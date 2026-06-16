const std = @import("std");
const Allocator = std.mem.Allocator;
const Ast = @import("Ast.zig");

pub fn renderHtml(ast: Ast, writer: *std.Io.Writer) !void {
    for (ast.nodes) |node| try renderNode(node, writer);
}

fn renderNode(node: *Ast.Node, writer: *std.Io.Writer) anyerror!void {
    var cur: ?*Ast.Node = node;
    while (cur) |n| : (cur = n.next) switch (n.data) {
        .heading => |h| try renderHeading(h, writer),
        .paragraph => |p| try renderParagraph(p, writer),
        .inline_code => |c| try renderInlineCode(c, writer),
        .block_code => |c| try renderBlockCode(c, writer),
        .strong => |s| try renderStrong(s, writer),
        .italic => |i| try renderItalic(i, writer),
        .link => |l| try renderLink(l, writer),
        .unordered_list => |ul| try renderUnorderedList(ul, writer),
        .ordered_list => |ol| try renderOrderedList(ol, writer),
        .list_item => |li| try renderListItem(li, writer),
        .block_quote => |bq| try renderBlockQuote(bq, writer),
        .text => |t| try renderText(t, writer),
        else => {},
    };
}

fn renderHeading(heading: Ast.Node.Heading, writer: *std.Io.Writer) !void {
    try writer.print("<h{}>", .{ heading.level });
    if (heading.first_child) |child| try renderNode(child, writer);
    try writer.print("</h{}>", .{ heading.level });
}

fn renderParagraph(p: Ast.Node.Paragraph, writer: *std.Io.Writer) !void {
    try writer.writeAll("<p>");
    if (p.first_child) |child| try renderNode(child, writer);
    try writer.writeAll("</p>");
}

fn renderInlineCode(c: Ast.Node.InlineCode, writer: *std.Io.Writer) !void {
    try writer.writeAll("<code>");
    try writeEscape(c.content, writer);
    try writer.writeAll("</code>");
}

fn renderBlockCode(c: Ast.Node.BlockCode, writer: *std.Io.Writer) !void {
    try writer.writeAll("<pre><code>");
    try writeEscape(c.content, writer);
    try writer.writeAll("</code></pre>");
}

fn renderStrong(s: Ast.Node.Strong, writer: *std.Io.Writer) !void {
    try writer.writeAll("<strong>");
    if (s.first_child) |child| try renderNode(child, writer);
    try writer.writeAll("</strong>");
}

fn renderItalic(i: Ast.Node.Italic, writer: *std.Io.Writer) !void {
    try writer.writeAll("<em>");
    if (i.first_child) |child| try renderNode(child, writer);
    try writer.writeAll("</em>");
}

fn renderLink(l: Ast.Node.Link, writer: *std.Io.Writer) !void {
    try writer.print("<a href=\"{s}\">", .{l.url});
    if (l.first_child) |child| try renderNode(child, writer);
    try writer.writeAll("</a>");
}

fn renderUnorderedList(ul: Ast.Node.UnorderedList, writer: *std.Io.Writer) !void {
    try writer.writeAll("<ul>");
    if (ul.first_child) |child| try renderNode(child, writer);
    try writer.writeAll("</ul>");
}

fn renderOrderedList(ol: Ast.Node.OrderedList, writer: *std.Io.Writer) !void {
    try writer.writeAll("<ol>");
    if (ol.first_child) |child| try renderNode(child, writer);
    try writer.writeAll("</ol>");
}

fn renderListItem(li: Ast.Node.ListItem, writer: *std.Io.Writer) !void {
    try writer.writeAll("<li>");
    if (li.first_child) |child| try renderNode(child, writer);
    try writer.writeAll("</li>");
}

fn renderBlockQuote(bq: Ast.Node.BlockQuote, writer: *std.Io.Writer) !void {
    try writer.writeAll("<blockquote>");
    if (bq.first_child) |child| try renderNode(child, writer);
    try writer.writeAll("</blockquote>");
}

fn renderText(text: Ast.Node.Text, writer: *std.Io.Writer) !void {
    try writer.writeAll(text.content);
}

