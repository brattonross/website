build args="":
    zig build run {{args}}

serve:
    caddy run --config Caddyfile
