const Parser = @This();

const std = @import("std");
const Allocator = std.mem.Allocator;
const Ast = @import("Ast.zig");

allocator: Allocator,
src: []const u8,
pos: usize = 0,
nodes: []Ast.Node,
node_count: usize = 0,
roots: std.ArrayList(*Ast.Node),

pub fn init(allocator: Allocator, src: []const u8) !Parser {
    const capacity = src.len / 8 + 16;
    return .{
        .allocator = allocator,
        .src = src,
        .nodes = try allocator.alloc(Ast.Node, capacity),
        .roots = try std.ArrayList(*Ast.Node).initCapacity(allocator, capacity / 4 + 4),
    };
}

fn allocNode(p: *Parser) !*Ast.Node {
    if (p.node_count >= p.nodes.len) return error.OutOfMemory;
    const node = &p.nodes[p.node_count];
    p.node_count += 1;
    return node;
}

pub fn parse(p: *Parser) !Ast {
    std.debug.print("{s}\n", .{p.src});
    while (p.pos < p.src.len) {
        const node = switch (p.src[p.pos]) {
            '#' => try p.parseHeading(),
            '-' => switch (p.src[p.pos + 1]) {
                '-' => try p.parseFrontmatter(),
                else => try p.parseUnorderedList(),
            },
            '`' => switch (p.src[p.pos + 1]) {
                '`' => try p.parseBlockCode(),
                else => try p.parseParagraph(),
            },
            '1' => switch (p.src[p.pos + 1]) {
                '.' => try p.parseOrderedList(),
                else => try p.parseParagraph(),
            },
            '>' => try p.parseBlockQuote(),
            else => try p.parseParagraph(),
        };
        try p.roots.append(p.allocator, node);
    }
    return .{ .nodes = p.roots.items };
}

fn parseHeading(p: *Parser) !*Ast.Node {
    const start = p.pos;
    p.skipWhile('#');
    const level: u8 = @intCast(p.pos - start);

    p.skipWhitespace();

    const text_start = p.pos;
    p.skipUntil('\n');

    const heading_node = try p.allocNode();
    heading_node.* = .{ .data = .{ .heading = .{ .level = level } } };

    const text_node = try p.allocNode();
    text_node.* = .{ .data = .{ .text = .{ .content = p.src[text_start..p.pos] } } };
    heading_node.data.heading.first_child = text_node;

    p.eat('\n');

    return heading_node;
}

fn parseFrontmatter(p: *Parser) !*Ast.Node {
    if (!std.mem.eql(u8, p.src[p.pos..p.pos+3], "---")) return error.ParseError;
    p.pos += 3;

    p.skipWhitespace();
    try p.expect('\n');

    const node = try p.allocNode();
    node.* = .{ .data = .{ .frontmatter = undefined } };

    while (p.pos < p.src.len) {
        if (std.mem.eql(u8, p.src[p.pos..p.pos+3], "---")) break;

        var start = p.pos;
        p.skipUntil(':');
        if (p.pos == start) return error.ParseError;

        const key = std.mem.trim(u8, p.src[start..p.pos], " \t");
        p.pos += 1; // skip `:`

        start = p.pos;
        p.skipUntil('\n');
        if (p.pos == start) return error.ParseError;

        const value = p.src[start..p.pos];
        p.pos += 1; // skip newline

        const value_parser = frontmatter_value_parsers.get(key) orelse {
            p.skipFind('\n');
            continue;
        };
        try value_parser(&node.data.frontmatter, value);
    }

    if (p.pos >= p.src.len) return error.ParseError;
    p.pos += 3;

    return node;
}

const frontmatter_value_parsers: std.StaticStringMap(*const fn(*Ast.Node.Frontmatter, []const u8) anyerror!void) = .initComptime(.{
    .{"title", parseFrontmatterTitle},
    .{"description", parseFrontmatterDescription},
    .{"publish_date", parseFrontmatterPublishDate},
});

fn parseFrontmatterTitle(f: *Ast.Node.Frontmatter, s: []const u8) !void {
    f.title = std.mem.trim(u8, s, " \t");
}

fn parseFrontmatterDescription(f: *Ast.Node.Frontmatter, s: []const u8) !void {
    f.description = std.mem.trim(u8, s, " \t");
}

