const Parser = @This();

arena: Allocator,
t: *Tokenizer,
root: *Node,
stack: std.ArrayList(*Node),
errors: std.ArrayList(ParseError),

pub const ParseError = struct {
    message: []const u8,
};

pub fn init(arena: Allocator, t: *Tokenizer) !Parser {
    const root = try arena.create(Node);
    root.* = .{ .document = .{ .children = try .initCapacity(arena, 1) } };

    const stack: std.ArrayList(*Node) = try .initCapacity(arena, 16);
    const errors: std.ArrayList(ParseError) = try .initCapacity(arena, 1);

    return .{ .arena = arena, .t = t, .root = root, .stack = stack, .errors = errors };
}

pub fn parse(p: *Parser) !*Node {
    while (p.t.next()) |token| switch (token.kind) {
        .doctype => {
            const node = try p.arena.create(Node);
            node.* = .{ .doctype = .{ .literal = token.literal } };
            try p.appendNode(node);
        },
        .opening_tag => {
            var pos: usize = 1;
            while (pos < token.literal.len) switch (token.literal[pos]) {
                'a'...'z', '0'...'9' => pos += 1,
                else => break,
            };
            const name = token.literal[1..pos];

            while (isWhitespace(token.literal[pos])) pos += 1;

            var attrs: std.ArrayList(Attribute) = try .initCapacity(p.arena, 2);

            while (isAlphabetic(token.literal[pos])) {
                var attr: Attribute = .{ .name = undefined, .value = null };

                const name_start = pos;
                while (isAlphabetic(token.literal[pos])) pos += 1;
                attr.name = token.literal[name_start..pos];

                if (token.literal[pos] == '=') {
                    pos += 2; // skip opening quote
                    const value_start = pos;
                    while (token.literal[pos] != '"') pos += 1;
                    attr.value = token.literal[value_start..pos];
                    pos += 1; // skip closing quote
                }

                while (isWhitespace(token.literal[pos])) pos += 1;

                try attrs.append(p.arena, attr);
            }

            const node = try p.arena.create(Node);
            node.* = .{
                .element = .{
                    .name = name,
                    .self_closing = token.self_closing,
                    .attributes = try attrs.toOwnedSlice(p.arena),
                    .children = try .initCapacity(p.arena, 4),
                },
            };

            try p.appendNode(node);
            if (!token.self_closing) try p.stack.append(p.arena, node);
        },
        .closing_tag => {
            if (p.stack.pop()) |top| {
                var pos: usize = 2;
                while (pos < token.literal.len) switch (token.literal[pos]) {
                    'a'...'z', '0'...'9' => pos += 1,
                    else => break,
                };
                const name = token.literal[2..pos];

                if (!std.mem.eql(u8, top.element.name, name)) {
                    try p.errors.append(p.arena, .{ .message = "mismatched closing tag" });
                }
            } else {
                try p.errors.append(p.arena, .{ .message = "unmatched closing tag" });
            }
        },
        .text => {
            if (std.mem.trim(u8, token.literal, " \t\r\n").len == 0) continue;
            const node = try p.arena.create(Node);
            node.* = .{ .text = .{ .literal = token.literal } };
            try p.appendNode(node);
        },
    };

    for (p.stack.items) |node| switch (node.*) {
        .element => try p.errors.append(p.arena, .{ .message = "unclosed tag" }),
        else => unreachable,
    };

    return p.root;
}

fn appendNode(p: *Parser, node: *Node) !void {
    if (p.stack.getLastOrNull()) |top| {
        try top.element.children.append(p.arena, node);
    } else {
        try p.root.document.children.append(p.arena, node);
    }
}

fn isWhitespace(c: u8) bool {
    return switch (c) {
        ' ', '\t', '\r', '\n' => true,
        else => false,
    };
}

fn isAlphabetic(c: u8) bool {
    return switch (c) {
        'a'...'z' => true,
        else => false,
    };
}

const Tokenizer = @import("Tokenizer.zig");
const ast = @import("ast.zig");
const Node = ast.Node;
const Attribute = ast.Attribute;

const std = @import("std");
const Allocator = std.mem.Allocator;
