#!/usr/bin/env bash
# One-command deploy for MavensFly — run this on any machine where you
# have signed in once with `firebase login`.
#
# This is the old way to the Firebase Hosting copy (mavensfly.web.app).
# The staff console and the API go live through Coolify, not through this
# script: see AGENTS.md.
#
#   ./deploy.sh            → build web + deploy hosting
#   ./deploy.sh --all      → also deploy the notification Cloud Function
#                            (requires the Blaze plan and the Twilio
#                             secrets — see docs/NOTIFICATIONS.md)
set -euo pipefail
cd "$(dirname "$0")"

command -v flutter >/dev/null || { echo "Install Flutter first: https://docs.flutter.dev/get-started"; exit 1; }
command -v firebase >/dev/null || { echo "Install the Firebase CLI first: npm i -g firebase-tools && firebase login"; exit 1; }

# The same gates the workflow enforces, or this script is the way
# round them: it used to build and deploy hosting AND the live Firestore
# rules from a laptop with no test, no guard and no smoke run.
echo "▸ Analyzer + tests…"
flutter pub get
flutter analyze
flutter test --exclude-tags golden

echo "▸ Build guards…"
for g in tool/build/check_*.mjs; do node "$g"; done
sh tool/build/smoke_server.sh

echo "▸ Building Flutter web (release)…"
flutter build web --release --no-web-resources-cdn

# ── PRERENDER GUARD ──────────────────────────────────────────────────────
# This script used to deploy build/web WITHOUT running the prerenderer,
# so a manual deploy could ship the Flutter shell with no per-route SEO
# HTML (no titles, no canonicals, no crawlable content) while the
# Docker/Coolify build — which DOES run prerender.mjs — kept serving
# the old, correct pages. Two surfaces disagreeing, silently.
#
# So the prerender runs HERE now, and the deploy STOPS unless its
# output is provably fresh and complete. "Fresh" means the sitemap the
# prerenderer just wrote; "complete" means every prerendered route got
# an index.html carrying a canonical, checked by check_meta.mjs (the
# same check the Dockerfile runs). A failure here exits before ANY
# firebase deploy step, so a broken SEO build can never reach Hosting.
echo "▸ Prerendering SEO HTML + guarding it…"
node tool/seo/prerender.mjs
if [ ! -f build/web/sitemap.xml ]; then
  echo "FATAL: prerender produced no build/web/sitemap.xml — refusing to deploy."
  exit 1
fi
prerendered="$(find build/web -mindepth 2 -name 'index.html' | wc -l)"
if [ "$prerendered" -lt 100 ]; then
  echo "FATAL: prerender produced only $prerendered route pages (expected 125+) — refusing to deploy."
  exit 1
fi
for probe in umrah-packages hajj-packages visas; do
  if ! grep -q 'rel="canonical"' "build/web/$probe/index.html"; then
    echo "FATAL: build/web/$probe/index.html has no canonical — prerender output incomplete, refusing to deploy."
    exit 1
  fi
done
node tool/seo/check_meta.mjs
echo "✓ Prerender guard passed ($prerendered route pages, canonicals present, meta check green)."

# Hosting only. This line also published firestore.rules until 21 Dec 2026.
# The rules that are live differ from the copy in this repository, so that
# would have changed who can read what (docs/ROLLBACK-RUNBOOK.md, step 4).
echo "▸ Deploying hosting…"
firebase deploy --only hosting --project mavensfly

if [ "${1:-}" = "--all" ]; then
  # ── FUNCTIONS DEPLOY GUARD ──────────────────────────────────────────
  # functions/ is a SUPERSEDED Cloud Functions shell: the production
  # backend is server/ on Coolify (see docs/COOLIFY_MIGRATION.md).
  # Deploying both means every trigger fires TWICE — double WhatsApp
  # messages, double vendor-sheet rows. The old --all path deployed it
  # on a single flag with no warning. It is now refused by default and
  # needs an explicit, deliberate opt-in; even then, read the header of
  # functions/index.js first. There is no normal reason to use this.
  if [ "${MF_ALLOW_FUNCTIONS_DEPLOY:-}" != "1" ]; then
    echo "REFUSED: --all would deploy functions/, the superseded Cloud"
    echo "Functions shell, alongside the production server/ on Coolify."
    echo "That double-fires every trigger (double WhatsApp, double vendor"
    echo "rows). Hosting above HAS been deployed; functions have"
    echo "NOT. If you truly mean to deploy the shell, re-run with"
    echo "MF_ALLOW_FUNCTIONS_DEPLOY=1 ./deploy.sh --all — and only after"
    echo "reading the DO NOT DEPLOY header in functions/index.js."
    exit 1
  fi
  echo "WARNING: MF_ALLOW_FUNCTIONS_DEPLOY=1 — deploying the superseded functions/ shell on purpose."
  (cd functions && npm install)
  firebase deploy --only functions --project mavensfly
fi

echo "✓ Deployed. Admin portal: https://mavensfly.web.app/admin"
