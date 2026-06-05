const Parser = @This();

t: *Tokenizer,

pub fn parse(p: *Parser, arena: Allocator) ![]Node {
    var nodes: std.ArrayList(Node) = try .initCapacity(arena, 64);

    while (try p.t.next()) |token| switch (token.kind) {
        .text => try nodes.append(arena, .{ .text = .{ .text = token.literal } }),
        .action => {
            const action = try parseAction(token.literal);
            switch (action) {
                .slot => |s| try nodes.append(arena, .{
                    .slot = .{ .key = s.key },
                }),
                .template => |t| {
                    const children = try p.parse(arena);
                    try nodes.append(arena, .{ .template = .{ .key = t.key, .children = children } });
                },
                .@"for" => |f| {
                    const children = try p.parse(arena);
                    try nodes.append(arena, .{
                        .@"for" = .{
                            .item_name = f.item_name,
                            .property_name = f.property_name,
                            .children = children,
                        },
                    });
                },
                .property_access => |pa| try nodes.append(arena, .{
                    .property_access = .{ .object = pa.object, .path = pa.path },
                }),
                .end => return nodes.toOwnedSlice(arena),
            }
        },
    };

    return nodes.toOwnedSlice(arena);
}

// Assumes that opening and closing braces are already validated by tokenizer.
fn parseAction(s: []const u8) !Action {
    var pos: usize = 2;
    while (isWhitespace(s[pos])) pos += 1;
    const start = pos;
    while (isIdentifierChar(s[pos])) pos += 1;
    const kind = s[start..pos];
    while (isWhitespace(s[pos])) pos += 1;
    const parse_fn = action_table.get(kind) orelse {
        if (pos < s.len and s[pos] == '.') {
            pos += 1;
            var end = s.len;
            while (end > pos and (s[end - 1] == '}' or s[end - 1] == ' ')) end -= 1;
            return .{ .property_access = .{ .object = kind, .path = s[pos..end] } };
        }
        return error.UnknownAction;
    };
    return try parse_fn(s[pos..]);
}

const ParseFn = *const fn([]const u8) anyerror!Action;
const action_table: std.StaticStringMap(ParseFn) = .initComptime(.{
    .{"template", parseTemplateAction},
    .{"slot", parseSlotAction},
    .{"for", parseForAction},
    .{"end", parseEndAction},
});

fn parseTemplateAction(s: []const u8) !Action {
    var pos: usize = 0;
    if (s[pos] == '"') pos += 1 else return error.InvalidAction;
    const start = pos;
    while (isIdentifierChar(s[pos])) pos += 1;
    if (pos == start) return error.InvalidAction;
    const key = s[start..pos];
    if (s[pos] == '"') pos += 1 else return error.InvalidAction;
    return .{ .template = .{ .key = key } };
}

fn parseSlotAction(s: []const u8) !Action {
    var pos: usize = 0;
    if (s[pos] == '"') pos += 1;
    const start = pos;
    while (isIdentifierChar(s[pos])) pos += 1;
    if (pos == start) {
        return error.InvalidAction;
    } else {
        const key = s[start..pos];
        if (s[pos] == '"') pos += 1 else return error.InvalidAction;
        return .{ .slot = .{ .key = key } };
    }
}

fn parseForAction(s: []const u8) !Action {
    // {{ for x in y }}
    //        ^
    var pos: usize = 0;
    while (isWhitespace(s[pos])) pos += 1;

    const name_start = pos;
    while (isIdentifierChar(s[pos])) pos += 1;
    const name = s[name_start..pos];

    while (isWhitespace(s[pos])) pos += 1;
    if (!std.mem.eql(u8, s[pos..pos+2], "in")) return error.InvalidAction;
    pos += 2;
    while (isWhitespace(s[pos])) pos += 1;

    const prop_start = pos;
    while (isIdentifierChar(s[pos])) pos += 1;
    const prop = s[prop_start..pos];

    return .{ .@"for" = .{ .item_name = name, .property_name = prop } };
}

fn parseEndAction(_: []const u8) !Action {
    return .{ .end = {} };
}

test parseAction {
    const test_cases = [_]struct{
        input: []const u8,
        expected: Action,
    }{
        .{ .input = "{{ template \"header\" }}", .expected = .{ .template = .{ .key = "header" } } },
        .{ .input = "{{template \"header\"}}", .expected = .{ .template = .{ .key = "header" } } },
        .{ .input = "{{ slot \"header\" }}", .expected = .{ .slot = .{ .key = "header" } } },
        .{ .input = "{{ end }}", .expected = .{ .end = {} } },
        .{ .input = "{{ for item in collection }}", .expected = .{ .@"for" = .{ .item_name = "item", .property_name = "collection" } } },
        .{ .input = "{{ post.frontmatter.title }}", .expected = .{ .property_access = .{ .object = "post", .path = "frontmatter.title" } } },
    };

    for (test_cases) |test_case| {
        const actual = try parseAction(test_case.input);
        switch (test_case.expected) {
            .template => |expected| try testTemplateAction(expected, actual.template),
            .slot => |expected| try testSlotAction(expected, actual.slot),
            .end => try std.testing.expect(actual.end == {}),
            .@"for" => |expected| try testForAction(expected, actual.@"for"),
            .property_access => |expected| try testPropertyAccessAction(expected, actual.property_access),
        }
    }
}

fn testTemplateAction(expected: TemplateAction, actual: TemplateAction) !void {
    try std.testing.expectEqualStrings(expected.key, actual.key);
}

fn testSlotAction(expected: SlotAction, actual: SlotAction) !void {
    try std.testing.expectEqualStrings(expected.key, actual.key);
}

fn testForAction(expected: ForAction, actual: ForAction) !void {
    try std.testing.expectEqualStrings(expected.item_name, actual.item_name);
    try std.testing.expectEqualStrings(expected.property_name, actual.property_name);
}

fn testPropertyAccessAction(expected: PropertyAccessAction, actual: PropertyAccessAction) !void {
    try std.testing.expectEqualStrings(expected.object, actual.object);
    try std.testing.expectEqualStrings(expected.path, actual.path);
}

fn isIdentifierChar(c: u8) bool {
    return switch (c) {
        'a'...'z', '_' => true,
        else => false,
    };
}

fn isWhitespace(c: u8) bool {
    return switch (c) {
        ' ', '\t' => true,
        else => false,
    };
}

const Action = union(enum) {
    template: TemplateAction,
    slot: SlotAction,
    end: void,
    @"for": ForAction,
    property_access: PropertyAccessAction,
};

const TemplateAction = struct {
    key: []const u8,
};

const SlotAction = struct {
    key: []const u8,
};

const ForAction = struct {
    item_name: []const u8,
    property_name: []const u8,
};

const PropertyAccessAction = struct {
    object: []const u8,
    path: []const u8,
};

const std = @import("std");
const Allocator = std.mem.Allocator;

const Tokenizer = @import("Tokenizer.zig");
const ast = @import("ast.zig");
const Node = ast.Node;
