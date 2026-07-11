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

echo "▸ Building Flutter web (release)…"
flutter pub get
flutter build web --release --no-web-resources-cdn

echo "▸ Deploying hosting + Firestore rules…"
firebase deploy --only hosting,firestore:rules --project mavensfly

if [ "${1:-}" = "--all" ]; then
  echo "▸ Deploying notification Cloud Function…"
  (cd functions && npm install)
  firebase deploy --only functions --project mavensfly
fi

echo "✓ Deployed. Admin portal: https://mavensfly.web.app/admin"
