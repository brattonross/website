const std = @import("std");
const Allocator = std.mem.Allocator;
const Parser = @import("markdown/Parser.zig");
const Ast = @import("markdown/Ast.zig");

pub fn getAllBlogPosts(io: std.Io, arena: Allocator, path: []const u8) ![]BlogPost {
    const cwd = std.Io.Dir.cwd();
    var dir = try cwd.openDir(io, path, .{ .iterate = true });

    var blog_posts: std.ArrayList(BlogPost) = try .initCapacity(arena, 8);

    var iter = dir.iterate();
    while (try iter.next(io)) |entry| {
        const is_md_file = entry.kind == .file and std.mem.eql(u8, std.fs.path.extension(entry.name), ".md");
        if (!is_md_file) continue;

        const full_path = try std.fs.path.join(arena, &.{ path, entry.name });
        const contents = try cwd.readFileAlloc(io, full_path, arena, .unlimited);

        const post: BlogPost = try .parse(arena, contents, entry.name);
        try blog_posts.append(arena, post);
    }

    std.mem.sort(BlogPost, blog_posts.items, {}, BlogPost.lessThan);
    return blog_posts.toOwnedSlice(arena);
}

pub const BlogPost = struct {
    slug: []const u8,
    frontmatter: Ast.Node.Frontmatter,
    content_md: []const u8,

    pub fn parse(arena: Allocator, input: []const u8, filename: []const u8) !BlogPost {
        const normalized_input = std.mem.trim(u8, input, " \t\r\n");
        if (!std.mem.startsWith(u8, normalized_input, "---")) return error.InvalidBlogPost;

        const frontmatter_end = (std.mem.indexOf(u8, input[3..], "---") orelse return error.InvalidBlogPost) + 6;

        var p: Parser = try .init(arena, input[0..frontmatter_end]);
        const ast = try p.parse();

        if (ast.nodes.len < 1 and ast.nodes[0].data != .frontmatter) return error.InvalidBlogPost;
        const frontmatter = ast.nodes[0].data.frontmatter;

        const content_md = std.mem.trim(u8, input[frontmatter_end..], " \t\r\n");

        const slug = try arena.dupe(u8, std.fs.path.stem(filename));

        return .{
            .slug = slug,
            .frontmatter = frontmatter,
            .content_md = content_md,
        };
    }

    fn lessThan(_: void, a: BlogPost, b: BlogPost) bool {
        const date_a = a.frontmatter.publish_date;
        const date_b = b.frontmatter.publish_date;

        if (date_a.year != date_b.year) return date_a.year > date_b.year;
        if (date_a.month != date_b.month) return date_a.month > date_b.month;
        if (date_a.day != date_b.day) return date_a.day > date_b.day;

        return false;
    }
};
