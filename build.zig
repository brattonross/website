const std = @import("std");

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe = b.addExecutable(.{
        .name = "website",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });

    exe.root_module.linkSystemLibrary("cmark", .{});

    b.installArtifact(exe);

    const run_step = b.step("run", "Run the static site generator");

    const run_ssg = b.addRunArtifact(exe);
    run_ssg.step.dependOn(b.getInstallStep());

    _ = try run_ssg.step.addDirectoryWatchInput(b.path("content"));
    _ = try run_ssg.step.addDirectoryWatchInput(b.path("templates"));
    run_step.dependOn(&run_ssg.step);

    const run_tailwind = b.addSystemCommand(&.{
        "pnpx", "@tailwindcss/cli",
        "-i", "src/styles.css",
        "-o", "zig-out/static/styles.css",
        "--minify",
    });
    try run_tailwind.step.addWatchInput(b.path("src/styles.css"));
    _ = try run_tailwind.step.addDirectoryWatchInput(b.path("templates"));

    run_tailwind.step.dependOn(&run_ssg.step);
    run_step.dependOn(&run_tailwind.step);

    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });

    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_exe_tests.step);
}