fn writeEscape(html: []const u8, writer: *std.Io.Writer) !void {
    for (html) |c| try switch (c) {
        '&' => writer.writeAll("&amp;"),
        '<' => writer.writeAll("&lt;"),
        '>' => writer.writeAll("&gt;"),
        '"' => writer.writeAll("&quot;"),
        '\'' => writer.writeAll("&#39;"),
        else => writer.writeByte(c),
    };
}

test "headings" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;
    try nodes.append(allocator, try makeHeading(allocator, 1, "heading 1"));
    try nodes.append(allocator, try makeHeading(allocator, 2, "heading 2"));
    try nodes.append(allocator, try makeHeading(allocator, 3, "heading 3"));
    try nodes.append(allocator, try makeHeading(allocator, 4, "heading 4"));
    try nodes.append(allocator, try makeHeading(allocator, 5, "heading 5"));
    try nodes.append(allocator, try makeHeading(allocator, 6, "heading 6"));
    
    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<h1>heading 1</h1><h2>heading 2</h2><h3>heading 3</h3><h4>heading 4</h4><h5>heading 5</h5><h6>heading 6</h6>",
    );
}

test "paragraph" {
    const allocator = std.testing.allocator;

    var nodes: std.ArrayList(*Ast.Node) = .empty;
    defer nodes.deinit(allocator);

    const text = try allocator.create(Ast.Node);
    defer allocator.destroy(text);

    text.* = .{ .data = .{ .text = .{ .content = "foo bar baz" } } };

    const p = try allocator.create(Ast.Node);
    defer allocator.destroy(p);

    p.* = .{ .data = .{ .paragraph = .{ .first_child = text } } };

    try nodes.append(allocator, p);

    try testRenderHtml(allocator, .{
        .nodes = nodes.items,
    }, "<p>foo bar baz</p>");
}

test "inline code" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const code = try allocator.create(Ast.Node);
    code.* = .{ .data = .{ .inline_code = .{ .content = "code here" } }};

    try nodes.append(allocator, code);
    
    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<code>code here</code>",
    );
}

test "block code" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const code = try allocator.create(Ast.Node);
    code.* = .{ .data = .{ .block_code = .{ .lang = "js", .content = 
        \\function hello() {
        \\  console.log("world");
        \\}
    } }};

    try nodes.append(allocator, code);
    
    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        \\<pre><code>function hello() {
        \\  console.log(&quot;world&quot;);
        \\}</code></pre>
    );
}

test "strong" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const text = try allocator.create(Ast.Node);
    text.* = .{ .data = .{ .text = .{ .content = "bold text" } } };

    const strong = try allocator.create(Ast.Node);
    strong.* = .{ .data = .{ .strong = .{ .first_child = text } } };

    try nodes.append(allocator, strong);
    
    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<strong>bold text</strong>",
    );
}

test "italic" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const text = try allocator.create(Ast.Node);
    text.* = .{ .data = .{ .text = .{ .content = "italic text" } } };

    const italic = try allocator.create(Ast.Node);
    italic.* = .{ .data = .{ .italic = .{ .first_child = text } } };

    try nodes.append(allocator, italic);
    
    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<em>italic text</em>",
    );
}

test "link" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const text = try allocator.create(Ast.Node);
    text.* = .{ .data = .{ .text = .{ .content = "see more" } } };

    const link = try allocator.create(Ast.Node);
    link.* = .{ .data = .{ .link = .{ .first_child = text, .url = "https://example.org" } } };

    try nodes.append(allocator, link);
    
    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<a href=\"https://example.org\">see more</a>",
    );
}

test "unordered list" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const li1_text = try allocator.create(Ast.Node);
    li1_text.* = .{ .data = .{ .text = .{ .content = "first item" } } };

    const li1 = try allocator.create(Ast.Node);
    li1.* = .{ .data = .{ .list_item = .{ .first_child = li1_text } } };

    const li2_text = try allocator.create(Ast.Node);
    li2_text.* = .{ .data = .{ .text = .{ .content = "second item" } } };

    const li2 = try allocator.create(Ast.Node);
    li2.* = .{ .data = .{ .list_item = .{ .first_child = li2_text } } };

    li1.next = li2;

    const ul = try allocator.create(Ast.Node);
    ul.* = .{ .data = .{ .unordered_list = .{ .first_child = li1 } } };

    try nodes.append(allocator, ul);
    
    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<ul><li>first item</li><li>second item</li></ul>",
    );
}

