pub fn renderToFile(arena: Allocator, io: std.Io, paths: []const []const u8, data: anytype, out_file: []const u8) !void {
    const cwd: std.Io.Dir = .cwd();
    const out_path = try std.fs.path.join(arena, &.{ "zig-out", "static", out_file });
    if (std.fs.path.dirname(out_path)) |dir| cwd.createDir(io, dir, .default_dir) catch |err| switch (err) {
        std.Io.Dir.CreateDirError.PathAlreadyExists => {},
        else => return err,
    };

    const rendered = try renderFromFilepaths(arena, io, paths, data);
    try cwd.writeFile(io, .{ .data = rendered, .sub_path = out_path });
}

const TemplateFile = struct {
    path: []const u8,
    content: []const u8,
};

fn renderFromFilepaths(arena: Allocator, io: std.Io, paths: []const []const u8, data: anytype) ![]const u8 {
    var files: std.ArrayList(TemplateFile) = try .initCapacity(arena, 4);
    defer files.deinit(arena);

    const cwd = std.Io.Dir.cwd();

    for (paths) |path| {
        const content = try cwd.readFileAlloc(io, path, arena, .unlimited);
        try files.append(arena, .{ .content = content, .path = path });
    }

    return renderFiles(arena, files.items, data);
}

fn renderFiles(arena: Allocator, files: []const TemplateFile, data: anytype) ![]const u8 {
    var nodes: std.ArrayList(Node) = try .initCapacity(arena, 64);

    for (files) |f| {
        var t: Tokenizer = .init(f.content);
        var p: Parser = .{ .t = &t };
        try nodes.appendSlice(arena, try p.parse(arena));
    }

    const result = try compile(arena, nodes.items);

    var writer: std.ArrayList(u8) = try .initCapacity(arena, 4096);
    try renderNodes(arena, result.nodes, data, &writer);

    return writer.toOwnedSlice(arena);
}

const compile = @import("template/compile.zig").compile;
const renderNodes = @import("template/render.zig").renderNodes;

const Tokenizer = @import("template/Tokenizer.zig");
const Parser = @import("template/Parser.zig");
const Node = @import("template/ast.zig").Node;

const std = @import("std");
const Allocator = std.mem.Allocator;

test {
    _ = @import("template/Parser.zig");
    _ = @import("template/Tokenizer.zig");
    _ = @import("template/compile.zig");
    _ = @import("template/render.zig");
}
