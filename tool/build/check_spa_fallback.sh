#!/bin/sh
# Assert what nginx ACTUALLY serves for every route class, under real nginx.
#
# The CI check (check_spa_fallback.mjs) proves the maps AGREE with the
# router and the manifest. That is necessary and not sufficient: a map
# can be perfectly valid nginx and still match nothing, and a rewrite
# can be perfectly valid and still lose a header on an internal
# redirect. This script lifts the two maps, the 301 locations, the
# try_files/@mf_fallback pair and the 404 page out of the real
# docker/nginx.conf, runs them under real nginx against a scratch
# root of marker files, and asserts status + body + X-Robots-Tag for
# every URL that matters — including the two that must NOT be cached…
# no: including the ones that must 404, the ones that must 301, and
# the ones whose shell must carry a noindex tag.
#
# Mirrors tool/build/check_cache_policy.sh (same extraction pattern,
# same port discipline, same cleanup). Runs in the Dockerfile's
# runtime stage, where nginx is installed — NOT in CI, where it is not.
#
# Run: sh tool/build/check_spa_fallback.sh [path/to/nginx.conf]
set -eu

CONF="${1:-docker/nginx.conf}"
DIR="$(mktemp -d)"
# Not 8791: that is check_cache_policy.sh's port, and the two run in
# the same Docker build. Overridable for the same reason.
PORT="${SPA_CHECK_PORT:-8792}"

# ── Lift the routing out of the real config ──────────────────────────
awk '/^map \$uri \$mf_spa_fallback \{/,/^\}/' "$CONF" > "$DIR/fallback.map"
[ -s "$DIR/fallback.map" ] || { echo "FATAL: no \$mf_spa_fallback map found in $CONF"; exit 1; }
awk '/^map \$uri \$mf_robots_tag \{/,/^\}/' "$CONF" > "$DIR/robots.map"
[ -s "$DIR/robots.map" ] || { echo "FATAL: no \$mf_robots_tag map found in $CONF"; exit 1; }
awk '/^    location \/ \{/ { capture=1; buf="" }
     capture { buf = buf $0 "\n" }
     capture && /^    \}/ { if (buf ~ /try_files/) printf "%s", buf; capture=0 }' "$CONF" > "$DIR/location-root.conf"
# NOTE: there are TWO `location /` blocks in the file — the localhost
# healthcheck's (`return 404`) and the apex server's (try_files). Only
# the try_files one is the routing block; the filter above keeps it.
[ -s "$DIR/location-root.conf" ] || { echo "FATAL: no location / block found in $CONF"; exit 1; }
awk '/^    location @mf_fallback \{/,/^    \}/' "$CONF" > "$DIR/location-fallback.conf"
[ -s "$DIR/location-fallback.conf" ] || { echo "FATAL: no location @mf_fallback block found in $CONF"; exit 1; }
awk '/^    location = \/404.html \{/,/^    \}/' "$CONF" > "$DIR/location-404.conf"
[ -s "$DIR/location-404.conf" ] || { echo "FATAL: no location = /404.html block found in $CONF"; exit 1; }
grep -h '^    location = .*return 301' "$CONF" > "$DIR/locations-301.conf" || true
[ -s "$DIR/locations-301.conf" ] || { echo "FATAL: no 301 locations found in $CONF"; exit 1; }
grep -h '^    error_page 404' "$CONF" > "$DIR/error-page.conf" || true
[ -s "$DIR/error-page.conf" ] || { echo "FATAL: no error_page 404 found in $CONF"; exit 1; }

# ── Scratch root: marker files, one per route class ──────────────────
mkdir -p "$DIR/html" "$DIR/logs"
printf 'SHELL-MARKER' > "$DIR/html/index.html"
printf 'NOTFOUND-MARKER' > "$DIR/html/404.html"
mkdir -p "$DIR/html/umrah-packages" "$DIR/html/visas/italy" \
  "$DIR/html/guides/how-to-perform-umrah" "$DIR/html/package/baku-tour" \
  "$DIR/html/book/umrah-economy-15" "$DIR/html/news" \
  "$DIR/html/promo/saudi-promo-tickets"
printf 'PRERENDER-UMRAH' > "$DIR/html/umrah-packages/index.html"
printf 'PRERENDER-ITALY' > "$DIR/html/visas/italy/index.html"
printf 'PRERENDER-GUIDE' > "$DIR/html/guides/how-to-perform-umrah/index.html"
printf 'PRERENDER-PACKAGE' > "$DIR/html/package/baku-tour/index.html"
printf 'PRERENDER-BOOK' > "$DIR/html/book/umrah-economy-15/index.html"
printf 'PRERENDER-NEWS' > "$DIR/html/news/index.html"
printf 'PRERENDER-PROMO' > "$DIR/html/promo/saudi-promo-tickets/index.html"

