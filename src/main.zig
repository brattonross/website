pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();

    const layout_path = try std.fs.path.join(arena, &.{ "templates", "layout.html" });
    const index_path = try std.fs.path.join(arena, &.{ "templates", "index.html" });

    const EmptyData = struct {};
    try html.compileHtmlTemplates(arena, io, &.{layout_path, index_path}, EmptyData{}, "index.html");
    std.log.info("wrote index.html", .{});

    const blog_posts = try blog.getAllBlogPosts(io, arena, try std.fs.path.join(arena, &.{ "content", "blog" }));

    const BlogPostData = struct {
        slug: []const u8,
        title: []const u8,
        description: []const u8,
        publish_date: []const u8,
    };
    var blog_data: std.ArrayList(BlogPostData) = try .initCapacity(arena, blog_posts.len);
    for (blog_posts) |post| {
        try blog_data.append(arena, .{
            .slug = post.slug,
            .title = post.frontmatter.title,
            .publish_date = try std.fmt.allocPrint(arena, "{}-{:0>2}-{:0>2}", .{post.frontmatter.publish_date.year, post.frontmatter.publish_date.month, post.frontmatter.publish_date.day}),
            .description = post.frontmatter.description,
        });
    }

    const blog_path = try std.fs.path.join(arena, &.{ "templates", "blog.html" });
    try html.compileHtmlTemplates(arena, io, &.{layout_path, blog_path}, .{
        .blog_posts = blog_data.items,
    }, "blog.html");
    std.log.info("wrote blog.html", .{});

    const blog_post_path = try std.fs.path.join(arena, &.{ "templates", "blog_post.html" });
    for (blog_posts) |post| {
        const document = c.cmark_parse_document(post.content_md.ptr, post.content_md.len, c.CMARK_OPT_DEFAULT);
        defer c.cmark_node_free(document);

        const html_content = c.cmark_render_html(document, c.CMARK_OPT_SMART | c.CMARK_OPT_NORMALIZE | c.CMARK_OPT_VALIDATE_UTF8);
        defer c.free(html_content);

        const filename = try std.fmt.allocPrint(arena, "blog/{s}.html", .{post.slug});

        try html.compileHtmlTemplates(arena, io, &.{layout_path, blog_post_path}, .{
            .title = post.frontmatter.title,
            .publish_date = try std.fmt.allocPrint(arena, "{}-{:0>2}-{:0>2}", .{post.frontmatter.publish_date.year, post.frontmatter.publish_date.month, post.frontmatter.publish_date.day}),
            .description = post.frontmatter.description,
            .content = std.mem.span(html_content),
        }, filename);
        std.log.info("wrote {s}", .{filename});
    }
}

const std = @import("std");
const Allocator = std.mem.Allocator;

const blog = @import("blog.zig");
const html = @import("html.zig");

const c = @cImport({
    @cInclude("cmark.h");
    @cInclude("stdlib.h");
});

test {
    _ = @import("html/Tokenizer.zig");
    _ = @import("template.zig");
}
