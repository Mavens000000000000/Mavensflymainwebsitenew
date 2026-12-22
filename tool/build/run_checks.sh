#!/bin/sh
# Everything .github/workflows/checks.yml runs, on your own computer, one
# after the other. Stops at the first red check, so the last line you see
# is either the failure or "All checks passed".
#
#   sh tool/build/run_checks.sh
#
# (README.md and AGENTS.md used to list these as a loop. A shell loop
# returns the result of its LAST command, so it reported success while a
# check in the middle was red.)
set -eu
cd "$(dirname "$0")/../.."

say() { printf '\n== %s\n' "$1"; }

for g in tool/build/check_*.mjs; do
  # Needs the built app; it runs after the build below.
  [ "$g" = tool/build/check_bundle_size.mjs ] && continue
  say "$g"; node "$g"
done
for t in test/*.js; do say "$t"; node "$t"; done
say "API smoke test"; sh tool/build/smoke_server.sh

say "Dart analyzer"; flutter pub get; flutter analyze
say "Dart tests"; flutter test --exclude-tags golden
say "Web build and its size"
flutter build web --release --no-web-resources-cdn
node tool/build/precompress.mjs
node tool/build/check_bundle_size.mjs

# The rigs drive a real Firestore emulator, a Java program. tool/ci holds
# its exact version, the one GitHub uses.
if command -v java >/dev/null 2>&1; then
  say "Rigs in tool/rules, against the Firestore emulator"
  (cd tool/ci && npm ci --no-audit --no-fund --silent)
  PATH="$PWD/tool/ci/node_modules/.bin:$PATH"; export PATH
  (cd tool/rules && npm ci --no-audit --no-fund --silent)
  (cd server && npm ci --no-audit --no-fund --silent)
  NODE_PATH="$PWD/server/node_modules" firebase emulators:exec \
    --only firestore --project mavensfly-rules-test \
    "cd tool/rules && node --test --test-concurrency=1 *.test.mjs"
  say "All checks passed"
else
  say "All checks passed, except the rigs in tool/rules: NOT RUN"
  echo "They need Java 21. GitHub runs them on your branch."
fi
