pub fn render(arena: Allocator, templates: []const []const u8, data: anytype) ![]const u8 {
    var nodes: std.ArrayList(Node) = try .initCapacity(arena, 64);

    for (templates) |template| try nodes.appendSlice(arena, try parse(arena, template));

    const result = try compile(arena, nodes.items);

    var writer: std.ArrayList(u8) = try .initCapacity(arena, 4096);
    try renderNodes(arena, result.nodes, data, &writer);

    return writer.toOwnedSlice(arena);
}

fn renderNodes(arena: Allocator, nodes: []const CompiledNode, data: anytype, writer: *std.ArrayList(u8)) !void {
    for (nodes) |node| switch (node) {
        .text => |t| try writer.appendSlice(arena, t.text),
        .resolved_slot => |s| try renderNodes(arena, s.template.nodes, data, writer),
        .@"for" => |f| {
            switch (@typeInfo(@TypeOf(data))) {
                .@"struct" => |si| {
                    inline for (si.fields) |field| {
                        if (std.mem.eql(u8, field.name, f.property_name)) {
                            switch (@typeInfo(field.type)) {
                                .pointer => |ptr| {
                                    const collection = @as([]const ptr.child, @field(data, field.name));
                                    for (collection) |item| {
                                        try renderNodes(arena, f.children, item, writer);
                                    }
                                },
                                else => std.debug.panic("expected a slice of values, but got {s}", .{@typeName(field.type)}),
                            }
                            break;
                        }
                    }
                },
                else => {},
            }
        },
        .property_access => |pa| try renderPropertyAccess(arena, data, pa.path, writer),
    };
}

fn renderPropertyAccess(arena: Allocator, obj: anytype, path: []const u8, writer: *std.ArrayList(u8)) !void {
    const value = try getPropertyValue(obj, path);
    try writer.appendSlice(arena, value);
}

fn getPropertyValue(obj: anytype, path: []const u8) ![]const u8 {
    const idx = std.mem.indexOfScalar(u8, path, '.');
    const prop = if (idx) |i| path[0..i] else path;
    const remainder = if (idx) |i| path[i+1..] else path;

    switch (@typeInfo(@TypeOf(obj))) {
        .@"struct" => |s| {
            inline for (s.fields) |field| {
                if (std.mem.eql(u8, field.name, prop)) {
                    switch (@typeInfo(field.type)) {
                        .@"struct" => return getPropertyValue(@field(obj, field.name), remainder),
                        .pointer => return @ptrCast(@field(obj, field.name)),
                        else => unreachable,
                    }
                    break;
                }
            }
        },
        else => {},
    }

    std.debug.print("wanted to get prop {s} from {}\n", .{path, obj});
    unreachable;
}

test {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    var writer: std.ArrayList(u8) = try .initCapacity(allocator, 4096);

    const Template = @import("compile.zig").Template;
    var registered_template: Template = .{ .nodes = &.{ .{ .text = .{ .text = "second text content" } } } };

    const input: []const CompiledNode = &.{
        .{ .text = .{ .text = "first text content, " } },
        .{ .resolved_slot = .{ .template = &registered_template } },
    };

    const Data = struct {};
    try renderNodes(allocator, input, Data{}, &writer);

    try std.testing.expectEqualStrings("first text content, second text content", writer.items);
}

test "for loop renders each item" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();
    var writer: std.ArrayList(u8) = try .initCapacity(allocator, 4096);

    const Item = struct { name: []const u8 };
    const Data = struct { items: []const Item };

    const input: []const CompiledNode = &.{
        .{ .text = .{ .text = "[" } },
        .{ .@"for" = .{
            .item_name = "item",
            .property_name = "items",
            .children = &.{
                .{ .text = .{ .text = "(" } },
                .{ .property_access = .{ .object = "item", .path = "name" } },
                .{ .text = .{ .text = ")" } },
            },
        } },
        .{ .text = .{ .text = "]" } },
    };

    const data = Data{ .items = &.{
        .{ .name = "a" },
        .{ .name = "b" },
        .{ .name = "c" },
    } };

    try renderNodes(allocator, input, data, &writer);

    try std.testing.expectEqualStrings("[(a)(b)(c)]", writer.items);
}

test "property access resolves nested path" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();
    var writer: std.ArrayList(u8) = try .initCapacity(allocator, 4096);

    const Inner = struct { value: []const u8 };
    const Outer = struct { inner: Inner };
    const Data = struct { outer: Outer };

    const input: []const CompiledNode = &.{
        .{ .property_access = .{ .object = "data", .path = "outer.inner.value" } },
    };

    const data = Data{ .outer = .{ .inner = .{ .value = "found it" } } };

    try renderNodes(allocator, input, data, &writer);

    try std.testing.expectEqualStrings("found it", writer.items);
}

test "for loop with property access inside body" {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();
    var writer: std.ArrayList(u8) = try .initCapacity(allocator, 4096);

    const Post = struct {
        frontmatter: struct { title: []const u8 },
    };
    const Data = struct { posts: []const Post };

    const input: []const CompiledNode = &.{
        .{ .text = .{ .text = "<ul>" } },
        .{ .@"for" = .{
            .item_name = "post",
            .property_name = "posts",
            .children = &.{
                .{ .text = .{ .text = "<li>" } },
                .{ .property_access = .{ .object = "post", .path = "frontmatter.title" } },
                .{ .text = .{ .text = "</li>" } },
            },
        } },
        .{ .text = .{ .text = "</ul>" } },
    };

    const data = Data{ .posts = &.{
        .{ .frontmatter = .{ .title = "First" } },
        .{ .frontmatter = .{ .title = "Second" } },
    } };

    try renderNodes(allocator, input, data, &writer);

    try std.testing.expectEqualStrings("<ul><li>First</li><li>Second</li></ul>", writer.items);
}

const std = @import("std");
const Allocator = std.mem.Allocator;
const Node = @import("ast.zig").Node;
const parse = @import("ast.zig").parse;
const compile = @import("compile.zig").compile;
const Compiled = @import("compile.zig").Compiled;
const CompiledNode = @import("compile.zig").CompiledNode;
