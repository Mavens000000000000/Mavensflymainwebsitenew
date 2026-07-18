# syntax=docker/dockerfile:1

# ─────────────────────────────────────────────────────────────────────────────
# Stage 1 — Build the Flutter web release bundle
# ─────────────────────────────────────────────────────────────────────────────
# Pinned to a Flutter release whose bundled Dart satisfies pubspec's
# `sdk: ^3.12.2`. The floating `:stable` tag resolved to Dart 3.12.0 on the
# build host (too old → `flutter pub get` version-solving failed); pinning
# also forces a fresh image pull instead of a cached stale `stable`.
FROM ghcr.io/cirruslabs/flutter:3.44.6 AS build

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
# Stage 2 — Serve the static bundle with nginx
# ─────────────────────────────────────────────────────────────────────────────
FROM nginx:alpine AS runtime

# SPA-aware server block (overwrites the stock default.conf).
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf

# Static site produced by stage 1.
COPY --from=build /app/build/web /usr/share/nginx/html

# Coolify's Traefik terminates TLS and reverse-proxies the domain to this port.
EXPOSE 80

# busybox wget ships in nginx:alpine; the SPA exposes a lightweight /healthz.
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD wget --quiet --spider http://127.0.0.1/healthz || exit 1

# nginx:alpine's default CMD already runs nginx in the foreground.
