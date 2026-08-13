#!/bin/sh
# Production-image smoke test for the API service.
#
# Rebuilds the EXACT layout server/Dockerfile ships — node_modules at
# the /app root, server/ and functions/ beside it, devDependencies
# pruned — then loads the full require graph plus every runtime-only
# lazy require. This is the gate that catches "the dependency exists in
# package.json but the deployed process cannot resolve it": on
# 2026-08-12 nodemailer was installed under server/node_modules where
# functions/email-channel.js could never find it, email died in
# production, and healthz kept saying it was armed.
#
# Run from the repo root: sh tool/build/smoke_server.sh
set -eu

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/server" "$TMP/functions"
cp "$ROOT"/server/*.js "$TMP/server/"
cp "$ROOT"/server/package.json "$ROOT"/server/package-lock.json "$TMP/"
cp "$ROOT"/functions/*.js "$TMP/functions/"

cd "$TMP"
npm ci --omit=dev --no-audit --no-fund --silent

# Load the composition root's module graph (no credentials, so index.js
# itself would exit — app/triggers/crons pull in everything it does),
# then force every LAZY require the delivery paths perform at runtime:
# those are invisible to a plain module-graph walk and are exactly the
# class that shipped broken.
node -e '
  require("./server/app.js");
  require("./server/triggers.js");
  require("./server/crons.js");
  require("nodemailer");            // email-channel lazy-requires this
  require("pdfkit");                // quote-pdf lazy-requires this
  const path = require("path");
  // index.js is the Cloud Functions shell — deployed separately with
  // its own package.json (firebase-functions), never required by the
  // server process. Everything else must load.
  const fns = require("fs").readdirSync("functions")
    .filter((f) => f.endsWith(".js") && f !== "index.js");
  for (const f of fns) require(path.resolve("functions", f));
  console.log("smoke: production-pruned require graph loads, " +
    fns.length + " functions modules + lazy deps resolved");
'