{
  # The scratch root is owned by the user running this script (root in
  # the Docker build); nginx's default worker user cannot read it.
  # The production image runs nginx as root too, so this is faithful.
  echo "user root;"
  echo "events {}"
  echo "http {"
  echo "  access_log off;"
  echo "  error_log $DIR/logs/error.log warn;"
  cat "$DIR/fallback.map"
  cat "$DIR/robots.map"
  echo "  server { listen $PORT;"
  echo "    root $DIR/html;"
  echo "    index index.html;"
  cat "$DIR/error-page.conf"
  cat "$DIR/location-404.conf"
  cat "$DIR/locations-301.conf"
  cat "$DIR/location-root.conf"
  cat "$DIR/location-fallback.conf"
  echo "  }"
  echo "}"
} > "$DIR/test.conf"

nginx -t -c "$DIR/test.conf" -p "$DIR" >/dev/null 2>&1 \
  || { echo "FATAL: the extracted routing is not valid nginx"; nginx -t -c "$DIR/test.conf" -p "$DIR"; exit 1; }

nginx -c "$DIR/test.conf" -p "$DIR"
sleep 1

fail=0
# check <url> <want-status> <want-body-marker|-> <want-tag|-> <want-location|-> <label>
#   want-tag "-": the X-Robots-Tag header must be absent or empty.
#   want-tag "noindex, nofollow": it must be exactly that.
#   want-location "-": no Location assertion.
check() {
  url="$1"; want_status="$2"; want_body="$3"; want_tag="$4"; want_loc="$5"; label="$6"
  out="$DIR/resp.txt"
  # -D- prints headers; the body follows. No -L: a 301 must be SEEN.
  curl -sS -D- -o "$DIR/body.txt" "http://127.0.0.1:$PORT$url" > "$out" 2>/dev/null
  got_status=$(head -1 "$out" | sed 's/HTTP\/[0-9.]* //;s/[^0-9].*//')
  got_tag=$(tr -d '\r' < "$out" | sed -n 's/^[Xx]-[Rr]obots-[Tt]ag: *//p' | head -1)
  got_loc=$(tr -d '\r' < "$out" | sed -n 's/^[Ll]ocation: *//p' | head -1)
  ok=1
  [ "$got_status" = "$want_status" ] || ok=0
  if [ "$want_body" != "-" ]; then
    grep -q "$want_body" "$DIR/body.txt" || ok=0
  fi
  if [ "$want_tag" = "-" ]; then
    [ -z "$got_tag" ] || ok=0
  else
    [ "$got_tag" = "$want_tag" ] || ok=0
  fi
  if [ "$want_loc" != "-" ]; then
    [ "$got_loc" = "$want_loc" ] || ok=0
  fi
  if [ "$ok" -eq 1 ]; then
    printf '  ok   %-42s %s %s\n' "$url" "$got_status" "$label"
  else
    printf '  FAIL %-42s got status=%s tag="%s" loc="%s" body=%s want status=%s tag="%s" loc="%s"\n' \
      "$url" "$got_status" "$got_tag" "$got_loc" "$(head -c 40 "$DIR/body.txt")" \
      "$want_status" "$want_tag" "$want_loc"
    fail=1
  fi
}

# ── Prerendered routes: the static file wins, no tag ─────────────────
check / 200 SHELL-MARKER - - "homepage shell"
check /umrah-packages 200 PRERENDER-UMRAH - - "prerendered hub"
check /visas/italy 200 PRERENDER-ITALY - - "prerendered visa (Schengen)"
check /guides/how-to-perform-umrah 200 PRERENDER-GUIDE - - "prerendered guide"
check /package/baku-tour 200 PRERENDER-PACKAGE - - "prerendered package"
check /book/umrah-economy-15 200 PRERENDER-BOOK - - "prerendered booking (meta noindex in file, no header)"
check /news 200 PRERENDER-NEWS - - "prerendered news hub"
check /promo/saudi-promo-tickets 200 PRERENDER-PROMO - - "prerendered campaign"

# ── Exact Dart-only routes: shell, tag only where declared ───────────
check /services 200 SHELL-MARKER "noindex, nofollow" - "services hub (interim noindex, P1-05)"
check /account 200 SHELL-MARKER "noindex, nofollow" - "account screen"
check /admin 200 SHELL-MARKER - - "admin console (robots Disallow, no tag)"
check /visas/oman 200 SHELL-MARKER - - "Dart-only visa (X5 prerenders it)"
check /visas/vietnam 200 SHELL-MARKER - - "Dart-only visa"
check /visas/cambodia 200 SHELL-MARKER - - "Dart-only visa"
check /visas/sri-lanka 200 SHELL-MARKER - - "Dart-only visa"

# ── Runtime-open prefixes, real slugs: shell, tag only where declared ─
check /package/new-package-id 200 SHELL-MARKER - - "new Firestore package"
check /book/new-package-id 200 SHELL-MARKER "noindex, nofollow" - "new package booking"
check /visas/new-country 200 SHELL-MARKER - - "new Firestore visa product"
check /apply-visa/turkey 200 SHELL-MARKER "noindex, nofollow" - "apply form (real country)"
check /apply-visa/oman 200 SHELL-MARKER "noindex, nofollow" - "apply form (Dart-only country)"
check /services/new-category 200 SHELL-MARKER - - "new Firestore category"
check /news/some-post 200 SHELL-MARKER - - "new Firestore post"
check /promo/new-campaign 200 SHELL-MARKER - - "new Firestore campaign"

