const std = @import("std");
const Allocator = std.mem.Allocator;
const Parser = @import("markdown/Parser.zig");
const _renderHtml = @import("markdown/render.zig").renderHtml;

pub fn renderHtml(gpa: Allocator, markdown: [:0]const u8, writer: *std.Io.Writer) !void {
    var p: Parser = .init(gpa, markdown);
    const ast = try p.parse();
    try _renderHtml(ast, writer);
}

test {
    _ = @import("markdown/Parser.zig");
    _ = @import("markdown/render.zig");
}
