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

# Fail the build on a character no bundled font can draw.
#
# Flutter web silently falls back to a Noto font from fonts.gstatic.com
# for a missing glyph, so the defect renders correctly on a fast
# connection and as a tofu box otherwise — mid-fetch, behind a filter, or
# offline in the installed PWA. It is invisible to `flutter analyze`.
# One shipped: the hotel strip read "22 Aug ▯ 26 Aug" because Nunito has
# no U+2192, and fifty-four files used that arrow.
#
# The build image has no Node, so this runs in the SEO stage's node:20
# container below, before the artifacts are compressed and served.
# NO --wasm. It shipped on 2026-08-12 and dart2wasm's runtime broke the
# flight-inquiry submit on Chrome within the hour ("type 'minified:IN'
# is not a subtype of type 'String'" out of the Firebase interop) — the
# compile-time dry run passes, the REAL browser runtime does not. Do
# not re-add the flag without driving a real wasmGC browser through
# every form submit first.
#
# --no-wasm-dry-run (22 Dec 2026): since Flutter 3.35 a plain build also
# compiles the whole app a second time to wasm, only to print a hint that
# --wasm would work. Nothing from it is shipped. That second compile took
# the build from 1.8 GB to 4.5 GB of memory, on the same 8 GB server that
# runs the live console, website and API, and on 22 Dec it froze all
# three. The check keeps an older Flutter image, without the flag, building.
RUN extra=""; \
    if flutter build web --help | grep -q 'wasm-dry-run'; then extra="--no-wasm-dry-run"; fi; \
    flutter build web --release --no-web-resources-cdn $extra

# ─────────────────────────────────────────────────────────────────────────────
# Stage 2 — Prerender crawlable SEO HTML for every marketing route
# ─────────────────────────────────────────────────────────────────────────────
# Flutter/CanvasKit renders no crawlable text, so tool/seo/prerender.mjs stamps
# build/web/<route>/index.html for each of the 71 sitemap routes (unique title,
# meta description, canonical, JSON-LD, H1 + body) and regenerates sitemap.xml.
# nginx's `try_files $uri $uri/index.html @mf_fallback` then serves these per-route files to
# crawlers while the Flutter app hydrates over them for users. Needs Node.
FROM node:20-alpine AS seo
WORKDIR /app
COPY tool ./tool
COPY web ./web
COPY --from=build /app/build/web ./build/web
# Glyph coverage first: a tofu box is a rendering bug, and it should stop
# the build rather than reach a visitor. lib/ and assets/ are needed for
# it, and both are already in this stage via the build-stage copy plus the
# explicit COPY lines above.
COPY lib ./lib
COPY assets ./assets
RUN node tool/build/check_glyphs.mjs

# Contrast, for the same reason: the paper grade changed what sits under
# the text, and two colours had quietly dropped below the WCAG floor —
# an icon at 1.97:1 and 13px text at 3.50:1. Neither looks broken; they
# are simply too faint for some readers on the rows nearest the bottom of
# the viewport.
RUN node tool/build/check_contrast.mjs

# Reduced motion. This redesign added a lot of movement, and three of the
# six files that animate continuously never read the visitor's
# prefers-reduced-motion setting — including the scroll-entrance wrapper
# used in 75 places, which meant the whole document rose and faded past
# readers who had explicitly asked their system for less of that.
RUN node tool/build/check_motion.mjs

# The advert and the product must be the same thing. Packages are declared
# in Dart (what the page renders) and in JS (what Google is told), and
# nothing compared them: one tour was indexed at PKR 185,000 against a
# page selling it for 240,000, and another was advertised as a "4
# Countries EUROPE Tour" when the itinerary is Sri Lanka, Thailand,
# Indonesia and Malaysia. Both files were internally consistent, which is
# why review never caught it. Runs BEFORE prerender, so a mismatch is
# never written into 125 HTML files.
RUN node tool/build/check_package_consistency.mjs

# A console toolbar that pushes its buttons right with a Spacer, and has
# no elastic child to absorb a shortfall, clips those buttons off the
# screen on anything narrower than a desktop — silently, because a
# release build carries no layout assertions. Three were live, including
# the Files toolbar's "New File" and the control that removes a
# vendor-branded screenshot before approval can mirror it to a customer.
RUN node tool/build/check_toolbars.mjs

