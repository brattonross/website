const Tokenizer = @This();

src: []const u8,
pos: usize = 0,

pub fn init(src: []const u8) Tokenizer {
    return .{ .src = src };
}

const State = enum {
    start,
    doctype,
    open_tag,
    close_tag,
    text,
};

pub fn next(t: *Tokenizer) ?Token {
    t.skipWhitespace();

    const start = t.pos;
    var token: Token = .{ .kind = undefined, .literal = undefined };

    state: switch (State.start) {
        .start => switch (t.current()) {
            '<' => switch (t.peek()) {
                '!' => continue :state .doctype,
                '/' => continue :state .close_tag,
                else => continue :state .open_tag,
            },
            EOF => return null,
            else => continue :state .text,
        },
        .doctype => {
            while (t.current() != '>') t.advance();
            t.advance();
            token.kind = .doctype;
        },
        .open_tag => {
            while (t.current() != '>') t.advance();
            if (t.src[t.pos - 1] == '/') token.self_closing = true;
            t.advance();
            token.kind = .opening_tag;
        },
        .close_tag => {
            while (t.current() != '>') t.advance();
            t.advance();
            token.kind = .closing_tag;
        },
        .text => {
            while (t.current() != '<') t.advance();
            token.kind = .text;
        },
    }

    token.literal = t.src[start..t.pos];
    return token;
}

fn skipWhitespace(t: *Tokenizer) void {
    while (isWhitespace(t.current())) t.advance();
}

fn advance(t: *Tokenizer) void {
    if (t.pos >= t.src.len) return;
    t.pos += 1;
}

fn current(t: *Tokenizer) u8 {
    return t.charAt(t.pos);
}

fn peek(t: *Tokenizer) u8 {
    return t.charAt(t.pos + 1);
}

fn charAt(t: *Tokenizer, pos: usize) u8 {
    return if (pos >= t.src.len) EOF else t.src[pos];
}

fn isWhitespace(c: u8) bool {
    return switch (c) {
        ' ', '\t', '\r', '\n' => true,
        else => false,
    };
}

const EOF = 0;

pub const TokenKind = enum {
    doctype,
    opening_tag,
    closing_tag,
    text,
};

pub const Token = struct {
    kind: TokenKind,
    literal: []const u8,
    self_closing: bool = false,
};

test {
    var t: Tokenizer = .init("<div>hello world</div><div />");
    const expected = [_]Token{
        .{ .kind = .opening_tag, .literal = "<div>" },
        .{ .kind = .text, .literal = "hello world" },
        .{ .kind = .closing_tag, .literal = "</div>" },
        .{ .kind = .opening_tag, .literal = "<div />", .self_closing = true },
    };

    for (expected) |e| {
        const actual = t.next().?;
        try std.testing.expectEqual(e.kind, actual.kind);
        try std.testing.expectEqualStrings(e.literal, actual.literal);
        try std.testing.expectEqual(e.self_closing, actual.self_closing);
    }
}

const std = @import("std");
const Loc = @import("ast.zig").Loc;
