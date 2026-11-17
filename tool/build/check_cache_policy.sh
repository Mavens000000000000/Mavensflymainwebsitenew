#!/bin/sh
# Assert the Cache-Control nginx ACTUALLY emits, per URL.
#
# The Dockerfile deliberately does not `nginx -t` the real config: it
# contains `proxy_pass https://api.travelpayouts.com`, which nginx
# resolves at parse time and which would fail any build network without
# DNS, for a reason unrelated to correctness.
#
# So the caching policy shipped unverified — and a rule can be perfectly
# valid nginx and still match nothing. "~*^/assets/fonts/" was written to
# give the bundled brand faces a week. It only ever caught Flutter's own
# MaterialIcons: the brand faces are bundled from assets/google_fonts/,
# so Flutter serves them at /assets/assets/google_fonts/… and they fell
# through to the one-hour rule. Roughly 700 KB of Montserrat and Nunito
# was re-fetched by anyone returning an hour later.
#
# This lifts the map block out of the real config, runs it under real
# nginx, and checks the header for representative URLs — including the
# two that must NOT be cached, because pinning those is how a deploy
# goes stale.
#
# Run: sh tool/build/check_cache_policy.sh [path/to/nginx.conf]
set -eu

CONF="${1:-docker/nginx.conf}"
DIR="$(mktemp -d)"
# Not 8099: that is the port tool/audit/README.md tells you to serve the
# build on, so the two collide exactly when someone runs this locally
# while looking at the site. Overridable for the same reason.
PORT="${CACHE_CHECK_PORT:-8791}"

awk '/^map \$uri \$mf_cache_control \{/,/^\}/' "$CONF" > "$DIR/map.conf"
[ -s "$DIR/map.conf" ] || { echo "FATAL: no \$mf_cache_control map found in $CONF"; exit 1; }

mkdir -p "$DIR/logs"
{
  echo "events {}"
  echo "http {"
  echo "  access_log off;"
  cat "$DIR/map.conf"
  echo "  server { listen $PORT;"
  echo "    location / { add_header Cache-Control \$mf_cache_control always; return 200 \"ok\"; }"
  echo "  }"
  echo "}"
} > "$DIR/test.conf"

nginx -t -c "$DIR/test.conf" -p "$DIR" >/dev/null 2>&1 \
  || { echo "FATAL: the cache-control map is not valid nginx"; nginx -t -c "$DIR/test.conf" -p "$DIR"; exit 1; }

nginx -c "$DIR/test.conf" -p "$DIR"
sleep 1

fail=0
check() {
  url="$1"; want="$2"
  # curl, not wget: BusyBox's wget (Alpine's default) has no -S, so the
  # header would come back empty and every check would "fail" for a
  # reason that has nothing to do with the config.
  got=$(curl -sS -D- -o /dev/null "http://127.0.0.1:$PORT$url" \
        | tr -d '\r' | sed -n 's/^[Cc]ache-[Cc]ontrol: //p')
  if [ "$got" = "$want" ]; then
    printf '  ok   %-48s %s\n' "$url" "$got"
  else
    printf '  FAIL %-48s got "%s" want "%s"\n' "$url" "$got" "$want"
    fail=1
  fi
}

# The brand faces, at the path Flutter actually serves them from.
check /assets/assets/google_fonts/Nunito-Regular.ttf  "public, max-age=604800"
check /assets/assets/google_fonts/Montserrat-Bold.ttf "public, max-age=604800"
check /assets/fonts/MaterialIcons-Regular.otf         "public, max-age=604800"
# Pinned for a year: the filename carries the engine revision.
check /canvaskit/chromium/canvaskit.wasm              "public, max-age=31536000, immutable"
# These two MUST revalidate. Flutter emits main.dart.js unhashed, so a
# long cache here is exactly the "owner keeps seeing the old version"
# failure that got the service worker removed.
check /main.dart.js                                   "no-cache, must-revalidate"
check /index.html                                     "no-cache, must-revalidate"
# Stage B (B-1): prerendered route HTML is edge-cacheable for 60 s
# (+ 300 s SWR). The shell itself must still revalidate (checked above).
# The harness serves no files — the URL requested IS the map input, so
# these probe the post-try_files URI (/umrah-packages/index.html) that
# a slash-less request is judged as at response time.
check /umrah-packages/index.html                     "public, max-age=60, stale-while-revalidate=300"
check /visas/index.html                               "public, max-age=60, stale-while-revalidate=300"

nginx -s stop -c "$DIR/test.conf" -p "$DIR" >/dev/null 2>&1 || true
rm -rf "$DIR"

[ "$fail" -eq 0 ] || { echo "CACHE POLICY CHECK FAILED"; exit 1; }
echo "cache policy: every rule matches the URL it was written for"
