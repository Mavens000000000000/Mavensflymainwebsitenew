# syntax=docker/dockerfile:1

# ─────────────────────────────────────────────────────────────────────────────
# Stage 1 — Build the Flutter web release bundle
# ─────────────────────────────────────────────────────────────────────────────
# cirruslabs :stable currently ships Dart 3.12.0; pubspec's SDK floor was
# relaxed to ^3.12.0 to match (patch releases add no language features, so
# the app compiles identically). Using the standard :stable tag avoids
# guessing a version-pinned tag that may not be published.
FROM ghcr.io/cirruslabs/flutter:stable AS build

# CI=true keeps Flutter/Dart non-interactive and suppresses analytics prompts;
# the explicit disables below make that intent unmistakable and stable across
# tool versions.
ENV CI=true \
    FLUTTER_SUPPRESS_ANALYTICS=true \
    PUB_CACHE=/root/.pub-cache

# The cirruslabs image ships the Flutter SDK as a git checkout; when the build
# runs it as a different uid, git aborts with "detected dodgy ownership".
# Marking every repository as safe covers both the SDK and the copied app
# source (Flutter shells out to git during the build). Analytics are disabled
# so nothing tries to phone home or write to an interactive prompt.
RUN git config --global --add safe.directory '*' \
    && flutter config --no-analytics --no-cli-animations \
    && dart --disable-analytics \
    && flutter --version

WORKDIR /app

# Resolve dependencies first so this layer is reused whenever only source (not
# the manifest) changes. pubspec.lock is present in the repo for reproducibility.
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

# Copy the rest of the source and build the static site.
#   --release              → optimized, tree-shaken output
#   --no-web-resources-cdn → bundle CanvasKit into build/web/canvaskit locally
#                            (no runtime dependency on gstatic.com)
COPY . .
RUN flutter build web --release --no-web-resources-cdn

# ─────────────────────────────────────────────────────────────────────────────
# Stage 2 — Prerender crawlable SEO HTML for every marketing route
# ─────────────────────────────────────────────────────────────────────────────
# Flutter/CanvasKit renders no crawlable text, so tool/seo/prerender.mjs stamps
# build/web/<route>/index.html for each of the 71 sitemap routes (unique title,
# meta description, canonical, JSON-LD, H1 + body) and regenerates sitemap.xml.
# nginx's `try_files $uri $uri/ /index.html` then serves these per-route files to
# crawlers while the Flutter app hydrates over them for users. Needs Node.
FROM node:20-alpine AS seo
WORKDIR /app
COPY tool ./tool
COPY web ./web
COPY --from=build /app/build/web ./build/web
RUN node tool/seo/prerender.mjs
# Best-effort IndexNow ping (Bing/Yandex) — never fails the build.
RUN node tool/seo/indexnow.mjs || true

# ─────────────────────────────────────────────────────────────────────────────
# Stage 3 — Serve the static bundle with nginx
# ─────────────────────────────────────────────────────────────────────────────
FROM nginx:alpine AS runtime

# SPA-aware server block (overwrites the stock default.conf).
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf

# Prerendered static site (Flutter build + per-route SEO HTML from stage 2).
COPY --from=seo /app/build/web /usr/share/nginx/html

# Coolify's Traefik terminates TLS and reverse-proxies the domain to this port.
EXPOSE 80

# busybox wget ships in nginx:alpine; the SPA exposes a lightweight /healthz.
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD wget --quiet --spider http://127.0.0.1/healthz || exit 1

# nginx:alpine's default CMD already runs nginx in the foreground.
