build args="":
    zig build run {{args}}

serve:
    caddy run --config Caddyfile

deploy: build
    pnpm wrangler pages deploy

preview: build
    pnpm wrangler pages deploy --branch preview
