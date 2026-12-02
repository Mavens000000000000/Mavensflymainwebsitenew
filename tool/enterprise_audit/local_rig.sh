#!/usr/bin/env bash
# Serve a MavensflyHTML checkout locally with ITS OWN nginx.conf, on a
# private port, so screenshots, form tests and config changes can be checked
# without touching production.
#
# On a non-production hostname the site's Firebase wiring stays dormant
# (mf-production-config.js only activates on mavensflytravel.com), so forms
# submitted here write nothing anywhere.
#
# Usage: tool/enterprise_audit/local_rig.sh <site_root> <port> <work_dir> [start|stop|test]
set -euo pipefail
SITE="$(cd "$1" && pwd)"; PORT="$2"; WORK="$3"; CMD="${4:-start}"
mkdir -p "$WORK/tmp"
MAIN="$WORK/nginx-main.conf"
sed -e "s#listen 80 default_server;#listen ${PORT} default_server;#" \
    -e "s#listen 80;#listen ${PORT};#" \
    -e "s#root /usr/share/nginx/html;#root ${SITE};#" \
    "$SITE/nginx.conf" > "$WORK/site.conf"
cat > "$MAIN" <<EOF
worker_processes 2;
pid $WORK/nginx.pid;
error_log $WORK/error.log warn;
events { worker_connections 512; }
http {
  include /etc/nginx/mime.types;
  default_type application/octet-stream;
  access_log off;
  sendfile on;
  client_body_temp_path $WORK/tmp/body;
  proxy_temp_path $WORK/tmp/proxy;
  fastcgi_temp_path $WORK/tmp/fcgi;
  uwsgi_temp_path $WORK/tmp/uwsgi;
  scgi_temp_path $WORK/tmp/scgi;
  include $WORK/site.conf;
}
EOF
case "$CMD" in
  test) nginx -t -c "$MAIN" ;;
  stop) [ -f "$WORK/nginx.pid" ] && nginx -s quit -c "$MAIN" || true ;;
  start)
    nginx -t -c "$MAIN"
    if [ -f "$WORK/nginx.pid" ] && kill -0 "$(cat "$WORK/nginx.pid")" 2>/dev/null; then
      nginx -s reload -c "$MAIN"
    else
      nginx -c "$MAIN"
    fi
    echo "serving $SITE on http://127.0.0.1:${PORT}" ;;
esac