# ── Runtime-open prefixes, BOGUS slugs: the accepted residual ────────
# These still reach the shell by design (the valid set lives in
# Firestore and cannot be enumerated here). They are listed so the
# residual is a DECISION, not a surprise: if any of these ever 404s,
# the prefix it sits under has been tightened, and the design doc
# must be updated to say so.
check /package/no-such-package 200 SHELL-MARKER - - "RESIDUAL: bogus package slug"
check /visas/bogus 200 SHELL-MARKER - - "RESIDUAL: bogus visa slug"
check /news/bogus 200 SHELL-MARKER - - "RESIDUAL: bogus news slug"
check /promo/bogus 200 SHELL-MARKER - - "RESIDUAL: bogus promo slug"
check /apply-visa/bogus 200 SHELL-MARKER "noindex, nofollow" - "RESIDUAL: bogus apply slug (tagged)"
check /book/bogus 200 SHELL-MARKER "noindex, nofollow" - "RESIDUAL: bogus book slug (tagged)"
check /services/bogus 200 SHELL-MARKER - - "RESIDUAL: bogus category slug"

# ── Bogus slugs under STATIC families: real 404s ─────────────────────
check /guides/nonexistent-slug 404 NOTFOUND-MARKER - - "bogus guide"
check /destinations/nowhere 404 NOTFOUND-MARKER - - "bogus destination"
check /info/no-such-page 404 NOTFOUND-MARKER - - "bogus info page"
check /umrah-packages/nowhere-city 404 NOTFOUND-MARKER - - "bogus city"
check /travel-agency-in-nowhere 404 NOTFOUND-MARKER - - "bogus agency city"
check /umrah-visa-assistance/oman 404 NOTFOUND-MARKER - - "never a route (not /visas/oman)"
check /this-page-does-not-exist-xyz123 404 NOTFOUND-MARKER - - "no-route path"
check /package/foo/bar 404 NOTFOUND-MARKER - - "multi-segment under a prefix"
check /visas/oman/ 404 NOTFOUND-MARKER - - "trailing slash on a Dart-only route"
check /services/ 404 NOTFOUND-MARKER - - "trailing slash on the services hub"

# ── The shell from @mf_fallback carries the server's headers ─────────
# An add_header inside @mf_fallback replaces the server-level set, so
# the block repeats it. Without that, /admin went out with no
# Cache-Control and no X-Frame-Options (found 8 Dec 2026).
check_headers() {
  url="$1"; label="$2"
  curl -sS -D- -o /dev/null "http://127.0.0.1:$PORT$url" 2>/dev/null | tr -d '\r' > "$DIR/hdr.txt"
  ok=1
  grep -qi '^cache-control: no-cache, must-revalidate$' "$DIR/hdr.txt" || ok=0
  grep -qi '^x-frame-options: SAMEORIGIN$' "$DIR/hdr.txt" || ok=0
  grep -qi '^x-content-type-options: nosniff$' "$DIR/hdr.txt" || ok=0
  grep -qi '^referrer-policy: strict-origin-when-cross-origin$' "$DIR/hdr.txt" || ok=0
  grep -qi '^strict-transport-security: max-age=31536000$' "$DIR/hdr.txt" || ok=0
  if [ "$ok" -eq 1 ]; then
    printf '  ok   %-42s %s\n' "$url" "$label"
  else
    printf '  FAIL %-42s shell headers missing; got:\n%s\n' "$url" "$(cat "$DIR/hdr.txt")"
    fail=1
  fi
}
check_headers /admin "console shell: cache and security headers"
check_headers /services "tagged shell keeps the headers too"
check_headers /book/new-package-id "runtime-open shell keeps the headers"

# ── Server 301s ──────────────────────────────────────────────────────
check /saudi-airline-promo-2026 301 - - "https://mavensflytravel.com/promo/saudi-promo-tickets" "promo redirect"
check "/saudi-airline-promo-2026?utm_source=test" 301 - - "https://mavensflytravel.com/promo/saudi-promo-tickets?utm_source=test" "promo redirect, query preserved"
check /umrah 301 - - "https://mavensflytravel.com/umrah-packages" "legacy 301"
check /mavensfly-umrah-packages 301 - - "https://mavensflytravel.com/umrah-packages" "GSC 301"
check /28-days-umrah-packages 301 - - "https://mavensflytravel.com/umrah-packages" "GSC 301"
check /4-countries-tour 301 - - "https://mavensflytravel.com/package/4-countries-tour" "legacy 301"

nginx -s stop -c "$DIR/test.conf" -p "$DIR" >/dev/null 2>&1 || true
rm -rf "$DIR"

[ "$fail" -eq 0 ] || { echo "SPA FALLBACK CHECK FAILED"; exit 1; }
echo "spa fallback: every real route reaches the app, every bogus slug 404s, every tag and shell header lands"
