#!/bin/bash
# Mirror the live console build with plain GETs (read-only) into $2.
# The file list comes from a local build of the same app ($3); files
# the live build does not have answer 404 and are skipped.
LIVE=https://admin.mavensflytravel.com; OUT=$1; REF=$2
mkdir -p "$OUT"; n=0; miss=0
( cd "$REF" && find . -type f ! -name '*.br' ! -name '*.gz' | sed 's#^\./##' | grep -v '/index\.html$' ) > "$OUT.list"
for i in $(seq 1 80); do echo "main.dart.js_$i.part.js"; done >> "$OUT.list"
sort -u "$OUT.list" -o "$OUT.list"
while read -r p; do
  mkdir -p "$OUT/$(dirname "$p")"
  code=$(curl -s -m 120 -o "$OUT/$p" -w '%{http_code}' "$LIVE/$p")
  if [ "$code" = "200" ]; then n=$((n+1)); else rm -f "$OUT/$p"; miss=$((miss+1)); fi
done < "$OUT.list"
# The console page itself, as the live server sends it for /admin.
curl -s -m 60 -o "$OUT/index.html" "$LIVE/admin"
echo "mirrored $n files, $miss not on the live build; $(du -sh "$OUT" | cut -f1)"
