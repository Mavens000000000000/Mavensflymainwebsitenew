# MavensFly API — the Cloud Functions backend as a plain Node service.
#
# Build context is the REPO ROOT (the service shares its logic modules
# with functions/), so in Coolify set:
#   Build Pack        Dockerfile
#   Dockerfile        server/Dockerfile
#   Base directory    /   (repo root)
#
# No secrets are baked in: the service-account key arrives at runtime as
# the FIREBASE_SERVICE_ACCOUNT environment variable.

FROM node:20-alpine AS deps
WORKDIR /app/server
COPY server/package.json server/package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund

FROM node:20-alpine
# ── Sizing, measured rather than guessed ────────────────────────────────
#
# tool/build/measure_server.mjs, run against the Firestore emulator
# (node 22, 2 × 1000 /trackRequest calls):
#
#   boot → first /healthz      ~0.6 s
#   RSS at first healthz        93 MB
#   RSS settled, pre-load       99 MB
#   RSS plateau after 2000 req 125 MB
#   heap after a forced GC      22.0 → 23.4 → 22.8 MB
#
# The last line is the one that matters. RSS climbed ~25 MB during the
# first thousand requests and ~1 MB during the second, while reachable
# memory after a full collection stayed flat — a working set reaching
# its size, not a leak. So the process plateaus, and can be sized for
# the plateau instead of being given room to keep growing.
#
# WHY max-old-space-size IS SET EXPLICITLY: V8 sizes its heap from TOTAL
# HOST memory, not from the container's cgroup limit. On a 16 GB box
# with a 512 MB container, Node believes it may grow to several
# gigabytes, so it does not collect urgently as it approaches the limit
# — it sails past it and the kernel OOM-kills the container. The symptom
# is a process that vanishes with no error, no stack and no log line,
# and restarts clean; it reads as a crash and is not one.
#
# 256 MB is ~11× the measured live heap and comfortably above the
# observed RSS plateau, while staying under any sane container limit so
# V8 collects before the kernel intervenes. Pair it with a container
# limit of 384–512 MB in Coolify (RSS includes the ~70 MB of code, stacks
# and native buffers that live outside the JS heap). If a limit below
# 384 MB is ever needed, lower this value with it — they are one setting
# in two places, and only one of them is in this repository.
ENV NODE_ENV=production \
    PORT=8080 \
    NODE_OPTIONS=--max-old-space-size=256
WORKDIR /app
# node_modules land at /app, NOT /app/server: the shared functions/
# modules require packages too (email-channel -> nodemailer), and Node
# resolves from the REQUIRING file's directory upward — /app/functions
# never looks inside /app/server/node_modules. That exact miss shipped
# on 2026-08-12 as "Cannot find module 'nodemailer'" in production
# while healthz claimed email was armed. tool/build/smoke_server.sh is
# the regression gate; keep it green before touching this layout.
COPY --from=deps /app/server/node_modules node_modules
COPY server/*.js server/package.json server/
# The shared, dependency-injected logic modules. Only the sources — the
# functions/ package.json pulls firebase-functions, which this service
# deliberately does not need.
COPY functions/*.js functions/

EXPOSE 8080
# start-period must exceed the real boot time, or the orchestrator kills
# the container while it is still starting — forever, in a loop that
# looks exactly like a crash. Measured boot → first /healthz is ~0.6 s
# against a local emulator; 25 s leaves room for production TLS
# handshakes and the Firestore round trips made during startup. Verified
# rather than inherited: re-run tool/build/measure_server.mjs before
# lowering it.
HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
  CMD wget -qO- "http://127.0.0.1:${PORT}/healthz" || exit 1

USER node
CMD ["node", "server/index.js"]
