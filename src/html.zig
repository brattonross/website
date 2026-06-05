const std = @import("std");
const Allocator = std.mem.Allocator;

const Tokenizer = @import("html/Tokenizer.zig");
const Parser = @import("html/Parser.zig");

const templ = @import("template.zig");

/// Compiles and writes the html template files at the provided paths into a single
/// file, located at the given output path, relative to the static output directory.
pub fn compileHtmlTemplates(arena: Allocator, io: std.Io, paths: []const []const u8, data: anytype, out_path: []const u8) !void {
    const rendered_html = try templ.renderFromFilepaths(arena, io, paths, data);

    var t: Tokenizer = .init(rendered_html);
    var p: Parser = try .init(arena, &t);
    const root = try p.parse();

    for (p.errors.items) |err| {
        std.debug.print("ERR: {s}\n", .{ err.message });
    }
    std.debug.assert(p.errors.items.len == 0);

    const cwd = std.Io.Dir.cwd();
    const output_path = try std.fs.path.join(arena, &.{ "zig-out", "static", out_path });
    if (std.fs.path.dirname(output_path)) |dirname| cwd.createDir(io, dirname, .default_dir) catch |err| switch (err) {
        std.Io.Dir.CreateDirError.PathAlreadyExists => {},
        else => return err,
    };
    const formatted_output = try std.fmt.allocPrint(arena, "{f}", .{root});
    try cwd.writeFile(io, .{ .data = formatted_output, .sub_path = output_path });
}