fn parseFrontmatterPublishDate(f: *Ast.Node.Frontmatter, s: []const u8) !void {
    f.publish_date = try .parse(std.mem.trim(u8, s, " \t"));
}

fn parseParagraph(p: *Parser) !*Ast.Node {
    const text_start = p.pos;

    while (p.pos < p.src.len) {
        if (p.src[p.pos] == '\n' and p.pos + 1 < p.src.len and p.src[p.pos + 1] == '\n') break;
        if (p.src[p.pos] == '\n' and p.pos + 1 == p.src.len) break;
        p.pos += 1;
    }

    const paragraph_node = try p.allocNode();
    paragraph_node.* = .{ .data = .{ .paragraph = .{ .first_child = try p.parseInline(p.src[text_start..p.pos]) } } };

    p.eat('\n');
    p.eat('\n');

    return paragraph_node;
}

fn parseInline(p: *Parser, text: []const u8) !?*Ast.Node {
    var head: ?*Ast.Node = null;
    var tail: ?*Ast.Node = null;
    var pos: usize = 0;

    while (pos < text.len) switch (text[pos]) {
        '`' => {
            const code_start = pos + 1;
            pos = code_start;
            while (pos < text.len and text[pos] != '`') pos += 1;
            if (pos == text.len) return error.ParseError;

            const node = try p.allocNode();
            node.* = .{ .data = .{ .inline_code = .{ .content = text[code_start..pos] } } };
            pos += 1; // eat '`'

            if (tail) |t| t.next = node else head = node;
            tail = node;
        },
        '_' => {
            pos += 1;
            const start = pos;
            while (pos < text.len and text[pos] != '_') pos += 1;
            if (pos == text.len) return error.ParseError;

            const first_child = try p.parseInline(text[start..pos]);

            const node = try p.allocNode();
            node.* = .{ .data = .{ .italic = .{ .first_child = first_child } } };
            pos += 1; // eat '_'

            if (tail) |t| t.next = node else head = node;
            tail = node;
        },
        '*' => switch (text[pos + 1]) {
            '*' => {
                pos += 2;
                const start = pos;
                while (pos < text.len) switch (text[pos]) {
                    '*' => switch (text[pos + 1]) {
                        '*' => break,
                        else => pos += 1,
                    },
                    else => pos += 1,
                };
                if (pos == text.len) return error.ParseError;

                const first_child = try p.parseInline(text[start..pos]) orelse return error.ParseError;

                const node = try p.allocNode();
                node.* = .{ .data = .{ .strong = .{ .first_child = first_child } } };

                pos += 2; // eat "**"

                if (tail) |t| t.next = node else head = node;
                tail = node;
            },
            else => {
                pos += 1;
                const start = pos;
                while (pos < text.len and text[pos] != '*') pos += 1;
                if (pos == text.len) return error.ParseError;

                const first_child = try p.parseInline(text[start..pos]) orelse return error.ParseError;

                const node = try p.allocNode();
                node.* = .{ .data = .{ .italic = .{ .first_child = first_child } } };

                pos += 1; // eat '*'

                if (tail) |t| t.next = node else head = node;
                tail = node;
            },
        },
        '[' => {
            pos += 1;
            var start = pos;
            while (pos < text.len and text[pos] != ']') pos += 1;
            if (pos == text.len) return error.ParseError;

            const first_child = try p.parseInline(text[start..pos]);
            pos += 1; // eat ']'

            if (text[pos] != '(') return error.ParseError;
            pos += 1; // eat '('
            start = pos;

            while (pos < text.len and text[pos] != ')') pos += 1;
            if (pos == text.len) return error.ParseError;

            const url = text[start..pos];
            pos += 1; // eat ')'

            const node = try p.allocNode();
            node.* = .{ .data = .{ .link = .{ .url = url, .first_child = first_child } } };

            if (tail) |t| t.next = node else head = node;
            tail = node;
        },
        else => {
            const text_start = pos;
            while (pos < text.len) switch (text[pos]) {
                '`', '_', '*', '[' => break,
                else => pos += 1,
            };

            const node = try p.allocNode();
            node.* = .{ .data = .{ .text = .{ .content = text[text_start..pos] } } };

            if (tail) |t| t.next = node else head = node;
            tail = node;
        },
    };

    return head;
}

