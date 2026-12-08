#!/bin/bash
# Read-only snapshot of the live site for release 10 (GET/HEAD only).
date -u
for u in https://admin.mavensflytravel.com/admin https://admin.mavensflytravel.com/ https://admin.mavensflytravel.com/main.dart.js https://admin.mavensflytravel.com/flutter_bootstrap.js https://admin.mavensflytravel.com/version.txt https://admin.mavensflytravel.com/canvaskit/chromium/canvaskit.wasm https://api.mavensflytravel.com/healthz https://mavensflytravel.com/ https://mavensflytravel.com/main.dart.js; do
  echo "== $u"
  curl -s --max-time 60 -D /tmp/r10hdr.$$ -o /tmp/r10body.$$ "$u"
  head -1 /tmp/r10hdr.$$ | tr -d '\r'
  grep -iE '^(cache-control|x-frame-options|x-content-type-options|referrer-policy|strict-transport-security|etag|last-modified|cf-cache-status):' /tmp/r10hdr.$$ | tr -d '\r' | sort
  echo "sha256 $(sha256sum /tmp/r10body.$$ | cut -c1-16) bytes $(stat -c %s /tmp/r10body.$$)"
  case "$u" in
    *flutter_bootstrap.js) grep -o '"engineRevision":"[0-9a-f]*"' /tmp/r10body.$$ ;;
    *version.txt) echo "commit $(cat /tmp/r10body.$$)" ;;
    *healthz) python3 -c "import json,sys; d=json.load(open('/tmp/r10body.$$')); print('ok', d.get('ok'), '| uptimeSec', d.get('uptimeSec'))" 2>/dev/null ;;
    */admin|*.com/) echo "repair script in page: $(grep -c 'window.mfFreshReload = function' /tmp/r10body.$$)" ;;
  esac
done
rm -f /tmp/r10hdr.$$ /tmp/r10body.$$
