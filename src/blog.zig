const std = @import("std");
const Allocator = std.mem.Allocator;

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

const Date = struct {
    year: i32,
    month: u8,
    day: u8,

    pub fn parse(input: []const u8) !Date {
        var iter = std.mem.splitScalar(u8, input, '-');
        return .{
            .year = try std.fmt.parseInt(i32, iter.next() orelse return error.InvalidDate, 10),
            .month = try std.fmt.parseInt(u8, iter.next() orelse return error.InvalidDate, 10),
            .day = try std.fmt.parseInt(u8, iter.next() orelse return error.InvalidDate, 10),
        };
    }
};

pub const BlogPost = struct {
    slug: []const u8,
    frontmatter: Frontmatter,
    content_md: [:0]const u8,

    pub const Frontmatter = struct {
        title: []const u8,
        description: []const u8,
        publish_date: Date,
    };

    pub fn parse(arena: Allocator, input: []const u8, filename: []const u8) !BlogPost {
        const frontmatter_start_index = (std.mem.indexOf(u8, input, "---") orelse return error.InvalidBlogPost) + 3;
        const frontmatter_end_index = frontmatter_start_index + (std.mem.indexOf(u8, input[frontmatter_start_index..], "---") orelse return error.InvalidBlogPost);

        const frontmatter = try parseFrontmatter(arena, input[frontmatter_start_index..frontmatter_end_index]);

        const content_start_index = frontmatter_end_index + 3;
        const content_md = std.mem.trim(u8, input[content_start_index..], " \t\r\n");

        const slug = try arena.dupe(u8, std.fs.path.stem(filename));

        return .{ .slug = slug, .frontmatter = frontmatter, .content_md = try arena.dupeZ(u8, content_md) };
    }

    fn parseFrontmatter(arena: Allocator, input: []const u8) !Frontmatter {
        var fm: Frontmatter = undefined;

        var lines = std.mem.splitScalar(u8, input, '\n');
        while (lines.next()) |line| {
            const colon_idx = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            const key = std.mem.trim(u8, line[0..colon_idx], " \t\r");
            const value = std.mem.trim(u8, line[colon_idx + 1 ..], " \t\r");
            if (std.mem.eql(u8, key, "title")) {
                fm.title = try arena.dupe(u8, value);
            } else if (std.mem.eql(u8, key, "description")) {
                fm.description = try arena.dupe(u8, value);
            } else if (std.mem.eql(u8, key, "publish_date")) {
                fm.publish_date = try .parse(value);
            }
        }

        return fm;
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