fn parseBlockCode(p: *Parser) !*Ast.Node {
    if (!std.mem.eql(u8, p.src[p.pos..p.pos+3], "```")) return error.ParseError;
    p.pos += 3;

    var lang: ?[]const u8 = null;
    if (p.src[p.pos] != '\n') {
        const start = p.pos;
        p.skipUntil('\n');
        lang = p.src[start..p.pos];
    }
    p.pos += 1;

    const start = p.pos;
    while (p.pos < p.src.len) switch (p.src[p.pos]) {
        '`' => {
            if (p.src[p.pos + 1] == '`' and p.src[p.pos + 2] == '`') break;
            p.pos += 1;
        },
        else => p.pos += 1,
    };

    const content = std.mem.trim(u8, p.src[start..p.pos], " \n");
    p.pos += 3;

    p.eat('\n');

    const node = try p.allocNode();
    node.* = .{ .data = .{ .block_code = .{ .content = content, .lang = lang } } };
    return node;
}

fn parseUnorderedList(p: *Parser) !*Ast.Node {
    var first_child: ?*Ast.Node = null;
    var cur: ?*Ast.Node = null;

    while (p.pos < p.src.len and p.src[p.pos] == '-') {
        p.pos += 2;

        const start = p.pos;
        p.skipUntil('\n');

        const child = try p.parseInline(p.src[start..p.pos]) orelse return error.ParseError;

        const node = try p.allocNode();
        node.* = .{ .data = .{ .list_item = .{ .first_child = child } } };

        if (cur) |c| c.next = node else first_child = node;
        cur = node;

        p.eat('\n');
    }

    if (first_child == null) return error.ParseError;

    const node = try p.allocNode();
    node.* = .{ .data = .{ .unordered_list = .{ .first_child = first_child.? } } };

    return node;
}

fn parseOrderedList(p: *Parser) !*Ast.Node {
    var head: ?*Ast.Node = null;
    var tail: ?*Ast.Node = null;

    while (p.pos < p.src.len) switch (p.src[p.pos]) {
        '1'...'9' => switch (p.src[p.pos + 1]) {
            '.' => {
                p.pos += 3;

                const start = p.pos;
                p.skipUntil('\n');

                const child = try p.parseInline(p.src[start..p.pos]) orelse return error.ParseError;

                const node = try p.allocNode();
                node.* = .{ .data = .{ .list_item = .{ .first_child = child } } };

                if (tail) |t| t.next = node else head = node;
                tail = node;

                p.eat('\n');
            },
            else => break,
        },
        else => break,
    };

    if (head == null) return error.ParseError;

    const node = try p.allocNode();
    node.* = .{ .data = .{ .ordered_list = .{ .first_child = head.? } } };

    return node;
}

fn parseBlockQuote(p: *Parser) !*Ast.Node {
    var head: ?*Ast.Node = null;
    var tail: ?*Ast.Node = null;

    while (p.pos < p.src.len and p.src[p.pos] == '>') {
        p.eat('>');
        p.eat(' ');

        const start = p.pos;
        p.skipUntil('\n');

        const text = std.mem.trim(u8, p.src[start..p.pos], " \t");

        if (text.len > 0) {
            const para = try p.allocNode();
            para.* = .{ .data = .{ .paragraph = .{ .first_child = try p.parseInline(text) orelse return error.ParseError } } };
            if (tail) |t| t.next = para else head = para;
            tail = para;
        }

        p.eat('\n');
    }

    if (head == null) return error.ParseError;

    const quote = try p.allocNode();
    quote.* = .{ .data = .{ .block_quote = .{ .first_child = head.? } } };
    return quote;
}

fn eat(p: *Parser, target: u8) void {
    if (p.pos < p.src.len and p.src[p.pos] == target) p.pos += 1;
}

fn skipWhitespace(p: *Parser) void {
    p.skipWhileAny(" \t");
}

fn skipWhile(p: *Parser, target: u8) void {
    while (p.pos < p.src.len and p.src[p.pos] == target) p.pos += 1;
}

fn skipWhileAny(p: *Parser, targets: []const u8) void {
    while (p.pos < p.src.len) {
        var end = true;
        for (targets) |target| {
            if (p.src[p.pos] == target) {
                end = false;
                break;
            }
        }
        if (end) break;
        p.pos += 1;
    }
}

