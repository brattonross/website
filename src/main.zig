const std = @import("std");
const Allocator = std.mem.Allocator;

const blog = @import("blog.zig");
const markdown = @import("markdown.zig");
const templ = @import("template.zig");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const allocator = init.arena.allocator();

    const cwd: std.Io.Dir = .cwd();

    const layout_templ_path = try std.fs.path.join(allocator, &.{ "templates", "layout.html" });
    const layout_templ = try cwd.readFileAlloc(io, layout_templ_path, allocator, .unlimited);

    const index_templ_path = try std.fs.path.join(allocator, &.{ "templates", "index.html" });
    const index_templ = try cwd.readFileAlloc(io, index_templ_path, allocator, .unlimited);
    const index_compiled = try templ.compile(allocator, &.{layout_templ, index_templ});

    const blog_templ_path = try std.fs.path.join(allocator, &.{ "templates", "blog.html" });
    const blog_templ = try cwd.readFileAlloc(io, blog_templ_path, allocator, .unlimited);
    const blog_compiled = try templ.compile(allocator, &.{layout_templ, blog_templ});

    const blog_post_templ_path = try std.fs.path.join(allocator, &.{ "templates", "blog_post.html" });
    const blog_post_templ = try cwd.readFileAlloc(io, blog_post_templ_path, allocator, .unlimited);
    const blog_post_compiled = try templ.compile(allocator, &.{layout_templ, blog_post_templ});
    
    const index_html = try templ.render(allocator, index_compiled, .{});
    try writeFile(allocator, io, cwd, "index.html", index_html);
    std.log.info("wrote index.html", .{});

    const blog_posts = try blog.getAllBlogPosts(io, allocator, try std.fs.path.join(allocator, &.{ "content", "blog" }));

    const BlogPostData = struct {
        slug: []const u8,
        title: []const u8,
        description: []const u8,
        publish_date: []const u8,
    };
    var blog_data: std.ArrayList(BlogPostData) = try .initCapacity(allocator, blog_posts.len);
    for (blog_posts) |post| {
        try blog_data.append(allocator, .{
            .slug = post.slug,
            .title = post.frontmatter.title,
            .publish_date = try std.fmt.allocPrint(allocator, "{}-{:0>2}-{:0>2}", .{post.frontmatter.publish_date.year, post.frontmatter.publish_date.month, post.frontmatter.publish_date.day}),
            .description = post.frontmatter.description,
        });
    }

    const blog_html = try templ.render(allocator, blog_compiled, .{
        .blog_posts = blog_data.items,
    });
    try writeFile(allocator, io, cwd, "blog.html", blog_html);
    std.log.info("wrote blog.html", .{});

    for (blog_posts) |post| {
        var allocating: std.Io.Writer.Allocating = .init(allocator);
        defer allocating.deinit();

        try markdown.renderHtml(allocator, post.content_md, &allocating.writer);

        const filename = try std.fmt.allocPrint(allocator, "blog/{s}.html", .{post.slug});
        defer allocator.free(filename);

        const publish_date = try std.fmt.allocPrint(allocator, "{}-{:0>2}-{:0>2}", .{post.frontmatter.publish_date.year, post.frontmatter.publish_date.month, post.frontmatter.publish_date.day});
        defer allocator.free(publish_date);

        const blog_post_html = try templ.render(allocator, blog_post_compiled, .{
            .title = post.frontmatter.title,
            .publish_date = publish_date,
            .description = post.frontmatter.description,
            .content = allocating.written(),
        });
        try writeFile(allocator, io, cwd, filename, blog_post_html);
        std.log.info("wrote {s}", .{filename});
    }

    std.log.info("done", .{});
}

fn writeFile(gpa: Allocator, io: std.Io, cwd: std.Io.Dir, file_name: []const u8, data: []const u8) !void {
    const sub_path = try std.fs.path.join(gpa, &.{ "zig-out", "static", file_name });
    defer gpa.free(sub_path);

    try cwd.writeFile(io, .{
        .data = data,
        .sub_path = sub_path,
    });
}

test {
    _ = @import("template.zig");
    _ = @import("markdown.zig");
}
