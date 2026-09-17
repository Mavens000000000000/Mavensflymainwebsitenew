#!/usr/bin/env bash
# One-command deploy for MavensFly — run this on any machine where you
# have signed in once with `firebase login`.
#
#   ./deploy.sh            → build web + deploy hosting & rules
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

echo "▸ Deploying hosting + Firestore rules…"
firebase deploy --only hosting,firestore:rules --project mavensfly

if [ "${1:-}" = "--all" ]; then
  echo "▸ Deploying notification Cloud Function…"
  (cd functions && npm install)
  firebase deploy --only functions --project mavensfly
fi

echo "✓ Deployed. Admin portal: https://mavensfly.web.app/admin"