fn expect(p: *Parser, expected: u8) !void {
    if (p.src[p.pos] != expected) {
        std.debug.print("expected={}, got={}\n", .{expected, p.src[p.pos]});
        return error.ParseError;
    }
    p.pos += 1;
}

fn skipFind(p: *Parser, target: u8) void {
    p.skipUntil(target);
    p.eat(target);
}

fn skipUntil(p: *Parser, target: u8) void {
    while (p.pos < p.src.len and p.src[p.pos] != target) p.pos += 1;
}

test "frontmatter" {
    try testAst(
        \\---
        \\title: Article title
        \\description: More words here
        \\publish_date: 2026-06-12
        \\---
    , &.{
        .{ 
            .data = .{
                .frontmatter = .{
                    .title = "Article title",
                    .description = "More words here",
                    .publish_date = .{ .year = 2026, .month = 6, .day = 12 },
                },
            },
        },
    });
}

test "heading" {
    const text_node = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(text_node);

    text_node.* = .{ .data = .{ .text = .{ .content = "heading" } } };

    try testAst("### heading", &.{
        .{ .data = .{ .heading = .{ .level = 3, .first_child = text_node } } },
    });
}

test "paragraphs" {
    const p1_text = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(p1_text);

    p1_text.* = .{ .data = .{ .text = .{ .content = "paragraph 1" } } };

    const p2_text = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(p2_text);

    p2_text.* = .{ .data = .{ .text = .{ .content = "paragraph 2" } } };

    try testAst(
        \\paragraph 1
        \\
        \\paragraph 2
    , &.{
        .{ .data = .{ .paragraph = .{ .first_child = p1_text } } },
        .{ .data = .{ .paragraph = .{ .first_child = p2_text } } },
    });
}

test "inline code" {
    const code = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(code);

    code.* = .{ .data = .{ .inline_code = .{ .content = "code here" } } };

    try testAst("`code here`", &.{
        .{ .data = .{ .paragraph = .{ .first_child = code } } },
    });
}

test "code inside paragraph" {
    const t1 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(t1);

    t1.* = .{ .data = .{ .text = .{ .content = "hello world " } } };

    const code = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(code);

    code.* = .{ .data = .{ .inline_code = .{ .content = "code here" } } };

    const t2 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(t2);

    t2.* = .{ .data = .{ .text = .{ .content = " text after" } } };
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();

    t1.next = code;
    code.next = t2;

    try testAst("hello world `code here` text after", &.{
        .{ .data = .{ .paragraph = .{ .first_child = t1 } } },
    });
}

