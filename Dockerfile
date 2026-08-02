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

# ── Pre-compress every compressible asset (paired with gzip_static) ──────────
# The two files on the critical path are large and fixed:
#   main.dart.js                     5.1 MB  →  ~1.4 MB gzipped
#   canvaskit/chromium/canvaskit.wasm 5.5 MB  →  ~2.0 MB gzipped
# With plain `gzip on`, nginx recompressed BOTH of those from scratch on
# every single request — ~10 MB through the deflate encoder per visitor,
# burning CPU and delaying the first byte, to produce a result that is
# byte-identical every time because the files only change at build time.
#
# Compressing once here at -9 (better ratio than nginx's runtime level 6)
# and serving the .gz directly means zero compression work at request
# time. -k keeps the originals so clients that do not send
# `Accept-Encoding: gzip` still get served, and so `try_files $uri` in the
# extension-specific locations still matches.
RUN find build/web -type f \
      \( -name '*.js'   -o -name '*.wasm' -o -name '*.json' \
      -o -name '*.css'  -o -name '*.html' -o -name '*.svg'  \
      -o -name '*.xml'  -o -name '*.txt'  -o -name '*.map' \) \
      -size +1k -exec gzip -9 -k -f {} + \
    && echo "pre-compressed $(find build/web -name '*.gz' | wc -l) files"

# ─────────────────────────────────────────────────────────────────────────────
# Stage 3 — Serve the static bundle with nginx
# ─────────────────────────────────────────────────────────────────────────────
FROM nginx:alpine AS runtime

# SPA-aware server block (overwrites the stock default.conf).
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf

# Fail the BUILD, not the deployment, if this image lacks gzip_static.
#
# nginx.conf uses `gzip_static on`. If the module were ever absent, nginx
# would reject the whole config as an unknown directive and the container
# would refuse to start — a live outage discovered only after the old one
# had been replaced. Asserting it here means a bad base image fails the
# build instead, and Coolify keeps serving the previous container.
#
# Deliberately `nginx -V` (build flags only) rather than `nginx -t`:
# a full config test resolves `proxy_pass https://api.travelpayouts.com`
# through DNS, so a sandboxed build network would fail this step for a
# reason that has nothing to do with the config being correct.
RUN nginx -V 2>&1 | grep -q -- '--with-http_gzip_static_module' \
    || (echo "FATAL: this nginx has no gzip_static; nginx.conf requires it" && exit 1)

# Prerendered static site (Flutter build + per-route SEO HTML from stage 2).
COPY --from=seo /app/build/web /usr/share/nginx/html

# Coolify's Traefik terminates TLS and reverse-proxies the domain to this port.
EXPOSE 80

# busybox wget ships in nginx:alpine; the SPA exposes a lightweight /healthz.
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD wget --quiet --spider http://127.0.0.1/healthz || exit 1

# nginx:alpine's default CMD already runs nginx in the foreground.
