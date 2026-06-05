pub const Node = union(enum) {
    document: DocumentNode,
    doctype: DoctypeNode,
    element: ElementNode,
    text: TextNode,

    pub fn format(self: Node, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        try switch (self) {
            .document => |doc| doc.format(writer),
            .doctype => |dt| dt.format(writer),
            .element => |el| el.format(writer),
            .text => |text| text.format(writer),
        };
    }
};

pub const DocumentNode = struct {
    children: std.ArrayList(*Node),

    pub fn format(self: DocumentNode, writer: *std.Io.Writer) !void {
        for (self.children.items) |child| try child.format(writer);
    }
};

pub const DoctypeNode = struct {
    literal: []const u8,

    pub fn format(self: DoctypeNode, writer: *std.Io.Writer) !void {
        try writer.print("{s}", .{self.literal});
    }
};

pub const ElementNode = struct {
    name: []const u8,
    attributes: []const Attribute,
    self_closing: bool = false,
    children: std.ArrayList(*Node),

    pub fn format(self: ElementNode, writer: *std.Io.Writer) !void {
        try writer.print("<{s}", .{self.name});
        for (self.attributes) |attr| try writer.print(" {f}", .{attr});
        if (self.self_closing) try writer.print("/", .{});
        try writer.print(">", .{});

        if (!self.self_closing) {
            for (self.children.items) |child| {
                try child.format(writer);
            }

            try writer.print("</{s}>", .{self.name});
        }
    }
};

pub const Attribute = struct {
    name: []const u8,
    value: ?[]const u8,

    pub fn format(self: Attribute, writer: *std.Io.Writer) !void {
        try writer.print("{s}", .{self.name});
        if (self.value) |value| {
            try writer.print("=\"{s}\"", .{value});
        }
    }
};

pub const TextNode = struct {
    literal: []const u8,
    
    pub fn format(self: TextNode, writer: *std.Io.Writer) !void {
        try writer.print("{s}", .{self.literal});
    }
};

const std = @import("std");