test "code blocks" {
    try testAst(
        \\```js
        \\function hello() {
        \\  console.log("world");
        \\}
    , &.{
        .{
            .data = .{
                .block_code = .{
                    .lang = "js",
                    .content =
                        \\function hello() {
                        \\  console.log("world");
                        \\}
                },
            },
        },
    });
}

test "strong" {
    const strong_node = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(strong_node);

    strong_node.* = .{ .data = .{ .strong = .{ .first_child = undefined } } };

    const text_node = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(text_node);

    text_node.* = .{ .data = .{ .text = .{ .content = "strong text" } } };

    strong_node.data.strong.first_child = text_node;

    try testAst("**strong text**", &.{
        .{ .data = .{ .paragraph = .{ .first_child = strong_node } } },
    });
}

test "italic" {
    const italic_node = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(italic_node);

    italic_node.* = .{ .data = .{ .italic = .{ .first_child = undefined } } };

    const text_node = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(text_node);

    text_node.* = .{ .data = .{ .text = .{ .content = "italic text" } } };

    italic_node.data.italic.first_child = text_node;

    try testAst("_italic text_", &.{
        .{ .data = .{ .paragraph = .{ .first_child = italic_node } } },
    });
}

test "links" {
    const link = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(link);
    link.* = .{ .data = .{ .link = .{ .url = "https://example.com" } } };

    const text = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(text);
    text.* = .{ .data = .{ .text = .{ .content = "foo" } } };

    link.data.link.first_child = text;

    try testAst("[foo](https://example.com)", &.{
        .{ .data = .{ .paragraph = .{ .first_child = link } } },
    });
}

test "unordered list" {
    const li1 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(li1);
    li1.* = .{ .data = .{ .list_item = .{ .first_child = undefined } } };

    const li1_text = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(li1_text);
    li1_text.* = .{ .data = .{ .text = .{ .content = "foo" } } };

    li1.data.list_item.first_child = li1_text;

    const li2 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(li2);
    li2.* = .{ .data = .{ .list_item = .{ .first_child = undefined } } };

    const li2_text = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(li2_text);
    li2_text.* = .{ .data = .{ .text = .{ .content = "bar" } } };

    li2.data.list_item.first_child = li2_text;

    li1.next = li2;

    try testAst(
        \\- foo
        \\- bar
    , &.{
        .{ .data = .{ .unordered_list = .{ .first_child = li1 } } },
    });
}

test "ordered list" {
    const li1 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(li1);
    li1.* = .{ .data = .{ .list_item = .{ .first_child = undefined } } };

    const li1_text = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(li1_text);
    li1_text.* = .{ .data = .{ .text = .{ .content = "foo" } } };

    li1.data.list_item.first_child = li1_text;

    const li2 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(li2);
    li2.* = .{ .data = .{ .list_item = .{ .first_child = undefined } } };

    const li2_text = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(li2_text);
    li2_text.* = .{ .data = .{ .text = .{ .content = "bar" } } };

    li2.data.list_item.first_child = li2_text;

    li1.next = li2;

    try testAst(
        \\1. foo
        \\2. bar
    , &.{
        .{ .data = .{ .ordered_list = .{ .first_child = li1 } } },
    });
}

test "block quote" {
    const text1 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(text1);
    text1.* = .{ .data = .{ .text = .{ .content = "hello" } } };

    const p1 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(p1);
    p1.* = .{ .data = .{ .paragraph = .{ .first_child = text1 } } };

    const text2 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(text2);
    text2.* = .{ .data = .{ .text = .{ .content = "world" } } };

    const p2 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(p2);
    p2.* = .{ .data = .{ .paragraph = .{ .first_child = text2 } } };

    p1.next = p2;

    try testAst(
        \\> hello
        \\> world
    , &.{
        .{ .data = .{ .block_quote = .{ .first_child = p1 } } },
    });
}

test "block quote with blank line" {
    const text1 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(text1);
    text1.* = .{ .data = .{ .text = .{ .content = "hello" } } };

    const p1 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(p1);
    p1.* = .{ .data = .{ .paragraph = .{ .first_child = text1 } } };

    const text2 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(text2);
    text2.* = .{ .data = .{ .text = .{ .content = "world" } } };

    const p2 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(p2);
    p2.* = .{ .data = .{ .paragraph = .{ .first_child = text2 } } };

    p1.next = p2;

    try testAst(
        \\> hello
        \\>
        \\> world
    , &.{
        .{ .data = .{ .block_quote = .{ .first_child = p1 } } },
    });
}

test "link in paragraph" {
    const t1 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(t1);
    t1.* = .{ .data = .{ .text = .{ .content = "hello world " } } };

    const link_text = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(link_text);
    link_text.* = .{ .data = .{ .text = .{ .content = "link text" } } };

    const link = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(link);
    link.* = .{ .data = .{ .link = .{ .url = "https://example.org", .first_child = link_text } } };

    const t2 = try std.testing.allocator.create(Ast.Node);
    defer std.testing.allocator.destroy(t2);
    t2.* = .{ .data = .{ .text = .{ .content = " text after" } } };

    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();

    t1.next = link;
    link.next = t2;

    try testAst("hello world [link text](https://example.org) text after", &.{
        .{ .data = .{ .paragraph = .{ .first_child = t1 } } },
    });
}

fn testAst(src: []const u8, expected: []const Ast.Node) !void {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();

    var p: Parser = try .init(arena.allocator(), src);
    const ast = try p.parse();

    try testNodes(expected, ast.nodes);
}

fn testNodes(expected: []const Ast.Node, actual: []*Ast.Node) !void {
    try std.testing.expectEqual(expected.len, actual.len);
    for (0..expected.len) |i| {
        try testNode(expected[i], actual[i].*);
    }
}

fn testNode(expected: Ast.Node, actual: Ast.Node) anyerror!void {
    switch (expected.data) {
        .frontmatter => try testFrontmatter(expected.data.frontmatter, actual.data.frontmatter),
        .heading => try testHeading(expected.data.heading, actual.data.heading),
        .paragraph => try testParagraph(expected.data.paragraph, actual.data.paragraph),
        .block_code => try testBlockCode(expected.data.block_code, actual.data.block_code),
        .inline_code => try testInlineCode(expected.data.inline_code, actual.data.inline_code),
        .strong => try testStrong(expected.data.strong, actual.data.strong),
        .italic => try testItalic(expected.data.italic, actual.data.italic),
        .link => try testLink(expected.data.link, actual.data.link),
        .unordered_list => try testUnorderedList(expected.data.unordered_list, actual.data.unordered_list),
        .ordered_list => try testOrderedList(expected.data.ordered_list, actual.data.ordered_list),
        .list_item => try testListItem(expected.data.list_item, actual.data.list_item),
        .block_quote => try testBlockQuote(expected.data.block_quote, actual.data.block_quote),
        .text => try testText(expected.data.text, actual.data.text),
    }

    if (expected.next) |e| {
        try testNode(e.*, actual.next.?.*);
    }
}

fn testFrontmatter(expected: Ast.Node.Frontmatter, actual: Ast.Node.Frontmatter) !void {
    try std.testing.expectEqualStrings(expected.title, actual.title);
    try std.testing.expectEqualStrings(expected.description, actual.description);
    try std.testing.expectEqual(expected.publish_date.year, actual.publish_date.year);
    try std.testing.expectEqual(expected.publish_date.month, actual.publish_date.month);
    try std.testing.expectEqual(expected.publish_date.day, actual.publish_date.day);
}

fn testHeading(expected: Ast.Node.Heading, actual: Ast.Node.Heading) !void {
    try std.testing.expectEqual(expected.level, actual.level);
    if (expected.first_child) |e| {
        try testNode(e.*, actual.first_child.?.*);
    }
}

fn testParagraph(expected: Ast.Node.Paragraph, actual: Ast.Node.Paragraph) !void {
    if (expected.first_child) |e| {
        try testNode(e.*, actual.first_child.?.*);
    }
}

fn testBlockCode(expected: Ast.Node.BlockCode, actual: Ast.Node.BlockCode) !void {
    if (expected.lang) |e| {
        try std.testing.expectEqualStrings(e, actual.lang.?);
    }
    try std.testing.expectEqualStrings(expected.content, actual.content);
}

fn testInlineCode(expected: Ast.Node.InlineCode, actual: Ast.Node.InlineCode) !void {
    try std.testing.expectEqualStrings(expected.content, actual.content);
}

fn testStrong(expected: Ast.Node.Strong, actual: Ast.Node.Strong) !void {
    if (expected.first_child) |e| {
        try testNode(e.*, actual.first_child.?.*);
    }
}

fn testItalic(expected: Ast.Node.Italic, actual: Ast.Node.Italic) !void {
    if (expected.first_child) |e| {
        try testNode(e.*, actual.first_child.?.*);
    }
}

fn testLink(expected: Ast.Node.Link, actual: Ast.Node.Link) !void {
    try std.testing.expectEqualStrings(expected.url, actual.url);
    if (expected.first_child) |e| {
        try testNode(e.*, actual.first_child.?.*);
    }
}

fn testUnorderedList(expected: Ast.Node.UnorderedList, actual: Ast.Node.UnorderedList) !void {
    try testNode(expected.first_child.?.*, actual.first_child.?.*);
}

fn testOrderedList(expected: Ast.Node.OrderedList, actual: Ast.Node.OrderedList) !void {
    try testNode(expected.first_child.?.*, actual.first_child.?.*);
}

fn testListItem(expected: Ast.Node.ListItem, actual: Ast.Node.ListItem) !void {
    try testNode(expected.first_child.?.*, actual.first_child.?.*);
}

fn testBlockQuote(expected: Ast.Node.BlockQuote, actual: Ast.Node.BlockQuote) !void {
    try testNode(expected.first_child.?.*, actual.first_child.?.*);
}

fn testText(expected: Ast.Node.Text, actual: Ast.Node.Text) !void {
    try std.testing.expectEqualStrings(expected.content, actual.content);
}
