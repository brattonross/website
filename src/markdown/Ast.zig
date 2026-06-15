const std = @import("std");

const Ast = @This();

nodes: []*Node,

pub const Node = struct {
    data: Data,
    next: ?*Node = null,

    pub const Data = union(enum) {
        frontmatter: Frontmatter,
        heading: Heading,
        paragraph: Paragraph,
        inline_code: InlineCode,
        block_code: BlockCode,
        strong: Strong,
        italic: Italic,
        link: Link,
        unordered_list: UnorderedList,
        ordered_list: OrderedList,
        list_item: ListItem,
        block_quote: BlockQuote,
        text: Text,
    };

    pub const Frontmatter = struct {
        title: []const u8,
        description: []const u8,
        publish_date: Date,
    };

    pub const Date = struct {
        year: u16,
        month: u8,
        day: u8,

        pub fn parse(s: []const u8) !Date {
            var iter = std.mem.splitScalar(u8, s, '-');
            const year = try std.fmt.parseInt(u16, iter.next() orelse return error.InvalidDate, 10);
            const month = try std.fmt.parseInt(u8, iter.next() orelse return error.InvalidDate, 10);
            const day = try std.fmt.parseInt(u8, iter.next() orelse return error.InvalidDate, 10);
            return .{ .year = year, .month = month, .day = day };
        }
    };

    pub const Heading = struct {
        level: u8,
        first_child: ?*Node = null,
    };

    pub const Paragraph = struct {
        first_child: ?*Node = null,
    };

    pub const InlineCode = struct {
        content: []const u8,
    };

    pub const BlockCode = struct {
        lang: ?[]const u8 = null,
        content: []const u8,
    };

    pub const Strong = struct {
        first_child: ?*Node = null,
    };

    pub const Italic = struct {
        first_child: ?*Node = null,
    };

    pub const Link = struct {
        first_child: ?*Node = null,
        url: []const u8,
    };

    pub const UnorderedList = struct {
        first_child: ?*Node = null,
    };

    pub const OrderedList = struct {
        first_child: ?*Node = null,
    };

    pub const ListItem = struct {
        first_child: ?*Node = null,
    };

    pub const BlockQuote = struct {
        first_child: ?*Node = null,
    };

    pub const Text = struct {
        content: []const u8,
    };
};