# The page's self-repair after a release (8 Dec 2026): window.mfFreshReload
# in web/index.html, run exactly as written against a fake network and a
# fake clock. Builds cached in browsers call it by name, so it must stay.
RUN node tool/build/check_fresh_reload.mjs

RUN node tool/seo/prerender.mjs

# Dead internal links. check_meta.mjs catches a route nothing links TO;
# it cannot catch a link to a route that was never built. go_router hands
# an unmatched path to errorBuilder, so the visitor gets a polite 404 and
# the app carries on — which is why the homepage's "Continue on the Web"
# button pointed at a non-existent /booking without anyone noticing.
RUN node tool/build/check_links.mjs

# Verify what the crawler will actually receive. prerender.mjs writes 125
# HTML files and nothing checked them: the first run of this found
# thirteen titles Google would truncate, including the homepage,
# /umrah-packages and /hajj-packages — cut from the end, which on a
# package page is where the price is. Titles regress silently in ordinary
# copy edits, so this fails the build rather than warning.
RUN node tool/seo/check_meta.mjs

# Structured-data POLICY, not syntax. Two decisions that have been
# carried in prose all along and that a well-meaning edit would undo: no
# self-serving aggregateRating on this company's own business node (a
# Google manual-action risk), and no Lahore office address on a city page
# where there is no office. Both currently hold across all 125 routes.
RUN node tool/seo/check_schema.mjs
# Best-effort IndexNow ping (Bing/Yandex) — never fails the build.
RUN node tool/seo/indexnow.mjs || true

# ── Pre-compress every compressible asset (brotli_static / gzip_static) ─────
# Writes a .br and a .gz beside each compressible file so nginx never
# compresses anything at request time. Measured on this bundle:
#
#   main.dart.js     gzip-9 1.46 MB → brotli-11 1.08 MB
#   canvaskit.wasm   gzip-9 2.10 MB → brotli-11 1.56 MB
#   first paint      3.56 MB        → 2.64 MB          (-920 KB, -26%)
#
# Originals are kept, so `try_files $uri` in the extension-specific
# locations still matches and clients advertising neither encoding are
# still served.
RUN node tool/build/precompress.mjs

# Bundle-size budget (Stage C). The Flutter web bundle is the whole
# performance story: one 4.8 MB main.dart.js is why mobile LCP is 17 s.
# This gate fails the build when any compressed artifact grows past
# its budget, so a heavy import can never slip in silently again. It
# runs AFTER precompress.mjs because it measures the .br files the
# browser actually downloads. Budgets live in the script itself and
# are regression guards, not targets: after a successful split wave,
# LOWER the main.dart.js budget in the same commit — never raise a
# budget to make a red build green without a written reason.
RUN node tool/build/check_bundle_size.mjs

# ─────────────────────────────────────────────────────────────────────────────
# Stage 3 — Serve the static bundle with nginx
# ─────────────────────────────────────────────────────────────────────────────
# nginx.org's nginx:alpine image ships no brotli module, and third-party
# modules must be built against the exact nginx build to load at all.
# Alpine's own nginx package and its brotli module are version-locked to
# each other by apk, so taking both from Alpine is the combination that
# is actually guaranteed to match.
FROM alpine:3.21 AS runtime

RUN apk add --no-cache nginx nginx-mod-http-brotli \
    # Alpine's nginx logs to files; containers want the streams.
    && ln -sf /dev/stdout /var/log/nginx/access.log \
    && ln -sf /dev/stderr /var/log/nginx/error.log \
    # Alpine ships its own placeholder server block on :80 — ours replaces it.
    && rm -f /etc/nginx/http.d/default.conf

# SPA-aware server block. Alpine's nginx.conf includes http.d/, not conf.d/.
COPY docker/nginx.conf /etc/nginx/http.d/default.conf