test "ordered list" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const li1_text = try allocator.create(Ast.Node);
    li1_text.* = .{ .data = .{ .text = .{ .content = "first item" } } };

    const li1 = try allocator.create(Ast.Node);
    li1.* = .{ .data = .{ .list_item = .{ .first_child = li1_text } } };

    const li2_text = try allocator.create(Ast.Node);
    li2_text.* = .{ .data = .{ .text = .{ .content = "second item" } } };

    const li2 = try allocator.create(Ast.Node);
    li2.* = .{ .data = .{ .list_item = .{ .first_child = li2_text } } };

    li1.next = li2;

    const ol = try allocator.create(Ast.Node);
    ol.* = .{ .data = .{ .ordered_list = .{ .first_child = li1 } } };

    try nodes.append(allocator, ol);

    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<ol><li>first item</li><li>second item</li></ol>",
    );
}

test "block quote" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const text1 = try allocator.create(Ast.Node);
    text1.* = .{ .data = .{ .text = .{ .content = "hello" } } };

    const p1 = try allocator.create(Ast.Node);
    p1.* = .{ .data = .{ .paragraph = .{ .first_child = text1 } } };

    const text2 = try allocator.create(Ast.Node);
    text2.* = .{ .data = .{ .text = .{ .content = "world" } } };

    const p2 = try allocator.create(Ast.Node);
    p2.* = .{ .data = .{ .paragraph = .{ .first_child = text2 } } };

    p1.next = p2;

    const bq = try allocator.create(Ast.Node);
    bq.* = .{ .data = .{ .block_quote = .{ .first_child = p1 } } };

    try nodes.append(allocator, bq);

    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<blockquote><p>hello</p><p>world</p></blockquote>",
    );
}

test "paragraph with various nodes" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var nodes: std.ArrayList(*Ast.Node) = .empty;

    const initial_text = try allocator.create(Ast.Node);
    initial_text.* = .{ .data = .{ .text = .{ .content = "initial text " } } };

    const strong_text = try allocator.create(Ast.Node);
    strong_text.* = .{ .data = .{ .text = .{ .content = "bold text" } } };

    const strong = try allocator.create(Ast.Node);
    strong.* = .{ .data = .{ .strong = .{ .first_child = strong_text } } };

    const italic_text = try allocator.create(Ast.Node);
    italic_text.* = .{ .data = .{ .text = .{ .content = "italic text" } } };

    const italic = try allocator.create(Ast.Node);
    italic.* = .{ .data = .{ .italic = .{ .first_child = italic_text } } };

    const link_text = try allocator.create(Ast.Node);
    link_text.* = .{ .data = .{ .text = .{ .content = "link text" } } };

    const link = try allocator.create(Ast.Node);
    link.* = .{ .data = .{ .link = .{ .url = "https://example.org", .first_child = link_text } } };

    const ending_text = try allocator.create(Ast.Node);
    ending_text.* = .{ .data = .{ .text = .{ .content = " ending text" } } };

    initial_text.next = strong;
    strong.next = italic;
    italic.next = link;
    link.next = ending_text;

    const p = try allocator.create(Ast.Node);
    p.* = .{ .data = .{ .paragraph = .{ .first_child = initial_text } } };

    try nodes.append(allocator, p);
    
    try testRenderHtml(
        allocator,
        .{ .nodes = nodes.items },
        "<p>initial text <strong>bold text</strong><em>italic text</em><a href=\"https://example.org\">link text</a> ending text</p>",
    );
}

fn testRenderHtml(gpa: Allocator, ast: Ast, expected: []const u8) !void {
    var allocating: std.Io.Writer.Allocating = .init(gpa);
    defer allocating.deinit();

    try renderHtml(ast, &allocating.writer);
    try allocating.writer.flush();

    const actual = allocating.written();
    try std.testing.expectEqualStrings(expected, actual);
}

fn makeHeading(allocator: Allocator, level: u8, content: []const u8) !*Ast.Node {
    const text = try allocator.create(Ast.Node);
    text.* = .{ .data = .{ .text = .{ .content = content } } };

    const heading = try allocator.create(Ast.Node);
    heading.* = .{ .data = .{ .heading = .{ .level = level, .first_child = text } } };

    return heading;
}
