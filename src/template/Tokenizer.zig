const Tokenizer = @This();

pub const Token_Kind = enum {
    text,
    action,
};

pub const Token = struct {
    kind: Token_Kind,
    literal: []const u8,
};

const State = enum {
    initial,
    text,
    action,
    end,
};

const EOF = 0;

src: []const u8,
pos: usize = 0,

pub fn init(src: []const u8) Tokenizer {
    return .{ .src = src };
}


pub fn next(t: *Tokenizer) !?Token {
    var token: Token = .{
        .kind = undefined,
        .literal = undefined,
    };
    const start = t.pos;
    state: switch (State.initial) {
        .initial => switch (t.current()) {
            '{' => {
                token.kind = .action;
                continue :state .action;
            },
            EOF => return null,
            else => {
                token.kind = .text;
                continue :state .text;
            },
        },
        .text => while (true) switch (t.current()) {
            '{' => switch (t.peek()) {
                '{' => continue :state .end,
                else => t.advance(),
            },
            EOF => continue :state .end,
            else => t.advance(),
        },
        .action => while (true) switch (t.current()) {
            '}' => switch (t.peek()) {
                '}' => {
                    t.advanceN(2);
                    continue :state .end;
                },
                else => t.advance(),
            },
            EOF => return error.InvalidAction,
            else => t.advance(),
        },
        .end => {
            token.literal = t.src[start..t.pos];
            return token;
        },
    }

    return null;
}

fn advance(t: *Tokenizer) void {
    t.pos += 1;
}

fn advanceN(t: *Tokenizer, n: usize) void {
    for (0..n) |_| t.advance();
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

test {
    const test_cases = [_]struct {
        input: []const u8,
        expected: []const Token_Kind,
    }{
        // just text
        .{ .input = "hello world", .expected = &.{.text} },
        // just action
        .{ .input = "{{ action }}", .expected = &.{.action} },
        // mixed
        .{ .input = "before {{ action }} after", .expected = &.{ .text, .action, .text } },
    };

    for (test_cases) |test_case| {
        var t: Tokenizer = .init(test_case.input);
        for (test_case.expected) |expected| {
            const actual = try t.next();
            try std.testing.expectEqual(expected, actual.?.kind);
        }
    }
}

const std = @import("std");