# Fail the BUILD, not the deployment, if the compression modules are missing.
#
# nginx.conf uses `brotli_static on` and `gzip_static on`. If either were
# absent nginx would reject the whole config as an unknown directive and
# the container would refuse to start — a live outage found only after the
# healthy container had already been replaced. Asserting here means a bad
# base image or a renamed package fails the build instead, and Coolify
# keeps serving the previous container untouched.
#
# The check runs a THROWAWAY config rather than the real one. A file
# merely existing on disk does not prove nginx can load it, and
# `nginx -t` against the real config would resolve
# `proxy_pass https://api.travelpayouts.com` over DNS — failing any build
# network without resolution for a reason unrelated to correctness. A
# minimal config exercises exactly the two directives at issue and
# nothing else.
#
# It also asserts the main nginx.conf still includes modules/: brotli is
# a DYNAMIC module, so if that include ever disappeared the directive
# would be unknown at runtime even with the .so present.
RUN set -eu; \
    grep -q 'include /etc/nginx/modules' /etc/nginx/nginx.conf \
      || { echo "FATAL: nginx.conf no longer includes modules/; brotli would not load"; exit 1; }; \
    MOD="$(ls /usr/lib/nginx/modules/ | grep brotli_static)" \
      || { echo "FATAL: brotli_static module not installed"; exit 1; }; \
    printf 'load_module modules/%s;\nevents {}\nhttp { server { listen 8081; brotli_static on; gzip_static on; } }\n' "$MOD" \
      > /tmp/compression-check.conf; \
    nginx -t -c /tmp/compression-check.conf \
      || { echo "FATAL: nginx rejects brotli_static/gzip_static — do not deploy"; exit 1; }; \
    rm -f /tmp/compression-check.conf; \
    echo "verified: brotli_static + gzip_static load and are accepted"

# The caching policy, asserted against real nginx rather than read.
# A map rule can be perfectly valid and still match nothing: the rule
# written to give the bundled brand faces a week only ever caught
# Flutter's own MaterialIcons, because Flutter serves the bundled ones
# from /assets/assets/google_fonts/. This lifts the map out of the real
# config and checks the header emitted for each URL that matters —
# including main.dart.js and index.html, which must NOT be pinned.
COPY tool/build/check_cache_policy.sh /tmp/check_cache_policy.sh
RUN apk add --no-cache curl \
      && sh /tmp/check_cache_policy.sh /etc/nginx/http.d/default.conf \
      && apk del curl \
      && rm -f /tmp/check_cache_policy.sh

# P0-01 (2026-11-16): prove the SPA-fallback routing under real nginx.
# check_spa_fallback.mjs (CI) proves the maps agree with the router
# and the manifest; this proves they BEHAVE — status + body + tag for
# every route class, including the `break` rewrite and the if-guarded
# X-Robots-Tag. Same apk add/del pattern as the cache-policy check
# above (curl is the only extra tool it needs).
COPY tool/build/check_spa_fallback.sh /tmp/check_spa_fallback.sh
RUN apk add --no-cache curl \
      && sh /tmp/check_spa_fallback.sh /etc/nginx/http.d/default.conf \
      && apk del curl \
      && rm -f /tmp/check_spa_fallback.sh

# Prerendered static site (Flutter build + per-route SEO HTML from stage 2),
# with the .br/.gz siblings written by tool/build/precompress.mjs.
COPY --from=seo /app/build/web /usr/share/nginx/html

# ── Which commit is this image? ─────────────────────────────────────────
#
# The deploy workflow used to answer "did the public site take the new
# build?" by reading main.dart.js's Last-Modified header. That header is
# the file's mtime inside the Docker layer, not the moment the site went
# live, so it reported mavensflytravel.com STALE on 21 Aug for a deploy
# the site had in fact taken — proven by diffing the served bundle.
#
# A warning that is wrong every time is a warning nobody reads, which
# defeats the check the comment in deploy.yml argues so hard for. So the
# image says what it is, and the workflow compares SHAs.
#
# `.git` is excluded from the build context (.dockerignore), so this has
# to arrive as a build argument. Coolify passes SOURCE_COMMIT for
# Dockerfile builds; GitHub Actions passes it explicitly. When neither
# does, the value stays `unknown` and the workflow says the stamp is not
# wired rather than inventing a staleness it cannot see.
ARG SOURCE_COMMIT=unknown
RUN printf '%s\n' "$SOURCE_COMMIT" > /usr/share/nginx/html/version.txt

# Coolify's Traefik terminates TLS and reverse-proxies the domain to this port.
EXPOSE 80

# busybox wget ships in alpine; the SPA exposes a lightweight /healthz.
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD wget --quiet --spider http://127.0.0.1/healthz || exit 1

# Alpine's nginx package has no default CMD — run it in the foreground.
CMD ["nginx", "-g", "daemon off;"]
