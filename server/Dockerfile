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
ENV NODE_ENV=production \
    PORT=8080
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
HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
  CMD wget -qO- "http://127.0.0.1:${PORT}/healthz" || exit 1

USER node
CMD ["node", "server/index.js"]
