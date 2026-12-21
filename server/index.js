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
  const crons = startCrons(db, { log, messaging,
    driveBackup: () => app.locals.driveBackup() });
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
  // Every invoice is a confirmed booking: the ones saved before that
  // rule, or by an old console tab, get their booking here.
  // eslint-disable-next-line global-require
  const { runInvoiceBookingSweep } = require("../functions/invoice-booking.js");
  const sweepInvoiceBookings = () => runInvoiceBookingSweep(db, { log })
    .catch((e) => log.error("invoice booking sweep failed", {
      error: String(e),
    }));
  sweepInvoiceBookings();
  setInterval(sweepInvoiceBookings, 30 * 60 * 1000).unref();
  // Give every lead its department, so lead lists can be walled per
  // department: every lead once now, then the newest ones every few
  // minutes for forms that save a lead without one.
  // eslint-disable-next-line global-require
  const { stampLeadDepartments } = require("../functions/lead-dept.js");
  const stampLeads = (recent) => stampLeadDepartments(db, { recent })
    .then((r) => (r.inquiries + r.bookings) &&
      log.info("lead departments stamped", r))
    .catch((e) => log.error("lead department stamp failed", {
      error: String(e) }));
  stampLeads(0);
  setInterval(() => stampLeads(100), 3 * 60 * 1000).unref();
  // And its owner field, status and duplicate check, so a lead somebody
  // holds is closed to everyone else (functions/lead-ownership.js).
  // eslint-disable-next-line global-require
  const { sweepLeadIntake } = require("../functions/lead-ownership.js");
  const leadIntake = (recent) => sweepLeadIntake(db, { recent })
    .then((r) => (r.inquiries + r.bookings + r.mirrored) &&
      log.info("lead intake", r))
    .catch((e) => log.error("lead intake failed", { error: String(e) }));
  leadIntake(0);
  setInterval(() => leadIntake(100), 3 * 60 * 1000).unref();
  // Once a day from 09:00 in Pakistan, Accounts is told which sales
  // still have no vendor cost (functions/uncosted-reminder.js).
  // eslint-disable-next-line global-require
  const { runUncostedReminder } = require("../functions/uncosted-reminder.js");
  const remindUncosted = () => runUncostedReminder(db)
    .then((r) => r.sent && log.info("uncosted sales reminder", r))
    .catch((e) => log.error("uncosted sales reminder failed", {
      error: String(e) }));
  remindUncosted();
  setInterval(remindUncosted, 15 * 60 * 1000).unref();
  // Each morning from 09:00 in Pakistan, the CEO and Accounts are told
  // which currencies have no Daily ROE for today.
  // eslint-disable-next-line global-require
  const { runRoeReminder } = require("../functions/roe-reminder.js");
  const remindRoe = () => runRoeReminder(db)
    .then((r) => r.sent && log.info("daily ROE reminder", r))
    .catch((e) => log.error("daily ROE reminder failed", {
      error: String(e) }));
  remindRoe();
  setInterval(remindRoe, 15 * 60 * 1000).unref();
  // Each morning Accounts is told which vendor bills are not yet
  // allocated to a booking (functions/vendor-bill-reminder.js).
  // eslint-disable-next-line global-require
  const { runVendorBillReminder } = require("../functions/vendor-bill-reminder.js");
  const remindBills = () => runVendorBillReminder(db)
    .then((r) => r.sent && log.info("unallocated vendor bills reminder", r))
    .catch((e) => log.error("vendor bills reminder failed", {
      error: String(e) }));
  remindBills();
  setInterval(remindBills, 15 * 60 * 1000).unref();
  // And each Operations manager, which confirmed quotation lines
  // still wait for a supplier and cost.
  const remindQuoteCosts = () =>
    // eslint-disable-next-line global-require
    require("../functions/quotation-cost-reminder.js")
      .runQuotationCostReminder(db)
      .then((r) => r.sent && log.info("quotation cost reminder", r))
      .catch((e) => log.error("quotation cost reminder failed", {
        error: String(e) }));
  remindQuoteCosts();
  setInterval(remindQuoteCosts, 15 * 60 * 1000).unref();
  // And give every existing party the match keys, so the customer
  // dropdown stops growing a near-duplicate on every mistyped phone.
  // And file every earlier voucher under its party's sub-head.
  // eslint-disable-next-line global-require
  const partyAccounts = require("../functions/party-accounts.js");
  partyAccounts.syncAll(db)
    .then((moved) => moved && log.info("sub-heads: entries filed", { moved }))
    .catch((e) => log.error("sub-head sync failed", { error: String(e) }));
  // Whatever screen posts it, a voucher on a general control account
  // is filed under its party's sub-head.
  for (const [field, side] of [["debitAccountId", "ar"],
    ["creditAccountId", "ar"], ["debitAccountId", "ap"],
    ["creditAccountId", "ap"]]) {
    db.collection("finTxns").where(field, "==", side).onSnapshot((snap) => {
      const docs = snap.docChanges()
        .filter((c) => c.type !== "removed").map((c) => c.doc);
      if (!docs.length) return;
      partyAccounts.repointDocs(db, docs, false).catch((e) => log.error(
        "sub-head filing failed", { error: String(e) }));
    }, (e) => log.error("finTxns sub-head listener error",
      { error: String(e) }));
  }
  // Agent, vendor and customer codes (AG-0001, VN-0001, CU-0001): old
  // accounts first, then every new one as it is saved.
  // eslint-disable-next-line global-require
  const partyCodes = require("../functions/party-codes.js");
  partyCodes.runPartyCodeSweep(db, { log })
    .then(() => partyCodes.watchPartyCodes(db, { log }))
    .catch((e) => log.error("party code sweep failed", { error: String(e) }));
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
  const app = createApp(db, {
    log, auth, FieldValue: admin.firestore.FieldValue,
  });
  // Files held here while Google Drive was unavailable go up as soon
  // as it answers (server/documents.js).
  const flushDocuments = () => app.locals.flushDocumentSpool()
    .then((r) => (r.sent + r.failed) && log.info("document spool", r))
    .catch((e) => log.error("document spool failed", { error: String(e) }));
  flushDocuments();
  // Saved report views that are scheduled go out by email once on the
  // day they are due (server/reports.js).
  const scheduledReports = () => app.locals.runScheduledReports()
    .then((r) => (r.sent + r.failed) && log.info("scheduled reports", r))
    .catch((e) => log.error("scheduled reports failed", { error: String(e) }));
  setTimeout(scheduledReports, 60 * 1000).unref();
  setInterval(scheduledReports, 30 * 60 * 1000).unref();
  setInterval(flushDocuments, 2 * 60 * 1000).unref();
  // Once after a start, for the log only: is the document Drive usable,
  // is a backup folder set, how many records there are. Counts, no data
  // (functions/live-facts.js).
  // Everything inside the try, the two requires too: a throw in a timer
  // is an uncaught exception, and that would stop the API 90 seconds
  // after every start for the sake of one log line.
  const logLiveFacts = async () => {
    try {
      // eslint-disable-next-line global-require
      const { liveFacts } = require("../functions/live-facts.js");
      // eslint-disable-next-line global-require
      const { driveStorageFromEnv } = require("../functions/drive-storage.js");
      let quotationDrive = false;
      try { quotationDrive = !!driveStorageFromEnv(process.env); } catch { /* no */ }
      log.info("live facts", await liveFacts(db, {
        driveState: app.locals.documentDriveState,
        quotationDrive, backupFolder: !!process.env.BACKUP_DIR }));
    } catch (e) {
      log.error("live facts failed", { error: String(e) });
    }
  };
  setTimeout(logLiveFacts, 90 * 1000).unref();
  const server = app.listen(port, () => {
    log.info("mavensfly-api up", {
      port,
      project: process.env.FIREBASE_PROJECT_ID || "mavensfly",
      emulator: process.env.FIRESTORE_EMULATOR_HOST || null,
    });
  });

  // The proxy in front (Traefik) keeps idle connections open for 90 s.
  // Node's default is 5 s: it closed a connection the proxy was about
  // to reuse, and that request came back as 502 "server unavailable"
  // although nothing was down. Outlive the proxy.
  server.keepAliveTimeout = 95 * 1000;
  server.headersTimeout = 100 * 1000;
  // A request that never finishes must not hold memory for ever.
  server.requestTimeout = 120 * 1000;

  // Memory on record every five minutes, and a warning well before the
  // heap limit, so a restart is explained by the log before it.
  setInterval(() => {
    const m = process.memoryUsage();
    const mb = (n) => Math.round(n / 1048576);
    const line = { rssMb: mb(m.rss), heapUsedMb: mb(m.heapUsed),
      heapTotalMb: mb(m.heapTotal), uptimeMin: Math.round(process.uptime() / 60) };
    if (line.heapUsedMb > 190) log.error("memory high", line);
    else log.info("memory", line);
  }, 5 * 60 * 1000).unref();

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
