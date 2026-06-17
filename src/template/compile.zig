pub const Registry = std.StringHashMap(Template);

pub const CompileError = struct {
    message: []const u8,
    name: []const u8,
};

pub const CompiledNode = union(enum) {
    text: ast.TextNode,
    resolved_slot: ResolvedSlotNode,
    @"for": CompiledForNode,
    property_access: ast.PropertyAccessNode,
};

pub const CompiledForNode = struct {
    item_name: []const u8,
    property_name: []const u8,
    children: []const CompiledNode,
};

pub const Template = struct {
    nodes: []const CompiledNode,
};

pub const ResolvedSlotNode = struct {
    template: *Template,
};

pub const Compiled = struct {
    nodes: []CompiledNode,
    registry: Registry,
    errors: []CompileError,
};

pub fn compile(arena: Allocator, templates: []const []const u8) !Compiled {
    var nodes: std.ArrayList(ast.Node) = try .initCapacity(arena, 64);
    for (templates) |t| try nodes.appendSlice(arena, try ast.parse(arena, t));
    return compileNodes(arena, nodes.items);
}

pub fn compileNodes(arena: Allocator, nodes: []const ast.Node) !Compiled {
    var output_nodes: std.ArrayList(CompiledNode) = try .initCapacity(arena, nodes.len);
    var registry: Registry = .init(arena);
    var errors: std.ArrayList(CompileError) = try .initCapacity(arena, nodes.len / 2);

    for (nodes) |node| switch (node) {
        .template => |t| {
            const res = try registry.getOrPut(t.key);
            if (res.found_existing) try errors.append(arena, .{
                .message = try std.fmt.allocPrint(arena, "duplicate template definition: {s}", .{t.key}),
                .name = t.key,
            }) else {
                const child_res = try compileNodes(arena, t.children);
                res.value_ptr.* = .{ .nodes = child_res.nodes };
            }
        },
        else => {},
    };

    for (nodes) |node| switch (node) {
        .slot => |s| {
            if (registry.getPtr(s.key)) |t| {
                try output_nodes.append(arena, .{ .resolved_slot = .{ .template = t } });
            } else {
                try errors.append(arena, .{
                    .message = try std.fmt.allocPrint(arena, "unknown template '{s}'", .{s.key}),
                    .name = s.key,
                });
            }
        },
        .text => |t| try output_nodes.append(arena, .{ .text = t }),
        .@"for" => |f| {
            const compiled_children = try compileNodes(arena, f.children);
            try output_nodes.append(arena, .{ .@"for" = .{
                .item_name = f.item_name,
                .property_name = f.property_name,
                .children = compiled_children.nodes,
            } });
        },
        .property_access => |pa| try output_nodes.append(arena, .{ .property_access = pa }),
        else => {},
    };
    
    return .{
        .nodes = try output_nodes.toOwnedSlice(arena),
        .registry = registry,
        .errors = try errors.toOwnedSlice(arena),
    };
}

test {
    var arena_allocator: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_allocator.deinit();

    const allocator = arena_allocator.allocator();

    const input: []const ast.Node = &.{
        .{ .template = .{ .key = "content", .children = &.{ .{ .text = .{ .text = "the actual content" } } } } },
        .{ .slot = .{ .key = "content" } },
    };

    const actual = try compileNodes(allocator, input);

    try std.testing.expectEqual(0, actual.errors.len);
    try std.testing.expectEqual(1, actual.registry.count());
    try std.testing.expectEqual(1, actual.nodes.len);
    try std.testing.expectEqualStrings("the actual content", actual.nodes[0].resolved_slot.template.nodes[0].text.text);
}

const std = @import("std");
const Allocator = std.mem.Allocator;
const ast = @import("ast.zig");
