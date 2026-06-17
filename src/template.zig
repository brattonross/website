pub const compile = @import("template/compile.zig").compile;
pub const render = @import("template/render.zig").render;

test {
    _ = @import("template/Parser.zig");
    _ = @import("template/Tokenizer.zig");
    _ = @import("template/compile.zig");
    _ = @import("template/render.zig");
}
