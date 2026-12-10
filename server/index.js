/**
 * MavensFly API — composition root.
 *
 * The whole Cloud Functions backend as one long-running Node process on
 * the Coolify box: an Express app for the HTTP routes, Admin SDK
 * listeners for what used to be Firestore triggers, node-cron for what
 * used to be Cloud Scheduler. Firestore and Firebase Auth stay on the
 * free Spark plan; only compute moved.
 *
 * Credentials, in order of preference:
 *   FIREBASE_SERVICE_ACCOUNT          the service-account key JSON,
 *                                     pasted whole into a Coolify
 *                                     secret env var (recommended)
 *   GOOGLE_APPLICATION_CREDENTIALS    path to a mounted key file
 *   FIRESTORE_EMULATOR_HOST           no key needed (tests)
 *
 * The key is a secret. It is never committed (.gitignore covers it) and
 * never shipped to the Flutter client — this process is its only home.
 */

const admin = require("firebase-admin");
const log = require("./log");
const { createApp } = require("./app");
const {
  startListeners, runExtractRecovery, runCostingPrivacySweep,
  runPartyKeySweep,
} = require("./triggers");
const { startCrons } = require("./crons");

function credential() {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT || "";
  if (raw.trim()) {
    let parsed;
    try {
      parsed = JSON.parse(raw);
    } catch (e) {
      throw new Error(
        "FIREBASE_SERVICE_ACCOUNT is set but is not valid JSON — paste " +
        "the whole service-account key file, including the braces."
      );
    }
    return admin.credential.cert(parsed);
  }
  if (process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    return admin.credential.applicationDefault();
  }
  if (process.env.FIRESTORE_EMULATOR_HOST) return null;
  throw new Error(
    "No Firebase credentials. Set FIREBASE_SERVICE_ACCOUNT to the " +
    "service-account key JSON (Coolify -> the app -> Environment " +
    "Variables, mark it as secret), or GOOGLE_APPLICATION_CREDENTIALS " +
    "to a mounted key file."
  );
}

function main() {
  const cred = credential();
  admin.initializeApp({
    ...(cred ? { credential: cred } : {}),
    projectId: process.env.FIREBASE_PROJECT_ID || "mavensfly",
  });
  const db = admin.firestore();

  // REST, not gRPC — the 14 Aug 2026 outage.
  //
  // The container could POST to script.google.com all day (four Apps
  // Script executions, all Completed) while every Firestore read timed
  // out. Plain HTTPS working and Firestore hanging is the signature of
  // the Admin SDK's gRPC/HTTP2 channel being broken by the host network
  // — MTU, proxy, or middlebox — because gRPC is the only thing here
  // that does not ride ordinary HTTPS. preferRest puts Firestore on the
  // same transport that demonstrably works.
  //
  // The cost is real but small: REST cannot stream, so onSnapshot
  // listeners still open a gRPC channel. Everything else — the config
  // reads, the fan-out writes, the pull — goes over REST.
  try {
    db.settings({ preferRest: true });
    log.info("firestore transport: REST (preferRest)");
  } catch (e) {
    log.error("could not set REST transport", { error: String(e) });
  }

  // FCM needs real credentials; against the emulator there are none.
  const messaging = cred ? admin.messaging() : null;

  const listeners = startListeners(db, {
    messaging,
    FieldValue: admin.firestore.FieldValue,
    log,
  });
  const crons = startCrons(db, { log, messaging });
  // Once, after the listeners are watching: re-queue extractions that
  // failed under the old Drive-viewer fetch through the fixed path.
  runExtractRecovery(db, { log }).catch(
    (e) => log.error("extract recovery failed", { error: String(e) }));
  // And move any supplier cost/margin still sitting on a request the
  // customer is allowed to read. Self-terminating; a migrated estate
  // costs one empty query per boot.
  runCostingPrivacySweep(db, {
    FieldValue: admin.firestore.FieldValue, log,
  }).catch((e) => log.error("costing privacy sweep failed", {
    error: String(e),
  }));
  // And take supplier costs off the booking documents every booking
  // desk can read: now, and every half hour for bookings saved since by
  // a console tab still on an old version.
  // eslint-disable-next-line global-require
  const { runBookingCostSweep } = require("../functions/booking-costs.js");
  const sweepBookingCosts = () => runBookingCostSweep(db, {
    FieldValue: admin.firestore.FieldValue, log,
  }).catch((e) => log.error("booking cost sweep failed", {
    error: String(e),
  }));
  sweepBookingCosts();
  setInterval(sweepBookingCosts, 30 * 60 * 1000).unref();
  // And give every existing party the match keys, so the customer
  // dropdown stops growing a near-duplicate on every mistyped phone.
  runPartyKeySweep(db, { log }).catch(
    (e) => log.error("party key sweep failed", { error: String(e) }));
  // And any gateway job the previous process died in the middle of —
  // "running" for ever otherwise, with the operator told not to re-click.
  // eslint-disable-next-line global-require
  const { reapStaleGatewayJobs } = require("../functions/gateway-jobs.js");
  reapStaleGatewayJobs(db, { log }).catch(
    (e) => log.error("stale gateway job reap failed", { error: String(e) }));

  const port = Number(process.env.PORT || 8080);
  const auth = cred ? admin.auth() : null;
  const server = createApp(db, {
    log, auth, FieldValue: admin.firestore.FieldValue,
  }).listen(port, () => {
    log.info("mavensfly-api up", {
      port,
      project: process.env.FIREBASE_PROJECT_ID || "mavensfly",
      emulator: process.env.FIRESTORE_EMULATOR_HOST || null,
    });
  });

  const shutdown = (signal) => {
    log.info("shutting down", { signal });
    // Listeners first so no new work starts, then the HTTP socket. Any
    // handler mid-flight finishes against Firestore markers, so a kill
    // here is exactly as safe as a crash — which the markers already
    // survive.
    listeners.stop();
    crons.stop();
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(0), 8000).unref();
  };
  process.on("SIGTERM", () => shutdown("SIGTERM"));
  process.on("SIGINT", () => shutdown("SIGINT"));

  process.on("unhandledRejection", (e) => {
    log.error("unhandled rejection", { error: String(e).slice(0, 800) });
  });
  process.on("uncaughtException", (e) => {
    // Log and exit non-zero: Docker's restart policy brings the process
    // back, and the Firestore markers make the restart safe.
    log.error("uncaught exception", { error: String(e && e.stack || e).slice(0, 800) });
    process.exit(1);
  });
}

main();
