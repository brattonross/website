# Website

My personal website, generated using a custom static site generator.

## Development

Take a look at the justfile for available recipes.

The Zig build system is used to build the SSG binary, and to generate the site itself.

- `just build` (or `zig build run`) generates the static web files
- `just serve` starts an HTTP server that you can use to preview the site locally
