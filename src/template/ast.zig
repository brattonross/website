pub const Node = union(enum) {
    // Plain text content.
    text: TextNode,
    // Templates that can be embedded elsewhere.
    template: TemplateNode,
    // Slots that templates can be placed into.
    slot: SlotNode,
    // For loop that outputs a template for each item in a collection.
    @"for": ForNode,
    // Property access like {{ post.frontmatter.title }}.
    property_access: PropertyAccessNode,
};

pub const TextNode = struct {
    text: []const u8,
};

pub const TemplateNode = struct {
    key: []const u8,
    children: []const Node,
};

pub const SlotNode = struct {
    key: []const u8,
};

pub const ForNode = struct {
    item_name: []const u8,
    property_name: []const u8,
    children: []const Node,
};

pub const PropertyAccessNode = struct {
    object: []const u8,
    path: []const u8,
};
