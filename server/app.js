/**
 * The HTTP surface of the MavensFly API service.
 *
 * Exactly two public routes, because the old backend had exactly one
 * HTTPS function plus a health probe the platform used to provide:
 *
 *   GET  /healthz               liveness for Docker/Traefik
 *   GET|POST /trackRequest      the public tracker, same contract as the
 *                               Cloud Function it replaces (?phone= or
 *                               JSON body {phone}); CORS open, like the
 *                               function's `cors: true`.
 *
 * Everything else the backend does is Firestore listeners and cron —
 * see triggers.js and crons.js. Kept as a factory so the test rig can
 * mount it on an ephemeral port against the emulator.
 */

const express = require("express");
const { trackByPhone } = require("../functions/track");

function createApp(db, { log }) {
  const app = express();
  app.disable("x-powered-by");
  app.use(express.json({ limit: "64kb" }));

  // The Cloud Function ran with `cors: true` (any origin). The tracker
  // is public by design — what protects the data is that the caller
  // must already know the phone number and the response carries no
  // identifying field.
  app.use((req, res, next) => {
    res.set("Access-Control-Allow-Origin", "*");
    res.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
    res.set("Access-Control-Allow-Headers", "Content-Type");
    if (req.method === "OPTIONS") return res.status(204).end();
    next();
  });

  const started = Date.now();
  app.get("/healthz", (req, res) => {
    res.json({ ok: true, uptimeSec: Math.round((Date.now() - started) / 1000) });
  });

  const track = async (req, res, next) => {
    const phone = String(
      (req.query && req.query.phone) || (req.body && req.body.phone) || ""
    );
    if (!phone) {
      res.status(400).json({ error: "phone required" });
      return;
    }
    try {
      const found = await trackByPhone(db, phone);
      // 200 with found:false rather than 404 — a different status code
      // for "no such request" is an oracle worth nothing to the visitor
      // and something to anyone probing numbers.
      res.status(200).json(found ? { found: true, ...found } : { found: false });
    } catch (e) {
      next(e);
    }
  };
  app.get("/trackRequest", track);
  app.post("/trackRequest", track);

  app.use((req, res) => res.status(404).json({ error: "not found" }));

  // Global error handler: log the details server-side, tell the caller
  // nothing about internals.
  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => {
    log.error("request failed", {
      path: req.path,
      error: String(err && err.stack ? err.stack : err).slice(0, 800),
    });
    if (!res.headersSent) res.status(500).json({ error: "lookup failed" });
  });

  return app;
}

module.exports = { createApp };
