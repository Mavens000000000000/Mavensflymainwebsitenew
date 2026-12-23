/**
 * The HTTP surface of the MavensFly API service.
 *
 * The routes, and who may reach them. It used to say "exactly two
 * public routes", which was true of the Cloud Function this replaced
 * and has not been true of this file for a long time — somebody
 * reviewing the attack surface from that sentence would conclude there
 * were no admin routes to check.
 *
 *   PUBLIC, unauthenticated by design
 *     GET  /healthz                    liveness for Docker/Traefik
 *     GET|POST /trackRequest           the public tracker (?phone= or
 *                                      JSON {phone}); CORS open
 *     POST /campaign/track             landing-page analytics
 *
 *   PUBLIC, but only with the document's own unguessable key
 *     GET /q/o/:token  /q/v/:token     quotation open / view pixels
 *     GET /quote-pdf/:id?k=            the customer's quotation
 *     GET /quotation-view/:number?k=   native-quotation summary (M6)
 *     GET /voucher-pdf/:id?k=          the traveller's voucher
 *     GET /booking-voucher-pdf/...     one component's voucher
 *
 *   STAFF, Firebase ID token checked against staff/{email}
 *     POST /admin/voucher/:id
 *     POST /admin/booking-voucher/:number/:componentId
 *     POST /admin/quotation-pdf/:id        (decision-4 departments)
 *     POST /admin/quotation-share/:number  (quotations.view/manage)
 *     POST /admin/next-invoice-number      (invoices.create)
 *     POST /admin/gateway              the whitelisted Gateway actions
 *
 *   OPERATIONAL
 *     GET /healthz/reads /healthz/config /healthz/net
 *
 * Everything else the backend does is Firestore listeners and cron —
 * see triggers.js and crons.js. Kept as a factory so the test rig can
 * mount it on an ephemeral port against the emulator.
 */

/** Accounts by department, or by the CEO's grant to one person. */
const worksAccounts = (staff) => !!staff &&
  (staff.department === "accounts" ||
    (staff.perms || {})["accounts.desk"] === true);
/**
 * Purchase / vendor cost access: add, view, edit, approve, post.
 * Everything for the CEO, the Accounts desk and a login the CEO ticked
 * `accounts.costing` for by name; otherwise only what the CEO granted
 * in `staff.costAccess`. No role or other department carries any.
 */
const COST_ACTIONS = ["add", "view", "edit", "approve", "post"];
const costAccessOf = (staff, owner) => {
  const live = !!staff && staff.enabled === true;
  // Switched by hand by the CEO: exactly what is on, nothing by default.
  const custom = live && (staff.costAccess || {}).custom === true;
  const full = owner === true || (live && !custom && (worksAccounts(staff) ||
    ["super", "superAdmin"].includes(staff.department) ||
    (staff.perms || {})["accounts.costing"] === true));
  const g = (live && staff.costAccess) || {};
  return Object.fromEntries(
    COST_ACTIONS.map((a) => [a, full || g[a] === true]));
};
const { once } = require("node:events");
const zlib = require("node:zlib");
const express = require("express");
const { trackByPhone, trackByRef } = require("../functions/track");
const { postGateway } = require("../functions/request-fanout");
const { QUOTATION_GATEWAY_ACTIONS } =
  require("../functions/quotation-channel");

/**
 * The vendor whose record holds this sheet, or "" when no vendor does.
 * Both collections, both ways a vendor can hold a sheet: the Gateway
 * `sheetId`, and the legacy /exec URL the id may be embedded in.
 */
async function vendorHoldingSheet(db, sheetId) {
  const id = String(sheetId || "").trim();
  if (!id) return "";
  for (const col of ["vendors", "hotelVendors"]) {
    const snap = await db.collection(col).get().catch(() => null);
    if (!snap) continue;
    for (const d of snap.docs) {
      const v = d.data() || {};
      if (String(v.sheetId || "") === id ||
          String(v.sheetWebhookUrl || "").includes(id)) {
        return String(v.name || d.id);
      }
    }
  }
  return "";
}
const { composeEmail, validEmail } = require("../functions/customer-email");

/** Matches isSuperAdmin() in firestore.rules. */
const SUPER_ADMINS = [
  "m.mukhtar.ali445@gmail.com",
  "mavensflytravelandtours@gmail.com",
];

/** Gateway actions the admin proxy will forward — and nothing else.
 *  appendRequest/readQuotes stay server-internal: the browser never
 *  performs deliveries, it only manages vendors. */
const ADMIN_GATEWAY_ACTIONS = [
  "createVendorSheet", "syncVendorTabs", "reshareVendorSheet",
  // Read-only: what a vendor sheet's headers actually look like next to
  // what the registry says they should be, position included.
  "verifyLayout",
  // Read-only: every spreadsheet in the Vendors folder, so orphans —
  // files still shared as Editor that no vendor record points at — can
  // be seen at all.
  "listVendorSheets",
  // Closes link sharing on a vendor sheet, keeping every named editor.
  // A supplier's confidential rates are not a document to publish, and
  // "anyone with the link" is one wrong click away at all times.
  "makeSheetPrivate",
  // Read-only: per-vendor sheet reachability, sharing and editors —
  // scoped to the sheets the VENDOR RECORDS name, because the two live
  // suppliers' sheets are not in the Vendors folder the old audit
  // walked.
  "auditVendorSheets",
  // Read-only: what a migration WOULD do to each tab, reviewed before
  // it touches a live supplier sheet.
  "planMigration",
  // Read-only: rows of a CAMPAIGN LEADS sheet (Meta ads → Google Sheet)
  // for the Leads & CRM importer. Through the Gateway because the sheet
  // is PRIVATE — the legacy browser paths (API key, CSV export) only
  // work on link-shared sheets, and a list of customer names and phone
  // numbers must never be link-shared to make a sync error go away.
  "readLeadsSheet",
  // The whole import in one job: read the sheet via the Gateway, map
  // the columns, import new rows into the CRM, record honest counts on
  // the connection. With dryRun:true it is "Test connection" — same
  // code, nothing written. Server-side so the same engine also runs on
  // the 5-minute cron with no browser open.
  "syncLeadSheet",
  // The Central Leads register: create/adopt the master sheet, register
  // an existing one, send a test row, refresh status columns. The
  // Gateway refuses appends to any sheet other than the registered one
  // — but REGISTERING is the step that decides which sheet that is, and
  // a supplier's sheet link looks exactly like any other. The job
  // runner refuses to register a sheet any vendor record holds
  // (vendorHoldingSheet, below) before the Gateway is asked.
  "createCentralLeadsSheet", "setCentralLeadsSheet",
  "appendCentralLead", "updateCentralLeads",
  // The Confirmed Booking Data register: create/adopt it, register an
  // existing one, repaint its dashboard and views. `upsertBooking` is
  // NOT here — bookings reach the sheet through the mirror in
  // triggers.js, never from a browser button, so there is no path by
  // which a console can write a booking row by hand.
  "createBookingSheet", "setBookingSheet", "refreshBookingSheet",
  "revokeVendorAccess", "allowSheet", "rotateToken", "testGateway",
  "emailQuote",
  // §5: ask the selected supplier to hold a reservation. Server-side
  // because it writes a vendor's sheet with the server-held token and
  // WhatsApps a supplier — neither credential belongs in a browser.
  "needBooking", "paymentReceived",
  // Not Gateway forwards: server-side actions behind the same staff
  // authentication. testEmail exercises the email chain; the vendor OTP
  // pair verifies a supplier's WhatsApp number; testWaTemplate sends a
  // registered template to the CEO number so the admin can see exactly
  // what a vendor would receive.
  // Quotation wiring (Phase 1): the web admin's quotation wizard talks
  // to the deployed Apps Script quotation web app through these actions.
  // They do NOT go to settings.gatewayUrl (the VENDOR gateway) — the
  // job runner routes them to the quotation web app with the vault-held
  // per-workspace token (functions/quotation-channel.js). One action per
  // wizard call; quotationSave composes next -> upsert -> mirror write
  // in ONE job so no browser round-trip can interrupt the numbering
  // (D-09: the PDF is rendered locally by the Dart client on demand
  // for download/print — since 2026-12-05 nothing stores it;
  // quotationPdfStore refuses with pdf_store_disabled).
  // quotationList / quotationMasters are NOT here yet: the script has no
  // such action (deploy-gated, additive `list` / `masters` — see the
  // Phase 1 adapter contract). The list reads the Firestore `quotations`
  // mirror meanwhile; masters use a labelled mock locally.
  // Phase A (web-native programme): `quotationMasters` IS whitelisted —
  // the native engine (functions/quotation-native.js) serves it from
  // Firestore; on the sheet engine it answers `unsupported_action`,
  // which the Dart live masters source maps to the honest deploy-gated
  // message. `quotationList` (2026-12-05) IS whitelisted too: the
  // native engine serves the summary-only list projection (13 fields
  // per doc, no payloads); on the sheet engine it answers
  // `unsupported_action` and the Dart list source falls back to the
  // direct Firestore read, so counts never change with the engine.
  "quotationSave", "quotationPdfStore", "quotationVoucher", "quotationStatus",
  "quotationBookings", "quotationMasters", "quotationList",
  "testEmail", "vendorOtpSend", "vendorOtpCheck", "testWaTemplate",
  "validateWaTemplate",
  // Same question asked of every registered template at once — what the
  // daily cron runs, and what the admin's "Validate all" presses.
  "validateWaTemplates",
  "testWhatsApp",
  // Creates the missing vendor templates over Twilio's Content API and
  // registers them — the server already holds the credentials, so
  // there is no reason a human should retype the bodies into a console.
  "createWaTemplates",
  // Read-only: what {{1}}/{{2}}/{{3}} resolve to for a service, from
  // the one builder, so the admin's preview cannot drift from the send.
  "previewWaVariables",
];

/**
 * Actions serialized per target. Two overlapping `Sync tabs` presses
 * used to race one sheet — Apps Script has no transaction, so the
 * second repaint interleaved with the first mid-write. The map names a
 * lock key per action: same key = one at a time; the second press gets
 * an immediate 409 naming the job already running, which the admin's
 * job watcher renders inline. In-memory is enough: this server is one
 * process, and the lock guards operator double-presses, not a fleet.
 */
const SERIALIZED_GATEWAY_ACTIONS = {
  createVendorSheet: (p) => `sheet:${p.vendorId || p.sheetId || "new"}`,
  syncVendorTabs: (p) => `sheet:${p.sheetId || p.vendorId || "?"}`,
  reshareVendorSheet: (p) => `sheet:${p.sheetId || p.vendorId || "?"}`,
  makeSheetPrivate: (p) => `sheet:${p.sheetId || "?"}`,
  revokeVendorAccess: (p) => `sheet:${p.sheetId || p.vendorId || "?"}`,
  allowSheet: (p) => `sheet:${p.sheetId || "?"}`,
  // The token flips on BOTH ends in one request; two concurrent
  // rotations is how the two ends end up holding different tokens.
  rotateToken: () => "token",
  createCentralLeadsSheet: () => "central",
  setCentralLeadsSheet: () => "central",
  createBookingSheet: () => "bookingsheet",
  setBookingSheet: () => "bookingsheet",
  refreshBookingSheet: () => "bookingsheet",
  // Same connection synced from the button while a previous button
  // press still runs = two imports racing one dedupe scan.
  syncLeadSheet: (p) => `leads:${p.connectionId || "?"}`,
  // Quotation writes serialize per quotation number: two concurrent
  // saves of the SAME draft must not both issue numbers for it. Different
  // quotations proceed in parallel (the script lock serializes numbering).
  quotationSave: (p) =>
    `quotation:${p.quotationNo || (p.quotation || {}).quotationNo || "new"}`,
  quotationStatus: (p) => `quotation:${p.quotationNo || "?"}`,
  quotationVoucher: (p) => `quotation:${p.quotationNo || "?"}`,
  quotationPdfStore: (p) => `quotation:${p.quotationNo || "?"}`,
};

/** Server-side actions that work without a Sheet Gateway configured. */
const NON_GATEWAY_ACTIONS = [
  "testEmail", "vendorOtpSend", "vendorOtpCheck", "testWaTemplate",
  "validateWaTemplate",
  "validateWaTemplates",
  "testWhatsApp",
  "createWaTemplates",
  "previewWaVariables",
  // emailQuote rides the email-channel chain (SMTP first, Gateway
  // second) — SMTP-only setups must not 409 on "no Gateway".
  "emailQuote",
];

function createApp(db, { log, auth = null, FieldValue = null,
  mailTransport = null, driveFetch = fetch, docEnv = process.env }) {
  const app = express();
  app.disable("x-powered-by");
  // One proxy hop (Coolify's Traefik) sits in front of this app, so
  // req.ip must come from X-Forwarded-For's last untrusted entry or
  // every visitor shares the proxy's address — which would make the
  // per-IP throttle below one global bucket.
  app.set("trust proxy", 1);
  // Quotation PDF store (quotationPdfStore) carries a base64 PDF —
  // up to MAX_PDF_BYTES (10 MiB decoded, ~13.4 MiB on the wire). The
  // global 64kb parser below would 413 every real PDF before the
  // gateway handler runs (live cutover test, 2026-12-01:
  // PayloadTooLargeError on /admin/gateway). Route-level parser for
  // /admin/gateway only, registered BEFORE the global parser; every
  // other route keeps the 64kb limit.
  app.use("/admin/gateway", express.json({ limit: "16mb" }));
  // A document sent by email carries its PDF (8 MiB decoded at most,
  // checked again in document-email.js).
  app.use("/admin/send-document-email", express.json({ limit: "12mb" }));
  // A traveller list upload: up to 500 rows of names and passports.
  app.use("/admin/travellers", express.json({ limit: "1mb" }));
  // A service sheet: up to 2,000 rows of text cells.
  app.use("/admin/posting", express.json({ limit: "3mb" }));
  app.use("/admin/entry-types", express.json({ limit: "64kb" }));
  // A catalogue upload: one PDF or picture of at most 700 KB as base64.
  app.use("/admin/catalogue", express.json({ limit: "2mb" }));
  // A payment submission carries its receipt (at most 700 KB).
  app.use("/admin/payments", express.json({ limit: "2mb" }));
  app.use(express.json({ limit: "64kb" }));

  // Lock key -> running jobId, for SERIALIZED_GATEWAY_ACTIONS. Held
  // per app instance so test rigs stay independent.
  const runningGatewayJobs = new Map();

  // /campaign/track support: the slug -> docRef resolution cached 60s
  // (misses included), because the query fired on EVERY public promo
  // page view, WhatsApp click and lead — one billed query per hit on
  // an open endpoint. And a per-IP minute bucket, because an open
  // write endpoint with no throttle lets one curl loop inflate the
  // campaign counters and burn the daily quota.
  const trackSlugCache = new Map(); // slug -> { ref, at }
  const trackBuckets = new Map();   // ip -> { n, at }
  // The SAME shape for /trackRequest, in its own map so a busy promo
  // page cannot spend a customer's lookup budget. See the route.
  const lookupBuckets = new Map();  // ip -> { n, at }

  // The Cloud Function ran with `cors: true` (any origin). The tracker
  // is public by design — what protects the data is that the caller
  // must already know the phone number and the response carries no
  // identifying field.
  app.use((req, res, next) => {
    res.set("Access-Control-Allow-Origin", "*");
    res.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
    // Authorization included: the admin buttons send the staff ID token
    // in that header, and a preflight that doesn't allow it makes every
    // Gateway button die with "Failed to fetch" in the browser.
    res.set("Access-Control-Allow-Headers", "Content-Type, Authorization");
    if (req.method === "OPTIONS") return res.status(204).end();
    next();
  });

  const started = Date.now();
  // Channel visibility, not secrets: which email path is armed and
  // whether AI extraction has a key — the admin's "is it configured"
  // question answered without opening Coolify. Vault-aware (secrets/smtp,
  // secrets/anthropic win over env) and cached 30s so the admin panel's
  // health card can poll without a Firestore read per request.
  //
  // "smtp" is a PROVEN claim, not a config-present claim: the day
  // nodemailer shipped unresolvable, healthz kept saying "email":"smtp"
  // while every send crashed on require. So credentials only earn
  // "smtp" after require("nodemailer") succeeds AND transporter.verify()
  // has completed an SMTP handshake — re-proven hourly, and immediately
  // when the credentials change. Anything less is "error" with the
  // reason attached.
  //
  // HARD REAL-TIME BUDGET (live outage, 14 Aug 2026): the Dockerfile
  // healthcheck gives this route FIVE SECONDS. The day Firestore's free
  // daily quota ran out, the refresh below (two Firestore reads plus an
  // SMTP handshake) blocked past that budget, three probes timed out,
  // Coolify marked the container unhealthy and its proxy answered
  // "no available server" — the API taken down by its own diagnostics
  // while the process itself was fine. So the handler NEVER awaits:
  // it serves the cached body instantly and refreshes in the
  // background, with a hard timeout on every external step.
  let healthCache = { at: 0, body: { email: "gateway",
    aiExtraction: "off" } };
  let emailProof = { at: 0, fp: "", ok: false, verifiedAt: null,
    reason: "" };
  // The two secret documents, cached five minutes. The 30-second
  // refresh cadence re-read them ~5,800 times a day to rediscover
  // credentials that change a few times a year. A credential change or
  // a config outage now surfaces within five minutes instead of
  // thirty seconds — the 503-on-unreachable behaviour is unchanged,
  // only its detection latency.
  let configCache = { at: 0, smtp: null, anthropic: null };
  let healthRefreshing = false;
  /// Epoch ms the config store first became unreachable; 0 when healthy.
  let configDownSince = 0;
  const within = (ms, p) => Promise.race([p, new Promise((_, rej) => {
    const t = setTimeout(() => rej(new Error(`timed out after ${ms}ms`)), ms);
    if (t.unref) t.unref();
  })]);
  const refreshHealth = async () => {
    const now = Date.now();
    // eslint-disable-next-line global-require
    const { smtpCreds } = require("../functions/email-channel");
    let email = "gateway";
    let ai = process.env.ANTHROPIC_API_KEY ? "configured" : "off";
    let reason = "";
    let configRead = false;
    let configReadError = "";
    // Retry, rather than declaring the config dead on one 4s miss. A
    // transient blip should not take the fan-out path down; a real
    // outage still surfaces within ~12s.
    const attempts = 3;
    try {
      let c;
      let a;
      if (Date.now() - configCache.at < 300000 && configCache.smtp) {
        c = configCache.smtp;
        a = configCache.anthropic || {};
      } else {
        let lastErr;
        for (let i = 0; i < attempts; i += 1) {
          try {
            c = await within(4000, smtpCreds(db));
            lastErr = null;
            break;
          } catch (e) {
            lastErr = e;
            // 0.5s, 1s — bounded, so healthz still answers promptly.
            await new Promise((r) => setTimeout(r, 500 * (i + 1)));
          }
        }
        if (lastErr) throw lastErr;
        a = (await within(4000, db.doc("secrets/anthropic").get()))
          .data() || {};
        configCache = { at: Date.now(), smtp: c, anthropic: a };
      }
      if (a.apiKey) ai = "configured";
      if (c.host && c.user && c.pass) {
        const fp = JSON.stringify([c.host, c.port, c.user, c.pass]);
        if (fp !== emailProof.fp || now - emailProof.at > 3600000) {
          try {
            // eslint-disable-next-line global-require
            const nodemailer = require("nodemailer");
            const t = nodemailer.createTransport({
              host: c.host, port: c.port, secure: c.port === 465,
              auth: { user: c.user, pass: c.pass },
            });
            // A sick network HANGS the handshake more often than it
            // fails it — bound it, or the hourly re-proof wedges
            // the refresher.
            await within(8000, t.verify());
            emailProof = { at: now, fp, ok: true,
              verifiedAt: new Date().toISOString(), reason: "" };
          } catch (e) {
            emailProof = { at: now, fp, ok: false, verifiedAt: null,
              reason: String(e && e.message ? e.message : e)
                .slice(0, 200) };
          }
        }
        email = emailProof.ok ? "smtp" : "error";
        reason = emailProof.reason;
      }
      configRead = true;
    } catch (e) {
      // Could not READ the configuration — which is a different claim
      // from "no SMTP is configured", and during the 14 Aug quota
      // outage the difference mattered: Diagnostics said the email
      // channel was Gateway-only while SMTP was in fact set up and
      // merely unreadable. Say which one it is.
      configReadError = String(e && e.message ? e.message : e).slice(0, 120);
      // ONE loud line when the outage starts, not one per refresh. The
      // 14 Aug logs were a wall of identical timeouts, which is how the
      // single useful fact — that it began at a specific moment — got
      // lost.
      if (!configDownSince) {
        configDownSince = Date.now();
        log.error("CONFIG UNREACHABLE", {
          since: new Date(configDownSince).toISOString(),
          error: configReadError,
          hint: "check GET /healthz/net — DNS/TCP per host",
        });
      }
    }
    if (configRead && configDownSince) {
      log.info("config reachable again", {
        downForSec: Math.round((Date.now() - configDownSince) / 1000),
      });
      configDownSince = 0;
    }
    healthCache = { at: Date.now(), body: {
      email: configRead ? email : "unknown",
      aiExtraction: configRead ? ai : "unknown",
      ...(configRead ? {} : { configUnavailable: configReadError }),
      ...(emailProof.verifiedAt && email === "smtp"
        ? { emailVerifiedAt: emailProof.verifiedAt } : {}),
      ...(reason ? { emailError: reason } : {}),
    } };
  };
  app.get("/healthz", (req, res) => {
    // Answer FIRST; refresh in the background. A 30-second-old body is
    // still the truth about channel configuration — a timed-out
    // probe is an outage.
    if (Date.now() - healthCache.at > 30000 && !healthRefreshing) {
      healthRefreshing = true;
      refreshHealth().catch(() => {})
        .finally(() => { healthRefreshing = false; });
    }
    // ok:false AND 503 when the config store cannot be read.
    //
    // On 14 Aug 2026 this route said {"ok":true, configUnavailable:…}
    // for twelve hours. Coolify read the 200, kept the container in
    // rotation, and every human who looked read "ok":true and moved on
    // — while the service could not load a single setting, so the
    // fan-out, the email channel and the desk were all dead. A process
    // that cannot reach its configuration is not healthy, and it must
    // say so in the STATUS CODE, which is the only part an orchestrator
    // reads. The reason field stays: it is what made the diagnosis
    // possible at all.
    // 503 ONLY for a fault a restart could plausibly clear.
    //
    // Failing the health check tells Coolify to replace the container.
    // That is right for a wedged network channel and WRONG for a
    // condition the next container inherits — an exhausted daily quota
    // or rejected credentials survive a restart, so answering 503 would
    // just spin the service in a crash loop while it waits for
    // midnight Pacific. Those stay 200-but-degraded: visibly unhealthy
    // in the body, not restart-looping.
    const reason = healthCache.body.configUnavailable;
    // PROVEN IN PRODUCTION (14 Aug 2026, 05:04-05:12 UTC): returning
    // 503 here took the API out of the proxy entirely — "no available
    // server" — and restarting did NOT restore config reads, so the
    // container simply looped. Meanwhile /trackRequest, /quote-pdf and
    // the campaign endpoints were all still serving correctly from the
    // same process.
    //
    // A config outage is therefore NOT a reason to destroy a container
    // that is still doing most of its job. The health check now stays
    // green by default and the degradation is carried honestly in the
    // body (ok:false + the reason), which is what a human reads.
    // Set HEALTHZ_FAIL_ON_CONFIG=1 to opt back into hard-failing if a
    // future fault really is restart-clearable.
    const failOnConfig = process.env.HEALTHZ_FAIL_ON_CONFIG === "1";
    const unfixableByRestart = !failOnConfig ||
      /quota|RESOURCE_EXHAUSTED|PERMISSION_DENIED|UNAUTHENTICATED|timed out/i
        .test(String(reason || ""));
    // A boot grace period, too: the first refresh has not finished in
    // the first few seconds, and a container must not be killed for
    // being young.
    const booting = Date.now() - started < 90000;
    const degraded = reason !== undefined;
    const shouldFail = degraded && !unfixableByRestart && !booting;
    // The late-attachment backfill's last outcome — counts and an error
    // class only, never a vendor name, url or request id. Public on
    // purpose: "did the backfill run, and did the gateway answer" must
    // be checkable without desk credentials.
    const { backfillDiag } = require("../functions/vendor-pull");
    res.status(shouldFail ? 503 : 200).json({
      ok: !degraded,
      uptimeSec: Math.round((Date.now() - started) / 1000),
      attachmentBackfill: backfillDiag(),
      ...(degraded && unfixableByRestart
        ? { restartWillNotHelp: true } : {}),
      ...healthCache.body,
      ...(degraded
        ? { degradedSince: new Date(configDownSince || Date.now())
          .toISOString() }
        : {}),
    });
  });

  /**
   * Which HOST is unreachable — answered in seconds, not by bisecting
   * a production outage by hand.
   *
   * The 14 Aug incident took hours largely because "the server can't
   * reach Firestore" and "the server can't reach anything" look
   * identical from the outside. They are not: Apps Script was reachable
   * the whole time, which is what finally identified gRPC as the
   * culprit. This measures DNS and TCP per host so that comparison is
   * one request.
   */
  /**
   * P1 — what is reading Firestore, and how much.
   *
   * The console shows a total; a total tells you the bill, not the line
   * to change. This answers the question the August outage could not:
   * which call site, how many documents, how many times, and what that
   * projects to over a day.
   *
   * Public, deliberately, and safe to be: it carries counters and code
   * labels — no document contents, no customer data, no configuration.
   * Putting it behind the admin token would mean the one person most
   * likely to need it during an incident (whoever is holding a terminal)
   * cannot reach it, which is exactly when it matters.
   */
  app.get("/healthz/reads", (req, res) => {
    // eslint-disable-next-line global-require
    const { report } = require("../functions/read-meter");
    const limit = Math.min(Math.max(
      Number(req.query && req.query.limit) || 20, 1), 100);
    res.json(report({ limit }));
  });

  /**
   * What is wired, and which home each credential came from.
   *
   * Every secret in this system can live in the Firestore vault or in an
   * environment variable, first-configured-wins, and the two are edited
   * in different places. That makes "is Twilio set up?" ambiguous in the
   * exact moment it is asked — during a send that did not happen. This
   * answers the unambiguous version: configured or not, vault or env.
   *
   * Public for the same reason /healthz/reads is: it carries booleans,
   * counts and the words vault/env/none, never a value (asserted in
   * config-report.test.mjs), and the person who needs it during an
   * incident is holding a terminal, not an admin login.
   *
   * `?force=1` skips the 60s cache, for "I just saved it — did it land?"
   */
  app.get("/healthz/config", async (req, res, next) => {
    try {
      // eslint-disable-next-line global-require
      const { configReport } = require("../functions/config-report");
      res.json(await configReport(db, {
        force: String((req.query && req.query.force) || "") === "1",
      }));
    } catch (e) {
      next(e);
    }
  });

  app.get("/healthz/net", async (req, res) => {
    // eslint-disable-next-line global-require
    const dns = require("node:dns").promises;
    // eslint-disable-next-line global-require
    const net = require("node:net");
    const hosts = ["firestore.googleapis.com", "script.google.com",
      "www.googleapis.com"];
    const probe = async (host) => {
      const t0 = Date.now();
      let addr = null;
      try {
        addr = (await within(4000, dns.lookup(host))).address;
      } catch (e) {
        return { host, ok: false, stage: "dns",
          error: String(e && e.message ? e.message : e).slice(0, 120) };
      }
      const dnsMs = Date.now() - t0;
      const t1 = Date.now();
      try {
        await within(5000, new Promise((resolve, reject) => {
          const sock = net.connect({ host: addr, port: 443 }, () => {
            sock.destroy();
            resolve();
          });
          sock.on("error", reject);
        }));
      } catch (e) {
        return { host, ok: false, stage: "connect", dnsMs,
          error: String(e && e.message ? e.message : e).slice(0, 120) };
      }
      return { host, ok: true, dnsMs, connectMs: Date.now() - t1 };
    };
    const results = await Promise.all(hosts.map(probe));
    res.json({ ok: results.every((r) => r.ok), hosts: results });
  });

  const track = async (req, res, next) => {
    const phone = String(
      (req.query && req.query.phone) || (req.body && req.body.phone) || ""
    );
    // By reference as well, through the same door. The browser used to
    // read the mirror document directly for this; see trackByRef.
    const ref = String(
      (req.query && req.query.ref) || (req.body && req.body.ref) || ""
    );
    if (!phone && !ref) {
      res.status(400).json({ error: "phone or ref required" });
      return;
    }
    // ── WHY A PUBLIC LOOKUP NEEDS A CEILING ────────────────────────
    //
    // functions/track.js defends this endpoint in its own header: an
    // attacker "must guess a full number one at a time instead of
    // downloading the set". That was the right trade — listing is
    // staff-only precisely so the phone lookup could stay — but the
    // argument only holds while guessing COSTS something, and nothing
    // here charged for it. Open CORS, no auth, no ceiling: one at a
    // time, a few hundred times a second.
    //
    // And the answer is not nothing. A hit returns the destination
    // city, the hotel, the sanitised flight, the price and the booking
    // reference. Anyone holding a list of numbers — a marketing list,
    // a competitor's book, or just one person they want to know about
    // — could ask it of every number on it and learn who is travelling
    // where, and what they paid.
    //
    // 30 a minute per IP. A real customer presses the button and reads
    // the answer; there is no polling (hotel_request.dart calls this
    // once per press). Pakistani mobile networks put many customers
    // behind one CGNAT address, which is why this is 30 and not 3 —
    // the ceiling is set to be invisible to a shared carrier address
    // and still turn a list sweep into something that takes weeks.
    //
    // This RAISES THE COST; it does not make the endpoint private. A
    // patient attacker with many addresses still gets answers. Closing
    // that properly means asking for a second fact (a reference, a
    // name) and losing "I lost my reference", which is the case this
    // feature exists for — the owner's call, not a change to slip in.
    const nowLookup = Date.now();
    const lip = String(req.ip || "");
    const lb = lookupBuckets.get(lip) || { n: 0, at: nowLookup };
    if (nowLookup - lb.at > 60000) { lb.n = 0; lb.at = nowLookup; }
    lb.n++;
    if (lookupBuckets.size > 5000) lookupBuckets.clear();
    lookupBuckets.set(lip, lb);
    if (lb.n > 30) {
      log.warn("tracker lookup throttled", { ip: lip, n: lb.n });
      // A DIFFERENT answer from found:false on purpose. The 200 body
      // is deliberately identical for "no such request" and "found" so
      // it is no oracle; but a throttled CUSTOMER must not be told
      // their booking does not exist. 429 is the honest code, and the
      // client says so in words.
      res.status(429).json({
        error: "too many lookups from this connection — wait a minute " +
          "and try again, or message us on WhatsApp",
      });
      return;
    }
    try {
      const found = ref
        ? await trackByRef(db, ref)
        : await trackByPhone(db, phone);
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

  /**
   * "Is this request from a staff member who may do X?"
   *
   * Server-side authorisation for staff actions, checked against
   * `staff/{email}` with the Admin SDK — deliberately not through
   * Firestore rules, so a new staff action ships the moment the API
   * deploys rather than waiting on a rules publish.
   *
   * Mirrors the check `/admin/gateway` performs inline (a super admin,
   * or an enabled staff member who is either a systemAdmin or holds the
   * named permission). Written as a helper because the next staff route
   * after that one — this wave's voucher issue — must not be a
   * copy-paste of an authorisation block: the copy is what drifts.
   *
   * Returns `{ok:true, email}` or `{ok:false, status, error}`; never
   * throws for an auth reason, and never says WHICH part failed to the
   * caller.
   */
  /**
   * Any ONE of these permissions opens the door.
   *
   * Exists so a permission can be introduced without taking away the
   * one that used to work. The customer service voucher was gated on
   * `procurement.manage` — a procurement key doing a delivery job — so
   * a Ticketing staffer could not issue a voucher for their own booking
   * while anyone who could manage procurement could issue one for
   * anything. `vouchers.issue` names the action; `procurement.manage`
   * stays accepted so nobody who could do it yesterday cannot today.
   */
  async function requireStaffAny(req, permissions) {
    let last = { ok: false, status: 403, error: "not authorised" };
    for (const permission of permissions) {
      // eslint-disable-next-line no-await-in-loop
      const gate = await requireStaff(req, permission);
      if (gate.ok) return gate;
      // A missing or invalid token is the honest answer whichever
      // permission was asked for; only 403 is worth retrying.
      if (gate.status !== 403) return gate;
      last = gate;
    }
    return last;
  }

  /**
   * The rules' own legacy clause (hasPerm in firestore.rules): an
   * account whose permissions have never been configured and that
   * carries no map passes — "nobody is locked out on deploy day". The
   * API refused exactly those accounts while Firestore let them
   * through, so a hotels desk that predates permissions saw 'Issue
   * voucher' in the console and got 403 from it, until the owner
   * pressed 'Apply department defaults'. Three gates, one rule; and
   * like the rule, an EMPTY map that a human saved (permsConfigured)
   * means nothing, not everything.
   */
  const legacyStaff = (staff) =>
    staff.permsConfigured !== true &&
    Object.keys(staff.perms || {}).length === 0;

  /**
   * M17 (2026-12-06): an EMPTY permission map — including one a
   * human saved with nothing ticked (permsConfigured: true, which
   * is what the create-user editor writes when no profile is
   * picked) — resolves to the department defaults, mirroring
   * staffCan() in lib/data/models/permissions.dart. It must NOT
   * resolve to the legacy blanket above: a new user gets what
   * their department plausibly needs, not everything. Locking a
   * user out is enabled: false. A NON-empty map still governs
   * exactly as saved, and the never-configured legacy blanket is
   * unchanged. This table mirrors kDepartmentDefaults in
   * permissions.dart (keyed by Department id, primary department
   * only, like staffCan) — keep the two in step.
   */
  const DEPARTMENT_DEFAULTS = {
    accounts: [
      "accounts.view", "accounts.post", "accounts.reports",
      "accounts.costing",
      "invoices.view", "invoices.create", "invoices.edit",
      "invoices.print", "invoices.export",
      "crm.view", "quotations.view",
      "notifications.view",
      "rates.view",
    ],
    sales: [
      "crm.view", "crm.create", "crm.edit", "crm.assign", "crm.export",
      "crm.insights",
      "invoices.view", "invoices.create", "invoices.edit",
      "invoices.print",
      "bookings.view", "bookings.update", "bookings.cancel",
      "packages.view", "groupTickets.view",
      "quotations.view", "quotations.manage",
      "notifications.view",
      "rates.view",
    ],
    umrah: [
      "crm.view", "crm.create", "crm.edit",
      "bookings.view", "bookings.update", "bookings.approve",
      "bookings.cancel",
      "packages.view", "packages.create", "packages.edit",
      "packages.publish", "packages.export",
      "invoices.view", "invoices.create", "invoices.print",
      "quotations.view", "quotations.manage",
      "notifications.view",
      "rates.view",
    ],
    tours: [
      "crm.view", "crm.create", "crm.edit",
      "bookings.view", "bookings.update", "bookings.cancel",
      "packages.view", "packages.create", "packages.edit",
      "packages.publish", "packages.export",
      "invoices.view", "invoices.create", "invoices.print",
      "quotations.view", "quotations.manage",
      "notifications.view",
      "rates.view",
    ],
    visas: [
      "crm.view", "crm.create", "crm.edit",
      "bookings.view", "bookings.update", "bookings.approve",
      "bookings.cancel",
      "packages.view",
      "invoices.view", "invoices.create", "invoices.print",
      "quotations.view", "quotations.manage",
      "notifications.view",
      "rates.view",
    ],
    hotels: [
      "crm.view", "crm.create", "crm.edit",
      "bookings.view", "bookings.update", "bookings.cancel",
      "procurement.view", "procurement.manage", "procurement.vendors",
      "packages.view",
      "invoices.view", "invoices.create", "invoices.print",
      "quotations.view", "quotations.manage",
      "notifications.view",
      "rates.view",
    ],
    transport: [
      "crm.view", "crm.edit",
      "bookings.view",
      "procurement.view", "procurement.manage",
      "packages.view",
      "notifications.view",
      "rates.view",
    ],
    ticketing: [
      "crm.view", "crm.create", "crm.edit",
      "bookings.view", "bookings.update", "bookings.cancel",
      "groupTickets.view", "groupTickets.create", "groupTickets.edit",
      "groupTickets.export",
      "procurement.view",
      "invoices.view", "invoices.create", "invoices.print",
      "quotations.view", "quotations.manage",
      "notifications.view",
      "rates.view",
    ],
    groupTickets: [
      "crm.view", "crm.create", "crm.edit",
      "groupTickets.view", "groupTickets.create", "groupTickets.edit",
      "groupTickets.delete", "groupTickets.export",
      "bookings.view",
      "invoices.view", "invoices.create", "invoices.print",
      "quotations.view", "quotations.manage",
      "notifications.view",
      "rates.view",
    ],
    digitalMarketing: [
      "content.view", "content.edit",
      "marketing.view", "marketing.manage",
      "notifications.view",
      "rates.view", "rates.add", "rates.edit", "rates.upload",
      "rates.publish", "rates.archive",
      "packages.view", "packages.create", "packages.edit", "packages.publish",
      "groupTickets.view", "groupTickets.create", "groupTickets.edit",
    ],
    hr: [
      "users.view", "users.create", "users.edit", "users.suspend",
      "users.resetPassword",
      "notifications.view",
    ],
    operations: [
      "bookings.view",
      "bookings.update",
      "bookings.approve",
      "bookings.cancel",
      "procurement.view",
      "procurement.manage",
      "procurement.vendors",
      "packages.view",
      "groupTickets.view",
      "quotations.view",
      "notifications.view",
      "rates.view",
    ],
  };
  const deptDefaultHolds = (staff, permission) => {
    const perms = (staff || {}).perms || {};
    if (Object.keys(perms).length !== 0) return false;
    const defaults =
      DEPARTMENT_DEFAULTS[String((staff || {}).department || "")] || [];
    return defaults.includes(permission);
  };

  async function requireStaff(req, permission) {
    if (!auth) return { ok: false, status: 503, error: "auth unavailable" };
    const header = String((req.headers || {}).authorization || "");
    const idToken = header.startsWith("Bearer ") ? header.slice(7) : "";
    if (!idToken) {
      return { ok: false, status: 401, error: "sign in required" };
    }
    let email = "";
    let verified = false;
    try {
      const decoded = await auth.verifyIdToken(idToken);
      email = String(decoded.email || "").toLowerCase();
      verified = decoded.email_verified === true;
    } catch {
      return { ok: false, status: 401, error: "invalid token" };
    }
    // ── THE SAME QUESTION THE RULES NOW ASK ───────────────────────────
    //
    // firestore.rules requires `email_verified == true` before an
    // address counts as a staff identity: Email/Password sign-up is
    // open to the public, so a squatter could register a soon-to-be-
    // whitelisted address and pass `staff/{email}` on the strength of
    // having typed it. This gate read `decoded.email` and nothing else,
    // so closing Firestore alone would have left the API open to the
    // identical token. Three gates, one rule. Firebase sets this claim
    // itself; staff sign in with Google, which sets it on every token.
    if (!verified) {
      return { ok: false, status: 403,
        error: "email not verified — sign in with Google" };
    }
    req.staffEmail = email; // who saved, for a booking's history
    if (SUPER_ADMINS.includes(email)) return { ok: true, email };
    const staff = email
      ? (await db.collection("staff").doc(email).get()).data()
      : null;
    // `=== true`, not `!== false`. firestore.rules reads `enabled ==
    // true` and StaffMember.fromMap defaults it to false, so a staff
    // document written without the field — an import, a script, the
    // Firebase console — was locked out everywhere a human looked and
    // still passed this gate.
    // The Admin (Manager) role carries everything but costs, profit
    // and the financial reports, which are the CEO's
    // (kCeoOnlyPermissions in permissions.dart).
    const isAdmin = !!staff && staff.role === "systemAdmin";
    const ok = !!staff && staff.enabled === true && (isAdmin
      ? (!["accounts.costing", "accounts.reports"].includes(permission) ||
          worksAccounts(staff))
      : (legacyStaff(staff) ||
        ((staff.perms || {})[permission] === true) ||
        deptDefaultHolds(staff, permission)));
    if (!ok) {
      log.warn("staff action denied", { email, permission });
      return { ok: false, status: 403, error: "not authorised" };
    }
    return { ok: true, email };
  }

  /**
   * The customer quotation as a PDF document. Twilio fetches this URL
   * to attach the proforma to the customer's WhatsApp; the customer's
   * own link (from the email) opens the same document.
   *
   * Access: the per-request `pdfKey` minted at notify time — 128 bits,
   * unguessable, useless for any other request. Everything rendered is
   * server-authoritative: the SELLING price chain and the reviewed
   * ticket off the selected quote. Wrong id and wrong key are the same
   * 404 — no oracle.
   */
  // ── §11 The two read-markers ─────────────────────────────────────────
  //
  // Both are served to a customer's mail client, so both answer the same
  // way whatever the database says: a broken image or a dead link in
  // somebody's inbox is a worse outcome than an unrecorded open.
  app.get("/q/o/:token", async (req, res) => {
    // eslint-disable-next-line global-require
    const { recordQuoteView, PIXEL_GIF } = require("../functions/quote-view");
    await recordQuoteView(db, String(req.params.token || ""), {
      kind: "open", userAgent: req.get("user-agent") || "",
    }).catch(() => {});
    res.set("Content-Type", "image/gif");
    // Never cached: a proxy that served this once would hide every
    // later open, and Apple/Gmail already cache aggressively.
    res.set("Cache-Control", "no-store, no-cache, must-revalidate, private");
    res.set("Pragma", "no-cache");
    res.status(200).end(PIXEL_GIF);
  });

  app.get("/q/v/:token", async (req, res) => {
    // eslint-disable-next-line global-require
    const { recordQuoteView } = require("../functions/quote-view");
    const r = await recordQuoteView(db, String(req.params.token || ""), {
      kind: "view", userAgent: req.get("user-agent") || "",
    }).catch(() => ({ ok: false }));
    // ── HEAL A LINK THAT WAS SENT WITH NO KEY ──────────────────────
    //
    // Every quotation emailed before the mint was shared wrote
    // `pdfKey: ""` into quoteViews, so this test failed and the
    // customer got the expired-link page for a quotation that exists.
    // Those links are already in inboxes and cannot be recalled, so
    // resolve the key from the request itself rather than apologising.
    //
    // Minting here grants nothing: the caller has already presented an
    // unguessable 128-bit view token, which is the same bar the PDF
    // route holds. `ensurePdfKey` is mint-once, so a healed link and
    // the WhatsApp cover note keep pointing at the same key.
    let pdfKey = r && r.pdfKey ? String(r.pdfKey) : "";
    if (r && r.ok && r.requestId && !pdfKey) {
      // eslint-disable-next-line global-require
      const { ensurePdfKey } = require("../functions/quote-view");
      pdfKey = await ensurePdfKey(db, r.requestId, null).catch(() => "");
      if (pdfKey) {
        await db.collection("quoteViews")
          .doc(String(req.params.token || "").replace(/\.(gif|png)$/i, ""))
          .set({ pdfKey }, { merge: true })
          .catch(() => {});
      }
    }
    if (r && r.ok && r.requestId && pdfKey) {
      res.redirect(302, `/quote-pdf/${encodeURIComponent(r.requestId)}` +
        `?k=${encodeURIComponent(pdfKey)}`);
      return;
    }
    // An unknown or expired token: say so like a person would, and give
    // them the number to call. Never a stack trace, never a 404 page
    // that looks like the company has vanished.
    res.status(404).type("html").send(
      "<!doctype html><meta charset=utf-8><meta name=viewport " +
      "content='width=device-width,initial-scale=1'><title>MavensFly" +
      "</title><body style=\"font-family:system-ui,sans-serif;max-width:" +
      "34rem;margin:12vh auto;padding:0 1.5rem;color:#0B1B33\">" +
      "<h1 style=\"font-size:1.25rem\">This quotation link has expired" +
      "</h1><p>Please reply to the email we sent you, or WhatsApp us on " +
      "<a href=\"https://wa.me/923257359610\">+92 325 7359610</a> and we " +
      "will resend it straight away.</p></body>");
  });

  app.get("/quote-pdf/:id", async (req, res, next) => {
    try {
      const snap = await db.collection("hotelRequests")
        .doc(String(req.params.id || "")).get();
      const data = snap.data();
      const key = String((req.query && req.query.k) || "");
      if (!data || !data.pdfKey || !key || key !== String(data.pdfKey)) {
        res.status(404).json({ error: "not found" });
        return;
      }
      const rate = Number(data.sellingPkr || 0) ||
        Number(data.confirmedRatePkr || 0) ||
        Number(data.tentativeRatePkr || 0);
      if (!rate) {
        res.status(404).json({ error: "not found" });
        return;
      }
      // The four supporting reads are independent of each other, so
      // they run in parallel — the route used to make five sequential
      // round trips before the first PDF byte. Each keeps its own
      // graceful degradation: a missing source renders without that
      // block, never a broken document.
      // eslint-disable-next-line global-require
      const { loadRegistry } = require("../functions/service-registry.js");
      // doc("") throws SYNCHRONOUSLY — before a .catch can attach — so
      // a request with no selection must not build that ref at all.
      const selectedId = String(data.selectedQuoteId || "");
      const [selectedQuote, payment, branding, registry] =
        await Promise.all([
          selectedId
            ? db.collection("hotelQuotes").doc(selectedId).get()
                .then((q) => q.data() || null)
                .catch(() => null)   /* renders without the flight table */
            : Promise.resolve(null),
          db.doc("settings/payment").get()
            .then((d) => d.data() || null)
            .catch(() => null),      /* renders without the payment block */
          db.doc("settings/docs").get()
            .then((d) => d.data() || null)
            .catch(() => null),      /* built-in wording */
          loadRegistry(db).catch(() => null), /* hardcoded labels */
        ]);
      const ticket = (selectedQuote || {}).ticket || null;
      // §25 — the quotation's own reference. Allocated once and stored;
      // the revision bumps only when the priced offer actually changes,
      // so Twilio's fetch, the customer's open and their forward are
      // three renders of ONE numbered document. A counter that cannot
      // be reached falls back to the request number and the page renders
      // exactly as it did before this existed.
      // eslint-disable-next-line global-require
      const { stampQuotation } = require("../functions/quotation-number.js");
      const stamp = await stampQuotation(db, req.params.id, data, rate,
        { log });
      // eslint-disable-next-line global-require
      const { buildQuotationPdf } = require("../functions/quote-pdf");
      const pdf = await buildQuotationPdf(data, rate, ticket,
        { quote: selectedQuote, payment, branding, registry,
          quotationLabel: stamp.revision ? stamp.label : "" });
      res.set("Content-Type", "application/pdf");
      res.set("Content-Disposition", "inline; filename=" +
        `"MavensFly-quotation-${String(stamp.label || data.number || "quote")
          .replace(/[^A-Za-z0-9-]/g, "")}.pdf"`);
      res.send(pdf);
    } catch (e) {
      next(e);
    }
  });

  /**
   * §14 — issue a customer-facing SERVICE VOUCHER for a request.
   *
   * A staff action, so it authenticates the way `/admin/gateway` does:
   * a Firebase ID token in the Authorization header, checked server-side
   * against `staff/{email}` — NOT against Firestore rules, which is why
   * this ships without waiting on a rules deployment.
   *
   * Idempotent by design. The voucher number is allocated exactly once
   * and stored on the request; every press after the first returns the
   * same number and the same link. A voucher that changes its own
   * reference between the email and the hotel desk is worse than no
   * voucher.
   */
  app.post("/admin/voucher/:id", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req,
        ["vouchers.issue", "procurement.manage"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const id = String(req.params.id || "");
      const ref = db.collection("hotelRequests").doc(id);
      const snap = await ref.get();
      const data = snap.data();
      if (!data) {
        res.status(404).json({ error: "request not found" });
        return;
      }
      // eslint-disable-next-line global-require
      const { voucherBlockers } = require("../functions/voucher-model.js");
      const blockers = voucherBlockers(data);
      if (blockers.length) {
        // 409, not 400: the request is fine, the BOOKING is not ready.
        // The desk gets the list to fix, not "bad request".
        res.status(409).json({ error: "voucher not ready", blockers });
        return;
      }
      let number = String(data.voucherNumber || "");
      let key = String(data.voucherKey || "");
      if (!number || !key) {
        // eslint-disable-next-line global-require
        const { nextVoucherNumber } =
          require("../functions/doc-number.js");
        // eslint-disable-next-line global-require
        const crypto = require("crypto");
        const minted = number || await nextVoucherNumber(db);
        // Its OWN key, not the quotation's. A quotation link that leaks
        // must not also hand over the traveller's booking references.
        const fresh = key || crypto.randomBytes(16).toString("hex");
        // In a transaction, as the booking-voucher route below already
        // was: two desks pressing at once both passed the check above,
        // both allocated, and the second update overwrote the first —
        // so the link the first desk had already sent carried a key
        // the document no longer held, and 404'd at /voucher-pdf. The
        // stored pair wins; a number minted and not used is a gap in
        // the daily sequence, which is the cheaper of the two outcomes.
        let issued = false;
        await db.runTransaction(async (tx) => {
          const now = (await tx.get(ref)).data() || {};
          if (now.voucherNumber && now.voucherKey) {
            number = String(now.voucherNumber);
            key = String(now.voucherKey);
            return;
          }
          number = minted;
          key = fresh;
          issued = true;
          tx.update(ref, {
            voucherNumber: number,
            voucherKey: key,
            voucherIssuedAt: new Date().toISOString(),
            voucherIssuedBy: gate.email,
          });
        });
        if (issued) log.info("voucher issued", { id, number, by: gate.email });
      }
      res.json({ ok: true, number,
        url: `/voucher-pdf/${encodeURIComponent(id)}` +
          `?k=${encodeURIComponent(key)}` });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Booking CRM — issue a voucher for ONE COMPONENT of a confirmed
   * booking.
   *
   * An Umrah booking is a flight, two hotels and a visa: four documents,
   * and the Makkah hotel must not be handed the Madinah one. So the
   * number and the access key live on the component, and the projection
   * in `booking-voucher.js` hands the EXISTING voucher engine the shape
   * it already reads. No second document engine exists for bookings.
   *
   * Idempotent for the same reason the request voucher is: a voucher
   * whose reference changes between the email and the hotel desk is
   * worse than no voucher.
   */
  app.post("/admin/booking-voucher/:number/:componentId", async (req, res,
    next) => {
    try {
      const gate = await requireStaffAny(req,
        ["vouchers.issue", "bookings.update"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const number = String(req.params.number || "");
      const componentId = String(req.params.componentId || "");
      const ref = db.collection("confirmedBookings").doc(number);
      // eslint-disable-next-line global-require
      const bv = require("../functions/booking-voucher.js");
      // eslint-disable-next-line global-require
      const { voucherBlockers } = require("../functions/voucher-model.js");
      // eslint-disable-next-line global-require
      const { nextVoucherNumber } = require("../functions/doc-number.js");
      // eslint-disable-next-line global-require
      const crypto = require("crypto");

      const snap = await ref.get();
      const data = snap.data();
      // Another department's booking is "not found", as in the rules.
      const scope = require("../functions/staff-scope.js");
      if (!data || !scope.canSeeBooking(
        await scope.loadViewerScope(db, gate.email), data)) {
        res.status(404).json({ error: "booking not found" });
        return;
      }
      const blockers = [
        ...bv.bookingVoucherBlockers(data, componentId),
        ...voucherBlockers(bv.bookingVoucherRequest(data, componentId)),
      ];
      if (blockers.length) {
        // 409, not 400: the request is fine, the BOOKING is not ready.
        res.status(409).json({ error: "voucher not ready", blockers });
        return;
      }
      const component = bv.componentOf(data, componentId) || {};
      const filed = bv.voucherOf(data, componentId);
      let voucherNumber = String(filed.number || "");
      let key = String(filed.key || "");
      if (!voucherNumber || !key) {
        voucherNumber = voucherNumber || await nextVoucherNumber(db);
        key = key || crypto.randomBytes(16).toString("hex");
        const issuedAt = new Date().toISOString();
        // In a transaction because two desks pressing the button at
        // once must not each allocate a number and have one of them
        // silently lose.
        await db.runTransaction(async (tx) => {
          const fresh = (await tx.get(ref)).data() || {};
          const already = bv.voucherOf(fresh, componentId);
          if (already.number && already.key) {
            voucherNumber = String(already.number);
            key = String(already.key);
            return;
          }
          tx.set(ref, {
            vouchers: {
              [componentId]: {
                number: voucherNumber,
                key,
                issuedAt,
                issuedBy: gate.email,
                kind: String(component.kind || ""),
              },
            },
            updatedAt: issuedAt,
          }, { merge: true });
          tx.set(ref.collection("timeline").doc(), {
            what: `Voucher ${voucherNumber} issued`,
            detail: String(component.kind || ""),
            by: gate.email,
            at: issuedAt,
          });
        });
        log.info("booking voucher issued",
          { number, componentId, voucher: voucherNumber, by: gate.email });
      }
      res.json({ ok: true, number: voucherNumber,
        url: `/booking-voucher-pdf/${encodeURIComponent(number)}/` +
          `${encodeURIComponent(componentId)}?k=${encodeURIComponent(key)}` });
    } catch (e) {
      next(e);
    }
  });

  /**
   * WAVE E (E.3) — quotation PDF for decision-4 staff, DEDICATED
   * ENDPOINT (owner decision 4, test-approved 2026-11-09).
   *
   * WHY A DEDICATED ENDPOINT, NOT A GATEWAY ACTION (researched):
   *  - The PDF is rendered server-side by `functions/quote-pdf.js`
   *    and served by the key-gated `GET /quote-pdf/:id` route. The
   *    Gateway is the Apps Script SHEET proxy — it cannot render a
   *    PDF, and every gateway action is an ASYNC job (202 +
   *    `gatewayJobs/{jobId}`), the wrong shape for a synchronous
   *    download.
   *  - The server already has this exact pattern: `POST
   *    /admin/voucher/:id` and `POST
   *    /admin/booking-voucher/:number/:componentId` verify the caller
   *    with `requireStaffAny` and return the key-gated URL. This
   *    route follows it: staff-checked, then the URL.
   *
   * WHO MAY CALL IT (owner decision 4): `procurement.view` holders
   * (who can already read the key off the doc) PLUS the four
   * departments sales / umrah / visas / accounts — checked here
   * server-side against `staff/{email}`. `procurement.view` is NOT
   * widened and `hotelRequests/{id}` is NOT re-ruled; a caller
   * without the grant gets 403 and never learns whether the request
   * exists (404 and 403 are kept apart deliberately: 403 = "you may
   * not", 404 = "no such request for someone who may").
   *
   * The key is minted once (`ensurePdfKey`, same helper the view
   * links use) and returned as the key-gated URL — the client fetches
   * it with NO auth header, exactly like the voucher flow.
   *
   * `requireStaff` cannot express this grant (it checks ONE named
   * permission, and the department half is not a permission), so the
   * gate below is `requireStaff` with the grant line widened to
   * "permission OR department" — every other check (verified email,
   * super admins, enabled === true, systemAdmin, the legacy clause)
   * is the same, word for word, so the three gates cannot drift.
   */
  async function requireQuotationPdf(req) {
    if (!auth) return { ok: false, status: 503, error: "auth unavailable" };
    const header = String((req.headers || {}).authorization || "");
    const idToken = header.startsWith("Bearer ") ? header.slice(7) : "";
    if (!idToken) {
      return { ok: false, status: 401, error: "sign in required" };
    }
    let email = "";
    let verified = false;
    try {
      const decoded = await auth.verifyIdToken(idToken);
      email = String(decoded.email || "").toLowerCase();
      verified = decoded.email_verified === true;
    } catch {
      return { ok: false, status: 401, error: "invalid token" };
    }
    // Same reasoning as requireStaff: an unproven address is not an
    // identity, whatever staff/{email} says.
    if (!verified) {
      return { ok: false, status: 403,
        error: "email not verified — sign in with Google" };
    }
    if (SUPER_ADMINS.includes(email)) return { ok: true, email };
    const staff = email
      ? (await db.collection("staff").doc(email).get()).data()
      : null;
    const deptOk = worksAccounts(staff) || ["sales", "umrah", "visas"]
      .includes(String((staff || {}).department || ""));
    const ok = !!staff && staff.enabled === true &&
      (staff.role === "systemAdmin" || legacyStaff(staff) ||
        ((staff.perms || {})["procurement.view"] === true) ||
        deptDefaultHolds(staff, "procurement.view") || deptOk);
    if (!ok) {
      log.warn("quotation-pdf denied", { email });
      return { ok: false, status: 403, error: "not authorised" };
    }
    return { ok: true, email };
  }

  app.post("/admin/quotation-pdf/:id", async (req, res, next) => {
    try {
      const gate = await requireQuotationPdf(req);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const id = String(req.params.id || "");
      const snap = await db.collection("hotelRequests").doc(id).get();
      const data = snap.data();
      if (!data) {
        res.status(404).json({ error: "request not found" });
        return;
      }
      // eslint-disable-next-line global-require
      const { ensurePdfKey } = require("../functions/quote-view.js");
      const key = await ensurePdfKey(db, id, data);
      if (!key) {
        res.status(404).json({ error: "no pdf yet" });
        return;
      }
      res.status(200).json({
        url: `/quote-pdf/${encodeURIComponent(id)}` +
          `?k=${encodeURIComponent(key)}`,
      });
    } catch (e) {
      next(e);
    }
  });

  /**
   * M6 (2026-12-07) — Copy link for NATIVE quotations.
   *
   * Native quotations have no server PDF (the Dart builder renders in
   * the browser; `/quote-pdf` above serves hotelRequests only), and
   * Drive storage was removed 2026-12-05 — so there was no URL to
   * copy. This pair of routes is the smallest safe replacement: a
   * staff press mints (once) a 128-bit `shareKey` on the quotation,
   * and the public route renders a read-only HTML summary from the
   * stored document. No Drive file, no PDF port, no guessable URL:
   * the number alone opens nothing, and wrong number / wrong key are
   * the same expired-link page. See functions/quotation-share.js.
   *
   * Gate: `quotations.view` OR `quotations.manage` — the link reveals
   * exactly what a viewer of the quotation already sees. `{rotate:
   * true}` mints a fresh key and kills every previously copied link.
   */
  app.post("/admin/quotation-share/:number", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req,
        ["quotations.view", "quotations.manage"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const number = String(req.params.number || "");
      const snap = await db.collection("quotations").doc(number).get();
      const data = snap.data();
      // Another desk's quotation is "not found", as in the rules.
      // eslint-disable-next-line global-require
      const qscope = require("../functions/staff-scope.js");
      if (!data || !qscope.canSeeQuotation(
        await qscope.loadViewerScope(db, gate.email), data.preparedBy)) {
        res.status(404).json({ error: "quotation not found" });
        return;
      }
      // eslint-disable-next-line global-require
      const { ensureShareKey } = require("../functions/quotation-share.js");
      const key = await ensureShareKey(db, number, data,
        { rotate: !!(req.body && req.body.rotate) });
      if (!key) {
        res.status(404).json({ error: "no share link yet" });
        return;
      }
      res.status(200).json({
        url: `/quotation-view/${encodeURIComponent(number)}` +
          `?k=${encodeURIComponent(key)}`,
      });
    } catch (e) {
      next(e);
    }
  });

  app.get("/quotation-view/:number", async (req, res, next) => {
    try {
      const snap = await db.collection("quotations")
        .doc(String(req.params.number || "")).get();
      const data = snap.data();
      // eslint-disable-next-line global-require
      const { shareKeyMatches, buildShareModel, renderShareHtml } =
        require("../functions/quotation-share.js");
      const key = String((req.query && req.query.k) || "");
      if (!data || !shareKeyMatches(data.shareKey, key)) {
        // Same page for wrong number and wrong key — no oracle, and
        // a person holding an old link gets a way back to us.
        res.status(404).type("html").send(
          "<!doctype html><meta charset=utf-8><meta name=viewport " +
          "content='width=device-width,initial-scale=1'><title>MavensFly" +
          "</title><body style=\"font-family:system-ui,sans-serif;max-width:" +
          "34rem;margin:12vh auto;padding:0 1.5rem;color:#0B1B33\">" +
          "<h1 style=\"font-size:1.25rem\">This quotation link has expired" +
          "</h1><p>Please reply to the message we sent you, or WhatsApp us on " +
          "<a href=\"https://wa.me/923257359610\">+92 325 7359610</a> and we " +
          "will resend it straight away.</p></body>");
        return;
      }
      res.set("Cache-Control", "no-store, private");
      res.set("Content-Security-Policy",
        "default-src 'none'; style-src 'unsafe-inline'");
      res.set("X-Content-Type-Options", "nosniff");
      res.status(200).type("html")
        .send(renderShareHtml(buildShareModel(data, req.params.number)));
    } catch (e) {
      next(e);
    }
  });

  /**
   * WAVE E (E.6) — sequential invoice number allocator.
   * `POST /admin/next-invoice-number` with a Bearer staff token; gate
   * is `invoices.create`. Allocates from `counters/invoices-YYYYMMDD`
   * inside a Firestore transaction — the same mechanism as vouchers
   * (`MF-VOU`) and quotations (`MF-QTN`) in `functions/doc-number.js`
   * — so two invoices minted in the same second can never collide.
   *
   * FORMAT CHANGE — READ BEFORE DEPLOYING: the allocator returns
   * `MF-INV-YYYYMMDD-0001` (daily sequential). Invoices today are
   * numbered CLIENT-side as `MF-INV-YYMMDD-SSSSSd` (seconds-of-day
   * + random digit, `lib/data/doc_numbers.dart`). The new shape is
   * collision-proof but DIFFERENT; the owner must confirm the shape
   * switch before this endpoint is used in production. Until then
   * the app client falls back to the legacy client mint and says so
   * (`InvoiceNumberService.serverAllocated == false`).
   *
   * ONE counter for retail, agent and bulk-posting invoices
   * (`nextInvoiceNumber`): they share the `MF-INV` format, and two
   * counters behind one format gave two invoices of a day the same
   * number. `b2b` in the body is accepted and ignored.
   *
   * A well-formed staff call never 500s: if the counter transaction
   * fails, the answer is a clean 503 and the client falls back to
   * the legacy mint, exactly as it does for a missing endpoint.
   */
  // An Umrah invoice's hotel, transport and flights become services of
  // its booking, so the voucher is ready the moment it is saved.
  app.post("/admin/invoice-travel", express.json(), async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "invoices.create");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const id = String((req.body || {}).id || "").trim();
      if (!id || id.includes("/")) {
        res.status(400).json({ error: "Which invoice?" });
        return;
      }
      // eslint-disable-next-line global-require
      const out = await require("../functions/invoice-booking.js")
        .syncInvoiceTravel(db, id, new Date(), gate.email);
      res.status(out.ok ? 200 : 400).json(out);
    } catch (e) {
      next(e);
    }
  });

  // Sales confirms an invoice: it enters the customer ledger at once.
  app.post("/admin/invoice-ledger", express.json(), async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "invoices.create");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const staff = ((await db.collection("staff").doc(gate.email).get())
        .data()) || {};
      const all = staff.department === "superAdmin" || worksAccounts(staff)
        || staff.role === "systemAdmin";
      // eslint-disable-next-line global-require
      const { postInvoiceSale } = require("../functions/invoice-ledger.js");
      const out = await postInvoiceSale(db, (req.body || {}).id,
        { email: gate.email, all });
      // The invoice is a confirmed booking: it goes on the Booking CRM.
      if (out.status === 200) {
        try {
          // eslint-disable-next-line global-require
          const made = await require("../functions/invoice-booking.js")
            .ensureInvoiceBooking(db, (req.body || {}).id, new Date(), gate.email);
          out.body = { ...out.body, booking: made.number || "" };
        } catch (e) {
          console.error("invoice booking failed", String(e).slice(0, 300));
        }
      }
      res.status(out.status).json(out.body);
    } catch (e) {
      next(e);
    }
  });

  // Invoices that share a number, with their ledger entries, for
  // Accounts to correct by hand. Reads only.
  app.get("/admin/invoice-number-duplicates", async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "accounts.view");
      const staff = gate.ok ? ((await db.collection("staff").doc(gate.email)
        .get()).data() || {}) : {};
      if (!gate.ok || !(SUPER_ADMINS.includes(gate.email)
          || worksAccounts(staff))) {
        res.status(gate.ok ? 403 : gate.status).json({
          error: gate.ok ? "Only Accounts can read this list." : gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const { invoiceNumberDuplicates } =
        require("../functions/invoice-duplicates.js");
      res.status(200).json({ ok: true, ...(await invoiceNumberDuplicates(db)) });
    } catch (e) {
      next(e);
    }
  });

  app.post("/admin/next-invoice-number", async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "invoices.create");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const { nextInvoiceNumber } = require("../functions/doc-number.js");
      let number;
      try {
        // One series for retail and agent invoices: `b2b` no longer
        // chooses a counter.
        number = await nextInvoiceNumber(db);
      } catch (e) {
        log.warn("invoice number allocation failed",
          { by: gate.email, error: String((e && e.message) || e) });
        res.status(503).json({ error: "number allocator unavailable" });
        return;
      }
      res.status(200).json({ number });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Which mailboxes can send right now, for the Send email dialog:
   * {company, gmail}, booleans only. Any login that may send one kind
   * of document may ask.
   */
  const DOC_EMAIL_PERMISSIONS = () => {
    // eslint-disable-next-line global-require
    const { DOC_KINDS } = require("../functions/document-email.js");
    return [...new Set(Object.values(DOC_KINDS)
      .flatMap((k) => k.permissions))];
  };
  app.get("/admin/mailboxes", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req, DOC_EMAIL_PERMISSIONS());
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const { mailboxStatus } = require("../functions/email-channel");
      const status = await mailboxStatus(db);
      res.status(200).json({ ok: true,
        company: status.company || !!mailTransport,
        gmail: status.gmail || !!mailTransport });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Send one document (invoice, receipt, statement, quotation, booking
   * voucher) to a customer or an agent, with its PDF attached.
   *
   * The gate is the permission of the document's own kind. The PDF is
   * the one the staff member's browser renders for Print, so what is
   * emailed is what they saw. SMTP only: the Gateway fallbacks carry
   * text and would drop the attachment. One send is one `emailLog`
   * entry (masked recipient, kind, number, sender, mailbox). At most
   * 40 sends an hour per login, so a stolen session is not a relay.
   */
  const docEmailSends = new Map();
  app.post("/admin/send-document-email", async (req, res, next) => {
    try {
      // eslint-disable-next-line global-require
      const de = require("../functions/document-email.js");
      const kind = String((req.body || {}).kind || "");
      const known = Object.prototype.hasOwnProperty.call(de.DOC_KINDS, kind);
      const gate = await requireStaffAny(req,
        known ? de.DOC_KINDS[kind].permissions : DOC_EMAIL_PERMISSIONS());
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const checked = de.validateSendRequest(req.body);
      if (!checked.ok) {
        res.status(400).json({ error: checked.error });
        return;
      }
      const v = checked.value;
      const hourAgo = Date.now() - 60 * 60 * 1000;
      const recent = (docEmailSends.get(gate.email) || [])
        .filter((t) => t > hourAgo);
      if (recent.length >= 40) {
        res.status(429).json({ error:
          "Too many emails in one hour. Try again later." });
        return;
      }
      let staffName = "";
      let staffDept = "";
      try {
        const sender = (await db.collection("staff").doc(gate.email)
          .get()).data() || {};
        staffName = String(sender.name || "");
        staffDept = String(sender.department || "");
      } catch { /* the signature falls back to the company name */ }
      const mail = de.composeDocumentEmail(v, { name: staffName });
      // eslint-disable-next-line global-require
      const { sendEmail } = require("../functions/email-channel");
      const er = await sendEmail(db, null, {
        to: v.to, cc: v.cc, replyTo: gate.email,
        subject: mail.subject, text: mail.text, html: mail.html,
        attachments: [v.attachment],
      }, {
        mailbox: v.mailbox, smtpOnly: true,
        ...(mailTransport ? { transport: mailTransport } : {}),
        meta: { kind: v.kind, number: v.number, by: gate.email,
          mailbox: v.mailbox },
      });
      if (!er.ok) {
        log.warn("document email failed", { by: gate.email, kind: v.kind,
          number: v.number, mailbox: v.mailbox, via: er.via });
        res.status(502).json({ error: er.via === "none"
          ? (v.mailbox === "gmail"
            ? "The Gmail mailbox is not set up yet. Ask the CEO office " +
              "to add it in Email & AI Setup."
            : "The company mailbox is not set up yet. Ask the CEO office " +
              "to add it in Email & AI Setup.")
          : "The mailbox refused the email. Nothing was sent." });
        return;
      }
      recent.push(Date.now());
      docEmailSends.set(gate.email, recent);
      // The history staff read before sending again. Its own
      // collection, readable only through the route below: `emailLog`
      // is open to every staff login, so it keeps the masked address.
      try {
        await db.collection("documentEmails").add({
          kind: v.kind, number: v.number, to: v.to, cc: v.cc,
          by: gate.email, byName: staffName, dept: staffDept,
          mailbox: v.mailbox,
          subject: mail.subject, at: new Date().toISOString(),
        });
      } catch (e) {
        log.warn("document email history not written", {
          kind: v.kind, number: v.number, error: e && e.message });
      }
      log.info("document email sent", { by: gate.email, kind: v.kind,
        number: v.number, mailbox: v.mailbox });
      res.status(200).json({ ok: true, mailbox: v.mailbox });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Who emailed one document, to whom and when: the newest 20 sends.
   * Same gate as sending that kind of document.
   */
  // Department wall: the owner, a System Admin and Accounts read every
  // send; anyone else reads the sends of their own department and
  // their own. A send from before the department was kept is its
  // sender's only.
  const docEmailSeen = async (email) => {
    // eslint-disable-next-line global-require
    const scope = await require("../functions/staff-scope.js")
      .loadViewerScope(db, email);
    return (d) => scope.isLeadOverseer ||
      String(d.by || "").toLowerCase() === scope.email ||
      (scope.department !== "" && String(d.dept || "") === scope.department);
  };
  app.get("/admin/document-emails", async (req, res, next) => {
    try {
      // eslint-disable-next-line global-require
      const de = require("../functions/document-email.js");
      const kind = String(req.query.kind || "");
      const number = String(req.query.number || "").trim().slice(0, 80);
      const known = Object.prototype.hasOwnProperty.call(de.DOC_KINDS, kind);
      const gate = await requireStaffAny(req,
        known ? de.DOC_KINDS[kind].permissions : DOC_EMAIL_PERMISSIONS());
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      if (!known || !number) {
        res.status(400).json({ error: "Unknown document." });
        return;
      }
      const snap = await db.collection("documentEmails")
        .where("number", "==", number).get();
      const seen = await docEmailSeen(gate.email);
      const sends = snap.docs.map((d) => d.data())
        .filter((d) => d.kind === kind && seen(d))
        .sort((a, b) => String(b.at).localeCompare(String(a.at)))
        .slice(0, 20)
        .map((d) => ({ to: d.to || "", cc: d.cc || [], by: d.by || "",
          byName: d.byName || "", mailbox: d.mailbox || "company",
          at: d.at || "" }));
      res.status(200).json({ ok: true, sends });
    } catch (e) {
      next(e);
    }
  });

  /**
   * The numbers of every document of one kind that has been emailed at
   * least once, for the "Never emailed" filter of a list. Numbers only:
   * no addresses leave here. Same gate as sending that kind.
   */
  app.get("/admin/document-emails/sent", async (req, res, next) => {
    try {
      // eslint-disable-next-line global-require
      const de = require("../functions/document-email.js");
      const kind = String(req.query.kind || "");
      const known = Object.prototype.hasOwnProperty.call(de.DOC_KINDS, kind);
      const gate = await requireStaffAny(req,
        known ? de.DOC_KINDS[kind].permissions : DOC_EMAIL_PERMISSIONS());
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      if (!known) {
        res.status(400).json({ error: "Unknown document." });
        return;
      }
      const snap = await db.collection("documentEmails")
        .where("kind", "==", kind).get();
      const seen = await docEmailSeen(gate.email);
      const numbers = [...new Set(snap.docs
        .filter((d) => seen(d.data() || {}))
        .map((d) => String((d.data() || {}).number || ""))
        .filter(Boolean))].sort();
      res.status(200).json({ ok: true, numbers });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Agent and customer statements for a selling desk
   * (functions/agent-statement.js). The ledger stays closed to them in
   * the rules; these two routes hand out agent-facing figures only.
   * Gate: invoices.view. Scope: Accounts, the CEO and system admins see
   * every account; anyone else only those their department invoiced or
   * they invoiced themselves.
   */
  const statementScope = async (req, res) => {
    const gate = await requireStaff(req, "invoices.view");
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    return statementScopeOf(gate.email);
  };
  const statementScopeOf = async (email) => {
    const gate = { email };
    // eslint-disable-next-line global-require
    const st = require("../functions/agent-statement.js");
    const staff = SUPER_ADMINS.includes(gate.email) ? null
      : (await db.collection("staff").doc(gate.email).get()).data() || {};
    const all = !staff || staff.role === "systemAdmin" ||
      worksAccounts(staff) ||
      ["super", "superAdmin"].includes(staff.department);
    if (all) return { st, allowed: null };
    const department = String(staff.department || "");
    const [ofDept, own] = await Promise.all([
      department
        ? db.collection("finTxns").where("dept", "==", department).get()
        : Promise.resolve({ docs: [] }),
      db.collection("invoices").where("createdBy", "==", gate.email).get(),
    ]);
    const numbers = own.docs.map((d) => String((d.data() || {}).number || ""))
      .filter(Boolean);
    const byRef = new Map();
    // Batches in parallel (owner, 20 Dec: statement page waiting).
    // Sequential 30-at-a-time queries made a big account wait one
    // Firestore round trip per batch, end to end.
    const refBatches = [];
    for (let i = 0; i < numbers.length; i += 30) {
      refBatches.push(db.collection("finTxns")
        .where("refNo", "in", numbers.slice(i, i + 30)).get());
    }
    for (const snap of await Promise.all(refBatches)) {
      for (const d of snap.docs) {
        const t = d.data() || {};
        if (t.voucher === "sale") byRef.set(t.refNo, t);
      }
    }
    return { st, allowed: st.allowedPartyIds({ all: false, department,
      saleTxnsOfDept: ofDept.docs.map((d) => d.data() || {}),
      ownInvoiceNumbers: numbers, saleTxnsByRef: byRef }) };
  };

  /** The customers and agents this login may open: id, name, type. */
  app.get("/admin/statement-accounts", async (req, res, next) => {
    try {
      const scope = await statementScope(req, res);
      if (!scope) return;
      const snap = await db.collection("parties").get();
      const accounts = snap.docs
        .map((d) => ({ id: d.id, ...(d.data() || {}) }))
        .filter((p) => ["customer", "agent"].includes(p.type || "customer") &&
          String(p.name || "").trim() &&
          (!scope.allowed || scope.allowed.has(p.id)))
        .map((p) => ({ id: p.id, name: String(p.name).trim(),
          code: String(p.code || ""), type: p.type || "customer" }))
        .sort((a, b) => a.name.localeCompare(b.name));
      res.status(200).json({ ok: true, accounts });
    } catch (e) {
      next(e);
    }
  });

  /** One account's statement: invoices, receipts, refunds and balance. */
  app.get("/admin/agent-statement", async (req, res, next) => {
    try {
      const scope = await statementScope(req, res);
      if (!scope) return;
      const id = String(req.query.party || "").trim().slice(0, 80);
      const snap = id ? await db.collection("parties").doc(id).get() : null;
      const p = snap && snap.exists ? snap.data() || {} : null;
      // One answer for "not there" and "not yours": no probing by id.
      if (!p || !["customer", "agent"].includes(p.type || "customer") ||
          (scope.allowed && !scope.allowed.has(id))) {
        res.status(404).json({ error: "This account is not available to " +
          "you." });
        return;
      }
      const txns = await db.collection("finTxns")
        .where("partyId", "==", id).get();
      const pk = new Date(Date.now() + 5 * 36e5).toISOString().slice(0, 10);
      // The invoices and receipts the entries name, for their details.
      const refs = [...new Set(txns.docs
        .map((d) => String((d.data() || {}).refNo || "")).filter(Boolean))];
      const docs = new Map();
      const docBatches = [];
      for (let i = 0; i < refs.length; i += 30) {
        docBatches.push(db.collection("invoices")
          .where("number", "in", refs.slice(i, i + 30)).get());
      }
      for (const found of await Promise.all(docBatches)) {
        for (const d of found.docs) {
          const inv = d.data() || {};
          docs.set(String(inv.number), inv);
        }
      }
      const statement = scope.st.buildStatement(p,
        txns.docs.map((d) => d.data() || {}),
        { from: scope.st.isoDay(req.query.from),
          to: scope.st.isoDay(req.query.to), today: pk,
          service: String(req.query.service || "").trim().slice(0, 40),
          docs });
      // The sub-head of the chart this account is filed under: for the
      // logins that may read the chart (Accounts, the CEO, the manager).
      // A selling desk's statement carries no ledger account.
      let subHead = "";
      if (!scope.allowed) {
        // eslint-disable-next-line global-require
        const headId = require("../functions/party-accounts.js").subHeadOf(p);
        const head = await db.collection("finAccounts").doc(headId).get();
        subHead = head.exists ? String((head.data() || {}).name || "") : "";
      }
      res.status(200).json({ ok: true,
        account: { id, name: String(p.name || ""),
          type: p.type || "customer", phone: String(p.phone || ""),
          email: String(p.email || ""), address: String(p.address || ""),
          subHead },
        ...statement });
    } catch (e) {
      next(e);
    }
  });

  /**
   * What a booking cost us (functions/booking-costs.js). The figures
   * are in `bookingCosts`, which no Firestore rule opens; these routes
   * are the only door. Gate: the Accounts department, the CEO, a
   * system admin, or `accounts.costing`. Changing a cost also takes
   * `bookings.update`.
   */
  const costingGate = async (req) => {
    if (!auth) return { ok: false, status: 503, error: "auth unavailable" };
    const header = String((req.headers || {}).authorization || "");
    if (!header.startsWith("Bearer ") || header.length < 8) {
      return { ok: false, status: 401, error: "sign in required" };
    }
    let email = "";
    let verified = false;
    try {
      const idToken = header.slice(7);
      const decoded = await auth.verifyIdToken(idToken);
      email = String(decoded.email || "").toLowerCase();
      verified = decoded.email_verified === true;
    } catch {
      return { ok: false, status: 401, error: "invalid token" };
    }
    const denied = { ok: false, status: 403, error: "not authorised" };
    if (!verified) {
      return { ok: false, status: 403,
        error: "email not verified — sign in with Google" };
    }
    if (!email) return denied;
    if (SUPER_ADMINS.includes(email)) {
      return { ok: true, email, cost: costAccessOf(null, true) };
    }
    const staff = (await db.collection("staff").doc(email).get()).data();
    if (!staff || staff.enabled !== true) return denied;
    // No legacy blanket and no role: the CEO, Accounts, or what the
    // CEO granted this login (owner decision 2026-12-18).
    const cost = costAccessOf(staff, false);
    const ok = COST_ACTIONS.some((a) => cost[a]);
    if (!ok) log.warn("staff action denied", { email,
      permission: "costAccess" });
    return ok ? { ok: true, email, cost } : denied;
  };

  /**
   * The sale side of a vendor bill — the account it was sold to, the
   * selling figure, the invoice total — lined up with the cost is the
   * profit: the CEO sees it, and whoever the CEO ticked
   * `accounts.profit` by name; nobody else (owner decision 2026-12-17,
   * the same gate as payCaller.see.profit). Every other costing viewer
   * gets the bill without those three fields.
   */
  const SALE_FACTS = ["sellingPkr", "invoiceTotalPkr", "accountName"];
  const seesProfit = async (email) => SUPER_ADMINS.includes(email) ||
    (((await db.collection("staff").doc(email).get()).data() || {})
      .perms || {})["accounts.profit"] === true;
  const saleFactsFor = async (email, bills) => (await seesProfit(email))
    ? bills
    : bills.map((b) => Object.fromEntries(
      Object.entries(b).filter(([k]) => !SALE_FACTS.includes(k))));

  /**
   * Deletes bookings for good: the CEO and the Admin (Manager) only.
   * A booking whose invoice still stands is refused; cancel the invoice
   * first, so the ledger never points at a booking that is gone.
   */
  /** Passes required documents without a file, or takes the pass back. */
  app.post("/admin/bookings/doc-pass", async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "bookings.view");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const staff = SUPER_ADMINS.includes(gate.email) ? null
        : (await db.collection("staff").doc(gate.email).get()).data();
      if (staff && staff.role !== "systemAdmin" &&
        !["super", "superAdmin"].includes(staff.department)) {
        res.status(403).json({ error:
          "Only the CEO or the Admin (Manager) can pass a missing document." });
        return;
      }
      const b = req.body || {};
      const number = String(b.number || "").trim();
      const keys = [...new Set((Array.isArray(b.keys) ? b.keys : [])
        .map((k) => String(k || "").trim())
        .filter((k) => /^[A-Za-z0-9_-]{1,60}\|[A-Za-z0-9_-]{1,60}$/.test(k)))]
        .slice(0, 300);
      const reason = String(b.reason || "").trim().slice(0, 200);
      if (!number || number.includes("/") || !keys.length) {
        res.status(400).json({ error: "Choose the documents to pass." });
        return;
      }
      const ref = db.collection("confirmedBookings").doc(number);
      const snap = await ref.get();
      if (!snap.exists) {
        res.status(404).json({ error: "That booking no longer exists." });
        return;
      }
      const have = new Set(((snap.data() || {}).components || [])
        .map((c) => String((c || {}).id || "")));
      const at = new Date().toISOString();
      const byName = String((staff || {}).name || gate.email.split("@")[0]);
      const patch = {};
      for (const k of keys) {
        if (!have.has(k.split("|")[0])) continue;
        patch[`docPasses.${k}`] = b.pass === false ? FieldValue.delete()
          : { by: gate.email, byName, at, reason };
      }
      if (!Object.keys(patch).length) {
        res.status(400).json({ error: "Those documents are not on this booking." });
        return;
      }
      await ref.update({ ...patch, updatedAt: at });
      await db.collection("activity").add({ user: gate.email,
        action: b.pass === false ? "document pass removed" : "document passed",
        module: "bookings",
        detail: `${number} · ${Object.keys(patch).length} document(s)` +
          `${reason ? ` · ${reason}` : ""}`, at });
      res.status(200).json({ ok: true, changed: Object.keys(patch).length });
    } catch (e) {
      next(e);
    }
  });

  // A red service status (awaiting supplier, confirmed with no
  // reference) or an overdue task, passed by the CEO or Admin Manager.
  // The service's own status is left as it is; the pass is recorded
  // beside it with who, when and why, and can be taken back.
  app.post("/admin/bookings/status-pass", async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "bookings.view");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const staff = SUPER_ADMINS.includes(gate.email) ? null
        : (await db.collection("staff").doc(gate.email).get()).data();
      if (staff && staff.role !== "systemAdmin" &&
        !["super", "superAdmin"].includes(staff.department)) {
        res.status(403).json({ error:
          "Only the CEO or the Admin (Manager) can pass a status." });
        return;
      }
      const b = req.body || {};
      const number = String(b.number || "").trim();
      const clean = (list, rx) => [...new Set((Array.isArray(list) ? list : [])
        .map((k) => String(k || "").trim()).filter((k) => rx.test(k)))]
        .slice(0, 300);
      const comps = clean(b.components, /^[A-Za-z0-9_-]{1,60}$/);
      const tasks = clean(b.tasks, /^[A-Za-z0-9_.:-]{1,80}\|[A-Za-z0-9_-]{0,60}$/);
      const reason = String(b.reason || "").trim().slice(0, 200);
      const pass = b.pass !== false;
      if (!number || number.includes("/") || (!comps.length && !tasks.length)) {
        res.status(400).json({ error: "Choose what to pass." });
        return;
      }
      const ref = db.collection("confirmedBookings").doc(number);
      const at = new Date().toISOString();
      const byName = String((staff || {}).name || gate.email.split("@")[0]);
      let changed = 0;
      let missing = false;
      await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        if (!snap.exists) {
          missing = true;
          return;
        }
        const data = snap.data() || {};
        const have = new Set((data.components || [])
          .map((c) => String((c || {}).id || "")));
        const patch = {};
        changed = 0;
        for (const id of comps) {
          if (!have.has(id)) continue;
          patch[`statusPasses.${id}`] = pass
            ? { by: gate.email, byName, at, reason } : FieldValue.delete();
          changed += 1;
        }
        if (tasks.length) {
          const want = new Set(tasks);
          const tag = `Passed by ${byName}${reason ? `: ${reason}` : ""}`;
          let touched = false;
          const next = (data.tasks || []).map((t) => {
            const key = `${(t || {}).code || ""}|${(t || {}).componentId || ""}`;
            if (!want.has(key)) return t;
            const open = t.state === "pending" || t.state === "blocked";
            const passed = t.state === "waived" &&
              String(t.waivedReason || "").startsWith("Passed by ");
            if (pass && open) {
              touched = true;
              changed += 1;
              return { ...t, state: "waived", waivedReason: tag,
                doneAt: at, doneBy: gate.email };
            }
            if (!pass && passed) {
              touched = true;
              changed += 1;
              const back = { ...t, state: "pending", waivedReason: "",
                doneBy: "" };
              delete back.doneAt;
              return back;
            }
            return t;
          });
          if (touched) patch.tasks = next;
        }
        if (changed) tx.update(ref, { ...patch, updatedAt: at });
      });
      if (missing) {
        res.status(404).json({ error: "That booking no longer exists." });
        return;
      }
      if (!changed) {
        res.status(400).json({ error: "Nothing on this booking to pass." });
        return;
      }
      await db.collection("activity").add({ user: gate.email,
        action: pass ? "status passed" : "status pass removed",
        module: "bookings",
        detail: `${number} · ${changed} item(s)` +
          `${reason ? ` · ${reason}` : ""}`, at });
      res.status(200).json({ ok: true, changed });
    } catch (e) {
      next(e);
    }
  });

  app.post("/admin/bookings/delete", async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "bookings.view");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const staff = SUPER_ADMINS.includes(gate.email) ? null
        : (await db.collection("staff").doc(gate.email).get()).data();
      if (staff && staff.role !== "systemAdmin" &&
        !["super", "superAdmin"].includes(staff.department)) {
        res.status(403).json({ error:
          "Only the CEO or the Admin (Manager) can delete a booking." });
        return;
      }
      const numbers = [...new Set((Array.isArray((req.body || {}).numbers)
        ? req.body.numbers : []).map((n) => String(n || "").trim())
        .filter((n) => n && n.length <= 80 && !n.includes("/")))].slice(0, 100);
      if (!numbers.length) {
        res.status(400).json({ error: "Tick at least one booking." });
        return;
      }
      const dryRun = (req.body || {}).dryRun === true;
      const deleted = [];
      const refused = [];
      const eligible = [];
      for (const number of numbers) {
        const ref = db.collection("confirmedBookings").doc(number);
        // eslint-disable-next-line no-await-in-loop
        const snap = await ref.get();
        if (!snap.exists) continue;
        const b = snap.data() || {};
        const invNo = String(b.invoiceNumber || "");
        let inv = null;
        if (invNo) {
          // eslint-disable-next-line no-await-in-loop
          const byNo = await db.collection("invoices")
            .where("number", "==", invNo).limit(1).get();
          inv = byNo.empty
            // eslint-disable-next-line no-await-in-loop
            ? (await db.collection("invoices").doc(invNo).get()).data() || null
            : byNo.docs[0].data();
        }
        const reasons = [];
        if (inv && inv.status !== "cancelled") {
          reasons.push(`Invoice ${invNo} still stands` +
            (Number(inv.paidPkr || 0) > 0 ? " and has payments received" : ""));
        } else if (inv && Number(inv.paidPkr || 0) > 0) {
          reasons.push(`Cancelled invoice ${invNo} holds payment history`);
        }
        // eslint-disable-next-line no-await-in-loop
        const linked = await db.collection("invoices")
          .where("bookingNumber", "==", number).get();
        for (const d of linked.docs) {
          const x = d.data() || {};
          if (String(x.number || d.id) === invNo) continue;
          if (x.status !== "cancelled" || Number(x.paidPkr || 0) > 0) {
            reasons.push(`Invoice ${x.number || d.id} is raised on it`);
          }
        }
        const ops = b.ops && typeof b.ops === "object" ? b.ops : {};
        if (Object.values(ops).some((o) => o && o.status)) {
          reasons.push("A check-in or transport trip has been marked on it");
        }
        if (reasons.length) {
          refused.push({ number, customer: String(b.customerName || ""),
            reason: `${reasons.join("; ")}. Cancel the booking instead: ` +
              "its history stays." });
          continue;
        }
        if (dryRun) {
          eligible.push(number);
          continue;
        }
        // eslint-disable-next-line no-await-in-loop
        const events = await ref.collection("timeline").get();
        for (const e of events.docs) {
          // eslint-disable-next-line no-await-in-loop
          await e.ref.delete();
        }
        // eslint-disable-next-line no-await-in-loop
        await db.collection("bookingCosts").doc(number).delete();
        // eslint-disable-next-line no-await-in-loop
        await ref.delete();
        // eslint-disable-next-line no-await-in-loop
        await db.collection("activity").add({ user: gate.email,
          action: "booking deleted", module: "bookings",
          detail: `${number} · ${String(b.customerName || "")}`,
          at: new Date().toISOString() });
        deleted.push(number);
        // Any Posting Center rows on its (cancelled) invoices come
        // back Unposted at once — automatically, no click (owner,
        // 21 Dec). Best effort: the delete above already stands.
        const syncNumbers = [...new Set([invNo,
          ...linked.docs.map((d) => String((d.data() || {}).number || d.id))]
          .filter(Boolean))];
        for (const n of syncNumbers) {
          try {
            // eslint-disable-next-line no-await-in-loop
            await postingSyncApply(n,
              { email: gate.email, name: gate.email }, null);
          } catch (_) { /* the stuck-rows alert will show it */ }
        }
      }
      if (dryRun) {
        res.status(200).json({ ok: true, eligible, refused });
        return;
      }
      res.status(200).json({ ok: true, deleted, refused });
    } catch (e) {
      next(e);
    }
  });

  app.get("/admin/booking-costs", async (req, res, next) => {
    try {
      const gate = await costingGate(req);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      // Entering a cost is not reading the costs already there.
      if (!gate.cost.view) {
        res.status(200).json({ ok: true, costs: {} });
        return;
      }
      // eslint-disable-next-line global-require
      const bc = require("../functions/booking-costs.js");
      res.status(200).json({ ok: true, costs: await bc.readAll(db) });
    } catch (e) {
      next(e);
    }
  });

  // One vendor's bills with what is allocated and what is left, for
  // the booking's costing: choose one instead of typing it again.
  app.get("/admin/booking-costs/vendor-bills", async (req, res, next) => {
    try {
      const gate = await costingGate(req);
      if (!gate.ok || !(gate.cost.add || gate.cost.view || gate.cost.edit)) {
        res.status(gate.ok ? 403 : gate.status)
          .json({ error: gate.error || "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const bc = require("../functions/booking-costs.js");
      res.status(200).json({ ok: true, bills: await saleFactsFor(gate.email,
        await bc.vendorBills(db, String(req.query.vendorId || ""))) });
    } catch (e) {
      next(e);
    }
  });

  // The CEO switches a login's purchase-cost actions here, on the
  // server, so it does not depend on the database rules in force.
  const ownerOnly = async (req, res) => {
    const gate = await costingGate(req);
    if (gate.ok && SUPER_ADMINS.includes(gate.email)) return gate;
    res.status(gate.ok ? 403 : gate.status)
      .json({ error: gate.ok ? "Only the CEO can change cost entry permissions."
        : gate.error });
    return null;
  };
  app.get("/admin/cost-access", async (req, res, next) => {
    try {
      if (!(await ownerOnly(req, res))) return;
      const snap = await db.collection("costAccessAudit")
        .orderBy("at", "desc").limit(200).get();
      res.status(200).json({ ok: true, log: snap.docs.map((d) => d.data()) });
    } catch (e) {
      next(e);
    }
  });
  app.post("/admin/cost-access", async (req, res, next) => {
    try {
      const gate = await ownerOnly(req, res);
      if (!gate) return;
      const b = req.body || {};
      const email = String(b.email || "").trim().toLowerCase().slice(0, 200);
      const ref = db.collection("staff").doc(email);
      const snap = email ? await ref.get() : null;
      if (!snap || !snap.exists) {
        res.status(404).json({ error: "This login was not found." });
        return;
      }
      const staff = snap.data() || {};
      const before = costAccessOf(staff, SUPER_ADMINS.includes(email));
      const granted = { custom: true };
      for (const a of COST_ACTIONS) {
        if ((b.access || {})[a] === true) granted[a] = true;
      }
      const changes = COST_ACTIONS
        .filter((a) => !!before[a] !== (granted[a] === true))
        .map((a) => ({ action: a, granted: granted[a] === true }));
      if (changes.length) {
        const batch = db.batch();
        batch.update(ref, { costAccess: granted });
        batch.set(db.collection("costAccessAudit").doc(), {
          user: email, userName: String(staff.name || ""), by: gate.email,
          byName: String(b.byName || "").slice(0, 120),
          at: new Date().toISOString(), changes,
          access: COST_ACTIONS.filter((a) => granted[a] === true) });
        await batch.commit();
      }
      res.status(200).json({ ok: true, access: granted, changes });
    } catch (e) {
      next(e);
    }
  });

  // Every vendor bill with the bookings it is allocated to: the trail
  // for the Costing report, the vendor statement and Posting Center.
  app.get("/admin/booking-costs/bills", async (req, res, next) => {
    try {
      const gate = await costingGate(req);
      if (!gate.ok || !gate.cost.view) {
        res.status(gate.ok ? 403 : gate.status)
          .json({ error: gate.error || "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const bc = require("../functions/booking-costs.js");
      res.status(200).json({ ok: true, bills: await saleFactsFor(gate.email,
        await bc.allBills(db, {
          vendorId: String(req.query.vendorId || ""),
          open: String(req.query.open || "") === "1" })) });
    } catch (e) {
      next(e);
    }
  });

  app.post("/admin/booking-costs", async (req, res, next) => {
    try {
      const gate = await costingGate(req);
      const edit = gate.ok ? await requireStaff(req, "bookings.update") : gate;
      if (!edit.ok) {
        res.status(edit.status).json({ error: edit.error });
        return;
      }
      const number = String((req.body || {}).number || "").trim();
      if (!number || number.length > 80 || number.includes("/")) {
        res.status(400).json({ error: "The booking has no number." });
        return;
      }
      // eslint-disable-next-line global-require
      const bc = require("../functions/booking-costs.js");
      const r = await bc.change(db, number, req.body,
        { FieldValue, by: gate.email, can: gate.cost });
      if (r.status !== 200) {
        res.status(r.status).json({ error: r.error });
        return;
      }
      // Entering a cost is not reading the others on the booking.
      res.status(200).json(gate.cost.view
        ? { ok: true, costs: r.costs } : { ok: true });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Traveller lists under an account (functions/traveller-lists.js).
   * `accountTravellers` is opened by no Firestore rule; these routes are
   * its only door. Reading takes bookings.view, changing bookings.update.
   */
  const travellerAccount = async (id) => {
    // eslint-disable-next-line global-require
    const tl = require("../functions/traveller-lists.js");
    if (id === tl.CASH.id) return tl.CASH;
    if (!id) return null;
    const snap = await db.collection("parties").doc(id).get();
    const p = snap.exists ? snap.data() || {} : null;
    if (!p || p.enabled === false) return null;
    const type = p.type === "agent" ? "agent"
      : (p.type || "customer") === "customer" ? "customer" : "";
    return type ? { id, name: String(p.name || ""), type } : null;
  };
  const travellerGate = async (req, res, permission) => {
    // Reading travellers is also for whoever raises invoices or posts:
    // a traveller is picked there, never typed a second time.
    const ways = permission === "bookings.view"
      ? ["bookings.view", "invoices.create", "accounts.post", "accounts.view"]
      : [permission];
    let gate = null;
    for (const p of ways) {
      // eslint-disable-next-line no-await-in-loop
      gate = await requireStaff(req, p);
      if (gate.ok || gate.status !== 403) break;
    }
    if (!gate.ok) res.status(gate.status).json({ error: gate.error });
    return gate;
  };
  /**
   * Department wall on traveller lists (names and passports). Accounts,
   * the CEO and a System Admin read every list, and the hotel and
   * transport desks serve every department's travellers, as with
   * bookings. Anyone else reads the travellers their own department
   * added (`depts`) and the ones they added. A traveller saved before
   * `depts` was kept belongs to the department of whoever added it.
   */
  const travellerWall = async (email) => {
    // eslint-disable-next-line global-require
    const scope = await require("../functions/staff-scope.js")
      .loadViewerScope(db, email);
    const all = scope.isLeadOverseer ||
      ["hotels", "transport"].includes(scope.department);
    let staffDept = null;
    const deptsOf = async (t) => {
      if (Array.isArray(t.depts) && t.depts.length) return t.depts;
      if (!staffDept) {
        staffDept = new Map((await db.collection("staff").get()).docs.map(
          (d) => [d.id.toLowerCase(), String((d.data() || {}).department || "")]));
      }
      const d = staffDept.get(String(t.addedBy || "").toLowerCase());
      return d ? [d] : [];
    };
    const sees = async (t) => all ||
      String(t.addedBy || "").toLowerCase() === scope.email ||
      (scope.department !== "" &&
        (await deptsOf(t)).includes(scope.department));
    return { all, department: scope.department, deptsOf, sees };
  };

  /**
   * The travel agents a quotation can be made out to: name, phone and
   * email. `parties` is closed to the selling desks in the rules, so the
   * New quotation form asks here. Gate: quotations.view or .manage.
   */
  // Files vouchers under each party's sub-head of the chart. With a
  // partyId: that party's vouchers follow its newly chosen sub-head.
  app.post("/admin/party-accounts/sync", express.json(), async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "accounts.view");
      const staff = gate.ok ? ((await db.collection("staff").doc(gate.email)
        .get()).data() || {}) : {};
      if (!gate.ok || !(SUPER_ADMINS.includes(gate.email)
          || worksAccounts(staff))) {
        res.status(gate.ok ? 403 : gate.status).json({
          error: gate.ok ? "Only Accounts can file entries." : gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const pa = require("../functions/party-accounts.js");
      const partyId = String((req.body || {}).partyId || "");
      const moved = partyId ? await pa.syncParty(db, partyId)
        : await pa.syncAll(db);
      if (moved) {
        await db.collection("activity").doc().set({ user: gate.email,
          action: "Ledger entries filed under sub-heads",
          detail: `${moved} entries`, at: new Date().toISOString(),
          module: "finance" });
      }
      res.status(200).json({ ok: true, moved });
    } catch (e) {
      next(e);
    }
  });

  // The selling desk opens a new travel agent account from the form.
  app.post("/admin/quotation-agents", express.json(), async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req,
        ["quotations.manage", "invoices.create"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const { createAgent } = require("../functions/agent-quick.js");
      const out = await createAgent(db, req.body || {}, gate.email);
      res.status(out.status).json(out.body);
    } catch (e) {
      next(e);
    }
  });

  // Customer accounts for the desk that is selling: name and contact
  // only, never a balance.
  app.post("/admin/quick-customers", express.json(), async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req,
        ["quotations.manage", "invoices.create"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const { createCustomer } = require("../functions/agent-quick.js");
      const out = await createCustomer(db, req.body || {}, gate.email);
      res.status(out.status).json(out.body);
    } catch (e) {
      next(e);
    }
  });

  app.get("/admin/quick-customers", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req,
        ["quotations.manage", "invoices.create", "invoices.edit"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const snap = await db.collection("parties")
        .where("type", "==", "customer").get();
      const agents = [];
      for (const d of snap.docs) {
        const p = d.data() || {};
        if (p.enabled === false) continue;
        agents.push({ id: d.id, name: String(p.name || ""),
          phone: String(p.phone || ""), email: String(p.email || ""),
          city: String(p.address || ""),
          salesAgent: String(p.salesAgent || "") });
      }
      agents.sort((a, b) => a.name.localeCompare(b.name));
      res.json({ ok: true, agents });
    } catch (e) {
      next(e);
    }
  });

  app.get("/admin/quotation-agents", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req,
        ["quotations.view", "quotations.manage", "invoices.create",
          "invoices.edit"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const snap = await db.collection("parties")
        .where("type", "==", "agent").get();
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      // eslint-disable-next-line global-require
      const st = require("../functions/agent-statement.js");
      const scope = (await requireStaff(req, "invoices.view")).ok
        ? await statementScopeOf(gate.email) : null;
      // Only the ledger rows of the agents whose balance will be shown.
      const shown = scope ? snap.docs.map((d) => d.id)
        .filter((id) => !scope.allowed || scope.allowed.has(id)) : [];
      const [portal, txRows] = await Promise.all([
        db.collection("agents").get(),
        (async () => {
          const batches = [];
          for (let i = 0; i < shown.length; i += 30) {
            batches.push(db.collection("finTxns")
              .where("partyId", "in", shown.slice(i, i + 30)).get());
          }
          const out = [];
          for (const part of await Promise.all(batches)) {
            for (const d of part.docs) out.push(d.data() || {});
          }
          return out;
        })()]);
      // The portal's agent register carries the agent code and agency.
      const register = portal.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }));
      const codeOf = (name) => {
        const n = name.toLowerCase();
        const hit = register.find((a) =>
          String(a.agencyName || "").trim().toLowerCase() === n ||
          (Array.isArray(a.registerRows) ? a.registerRows : []).some((r) =>
            String((r || {}).agentName || "").trim().toLowerCase() === n));
        return hit ? { code: String(hit.code || hit.id || ""),
          company: String(hit.agencyName || "") } : { code: "", company: "" };
      };
      const byParty = {};
      for (const t of txRows) {
        if (t.partyId) (byParty[t.partyId] || (byParty[t.partyId] = [])).push(t);
      }
      const agents = snap.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }))
        .filter((p) => p.enabled !== false && String(p.name || "").trim())
        .map((p) => {
          const name = String(p.name).trim();
          const reg = codeOf(name);
          return { id: p.id, name, phone: String(p.phone || ""),
            email: String(p.email || ""),
            code: String(p.code || reg.code || ""),
            company: String(p.company || p.agencyName || reg.company || ""),
            city: String(p.address || ""),
            salesAgent: String(p.salesAgent || ""),
            // The balance only of an account this login may open.
            ...(scope && (!scope.allowed || scope.allowed.has(p.id))
              ? ql.agentBalance(p, byParty[p.id] || [], st.signed, st.live)
              : {}) };
        })
        .sort((a, b) => a.name.localeCompare(b.name));
      res.status(200).json({ ok: true, agents });
    } catch (e) {
      next(e);
    }
  });

  /** Cash sale, then every customer and agent account: id, name, type. */
  app.get("/admin/traveller-accounts", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.view");
      if (!gate.ok) return;
      // eslint-disable-next-line global-require
      const tl = require("../functions/traveller-lists.js");
      const snap = await db.collection("parties").get();
      const accounts = snap.docs
        .map((d) => ({ id: d.id, ...(d.data() || {}) }))
        .filter((p) => p.enabled !== false &&
          ["customer", "agent"].includes(p.type || "customer") &&
          String(p.name || "").trim())
        .map((p) => ({ id: p.id, name: String(p.name).trim(),
          code: String(p.code || ""), type: p.type || "customer" }))
        .sort((a, b) => a.name.localeCompare(b.name));
      res.status(200).json({ ok: true, accounts: [tl.CASH, ...accounts] });
    } catch (e) {
      next(e);
    }
  });

  /** The Traveller Register: every traveller held, one line a person. */
  app.get("/admin/traveller-register", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.view");
      if (!gate.ok) return;
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const wall = await travellerWall(gate.email);
      const desk = { visas: "visa", ticketing: "ticket", hotels: "hotel",
        transport: "transport", umrah: "umrah", tours: "tour" }[wall.department];
      const [listSnap, partySnap, rowSnap] = await Promise.all([
        sharedScan("accountTravellers"),
        sharedScan("parties"),
        sharedScan("postingRows")]);
      const listed = [];
      for (const d of listSnap.docs) {
        // eslint-disable-next-line no-await-in-loop
        if (await wall.sees(d.data() || {})) listed.push(d.data() || {});
      }
      const accounts = {};
      for (const d of partySnap.docs) accounts[d.id] = d.data() || {};
      accounts.cash = accounts.cash || { name: "Walk-in / cash customer",
        type: "customer" };
      const labels = {};
      for (const k of ["visa", "ticket", "hotel", "transport", "umrah", "tour"]) {
        try { labels[k] = sp.serviceOf(k).label; } catch (_) { labels[k] = k; }
      }
      const rows = rowSnap.docs.map((d) => d.data() || {})
        .filter((r) => wall.all || !desk || r.service === desk);
      // "Same name" is told only while the invoice it names still bills him.
      // eslint-disable-next-line global-require
      const invoices = await require("../functions/traveller-allocation.js")
        .invoicesByNumber(db, rows.map((r) =>
          (sp.sameNameMark(r) || {}).invoice));
      // eslint-disable-next-line global-require
      const travellers = require("../functions/traveller-register.js")
        .buildRegister({ listed, accounts, rows, labels, invoices });
      res.status(200).json({ ok: true, travellers });
    } catch (e) {
      next(e);
    }
  });

  /** One traveller's history: import, invoice, payment, visa. */
  app.get("/admin/traveller-timeline", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.view");
      if (!gate.ok) return;
      const key = String(req.query.key || "").trim().slice(0, 200);
      if (!key) {
        res.status(400).json({ error: "No traveller was named." });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      // eslint-disable-next-line global-require
      const tt = require("../functions/traveller-timeline.js");
      // eslint-disable-next-line global-require
      const vt = require("../functions/visa-travel.js");
      const wall = await travellerWall(gate.email);
      const desk = { visas: "visa", ticketing: "ticket", hotels: "hotel",
        transport: "transport", umrah: "umrah", tours: "tour" }[wall.department];
      const [listSnap, partySnap, rowSnap] = await Promise.all([
        sharedScan("accountTravellers"), sharedScan("parties"),
        sharedScan("postingRows")]);
      const listed = [];
      for (const d of listSnap.docs) {
        // eslint-disable-next-line no-await-in-loop
        if (await wall.sees(d.data() || {})) listed.push(d.data() || {});
      }
      const accounts = {};
      for (const d of partySnap.docs) accounts[d.id] = d.data() || {};
      accounts.cash = accounts.cash || { name: "Walk-in / cash customer",
        type: "customer" };
      const labels = Object.fromEntries(Object.entries(sp.SERVICES)
        .map(([k, v]) => [k, v.label]));
      const rows = rowSnap.docs.map((d) => d.data() || {})
        .filter((r) => wall.all || !desk || r.service === desk);
      const args = { key, rows, listed, accounts, labels,
        today: vt.companyToday() };
      // First pass names the invoices; then their documents and receipts.
      const numbers = tt.buildTimeline(args).invoices.slice(0, 30);
      const invoices = new Map();
      const receipts = new Map();
      if (numbers.length) {
        const [inv, rcp] = await Promise.all([
          db.collection("invoices").where("number", "in", numbers).get(),
          db.collection("invoices").where("relatedNumber", "in", numbers).get()]);
        for (const d of inv.docs) {
          invoices.set(String((d.data() || {}).number), d.data() || {});
        }
        for (const d of rcp.docs) {
          const x = d.data() || {};
          if ((x.kind || "") !== "receipt") continue;
          const n = String(x.relatedNumber);
          receipts.set(n, [...(receipts.get(n) || []), x]);
        }
      }
      const t = tt.buildTimeline({ ...args, invoices, receipts });
      delete t.invoices;
      res.status(200).json({ ok: true, ...t });
    } catch (e) {
      next(e);
    }
  });

  /** The travellers kept under one account, by name. */
  app.get("/admin/travellers", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.view");
      if (!gate.ok) return;
      // eslint-disable-next-line global-require
      const tl = require("../functions/traveller-lists.js");
      const account = await travellerAccount(
        String(req.query.account || "").trim().slice(0, 80));
      if (!account) {
        res.status(400).json({ error: "Unknown account." });
        return;
      }
      const snap = await db.collection("accountTravellers")
        .where("accountId", "==", account.id).get();
      const wall = await travellerWall(gate.email);
      const travellers = [];
      for (const d of snap.docs) {
        // eslint-disable-next-line no-await-in-loop
        if (await wall.sees(d.data() || {})) {
          travellers.push(tl.publicTraveller(d.id, d.data()));
        }
      }
      travellers.sort((a, b) => a.name.localeCompare(b.name));
      res.status(200).json({ ok: true, account, travellers });
    } catch (e) {
      next(e);
    }
  });

  /** Adds an uploaded list; a traveller already there is not added twice. */
  app.post("/admin/travellers/import", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.update");
      if (!gate.ok) return;
      // eslint-disable-next-line global-require
      const tl = require("../functions/traveller-lists.js");
      const checked = tl.validateImport(req.body);
      if (!checked.ok) {
        res.status(400).json({ error: checked.error });
        return;
      }
      const v = checked.value;
      const account = await travellerAccount(v.accountId);
      if (!account) {
        res.status(400).json({ error: "Unknown account." });
        return;
      }
      const existing = await db.collection("accountTravellers")
        .where("accountId", "==", account.id).get();
      const have = new Map(existing.docs.map((d) => [d.id, d.data() || {}]));
      const wall = await travellerWall(gate.email);
      const at = new Date().toISOString();
      let added = 0;
      let skipped = 0;
      const writes = [];
      for (const row of v.rows) {
        const id = tl.travellerId(account.id, tl.travellerKey(row));
        if (have.has(id)) {
          const old = have.get(id);
          // eslint-disable-next-line no-await-in-loop
          if (old === true || await wall.sees(old) || !wall.department) {
            skipped++;
            continue;
          }
          // Another department's traveller, uploaded here too: shared
          // with this department, and nothing on it is changed.
          // eslint-disable-next-line no-await-in-loop
          const depts = [...new Set([...(await wall.deptsOf(old)),
            wall.department])];
          have.set(id, true);
          writes.push([db.collection("accountTravellers").doc(id),
            { ...old, depts }]);
          added++;
          continue;
        }
        have.set(id, true);
        writes.push([db.collection("accountTravellers").doc(id), {
          ...row, accountId: account.id, accountName: account.name,
          accountType: account.type, source: v.source,
          depts: wall.department ? [wall.department] : [],
          addedBy: gate.email, addedAt: at, posted: [],
        }]);
        added++;
      }
      // A Firestore batch holds 500 writes at most.
      for (let i = 0; i < writes.length; i += 400) {
        const batch = db.batch();
        for (const [ref, data] of writes.slice(i, i + 400)) {
          batch.set(ref, data);
        }
        // eslint-disable-next-line no-await-in-loop
        await batch.commit();
      }
      res.status(200).json({ ok: true, added, skipped });
    } catch (e) {
      next(e);
    }
  });

  /** Tags the ticked travellers as posted to a booking and its invoice. */
  app.post("/admin/travellers/post", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.update");
      if (!gate.ok) return;
      // eslint-disable-next-line global-require
      const tl = require("../functions/traveller-lists.js");
      const checked = tl.validatePost(req.body);
      if (!checked.ok) {
        res.status(400).json({ error: checked.error });
        return;
      }
      const v = checked.value;
      const bSnap = await db.collection("confirmedBookings")
        .doc(v.booking).get();
      // Another department's booking is "not there", as in the rules.
      const sscope = require("../functions/staff-scope.js");
      if (!bSnap.exists || !sscope.canSeeBooking(
        await sscope.loadViewerScope(db, gate.email), bSnap.data())) {
        res.status(400).json({ error: "That booking no longer exists." });
        return;
      }
      const invoice = String((bSnap.data() || {}).invoiceNumber || "");
      const at = new Date().toISOString();
      const wall = await travellerWall(gate.email);
      let posted = 0;
      for (const id of v.ids) {
        const ref = db.collection("accountTravellers").doc(id);
        // eslint-disable-next-line no-await-in-loop
        const snap = await ref.get();
        // eslint-disable-next-line no-await-in-loop
        if (!snap.exists || !(await wall.sees(snap.data() || {}))) continue;
        const list = Array.isArray((snap.data() || {}).posted)
          ? snap.data().posted : [];
        if (!list.some((p) => p.booking === v.booking &&
            (p.componentId || "") === v.componentId)) {
          // eslint-disable-next-line no-await-in-loop
          await ref.update({ posted: [...list, { booking: v.booking,
            componentId: v.componentId, service: v.service, invoice,
            by: gate.email, at }] });
        }
        posted++;
      }
      res.status(200).json({ ok: true, posted, invoice });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Travellers chosen from the register and used on a document (an
   * invoice, its vendor bill, a booking, a voucher) post to the
   * agent/customer account: the register then says Posted with the
   * document named, never "Not posted" for a traveller already
   * used. Status and link only — no money moves, and the same
   * document never posts a traveller twice.
   */
  app.post("/admin/travellers/post-use", async (req, res, next) => {
    try {
      // Whoever used the traveller on a document may post them:
      // bookings, invoices or Accounts.
      const gate = await requireStaffAny(req,
        ["bookings.update", "invoices.create", "invoices.edit",
          "accounts.post"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const tl = require("../functions/traveller-lists.js");
      const checked = tl.validatePostUse(req.body);
      if (!checked.ok) {
        res.status(400).json({ error: checked.error });
        return;
      }
      const v = checked.value;
      const wall = await travellerWall(gate.email);
      const parties = (await db.collection("parties").get()).docs
        .map((d) => ({ id: d.id, ...(d.data() || {}) }))
        .filter((x) => x.enabled !== false && String(x.name || "").trim());
      const accountOf = (name, type) => {
        const want = String(name || "").trim().toLowerCase();
        if (!want) return null;
        const hit = parties.find((x) =>
          String(x.name).trim().toLowerCase() === want &&
          (!type || (x.type === "agent" ? "agent" : "customer") === type));
        return hit ? { id: hit.id, name: String(hit.name).trim(),
          type: hit.type === "agent" ? "agent" : "customer" } : null;
      };
      const at = new Date().toISOString();
      const use = { booking: v.booking, componentId: "",
        service: v.service, invoice: v.invoice, by: gate.email, at };
      let posted = 0;
      for (const t of v.travellers) {
        const account = accountOf(v.accountName, v.accountType) ||
          accountOf(t.account, "") || tl.CASH;
        const id = tl.travellerId(account.id, tl.travellerKey(t));
        const ref = db.collection("accountTravellers").doc(id);
        // eslint-disable-next-line no-await-in-loop
        const snap = await ref.get();
        const old = snap.exists ? snap.data() || {} : null;
        if (old && !(await wall.sees(old))) continue;
        const merged = tl.mergePostedUse(old ? old.posted : [], use);
        const fill = (k) => (old && old[k]) || t[k] || "";
        // eslint-disable-next-line no-await-in-loop
        await ref.set({
          name: fill("name"), passportNumber: fill("passportNumber"),
          passportExpiry: fill("passportExpiry"),
          dateOfBirth: fill("dateOfBirth"),
          nationality: fill("nationality"), gender: fill("gender"),
          accountId: account.id, accountName: account.name,
          accountType: account.type,
          source: (old && old.source) || "Traveller Register",
          depts: old && Array.isArray(old.depts) && old.depts.length
            ? old.depts : wall.department ? [wall.department] : [],
          addedBy: (old && old.addedBy) || gate.email,
          addedAt: (old && old.addedAt) || at,
          posted: merged,
          ...(v.invoice ? { invoiceLinked: true,
            invoiceNumbers: [...new Set([
              ...((old && old.invoiceNumbers) || []), v.invoice])] } : {}),
        }, { merge: true });
        posted++;
      }
      // An imported sheet row that is the same person links to the
      // invoice too, so it cannot be billed again and the register
      // reads Posted from either source. One that only has the name is
      // marked for a person to look at (tl.postUseDecisions). Read are
      // the rows of the invoice's account and those with none.
      if (v.invoice) {
        const acct = accountOf(v.accountName, v.accountType);
        const found = await db.collection("postingRows")
          .where("agentId", "in", acct ? [acct.id, ""] : [""]).get();
        const decided = tl.postUseDecisions(found.docs.map((d) =>
          ({ id: d.id, row: d.data() || {} })), v.travellers,
        acct ? acct.id : "");
        // eslint-disable-next-line global-require
        const sp = require("../functions/service-posting.js");
        // eslint-disable-next-line global-require
        const ta = require("../functions/traveller-allocation.js");
        const inv = decided.some((d) => d.action === "check")
          ? await ta.invoiceByNumber(db, v.invoice) : null;
        for (const { id, action, why, traveller: t } of decided) {
          const ref = db.collection("postingRows").doc(id);
          // eslint-disable-next-line no-await-in-loop
          await db.runTransaction(async (tx) => {
            const snap = await tx.get(ref);
            const r = snap.exists ? snap.data() || {} : null;
            // Posted or set aside at this very moment: left as it is.
            if (!r || (r.posting || {}).invoice || r.state === "rejected") {
              return;
            }
            const f = r.fields || {};
            const was = r.linkCheck || {};
            if (action === "check") {
              const mark = { invoice: v.invoice,
                account: acct ? acct.name : v.accountName,
                name: t.name, why,
                // Off that line again, nobody is told it bills him.
                onLine: sp.billsName(inv, t.name) };
              if (Object.keys(mark).some((k) => mark[k] !== was[k])) {
                tx.update(ref, { linkCheck: { ...mark, by: gate.email, at } });
              }
              return;
            }
            tx.update(ref, {
              ...(t.travelDate || t.returnDate
                ? { fields: { ...f,
                  travelDate: f.travelDate || t.travelDate || "",
                  returnDate: f.returnDate || t.returnDate || "" },
                travel: { ...(r.travel || {}),
                  departure: (r.travel || {}).departure || t.travelDate || "",
                  return: (r.travel || {}).return || t.returnDate || "" } }
                : {}),
              ...(r.linkCheck ? { linkCheck: null } : {}),
              posting: { invoice: v.invoice, via: "invoice", reserved: false,
                account: v.accountType === "agent" ? "agent" : "customer",
                by: gate.email, at, prevAgentId: r.agentId || "",
                prevAgentName: r.agentName || "" } });
          });
        }
      }
      res.status(200).json({ ok: true, posted });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Service imports and bulk posting to an agent's account
   * (functions/service-posting.js). `postingRows` is opened by no
   * Firestore rule; these routes are its only door.
   *
   * Who: Accounts, the owner and a manager see every service. The four
   * service desks see their own service. Any other desk that may update
   * bookings sees all four. Importing and allocating take accounts.post
   * or bookings.update; POSTING takes accounts.post AND the Accounts
   * department (or the owner or a manager), like the ledger rules.
   */
  const postingCaller = async (req, res) => {
    const gate = await requireStaffAny(req,
      ["accounts.post", "bookings.update", "bookings.view"]);
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    const owner = SUPER_ADMINS.includes(gate.email);
    const staff = owner ? { name: "CEO", department: "super" }
      : ((await db.collection("staff").doc(gate.email).get()).data() || {});
    const department = String(staff.department || "");
    const finance = owner || worksAccounts(staff) ||
      staff.role === "systemAdmin";
    const [post, update] = await Promise.all([
      requireStaff(req, "accounts.post"), requireStaff(req, "bookings.update")]);
    const desk = { visas: "visa", ticketing: "ticket", hotels: "hotel",
      transport: "transport", umrah: "umrah", tours: "tour" }[department];
    return { email: gate.email, name: String(staff.name || gate.email),
      department, finance, owner,
      services: finance || !desk
        ? ["visa", "ticket", "hotel", "transport", "umrah", "tour"]
        : [desk],
      canImport: post.ok || update.ok,
      canPost: finance && post.ok,
      // Travelling dates of a visa: the desks that may update bookings,
      // and whoever may post (they set them when they post it).
      canSetDates: update.ok || (finance && post.ok),
      // Delete (owner, 22 Dec): only the CEO removes traveller rows.
      canDelete: owner };
  };
  const postingService = (who, res, id) => {
    // eslint-disable-next-line global-require
    const sp = require("../functions/service-posting.js");
    const service = sp.clip(id, 20);
    if (!sp.serviceOf(service) || !who.services.includes(service)) {
      // With those that are open, in the order of their buttons.
      res.status(403).json({ error: "This service is not open to your login.",
        services: who.services });
      return null;
    }
    return service;
  };
  // `salesAgent`: whom the CEO linked to the agent. An invoice for that agent
  // counts for him. Only for the postings; no list tells it.
  const postingAgents = async () =>
    (await db.collection("parties").where("type", "==", "agent").get()).docs
      .map((d) => ({ id: d.id, ...(d.data() || {}) }))
      .filter((p) => p.enabled !== false && String(p.name || "").trim())
      .map((p) => ({ id: p.id, name: String(p.name).trim(),
        phone: String(p.phone || ""), email: String(p.email || ""),
        code: String(p.code || ""),
        company: String(p.company || p.agencyName || ""),
        salesAgent: String(p.salesAgent || "") }))
      .sort((a, b) => a.name.localeCompare(b.name));

  // B2C / cash sale: the direct customers a posting may be raised for.
  const postingCustomers = async () =>
    (await db.collection("parties").where("type", "==", "customer").get()).docs
      .map((d) => ({ id: d.id, ...(d.data() || {}) }))
      .filter((p) => p.enabled !== false && String(p.name || "").trim())
      .map((p) => ({ id: p.id, name: String(p.name).trim(),
        phone: String(p.phone || ""), email: String(p.email || ""),
        code: String(p.code || ""), company: "", b2c: true }))
      .sort((a, b) => a.name.localeCompare(b.name));

  const postingVendors = async () =>
    (await db.collection("parties").where("type", "==", "vendor").get()).docs
      .map((d) => ({ id: d.id, ...(d.data() || {}) }))
      .filter((p) => p.enabled !== false && String(p.name || "").trim())
      .map((p) => ({ id: p.id, name: String(p.name).trim(),
        code: String(p.code || ""), city: String(p.address || "") }))
      .sort((a, b) => a.name.localeCompare(b.name));

  /**
   * The Unposted Entries Center's counters, per service this login may
   * open, counted from the stored rows.
   */
  app.get("/admin/posting/summary", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const rows = (await db.collection("postingRows").get()).docs
        .map((d) => d.data() || {})
        .filter((r) => who.services.includes(r.service));
      const sum = sp.summarise(rows);
      res.status(200).json({ ok: true, ...sum,
        labels: Object.fromEntries(who.services.map(
          (k) => [k, sp.serviceOf(k).label])),
        canPost: who.canPost });
    } catch (e) {
      next(e);
    }
  });

  /** Every row of one service with its four statuses, and what to pick from. */
  app.get("/admin/posting/rows", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      const service = postingService(who, res, req.query.service);
      if (!service) return;
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      // eslint-disable-next-line global-require
      const pi = require("../functions/posting-import.js");
      const [rowSnap, agents, customers, vendors, batchSnap, subSnap, revSnap] = await Promise.all([
        db.collection("postingRows").where("service", "==", service).get(),
        postingAgents(),
        who.canPost ? postingCustomers() : Promise.resolve([]),
        // Vendor and cost are Accounts' to see and enter.
        who.canPost ? postingVendors() : Promise.resolve([]),
        db.collection("postingBatches").where("service", "==", service).get(),
        db.collection("paymentSubmissions").get(),
        db.collection("postingReversals").where("service", "==", service).get()]);
      const reversals = revSnap.docs.map((d) => d.data() || {})
        .sort((a, b) => String(b.at || "").localeCompare(String(a.at || "")))
        .slice(0, 100);
      // The invoice a row is on, and the one its mark names.
      const numbers = [...new Set(rowSnap.docs.flatMap((d) => {
        const r = d.data() || {};
        return [(r.posting || {}).invoice, (r.linkCheck || {}).invoice];
      }).filter(Boolean))];
      const invoices = {};
      // eslint-disable-next-line global-require
      const ta = require("../functions/traveller-allocation.js");
      await Promise.all(numbers.map(async (n) => {
        const found = await ta.invoiceByNumber(db, n);
        if (found) invoices[n] = found;
      }));
      const waiting = {};
      for (const d of subSnap.docs) {
        const s = d.data() || {};
        if (s.status === "pending" || s.status === "evidence") {
          waiting[s.invoice] = (waiting[s.invoice] || 0) +
            (Number(s.amountPkr) || 0);
        }
      }
      const rows = rowSnap.docs.map((d) => {
        const r = d.data() || {};
        const inv = (r.posting || {}).invoice || "";
        const pub = sp.publicRow(d.id, r, invoices[inv] || null,
          waiting[inv] || 0, invoices[(r.linkCheck || {}).invoice]);
        if (!who.canPost) pub.cost = null;
        pub.notes = pi.notesNow(pub);
        return pub;
      }).sort((a, b) => (b.importedAt || "").localeCompare(a.importedAt || "") ||
        a.line - b.line);
      const batches = batchSnap.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }))
        .sort((a, b) => String(b.at || "").localeCompare(String(a.at || "")))
        .slice(0, 50);
      const s = sp.serviceOf(service);
      res.status(200).json({ ok: true, service, label: s.label,
        fields: s.fields.map((f) => ({ key: f.key, label: f.label,
          type: f.type, required: f.required,
          need: s.need.flat().includes(f.key) })),
        // What the lists show, whatever the template carries.
        columns: sp.columnsOf(service),
        template: sp.template(service), rows,
        agents: agents.map(({ salesAgent, ...a }) => a),
        customers, vendors, batches, reversals,
        summary: sp.summarise(rowSnap.docs.map((d) => d.data() || {})).all,
        services: who.services, canImport: who.canImport,
        canPost: who.canPost, canSetDates: who.canSetDates,
        canDelete: who.canDelete === true,
        // The door of the Full detail import: the CEO's alone.
        canFullImport: who.owner === true });
    } catch (e) {
      next(e);
    }
  });

  // Document Management: files in the company Google Drive, their
  // records and the audit trail (server/documents.js).
  // eslint-disable-next-line global-require
  const documents = require("./documents.js").mountDocuments(app, {
    express, db, log, requireStaffAny, SUPER_ADMINS, driveFetch,
    env: docEnv });
  app.locals.flushDocumentSpool = documents.flushSpool;
  app.locals.documentDriveState = documents.driveState;
  // Service Rate Management: Admin's rate catalogue, the only source
  // of quotation rates (server/service-rates.js).
  // eslint-disable-next-line global-require
  require("./service-rates.js").mountServiceRates(app, {
    express, db, log, requireStaffAny, SUPER_ADMINS });
  // Service Costing clean-up, the CEO's only (server/costing-cleanup.js).
  // eslint-disable-next-line global-require
  require("./costing-cleanup.js").mountCostingCleanup(app, {
    express, db, log, requireStaffAny, SUPER_ADMINS });
  // Hotel check-ins: an invoice's hotel stays on its booking, and the
  // CEO's one-time repair of older ones (server/hotel-checkins.js). They
  // hear only the routes that are registered after this line.
  // eslint-disable-next-line global-require
  require("./hotel-checkins.js").mountHotelCheckins(app, {
    express, db, log, requireStaffAny, SUPER_ADMINS });
  // The CEO's Full detail import: one workbook with a tab for each service,
  // checked, kept and posted (server/posting-full-import.js).
  // eslint-disable-next-line global-require
  require("./posting-full-import.js").mountPostingFullImport(app, {
    db, log, caller: postingCaller, isOwner: (e) => SUPER_ADMINS.includes(e),
    lists: { agents: postingAgents, customers: postingCustomers,
      vendors: postingVendors } });
  // Management reports: filtered on the server, saved views, and the
  // scheduled email of a view (server/reports.js).
  // eslint-disable-next-line global-require
  const reports = require("./reports.js").mountReports(app, {
    express, db, log, requireStaffAny, SUPER_ADMINS,
    // The company mailbox, as invoices are sent from.
    sendEmail: (d, settings, message) =>
      // eslint-disable-next-line global-require
      require("../functions/email-channel").sendEmail(d, settings, message, {
        mailbox: "company", smtpOnly: true,
        ...(mailTransport ? { transport: mailTransport } : {}),
        meta: { kind: "scheduledReport" } }) });
  app.locals.runScheduledReports = reports.runScheduled;

  /**
   * Visa Travel & Return Tracking: every visa that was posted to an
   * agent's account, with its travel dates and where the traveller
   * stands today. Read by whoever may open the visa service. The dates
   * are changed by the desks and managers that may update bookings and
   * by whoever may post (owner, 22 Dec); a return is confirmed, and
   * taken back, by those desks and managers alone.
   */
  const visaTravelCaller = async (req, res) => {
    const who = await postingCaller(req, res);
    if (!who) return null;
    if (!who.services.includes("visa")) {
      res.status(403).json({ error: "Visa records are not open to your login." });
      return null;
    }
    const update = await requireStaff(req, "bookings.update");
    const owner = SUPER_ADMINS.includes(who.email);
    return { ...who, canEdit: owner || update.ok };
  };
  app.use("/admin/visa-travel", express.json({ limit: "100kb" }));
  app.get("/admin/visa-travel", async (req, res, next) => {
    try {
      const who = await visaTravelCaller(req, res);
      if (!who) return;
      // eslint-disable-next-line global-require
      const vt = require("../functions/visa-travel.js");
      const today = vt.companyToday();
      const snap = await db.collection("postingRows")
        .where("service", "==", "visa").get();
      const rows = snap.docs.map((d) => vt.reportRow(d.id, d.data(), today))
        .filter(Boolean)
        .sort((a, b) => String(b.postedAt).localeCompare(String(a.postedAt)));
      res.status(200).json({ ok: true, today, timezone: vt.COMPANY_TZ,
        generatedAt: new Date().toISOString(), rows,
        summary: vt.summarise(rows), canEdit: who.canEdit,
        canSetDates: who.canSetDates, canSeePosting: who.finance });
    } catch (e) {
      next(e);
    }
  });
  app.post("/admin/visa-travel", async (req, res, next) => {
    try {
      const who = await visaTravelCaller(req, res);
      if (!who) return;
      const body = req.body || {};
      const datesOnly = body.op === "dates";
      if (!who.canEdit && !(datesOnly && who.canSetDates)) {
        res.status(403).json({ error: who.canSetDates
          ? "Your login can change the travel dates but not confirm or " +
            "correct a return."
          : "Your login can read travel tracking but not change it." });
        return;
      }
      // eslint-disable-next-line global-require
      const vt = require("../functions/visa-travel.js");
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const at = new Date().toISOString();
      const today = vt.companyToday();
      const typed = (v) => vt.cleanDate(v) || sp.clip(v, 200);
      if (datesOnly && Array.isArray(body.ids)) {
        // Apply to all: the same two dates for the travellers of an
        // invoice in one go. Only what is empty is filled, as each visa is
        // found at this moment; what is there stays (`kept`).
        const ids = [...new Set(body.ids.map((i) => sp.clip(i, 40))
          .filter(Boolean))];
        const sent = { departure: typed(body.departure),
          return: typed(body.return) };
        const checked = vt.checkDates(sent);
        if (!ids.length || ids.length > sp.MAX_POST || !checked.ok ||
            !sent.departure || !sent.return) {
          res.status(400).json({ error: !checked.ok ? checked.error
            : !ids.length ? "Which visas?"
              : ids.length > sp.MAX_POST
                ? `Not more than ${sp.MAX_POST} visas at a time.`
                : "Select both the departure and return dates." });
          return;
        }
        const out = { saved: [], kept: [], failed: [] };
        for (let i = 0; i < ids.length; i += 100) {
          // eslint-disable-next-line no-await-in-loop
          const part = await db.runTransaction(async (tx) => {
            const done = { saved: [], kept: [], failed: [] };
            const refs = ids.slice(i, i + 100)
              .map((id) => db.collection("postingRows").doc(id));
            const snaps = await Promise.all(refs.map((r) => tx.get(r)));
            snaps.forEach((snap, n) => {
              const row = snap.exists ? snap.data() || {} : null;
              const { id } = refs[n];
              const name = String(((row || {}).fields || {}).name || "");
              if (!row || row.service !== "visa" ||
                  !(row.posting && row.posting.invoice)) {
                done.failed.push({ id, name, reason:
                  "This visa is not posted any more." });
                return;
              }
              const s = vt.fillDates(row, sent, who, { at, today });
              if (s.error) {
                done.failed.push({ id, name, reason: s.error });
                return;
              }
              if (s.kept || !s.changed.length) {
                done.kept.push(vt.reportRow(id, row, today));
                return;
              }
              const next = { ...row, travel: s.travel || row.travel || null,
                fields: { ...(row.fields || {}), ...s.fields } };
              tx.update(refs[n], { ...(s.travel ? { travel: s.travel } : {}),
                "fields.travelDate": s.fields.travelDate,
                "fields.returnDate": s.fields.returnDate });
              const h = ((s.travel || {}).history || []).slice(-1)[0];
              tx.set(db.collection("activity").doc(), { user: who.email,
                action: "Visa travel tracking", module: "visaTravel", at,
                detail: `${name || id} ` +
                  `(${(row.fields || {}).passportNumber || ""}): ` +
                  `${h ? h.text : "Travel dates entered"}` });
              done.saved.push(vt.reportRow(id, next, today));
            });
            return done;
          });
          for (const k of Object.keys(out)) out[k].push(...part[k]);
        }
        res.status(200).json({ ok: true, ...out });
        return;
      }
      const ref = db.collection("postingRows").doc(sp.clip(body.id, 40) || "-");
      const out = await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        const row = snap.exists ? snap.data() || {} : null;
        if (!row || row.service !== "visa") {
          return { status: 404, error: "visa entry not found" };
        }
        if (!datesOnly && !(row.posting && row.posting.invoice)) {
          return { status: 400, error:
            "This visa's posting was reversed. Post it again first." };
        }
        let next;
        const patch = {};
        if (datesOnly) {
          // The dates alone, through the rule every date save uses. This
          // window sends both dates and an empty one is taken out, so an
          // older one is read as having shown what is stored now.
          const s = vt.saveDates(row,
            { departure: typed(body.departure), return: typed(body.return) },
            vt.seenOf(body, typed) || vt.datesOf(row),
            who, { at, today }, body.reason);
          if (s.error) return { status: 400, error: s.error };
          if (s.changed.length) {
            next = s.travel;
            if (next) patch.travel = next;
            patch["fields.travelDate"] = s.fields.travelDate;
            patch["fields.returnDate"] = s.fields.returnDate;
          }
        } else {
          const r = vt.applyTravelOp(row.travel, body, who, { at, today });
          if (!r.ok) return { status: 400, error: r.error };
          next = r.next;
          if (next) patch.travel = next;
        }
        // Only the dates and the return: the posting, the agent and the
        // amounts on the row are not written here.
        if (Object.keys(patch).length) tx.update(ref, patch);
        if (next) {
          const h = next.history[next.history.length - 1];
          tx.set(db.collection("activity").doc(), { user: who.email,
            action: "Visa travel tracking", module: "visaTravel", at,
            detail: `${(row.fields || {}).name || ref.id} ` +
              `(${(row.fields || {}).passportNumber || ""}): ${h.text}` });
        }
        return { status: 200, row: vt.reportRow(ref.id, { ...row,
          travel: next || row.travel,
          fields: { ...(row.fields || {}),
            ...("fields.travelDate" in patch
              ? { travelDate: patch["fields.travelDate"],
                returnDate: patch["fields.returnDate"] } : {}) } }, today) };
      });
      if (out.status !== 200) {
        res.status(out.status).json({ error: out.error });
        return;
      }
      res.status(200).json({ ok: true, row: out.row });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Checks a sheet and, unless `dryRun`, stores it. A row that fails
   * its checks is stored as Failed with its reasons; a row already
   * imported is not stored twice. `accounts` says which account an agent
   * name on the sheet means ("" for none yet); a real import remembers
   * it. A name nobody knows, a column nobody reads and whatever else looks
   * wrong is said in the answer and stops nothing
   * (functions/posting-import.js). A row that looks like a booking which is
   * there is asked about (`like`) and waits: `answers` say by its line that it
   * is that one, which then gets what it lacks, or a new one.
   */
  app.post("/admin/posting/import", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canImport) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      const body = req.body || {};
      const service = postingService(who, res, body.service);
      if (!service) return;
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      // eslint-disable-next-line global-require
      const pi = require("../functions/posting-import.js");
      // eslint-disable-next-line global-require
      const tw = require("../functions/posting-twins.js");
      const sheet = pi.readSheet(service, body.table);
      if (!sheet.ok) {
        res.status(400).json({ error: sheet.error });
        return;
      }
      const [existing, agents, memory] = await Promise.all([
        db.collection("postingRows").where("service", "==", service).get(),
        postingAgents(), pi.readMemory(db)]);
      // Whose account each name means. Chosen by hand it may be a direct
      // customer's too, as when rows are allocated; those are read only
      // when it is.
      const names = sheet.rows.map((r) => r.fields.agent);
      const choices = pi.choicesOf(body.accounts);
      const others = pi.namesOthers(names, { parties: agents,
        remembered: memory.agents, choices }) ? await postingCustomers() : [];
      const accounts = pi.accountsNamed(names, { choices,
        parties: [...agents, ...others],
        find: pi.accountFinder(agents, memory.agents, others) });
      const chosen = [...accounts.values()].filter((a) => a.how === "chosen");
      const gone = chosen.find((a) => !a.party);
      if (gone) {
        res.status(400).json({ error: `The account chosen for "${gone.sheet}" ` +
          "is not on the list any more. Choose it again." });
        return;
      }
      const at = new Date().toISOString();
      const batch = `B${at.replace(/\D/g, "").slice(0, 14)}${
        Math.random().toString(36).slice(2, 6).toUpperCase()}`;
      const source = sp.clip(body.source, 120);
      const { count, rows, writes, fills } = pi.importRows({ service, sheet,
        docs: existing.docs.map((d) => ({ id: d.id, row: d.data() || {} })),
        accounts, agencies: pi.agencyNames(agents, accounts, memory.agents),
        who, at, batch, source, answers: body.answers });
      const answer = { count,
        accounts: [...accounts.values()].map(pi.publicAccount),
        unread: sheet.unread,
        notes: [...pi.severalNotes(accounts), ...sheet.notes],
        columns: sp.columnsOf(service).table, rows };
      if (body.dryRun === true) {
        res.status(200).json({ ok: true, dryRun: true, ...answer });
        return;
      }
      for (let i = 0; i < writes.length; i += 400) {
        const b = db.batch();
        for (const [id, data] of writes.slice(i, i + 400)) {
          b.set(db.collection("postingRows").doc(id), data);
        }
        // eslint-disable-next-line no-await-in-loop
        await b.commit();
      }
      // The bookings that were there and get what they lacked, or only that
      // somebody said "the same one". Each is read again first: `left` are
      // the ones that were posted, corrected or deleted meanwhile, and why.
      const { left } = await tw.fillRows(db, fills, { who, at, source });
      const b = db.batch();
      b.set(db.collection("postingBatches").doc(batch), { service, source,
        by: who.email, byName: who.name, at, ...count });
      b.set(db.collection("activity").doc(), { user: who.email,
        action: `${sp.serviceOf(service).label} sheet imported`,
        detail: `${source || "file"}: ${count.valid} valid, ${count.invalid} failed, ${count.duplicates} already imported (${batch})${
          chosen.length ? `; chosen by hand: ${chosen.slice(0, 20).map((a) =>
            `"${a.sheet}" is ${a.party.name}`).join(", ")}` : ""}`,
        at, module: "posting" });
      await b.commit();
      // The rows are stored: a memory that cannot be written now is only
      // asked for again on the next sheet.
      await pi.remember(db, who, at, { agents: chosen }).catch((e) =>
        log.warn("posting import: the chosen accounts were not remembered",
          { batch, error: String((e && e.message) || e) }));
      res.status(200).json({ ok: true, batch, ...answer, left });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Corrects one row that is not posted yet; it is checked again. Read and
   * written in one transaction: posted, corrected or deleted by somebody
   * else in the same moment, it is judged as it stands then. A mistake in it
   * is refused, 400 with the `errors`, and nothing is stored, but for a row
   * that has failed already: that one keeps what is right by now. A row that
   * would become the same booking as another one is refused, 409 with the
   * others in `twins`, until somebody says that it is a different booking
   * (`different`: their ids; functions/posting-twins.js).
   */
  app.post("/admin/posting/update", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canImport) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      // eslint-disable-next-line global-require
      const vt = require("../functions/visa-travel.js");
      // eslint-disable-next-line global-require
      const pp = require("../functions/posting-price.js");
      // eslint-disable-next-line global-require
      const tw = require("../functions/posting-twins.js");
      const body = req.body || {};
      const ref = db.collection("postingRows").doc(sp.clip(body.id, 40) || "-");
      // Rupees sent beside the price of a stay are not read: the server
      // works them out.
      const typed = { ...(body.fields || {}),
        ...(body.pricing ? { salePkr: "" } : {}) };
      const at = new Date().toISOString();
      const prices = await pp.contextOf(db, body);
      const { status = 200, ...answer } = await db.runTransaction(async (tx) => {
        const no = (error, code = 400) => ({ status: code, error });
        const snap = await tx.get(ref);
        const row = snap.exists ? snap.data() || {} : null;
        if (!row || !who.services.includes(row.service)) {
          return no("That row no longer exists.", 404);
        }
        if (row.posting && row.posting.invoice) {
          return no(`This row is posted (${row.posting.invoice}). Open the ` +
            "row and press Edit, so that the invoice and the ledger move " +
            "with it.");
        }
        // A visa's dates change only when somebody changed them here, in
        // both places that keep them: one that came back Unposted still has
        // its tracking dates, which would hide a new one.
        const dates = row.service === "visa" ? vt.saveDates(row,
          { departure: sp.typedDate(typed.travelDate),
            return: sp.typedDate(typed.returnDate) },
          vt.seenOf(body, sp.typedDate), who,
          { at, today: vt.companyToday() }) : null;
        const cleaned = sp.cleanRow(row.service,
          sp.typedOver(row, typed, dates ? dates.fields : {}));
        const { errors } = cleaned;
        // Stored with its mistake a good row would be a failed one, without
        // its account. One that failed already is put right step by step.
        if (errors.length && row.state !== "failed") {
          return { ...no(`${errors.join(" ")} Nothing was saved.`), errors };
        }
        // The price: a stay's per room, night or person ([body.pricing]), or
        // rupees with their price in another currency. Basis, rate, currency
        // and rate of exchange stay together on the row; what is not said
        // here stays while it still comes to the rupees.
        const price = pp.savedPrice(row, cleaned.fields, body, prices);
        if (price.error) return no(price.error);
        const { fields } = price;
        const cost = pp.savedCost(row, fields);
        const notes = sp.notesLeft(row, fields, cleaned.notes);
        const key = errors.length ? "" : sp.serviceOf(row.service).key(fields);
        const next = { fields, errors, key: key || row.key || "",
          state: errors.length ? "failed" : "imported",
          ...(dates && dates.travel ? { travel: dates.travel } : {}),
          ...(price.pricedAt || body.pricedAt !== undefined || row.pricedAt
            ? { pricedAt: price.pricedAt } : {}),
          ...(price.pricing || row.pricing ? { pricing: price.pricing } : {}),
          ...(cost ? { cost } : {}),
          ...(notes.length || row.notes ? { notes } : {}),
          // The Description stays for the next posting when nothing is said
          // about it here.
          ...(body.description === undefined ? {}
            : { description: sp.clip(body.description, 500) }),
          editedBy: who.email, editedAt: at };
        // One booking, one row: charged from two of them, the agent would
        // owe it twice.
        const twin = errors.length ? {} : await tw.twinsAtSave(db, {
          id: ref.id, row: { ...row, ...next }, different: body.different,
          who, at, get: (q) => tx.get(q) });
        if (twin.refusal) return { status: 409, ...twin.refusal };
        tx.update(ref, { ...next, ...(twin.patch || {}) });
        return { ok: true, errors, notes };
      });
      res.status(status).json(answer);
    } catch (e) {
      next(e);
    }
  });

  /** Allocates the ticked rows to one agent ('' takes the agent off). */
  app.post("/admin/posting/allocate", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canImport) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const body = req.body || {};
      const ids = Array.isArray(body.ids)
        ? [...new Set(body.ids.map((i) => sp.clip(i, 40)).filter(Boolean))] : [];
      if (!ids.length || ids.length > sp.MAX_ROWS) {
        res.status(400).json({ error: "Tick at least one row." });
        return;
      }
      const agentId = sp.clip(body.agentId, 80);
      // B2B or B2C: a sheet is allocated to an agent or a direct customer.
      const agent = agentId
        ? [...await postingAgents(), ...await postingCustomers()]
          .find((a) => a.id === agentId) : null;
      if (agentId && !agent) {
        res.status(400).json({ error: "Choose an agent or customer from the list." });
        return;
      }
      const reject = body.reject === true;
      const at = new Date().toISOString();
      let done = 0;
      // As many as one transaction holds. A row that was posted, set aside
      // or deleted in the same moment is seen as it stands then, and
      // skipped; the others get their account.
      for (let i = 0; i < ids.length; i += 400) {
        const refs = ids.slice(i, i + 400)
          .map((id) => db.collection("postingRows").doc(id));
        // eslint-disable-next-line no-await-in-loop
        done += await db.runTransaction(async (tx) => {
          const snaps = typeof tx.getAll === "function"
            ? await tx.getAll(...refs)
            : await Promise.all(refs.map((r) => tx.get(r)));
          const goes = refs.filter((_, n) => {
            const row = snaps[n].exists ? snaps[n].data() || {} : null;
            return row && who.services.includes(row.service) &&
              !(row.posting && row.posting.invoice) &&
              (reject || row.state === "imported");
          });
          for (const ref of goes) {
            tx.update(ref, reject
              ? { state: "rejected", agentId: "", agentName: "",
                rejectedBy: who.email, rejectedAt: at }
              : { agentId: agent ? agent.id : "",
                agentName: agent ? agent.name : "",
                allocatedBy: agent ? who.email : "",
                allocatedAt: agent ? at : "" });
          }
          return goes.length;
        });
      }
      res.status(200).json({ ok: true, done, skipped: ids.length - done });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Delete (owner, 22 Dec): the CEO removes imported traveller rows in
   * bulk, ticked rows or one row. A row posted to an account never goes
   * (its invoice line points at it: reverse the posting first). A copy
   * of every removed row is kept in `postingRowsBin` with who removed
   * it and when, so nothing is lost for good. Opened by no Firestore
   * rule; this route is the only door.
   */
  app.post("/admin/posting/delete", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (who.canDelete !== true) {
        res.status(403).json({ error: "Only the CEO can delete traveller rows." });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const body = req.body || {};
      const ids = Array.isArray(body.ids)
        ? [...new Set(body.ids.map((i) => sp.clip(i, 40)).filter(Boolean))] : [];
      if (!ids.length) {
        res.status(400).json({ error: "Tick at least one row." });
        return;
      }
      if (ids.length > sp.MAX_ROWS) {
        res.status(400).json({ error: `At most ${sp.MAX_ROWS} rows in one `
          + "delete: tick fewer, or delete in parts." });
        return;
      }
      const at = new Date().toISOString();
      let done = 0;
      let skipped = 0;
      let posted = 0;
      // The activity line carries both vocabularies: the server's
      // (user, detail, module) and the console's (byEmail, summary,
      // dept, day), so the CEO's Recent activity tile shows it.
      const logDeleted = (tail) => {
        const detail = `${done} deleted from the Posting Center`
          + `${posted ? `, ${posted} posted kept` : ""}`
          + `${skipped - posted ? `, ${skipped - posted} not found` : ""}`
          + ` (copies in the bin; ids ${ids.slice(0, 20).join(", ")}`
          + `${ids.length > 20 ? ` and ${ids.length - 20} more` : ""})${tail}`;
        return db.collection("activity").doc().set({
          user: who.email, byEmail: who.email,
          dept: who.department || "super", day: at.slice(0, 10),
          action: "Traveller rows deleted", detail, summary: detail,
          at, module: "posting" });
      };
      // Read, decide and delete inside ONE transaction per slice, so a
      // row that Accounts posts in the same moment is seen posted and
      // stays (the transaction re-reads on contention). Two writes per
      // row (the copy and the delete): 200 rows a slice stays under
      // the 500-write limit. A slice is atomic; slices are not, so an
      // error after the first slice still logs what was removed.
      try {
        for (let i = 0; i < ids.length; i += 200) {
          const slice = ids.slice(i, i + 200);
          const refs = slice.map((id) => db.collection("postingRows").doc(id));
          // eslint-disable-next-line no-await-in-loop
          const decided = await db.runTransaction(async (tx) => {
            const snaps = typeof tx.getAll === "function"
              ? await tx.getAll(...refs)
              : await Promise.all(refs.map((r) => tx.get(r)));
            const d = sp.deleteDecisions(snaps.map((s, n) => ({
              id: slice[n], row: s.exists ? s.data() || {} : null })), who);
            for (const id of d.go) {
              const n = slice.indexOf(id);
              // Every deletion keeps its own copy: a traveller imported
              // again under the same row id and deleted again does not
              // overwrite the first copy.
              tx.set(db.collection("postingRowsBin").doc(), {
                ...(snaps[n].data() || {}), rowId: id,
                deletedBy: who.email, deletedAt: at, deletedFrom: "postingRows" });
              tx.delete(refs[n]);
            }
            return d;
          });
          done += decided.go.length;
          skipped += decided.stay.length;
          posted += decided.stay.filter((s) => s.why === "posted").length;
        }
      } catch (e) {
        if (done > 0) await logDeleted(`; stopped by an error after ${done}`);
        throw e;
      }
      if (done > 0) await logDeleted("");
      res.status(200).json({ ok: true, done, skipped, posted });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Posts the ticked rows to their agents' accounts: per agent, ONE
   * invoice with a line per row and its sale voucher (receivable up,
   * that service's sales up). Rows are read again inside the
   * transaction, so a row is never posted twice whoever presses what.
   */
  /**
   * A vendor or a direct customer added from inside the posting dialog,
   * so the posting need not be left. An account of the same name is
   * found again, never made twice.
   */
  app.post("/admin/posting/party", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canPost) {
        res.status(403).json({ error: "Only a login that may post can add an account here." });
        return;
      }
      const body = req.body || {};
      const type = ["vendor", "agent"].includes(body.type) ? body.type
        : "customer";
      const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
      const name = clip(body.name, 80);
      if (name.length < 2) {
        res.status(400).json({ error: "Write the name." });
        return;
      }
      const nameKey = name.toLowerCase().replace(/[^a-z0-9 ]/g, " ")
        .replace(/\s+/g, " ").trim();
      const same = (await db.collection("parties")
        .where("type", "==", type).get()).docs.find((d) => {
        const p = d.data() || {};
        return (p.nameKey || String(p.name || "").toLowerCase().trim()) === nameKey;
      });
      // eslint-disable-next-line global-require
      const pc = require("../functions/party-codes.js");
      let id = same ? same.id : "";
      if (!same) {
        const phone = clip(body.phone, 30);
        const digits = phone.replace(/[^0-9]/g, "");
        const at = new Date().toISOString();
        const ref = await db.collection("parties").add({ name, type, phone,
          email: "", address: clip(body.city, 60), cnic: "", note: "",
          phoneKey: digits.length > 10 ? digits.slice(-10) : digits, nameKey,
          openingPkr: 0, order: 0, enabled: true, services: [],
          createdBy: who.email, createdAt: at });
        id = ref.id;
        await db.collection("activity").add({ user: who.email,
          action: `${type} added from posting`, detail: name, at,
          module: "posting" });
      }
      const code = await pc.ensurePartyCode(db, id);
      res.status(200).json({ ok: true, id, name: same
        ? String((same.data() || {}).name || name) : name, code,
        existed: !!same });
    } catch (e) {
      next(e);
    }
  });

  app.post("/admin/posting/post", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canPost) {
        res.status(403).json({ error:
          "Only Accounts can post to an agent's account." });
        return;
      }
      // What posts, and what every row says when it cannot, is in
      // posting-post.js: the CEO's import raises its invoices with it too.
      // eslint-disable-next-line global-require
      const { status, ...out } = await require("./posting-post.js")
        .postFromWindow(db, who, req.body || {}, {
          accounts: async () => [...await postingAgents(),
            ...await postingCustomers()],
          vendors: postingVendors });
      if (out.error) {
        res.status(status).json(out);
        return;
      }
      res.status(200).json({ ok: true, ...out });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Staff-made service types and visa types for Posting Center › Add
   * entry, kept in settings/serviceEntryTypes (readable by staff; only
   * this route writes it). Anyone who may post entries may add one.
   */
  app.post("/admin/entry-types", async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "accounts.post");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
      const body = req.body || {};
      const ref = db.collection("settings").doc("serviceEntryTypes");
      const cur = (await ref.get()).data() || {};
      const types = Array.isArray(cur.types) ? cur.types : [];
      const visaTypes = Array.isArray(cur.visaTypes) ? cur.visaTypes : [];
      const same = (a, b) => a.toLowerCase() === b.toLowerCase();
      if (body.visaType !== undefined) {
        const v = clip(body.visaType, 60);
        if (v.length < 2) {
          res.status(400).json({ error: "Write the visa type." });
          return;
        }
        if (!visaTypes.some((x) => same(x, v))) visaTypes.push(v);
      }
      if (body.type !== undefined) {
        const t = body.type || {};
        const label = clip(t.label, 60);
        const dept = ["umrah", "tours", "visas", "ticketing", "hotels",
          "transport", ""].includes(t.dept) ? t.dept : "";
        const fields = (Array.isArray(t.fields) ? t.fields : [])
          .map((f) => ({ label: clip(f && f.label, 40),
            type: ["text", "date", "int", "airport"].includes(f && f.type)
              ? f.type : "text" }))
          .filter((f) => f.label).slice(0, 12)
          .map((f, i) => ({ key: `f${i + 1}`, ...f }));
        if (label.length < 2 || !fields.length) {
          res.status(400).json({ error:
            "A service type needs a name and at least one field." });
          return;
        }
        if (types.some((x) => same(String(x.label || ""), label))) {
          res.status(400).json({ error:
            "A service type with this name already exists." });
          return;
        }
        if (types.length >= 60) {
          res.status(400).json({ error: "There are already 60 service types." });
          return;
        }
        types.push({ id: `c${Date.now().toString(36)}`, label, dept, fields,
          by: gate.email, at: new Date().toISOString() });
      }
      await ref.set({ types, visaTypes }, { merge: true });
      res.status(200).json({ ok: true, types, visaTypes });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Reverses one posting: the invoice is cancelled, its sale voucher is
   * voided, and its rows go back to Allocated, each keeping the
   * reversal (who, when, why) in its history. Refused once money has
   * been received or is waiting to be verified on the invoice, and
   * while a vendor bill posted with it is paid or in a closed month.
   */
  /** Imported travellers no invoice holds yet, for the invoice editor. */
  app.get("/admin/posting/eligible", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.view");
      if (!gate.ok) return;
      // eslint-disable-next-line global-require
      const ta = require("../functions/traveller-allocation.js");
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const wall = await travellerWall(gate.email);
      const travellers = await ta.eligible(db, FieldValue, {
        services: Object.keys(sp.SERVICES), sees: wall.sees });
      res.status(200).json({ ok: true, travellers,
        labels: Object.fromEntries(Object.entries(sp.SERVICES)
          .map(([k, v]) => [k, v.label])) });
    } catch (e) {
      next(e);
    }
  });

  /** Links the travellers on an invoice to it, and frees the ones taken off. */
  app.post("/admin/posting/link-invoice", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.update");
      if (!gate.ok) return;
      // eslint-disable-next-line global-require
      const ta = require("../functions/traveller-allocation.js");
      const b = req.body || {};
      const staff = (await db.collection("staff").doc(gate.email).get())
        .data() || {};
      const r = await ta.link(db, FieldValue, {
        number: b.number, kind: b.kind === "invoice" ? "invoice" : "draft",
        partyType: b.partyType === "b2b" ? "b2b" : "b2c",
        agentId: b.agentId, agentName: b.agentName,
        customerName: b.customerName, service: b.service, ids: b.ids,
        // Of whom somebody said "a different person".
        different: b.different,
        amounts: b.amounts && typeof b.amounts === "object" ? b.amounts : {},
        by: gate.email, byName: String(staff.name || gate.email) });
      if (r.status === 409) {
        res.status(409).json({ taken: r.taken, error:
          r.taken.map((t) => `${t.name} ${t.invoice
            ? `is already on ${t.invoice}` : t.reason}`).join(". ") +
          ". Take them off this invoice; nothing was saved." });
        return;
      }
      if (r.status !== 200) {
        res.status(r.status).json({ error: r.error });
        return;
      }
      if (r.linked > 0) {
        await db.collection("activity").add({ user: gate.email,
          action: "travellers linked to invoice", module: "invoices",
          detail: `${r.linked} imported travellers on ${String(b.number)}`,
          at: new Date().toISOString() });
      }
      res.status(200).json({ ok: true, linked: r.linked });
    } catch (e) {
      next(e);
    }
  });

  /** The payments handed in for [invoice], and whether one still waits. */
  const paymentsOn = (invoice) => db.collection("paymentSubmissions")
    .where("invoice", "==", invoice);
  const paymentWaits = (snap) => snap.docs.some((d) =>
    ["pending", "evidence"].includes((d.data() || {}).status));
  /** What Reverse and Edit say then. */
  const PAYMENT_WAITS = "A payment on this invoice is waiting to be " +
    "verified. Verify or reject it first.";

  app.post("/admin/posting/reverse", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canPost) {
        res.status(403).json({ error:
          "Only Accounts can reverse a posting." });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const body = req.body || {};
      const number = sp.clip(body.invoice, 80);
      const reason = sp.clip(body.reason, 300);
      if (reason.length < 4) {
        res.status(400).json({ error: "Write the reason for the reversal." });
        return;
      }
      const invRef = db.collection("invoices").doc(number || "-");
      const [invSnap, rowSnap, subSnap] = await Promise.all([
        invRef.get(),
        db.collection("postingRows").where("posting.invoice", "==", number).get(),
        paymentsOn(number).get()]);
      if (rowSnap.docs.some((d) =>
        ((d.data() || {}).posting || {}).via === "invoice")) {
        res.status(400).json({ error: "These travellers were added on the " +
          "invoice itself. Cancel the invoice in Invoices & Receipts and " +
          "they are free again." });
        return;
      }
      if (!invSnap.exists || !rowSnap.docs.length) {
        res.status(404).json({ error: "No posting was found for that invoice." });
        return;
      }
      if (paymentWaits(subSnap)) {
        res.status(400).json({ error: PAYMENT_WAITS });
        return;
      }
      const at = new Date().toISOString();
      // eslint-disable-next-line global-require
      const books = await require("../functions/safeguards.js").readBooks(db);
      const result = await db.runTransaction(async (tx) => {
        const inv = (await tx.get(invRef)).data() || {};
        if ((Number(inv.paidPkr) || 0) > 0) return { paid: true };
        const fresh = [];
        for (const d of rowSnap.docs) {
          // eslint-disable-next-line no-await-in-loop
          const snap = await tx.get(db.collection("postingRows").doc(d.id));
          const row = snap.exists ? snap.data() || {} : null;
          if (row && row.posting && row.posting.invoice === number) {
            fresh.push({ id: d.id, row });
          }
        }
        if (!fresh.length) return { rows: 0 };
        const txnRef = db.collection("finTxns").doc(`sale_${number}`);
        // Only this posting's own sale entry is voided: under the old
        // numbering another invoice's sale could sit at this key.
        const txnSnap = await tx.get(txnRef);
        const hasTxn = txnSnap.exists
          && String((txnSnap.data() || {}).invoiceId || number) === number;
        // The vendor bill posted with each row. One that is paid, or
        // dated in a closed month, is Accounts' to decide about: then
        // nothing is reversed.
        const bills = [];
        for (const { row } of fresh) {
          // eslint-disable-next-line no-await-in-loop
          bills.push(await sp.vendorBillOf(db, (r) => tx.get(r),
            (row.cost || {}).bill, books));
        }
        const held = bills.filter((b) => b.hold);
        if (held.length) return { held };
        const taxes = await sp.taxEntriesOf(db, (r) => tx.get(r), number);
        const first = fresh[0].row;
        const total = fresh.reduce((a, f) =>
          a + (Number(f.row.posting.amountPkr) || 0), 0);
        tx.update(invRef, { status: "cancelled", cancelReason: reason,
          cancelledBy: who.email, cancelledAt: at });
        const voidReason = `Posting reversed: ${reason}`;
        if (hasTxn) {
          tx.update(txnRef, { voided: true, voidReason,
            voidedBy: who.email, voidedAt: at });
        }
        // A tax added in the invoice form has an entry of its own: left
        // behind, the account would owe it for a cancelled invoice.
        for (const t of taxes) {
          tx.update(db.collection("finTxns").doc(t.id), t.voided === true
            ? { voidReason } : { voided: true, voidReason,
              voidedBy: who.email, voidedAt: at });
        }
        // The vendor bill posted with a row goes with it, while it still
        // stands. One taken out in Costs and vendors is left alone; one
        // voided by hand gets the reason it was left without, so that it
        // is not un-voided for a posting that is gone.
        for (const b of bills) {
          if (b.standing) {
            tx.update(db.collection("finTxns").doc(b.id), { voided: true,
              voidReason, voidedBy: who.email, voidedAt: at });
          } else if (b.unsaid) {
            tx.update(db.collection("finTxns").doc(b.id), { voidReason });
          }
        }
        for (const { id, row } of fresh) {
          tx.update(db.collection("postingRows").doc(id), { posting: null,
            ...sp.keptOnReturn(row, sp.lineForRow(id, row, inv)),
            ...(row.cost ? { cost: { ...row.cost, bill: "" } } : {}),
            reversals: [...(Array.isArray(row.reversals) ? row.reversals : []),
              { ref: row.posting.ref || "", invoice: number,
                amountPkr: row.posting.amountPkr || 0,
                postedBy: row.posting.by || "", postedAt: row.posting.at || "",
                by: who.email, byName: who.name, at, reason }] });
        }
        tx.set(db.collection("postingReversals").doc(), {
          service: first.service, ref: first.posting.ref || "", invoice: number,
          agentId: first.agentId || "", agentName: first.agentName || "",
          rows: fresh.length, totalPkr: total, reason,
          by: who.email, byName: who.name, at });
        tx.set(db.collection("activity").doc(), { user: who.email,
          action: "Posting reversed",
          detail: `${number} (${first.posting.ref || "no reference"}): ${fresh.length} rows, PKR ${total}, ${first.agentName || "no account"}. Reason: ${reason}`,
          at, module: "posting" });
        return { rows: fresh.length, totalPkr: total, ref: first.posting.ref };
      });
      if (result.paid) {
        res.status(400).json({ error:
          "Money has been received on this invoice. Refund or reverse the receipt first." });
        return;
      }
      if (result.held) {
        const more = result.held.length - 1;
        res.status(400).json({ error: `${result.held[0].hold.words}. ` +
          (more ? `${more} more vendor bill${more === 1 ? "" : "s"} of this ` +
            `posting ${more === 1 ? "is" : "are"} paid or in a closed ` +
            "month. " : "") +
          "Nothing was reversed: Accounts decides what happens to " +
          `${more ? "those vendor bills" : "that vendor bill"} first.` });
        return;
      }
      res.status(200).json({ ok: true, invoice: number, ...result });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Corrects ONE posted row (owner, 21 Dec): the traveller's details,
   * the selling rate, the vendor cost, or the agent/customer account
   * itself. Accounts staff, the Accounts Manager and the CEO may do
   * it (canPost); nobody else. Everything moves together in one
   * transaction, so nothing is ever duplicated or left behind:
   *  - same account: the invoice line, the sale voucher and the row
   *    take the new details and amount; the invoice status follows
   *    what has been paid on it;
   *  - another account, the row alone on its invoice: the invoice
   *    and its sale voucher change party, same number;
   *  - another account, other rows on the invoice: the line leaves
   *    the old invoice (its total and sale voucher drop) and a new
   *    invoice on the new account carries it, with its vendor bill. Not
   *    while another bill stands on that line or a later one: a bill
   *    finds its line by the line's number;
   *  - the vendor bill is left alone, unless its line left or the vendor
   *    or the cost itself changed: then it is voided, and a new one is
   *    raised under the next cost number of the invoice, in the currency
   *    it was entered in. One that is paid, or dated in a closed month,
   *    is never voided here, and a line never gets a second cost. What
   *    Costs and vendors has taken back, or asked to, is changed there.
   * What nobody changed stays as it is now: the Description written at
   * posting, the currency of the cost, a travel date. A stay's price and
   * cost may be charged per room, night or person (`pricing`,
   * `cost.pricing`): the server works them out with the rooms, nights and
   * guests as they are after this save. A rate of exchange that is not the
   * day's needs a reason (`roeReason`) and leaves its record.
   * Moving accounts is refused once money has been received on the
   * invoice, or a payment on it waits to be verified: that money came
   * from the old account. A sale entry that
   * was voided is not brought back from here. Every correction is kept
   * on the row (edits: who, when, what changed, from/to).
   */
  app.post("/admin/posting/edit-posted", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canPost) {
        res.status(403).json({ error:
          "Only Accounts staff, the Accounts Manager or the CEO can " +
          "edit a posted entry." });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      // eslint-disable-next-line global-require
      const { nextInvoiceNumber } = require("../functions/doc-number.js");
      // eslint-disable-next-line global-require
      const vt = require("../functions/visa-travel.js");
      // eslint-disable-next-line global-require
      const { totals } = require("../functions/invoice-ledger.js");
      // eslint-disable-next-line global-require
      const hp = require("../functions/hotel-pricing.js");
      // eslint-disable-next-line global-require
      const pp = require("../functions/posting-price.js");
      // eslint-disable-next-line global-require
      const tw = require("../functions/posting-twins.js");
      const body = req.body || {};
      const id = sp.clip(body.id, 40);
      const reason = sp.clip(body.reason, 300);
      const at = new Date().toISOString();
      const rows = db.collection("postingRows");
      const invoices = db.collection("invoices");
      const fin = db.collection("finTxns");
      const accounts = new Map([...await postingAgents(),
        ...await postingCustomers()].map((a) => [a.id, a]));
      const vendors = new Map((body.cost ? await postingVendors() : [])
        .map((v) => [v.id, v]));
      const prices = await pp.contextOf(db, body, vendors);
      // eslint-disable-next-line global-require
      const books = await require("../functions/safeguards.js").readBooks(db);
      const no = (error, status = 400) => ({ error, status });
      // One transaction: everything is read and checked first, and a
      // refusal is answered before anything is written. [newNumber] is
      // for a line that leaves its invoice; without one it answers
      // `needsNumber` and has written nothing.
      const save = (newNumber) => db.runTransaction(async (tx) => {
        const read = async (ref) => {
          const snap = await tx.get(ref);
          return snap.exists ? snap.data() || {} : null;
        };

        // 1. The entry, and what the window asks for.
        const row = await read(rows.doc(id || "-"));
        if (!row || !who.services.includes(row.service)) {
          return no("That entry no longer exists.", 404);
        }
        const posted = row.posting || {};
        const { invoice } = posted;
        if (!invoice) {
          return no("This entry is not posted yet. Correct it with the " +
            "pencil.");
        }
        if (posted.via === "invoice") {
          return no("This traveller was added on the invoice itself. Edit " +
            "that invoice in Invoices & Receipts.");
        }
        const agent = accounts.get(sp.clip(body.agentId, 80) || row.agentId);
        if (!agent) {
          return no("Choose the agent or customer account from the list.");
        }
        const s = sp.serviceOf(row.service);
        // Rupees sent beside the price of a stay are not read: the server
        // works them out.
        const typed = { ...(body.fields || {}),
          ...(body.pricing ? { salePkr: "" } : {}) };
        const dates = row.service === "visa" ? vt.saveDates(row,
          { departure: sp.typedDate(typed.travelDate),
            return: sp.typedDate(typed.returnDate) },
          vt.seenOf(body, sp.typedDate), who,
          { at, today: vt.companyToday() }) : null;
        const cleaned = sp.cleanRow(row.service,
          sp.typedOver(row, typed, dates ? dates.fields : {}));
        if (cleaned.errors.length) return no(cleaned.errors.join(" "));
        // A sheet's count that cannot be read is filled in later. This one
        // stands on an invoice: it is not taken off it by a slip.
        if (cleaned.notes.length) {
          return no(cleaned.notes.map((n) => n.replace(
            "not read; fill in later", "is not a whole number")).join(" "));
        }
        if (dates && dates.error) return no(dates.error);
        const price = pp.savedPrice(row, cleaned.fields, body, prices);
        if (price.error) return no(price.error);
        const { fields } = price;
        const [waits] = hp.waitingFor(price.pricing, fields);
        if (waits) return no(`${waits}. Nothing was saved.`);
        if (!(Number(fields.salePkr) > 0)) return no("Write the selling rate.");
        // Another way to charge the same rupees is a change too. The price
        // sent back as the entry has it is none.
        const repriced = price.pricing
          ? !hp.samePrice(sp.sellingPricing(row), price.pricing)
          : !!hp.pricingFor(row);
        const pricing = repriced || hp.pricingFor(row) ? price.pricing : null;
        const changed = s.fields.filter((f) =>
          (dates && ["travelDate", "returnDate"].includes(f.key)
            ? dates.changed.includes(f.key)
            : String((row.fields || {})[f.key] ?? "") !==
              String(fields[f.key] ?? "")));
        const key = s.key(fields);
        // The same booking as another entry, until somebody says that it is
        // a different one (`different`: the ids of those he was shown).
        const twin = await tw.twinsAtSave(db, { id, row: { ...row, fields,
          ...(dates && dates.travel ? { travel: dates.travel } : {}) },
        different: body.different, who, at, get: (q) => tx.get(q) });
        if (twin.refusal) return { ...twin.refusal, status: 409 };
        // Vendor cost: absent keeps it, null takes it off; one sent back as
        // it was keeps the currency it was entered in, and its bill.
        const oldCost = row.cost && row.cost.vendorId ? row.cost : null;
        const sent = pp.editedCost(row, fields, body.cost, body.costFx, prices);
        if (sent.error) return no(sent.error);
        let { cost } = sent;
        const costChanged = sent.changed;

        // 2. The invoice it stands on, and the invoice's own sale entry.
        const inv = await read(invoices.doc(invoice));
        if (!inv) {
          return no(`Invoice ${invoice} was not found. Nothing was changed.`,
            404);
        }
        if (inv.status === "cancelled") {
          return no(`Invoice ${invoice} is cancelled. Reverse the posting ` +
            "and post the entry again.");
        }
        const found = await read(fin.doc(`sale_${invoice}`));
        const sale = found && String(found.invoiceId || invoice) === invoice
          ? found : null;
        if (sale && sale.voided === true) {
          return no(`The sale entry for ${invoice} was voided, so this ` +
            "entry cannot be changed here. Un-void it in Vouchers first, " +
            "or use Reverse posting. Nothing was saved.");
        }
        const items = Array.isArray(inv.items) ? inv.items : [];
        let idx = items.findIndex((i) => sp.stampedFor(i, id));
        let shared = false;
        let why = "";
        if (idx < 0) {
          // The console's invoice editor drops the stamp. The line is
          // found then as the invoice sync finds it, with every row of
          // the invoice.
          const all = await tx.get(
            rows.where("posting.invoice", "==", invoice));
          ({ index: idx, shared, reason: why } = sp.lineAmong(
            all.docs.map((d) => ({ id: d.id, row: d.data() || {} })),
            inv, id));
        }
        if (idx < 0 && why === "taken-off") {
          return no(`This entry is not on invoice ${invoice} any more. Put ` +
            "it back to Unposted in Review and post it again. Nothing was " +
            "changed.");
        }
        if (idx < 0) {
          // Once confirmed as posted it is not in Review any more.
          return no(`This entry's line was not found on invoice ${invoice}. ` +
            (why === "confirmed"
              ? "Write the traveller's name on his line in Invoices & " +
                "Receipts first. "
              : "If it has another name there, open Review in the Posting " +
                "Center and say which line is his. ") +
            "Nothing was changed.");
        }
        // The correction writes the line anew for this one entry, so the
        // line must charge for this entry alone, and what it charges now
        // is never changed without a word.
        // A stay posted by the night has a line of many units to itself.
        const [many, charged] = [sp.qtyOf(items[idx]), sp.lineTotal(items[idx])];
        const amountWas = Number(posted.amountPkr) || 0;
        const other = Math.abs(charged - amountWas) >= 0.005;
        if (shared || (other && many !== 1 && posted.qty == null)) {
          return no(`This entry's line on ${invoice} ("${items[idx].title}", ` +
            `${many !== 1 ? `${many} at ${sp.pkr(items[idx].unitPkr)}`
              : sp.pkr(charged)}) charges for more than this entry. Change ` +
            "it on the invoice. Nothing was saved.");
        }
        if (other && Number(fields.salePkr) ===
            Number((row.fields || {}).salePkr)) {
          return no(`This entry's line on ${invoice} charges ` +
            `${sp.pkr(charged)}, but the entry has ${sp.pkr(amountWas)}. ` +
            "Write the right rate here, or save the invoice once more so " +
            "that the entry follows it. Nothing was saved.");
        }
        const paid = Number(inv.paidPkr) || 0;
        const move = agent.id !== (row.agentId || "");
        if (move && paid > 0) {
          return no(`Money has been received on invoice ${invoice} from the ` +
            "present account. Refund or reverse that receipt before moving " +
            "this entry to another account.");
        }
        // Nor while that account's payment is with Accounts: verified
        // later, it would be credited to whoever has the invoice by then.
        if (move && paymentWaits(await tx.get(paymentsOn(invoice)))) {
          return no(PAYMENT_WAITS);
        }
        // On another account now, and others stay on this invoice.
        const leaves = move && items.length > 1;
        // An invoice in riyals has riyals on every line and in its total,
        // and those are worked out in the invoice form alone. A line written
        // anew here, or taken off, would leave the old riyals on the paper.
        const inCurrency = String(inv.currency || "PKR").toUpperCase();
        if (inCurrency !== "PKR" && (leaves || changed.length || repriced)) {
          return no(leaves
            ? `Invoice ${invoice} is in ${inCurrency}, so its lines cannot ` +
              "be moved from here. Take the line off in Invoices & " +
              "Receipts: the entry comes back to Unposted and can be " +
              "posted to the right account. Nothing was saved."
            : `Invoice ${invoice} is in ${inCurrency}. Change this entry on ` +
              "the invoice itself, in Invoices & Receipts. Nothing was saved.");
        }
        // The discount is the invoice's and stays with it: nothing here may
        // bring what is left of the invoice under zero.
        const underZero = (what, left) => {
          const total = sp.invoiceTotal(left);
          return total < 0 ? no(`${what} would leave invoice ${invoice} at ` +
            `${sp.pkr(total)}: its discount of ${sp.pkr(sp.discountOf(left))} ` +
            "is more than what stays on it. Change the discount in Invoices " +
            "& Receipts first. Nothing was saved.") : null;
        };
        const short = leaves ? underZero("Moving this entry",
          { ...inv, items: items.filter((_, n) => n !== idx) }) : null;
        if (short) return short;

        // 3. The vendor bills. The entry's own is voided and raised anew
        //    when the cost changed, and when its line leaves the invoice.
        const billWas = (oldCost || {}).bill || "";
        const bill = await sp.vendorBillOf(db, (r) => tx.get(r),
          costChanged || leaves ? billWas : "", books);
        // Costs and vendors has taken this bill back, or has asked to: the
        // cost is changed there, or the vendor would be owed twice.
        if (costChanged && bill.ref && !bill.standing) {
          return no("The cost of this entry was changed or removed in Costs " +
            "and vendors. Change it there. Nothing was changed.");
        }
        if (bill.hold) {
          return no(leaves
            ? `${bill.hold.words}, so this entry cannot move to another ` +
              `invoice from here: the bill would stay on ${invoice}. ` +
              "Nothing was saved."
            : `${bill.hold.words}, so its cost cannot be changed here. ` +
              "Nothing was saved. To save your other changes, leave the " +
              "vendor and the cost as they are.");
        }
        if (leaves && !costChanged && bill.standing) {
          // It goes along as it stands in the books: its amount may have
          // been corrected on the voucher. While that agrees with the entry,
          // the entry knows best how it was priced.
          const booked = sp.cleanFx({ currency: bill.entry.currency,
            amount: bill.entry.amountFx, rate: bill.entry.fxRate });
          const { fx: own } = oldCost;
          if (bill.amountPkr !== Number(oldCost.costPkr) ||
              (booked || {}).currency !== (own || {}).currency ||
              (booked || {}).amount !== (own || {}).amount) {
            cost = { ...oldCost, costPkr: bill.amountPkr, fx: booked,
              ...(oldCost.pricing ? { pricing: null } : {}) };
          }
        }
        // A bill Accounts took out does not come back with the line. A
        // cost that never had one gets it with this save.
        let raise = !!cost && (costChanged || !billWas || bill.standing);
        const costsOn = (number) => sp.costsOf(db, (r) => tx.get(r), number);
        let costs = leaves || raise ? await costsOn(invoice) : [];
        // On which line the bills of the entries are now: lines may have
        // been taken off since their notes were written.
        const places = async () => sp.billPlaces(costs, (await tx.get(rows
          .where("posting.invoice", "==", invoice))).docs
          .map((d) => ({ id: d.id, row: d.data() || {} })), inv);
        if (leaves) {
          const stay = sp.laterLineBills(costs, invoice, idx + 1, bill.id,
            await places()).map((b) => String(b.refNo));
          if (stay.length) {
            const many = stay.length > 1;
            const names = stay.slice(0, 3);
            const end = stay.length > 3 ? `${stay.length - 3} more`
              : names.pop();
            return no(`Line ${idx + 1} of ${invoice} cannot move on its own: ` +
              `the vendor bill${many ? "s" : ""} ` +
              `${names.length ? `${names.join(", ")} and ` : ""}${end} ` +
              (many
                ? "are tagged to that line or the lines after it, and they " +
                  "would end up on the wrong lines. "
                : "is tagged to that line or a line after it, and it would " +
                  "end up on the wrong line. ") +
              `Nothing was saved. Reverse posting ${invoice} and post its ` +
              "entries again to the right accounts.");
          }
          if (!newNumber) return { needsNumber: true };
          if (await read(invoices.doc(newNumber)) ||
              await read(fin.doc(`sale_${newNumber}`))) {
            return no(`Invoice number ${newNumber} is already used. Nothing ` +
              "was changed. Save again to take the next number.");
          }
          if (raise) costs = await costsOn(newNumber);
        }
        // The invoice and the line it stands on after this save.
        const target = leaves ? newNumber : invoice;
        const lineNo = leaves ? 1 : idx + 1;
        const costThere = (now) => sp.standingCostOnLine(costs, target,
          lineNo, `cos_${s.dept}`, bill.id, now);
        const twice = raise && costThere() &&
          costThere(leaves ? null : await places());
        if (twice && (costChanged || billWas)) {
          return no("This service already has a vendor cost on invoice " +
            `${target}: ${twice.refNo}, ${sp.pkr(twice.amountPkr)}. Change ` +
            "it in Costs and vendors. Nothing was saved.");
        }
        if (twice) raise = false;
        // The invoice goes to the other account whole: its tax goes too.
        const taxes = move && !leaves ? (await sp.taxEntriesOf(db,
          (r) => tx.get(r), invoice)).filter((t) => t.voided !== true) : [];
        const billNo = raise ? sp.nextCostNo(costs, target) : 0;
        const billRef = raise ? `${target}-COST-${billNo}` : "";
        if (raise && await read(fin.doc(billRef))) {
          return no(`Vendor bill number ${billRef} is already used. Nothing ` +
            "was saved. Save again to take the next number.");
        }

        // 4. Nothing stands in the way: write. First the invoice it stood
        //    on, with the corrected line or without it, and its sale. The
        //    sale is without the tax, which has an entry of its own.
        // Its price in another currency stays while it comes to the rate;
        // posted before it was kept on the entry, the line still says it.
        const pricedAt = price.pricedAt || (repriced || pricing ? null
          : sp.pricedAt({ fields }, items[idx]));
        // A line nothing on it was changed of stays as it is written.
        const line = !changed.length && !repriced
          ? { ...items[idx], postingRowId: id }
          : sp.correctedLine(row.service,
            { ...row, fields, pricedAt, pricing }, id, items[idx],
            changed.map((f) => f.key), row);
        const amount = sp.lineTotal(line);
        const account = { partyType: agent.b2c ? "b2c" : "b2b",
          customerName: agent.name, agencyName: agent.company,
          agentId: agent.b2c ? "" : agent.id,
          phone: agent.phone, email: agent.email };
        const ref = posted.ref || "";
        // The statement prints what stands after the second dash.
        const saleWords = (number) => `Invoice ${number} — ${agent.name} ` +
          `(${ref})${posted.description ? ` — ${posted.description}` : ""}`;
        const after = { ...inv, items: leaves
          ? items.filter((_, n) => n !== idx)
          : items.map((i, n) => (n === idx ? line : i)) };
        const total = sp.invoiceTotal(after);
        const lower = !leaves && total < sp.invoiceTotal(inv)
          ? underZero("This rate", after) : null;
        if (lower) return lower;
        tx.update(invoices.doc(invoice), { items: after.items,
          status: sp.statusForInvoice(total, paid),
          ...(move && !leaves ? account : {}) });
        // On another account both entries go back under the head Post uses:
        // the server files them under that account's own from there.
        const moved = { partyId: agent.id, debitAccountId: "ar" };
        if (sale) {
          tx.update(fin.doc(`sale_${invoice}`), {
            amountPkr: totals(after).revenue,
            ...(move && !leaves
              ? { ...moved, description: saleWords(invoice) } : {}) });
        }
        for (const t of taxes) {
          tx.update(fin.doc(t.id), { ...moved, description:
            String(t.description || "")
              .replace(/ — [^—]*$/, ` — ${agent.name}`) });
        }
        if (leaves) {
          // Raised as Post raises it. Whose it was, and why it moved, is
          // in the entry's history: these notes print for the customer.
          tx.create(invoices.doc(target), {
            number: target, kind: "invoice", ...account, dept: s.dept,
            serviceCategory: s.category, items: [line], discountPkr: 0,
            discountPct: 0, marginPkr: 0, taxPkr: 0, paidPkr: 0,
            status: "unpaid",
            notes: `Bulk ${s.label.toLowerCase()} posting ${ref}: 1 ` +
              `${s.noun}.${posted.description
                ? ` ${posted.description}` : ""}`,
            terms: "", createdBy: String(agent.salesAgent || "")
              || who.email, createdAt: at, paidAt: null,
            paymentMethod: null, relatedNumber: invoice,
            postingRef: ref, postedBy: who.email });
          tx.create(fin.doc(`sale_${target}`), {
            voucher: "sale", date: at, debitAccountId: "ar",
            creditAccountId: `sales_${s.dept}`, amountPkr: amount,
            partyId: agent.id, dept: s.dept, invoiceId: target,
            description: saleWords(target),
            refNo: target, createdBy: who.email, createdAt: at,
            voided: false, approved: true, reconciled: false,
            attachmentData: "", attachmentName: "" });
        }
        // Then the vendor bill: the old one is voided while it still
        // stands, never changed, and the new one is a bill like any other.
        // One voided by hand before gets the reason it was left without:
        // un-voided beside the new one, the vendor would be owed twice, and
        // after a move it would stand on a line that is another's.
        const voidReason = `Posted entry edited by ${who.name}` +
          `${reason ? `: ${reason}` : ""} — ` +
          (raise ? `replaced by ${billRef}`
            : costChanged ? "vendor cost taken off"
              : `the entry moved to invoice ${target}`);
        if (bill.standing) {
          tx.update(fin.doc(bill.id), { voided: true, voidReason,
            voidedBy: who.email, voidedAt: at });
        } else if (bill.unsaid) {
          tx.update(fin.doc(bill.id), { voidReason });
        }
        if (raise) {
          tx.create(fin.doc(billRef), sp.costBill({ invoice: target,
            n: billNo, line: lineNo, title: line.title, dept: s.dept, cost,
            pricing: sp.costPricing({ ...row, fields, cost }),
            by: who.email, at }));
        }
        // And the entry itself, with the correction in its history.
        const edit = { by: who.email, byName: who.name, at, reason,
          changed: [...changed.map((f) => f.label),
            ...(repriced && !changed.some((f) => f.key === "salePkr")
              ? ["Rate basis"] : []),
            ...(move ? ["Account"] : []),
            ...(costChanged ? ["Vendor cost"] : [])],
          from: { agentId: row.agentId || "", agentName: row.agentName || "",
            invoice, amountPkr: Number(posted.amountPkr) || 0 },
          to: { agentId: agent.id, agentName: agent.name, invoice: target,
            amountPkr: amount } };
        tx.update(rows.doc(id), { fields, key: key || row.key || "",
          ...(dates && dates.travel ? { travel: dates.travel } : {}),
          pricedAt, ...(pricing || row.pricing ? { pricing } : {}),
          ...(row.notes ? { notes: sp.notesLeft(row, fields, []) } : {}),
          ...twin.patch,
          agentId: agent.id, agentName: agent.name,
          allocatedBy: who.email, allocatedAt: at,
          cost: cost ? { ...cost, bill: raise ? billRef : billWas } : null,
          edits: [...(Array.isArray(row.edits) ? row.edits : []), edit],
          posting: { ...posted, invoice: target,
            ...(leaves ? { txn: `sale_${target}` } : {}),
            // Written anew, the line has the entry's own title again.
            ...((changed.length || repriced) && posted.lineTitle
              ? { lineTitle: "" } : {}),
            ...(row.service === "hotel" ? { qty: sp.qtyOf(line) } : {}),
            amountPkr: amount } });
        tx.set(db.collection("activity").doc(), { user: who.email,
          action: "Posted entry edited",
          detail: `${line.title}: ${edit.from.agentName} ` +
            `PKR ${edit.from.amountPkr} (${invoice}) to ` +
            `${agent.name} PKR ${amount} (${target})` +
            `${edit.changed.length
              ? `; changed ${edit.changed.join(", ")}` : ""}` +
            `${reason ? `. Reason: ${reason}` : ""}`,
          at, module: "posting" });
        return { invoice: target, oldInvoice: invoice, moved: move,
          agentName: agent.name, amountPkr: amount,
          oldTotalPkr: leaves ? total : sp.invoiceTotal(inv),
          newTotalPkr: leaves ? amount : total,
          changed: edit.changed,
          // The vendor bill this save raised, and the one it voided.
          bill: billRef, billPkr: raise ? cost.costPkr : 0,
          vendorName: raise ? cost.vendorName : "",
          voidedBill: bill.standing ? bill.ref : "",
          rates: [...(price.changed ? [[target, pricedAt]] : []),
            ...(sent.rateChanged && raise
              ? [[`${target} vendor cost`, cost.fx]] : [])] };
      });
      // An invoice number is taken only for a line that leaves, and only
      // when nothing stands in its way: the number of a refused save
      // would be missing from the books.
      let out = await save("");
      if (out.needsNumber) out = await save(await nextInvoiceNumber(db));
      if (out.error) {
        res.status(out.status).json({ error: out.error,
          ...(out.twins ? { twins: out.twins } : {}) });
        return;
      }
      // The entry is saved; what is left is the record of a rate of exchange
      // that is not the day's, in the name of the invoice it now stands on.
      const { rates, ...done } = out;
      // eslint-disable-next-line global-require
      const roe = require("../functions/posting-roe.js");
      for (const [document, note] of rates.filter(([, note]) => note)) {
        // eslint-disable-next-line no-await-in-loop
        await roe.record(db, { currency: note.currency, roe: note.rate,
          marks: [roe.marksOf(note)], day: prices.day, today: prices.today,
          who, document }).catch((e) => log.error(
          "record of a changed rate not written", { document,
            error: String((e && e.message) || e).slice(0, 160) }));
      }
      res.status(200).json({ ok: true, ...done });
    } catch (e) {
      next(e);
    }
  });

  /**
   * One posted [row] back to Unposted, inside [tx]: account cleared,
   * selling amount kept, history written with [reason], no money moved.
   * Its vendor bill is voided while it still stands: the caller has read
   * [bill] (vendorBillOf) and nothing holds it. One voided by hand before,
   * without a reason, gets this one, so that it is not un-voided for a
   * traveller who has gone back. The one place that does this for the
   * invoice sync, for Review and for the manual check.
   */
  const backToUnposted = (tx, sp, { id, row, inv, number, bill, who, at,
    amountPkr, action, reason: said }) => {
    const wasAgent = sp.accountOf(row, inv).name;
    const wasAmount = Number(row.posting.amountPkr) ||
      Number((row.fields || {}).salePkr) || 0;
    const reason = said +
      `${bill.standing ? ` Vendor bill ${bill.ref} voided.` : ""}`;
    if (bill.standing) {
      tx.update(db.collection("finTxns").doc(bill.id), {
        voided: true, voidReason: reason,
        voidedBy: who.email, voidedAt: at });
    } else if (bill.unsaid) {
      tx.update(db.collection("finTxns").doc(bill.id), { voidReason: reason });
    }
    const viaInvoice = row.posting.via === "invoice";
    tx.update(db.collection("postingRows").doc(id), {
      posting: null,
      // A cancelled invoice still has the row's own line; on any other
      // the lines that are left are other travellers'.
      ...sp.keptOnReturn(row, inv && inv.status === "cancelled"
        ? sp.lineForRow(id, row, inv) : null),
      // A traveller picked into the invoice goes back to the account it
      // was allocated to before; a Posting Center posting clears the
      // account so it is chosen afresh.
      agentId: viaInvoice ? row.posting.prevAgentId || "" : "",
      agentName: viaInvoice ? row.posting.prevAgentName || "" : "",
      customer: FieldValue.delete(),
      fields: Number((row.fields || {}).salePkr) > 0
        ? row.fields
        : { ...(row.fields || {}), salePkr: amountPkr },
      ...(row.cost ? { cost: { ...row.cost, bill: "" } } : {}),
      reversals: [...(Array.isArray(row.reversals) ? row.reversals : []),
        { ref: row.posting.ref || "", invoice: number,
          amountPkr: wasAmount, postedBy: row.posting.by || "",
          postedAt: row.posting.at || "", by: who.email,
          byName: who.name, at, reason }],
      edits: [...(Array.isArray(row.edits) ? row.edits : []),
        { by: who.email, byName: who.name, at, reason,
          changed: ["Status", "Account"],
          from: { agentId: row.agentId || "", agentName: wasAgent,
            invoice: number, amountPkr: wasAmount },
          to: { agentId: "", agentName: "", invoice: "", amountPkr } }] });
    tx.set(db.collection("activity").doc(), { user: who.email, action,
      detail: `${String((row.fields || {}).name || id)}: ` +
        `${wasAgent || "no account"} PKR ${wasAmount} (${number}) back to ` +
        `Unposted. ${reason}`,
      at, module: "posting" });
  };

  /**
   * Invoice -> Posting Center sync (owner, 21 Dec): a traveller taken
   * off an invoice in Invoices & Receipts comes back Unposted here —
   * agent cleared, selling amount retained, vendor bill voided,
   * history written — ready to repost to the right account. A line
   * whose amount changed syncs the row amount, and the words of its
   * old price are taken off it. When the whole invoice was given to
   * another account, its rows say that account. Identity is never
   * guessed (functions/service-posting.js syncDecisions): an
   * uncertain row is left exactly as it is. The invoice and its sale
   * were already corrected by the edit; the one entry voided here is
   * the row's own vendor bill, while it still stands. A row whose bill
   * is paid, or dated in a closed month, is left as it is for Accounts
   * and named in `accounts`. A receipt is never moved: a paid invoice
   * only earns a warning in the row's history.
   * [onlyIds] limits the apply to the rows a reconcile preview showed
   * and Accounts approved; null syncs the whole invoice.
   */
  const postingSyncApply = async (number, who, onlyIds, opts) => {
    // eslint-disable-next-line global-require
    const sp = require("../functions/service-posting.js");
    const deleted = !!(opts && opts.deleted);
    const q = await db.collection("invoices")
      .where("number", "==", number).limit(1).get();
    const invRef = q.empty
      ? db.collection("invoices").doc(number || "-") : q.docs[0].ref;
    const rowSnap = await db.collection("postingRows")
      .where("posting.invoice", "==", number).get();
    if (!rowSnap.docs.length) {
      return { unposted: [], amountSynced: [], accountSynced: [], manual: [],
        accounts: [], kept: 0 };
    }
    // eslint-disable-next-line global-require
    const books = await require("../functions/safeguards.js").readBooks(db);
    const at = new Date().toISOString();
    return db.runTransaction(async (tx) => {
      const invSnap = await tx.get(invRef);
      const inv = invSnap.exists ? invSnap.data() || {} : null;
      const fresh = [];
      for (const d of rowSnap.docs) {
        // eslint-disable-next-line no-await-in-loop
        const snap = await tx.get(db.collection("postingRows").doc(d.id));
        const row = snap.exists ? snap.data() || {} : null;
        if (row && row.posting && row.posting.invoice === number) {
          fresh.push({ id: d.id, row });
        }
      }
      // Given to another account in the invoice form: its rows follow.
      const account = onlyIds ? null
        : await sp.holderOf(db, (r) => tx.get(r), number, inv);
      const decisions = sp.syncDecisions(fresh, inv, { ...opts, account });
      const approved = (d) => !onlyIds || onlyIds.includes(d.id);
      // The vendor bill of every row about to go back, read before the
      // first write.
      const bills = new Map();
      for (const d of decisions) {
        if (d.action !== "unpost" || !approved(d)) continue;
        const { row } = fresh.find((f) => f.id === d.id);
        // eslint-disable-next-line no-await-in-loop
        bills.set(d.id, await sp.vendorBillOf(db, (r) => tx.get(r),
          (row.cost || {}).bill, books));
      }
      const out = { unposted: [], amountSynced: [], accountSynced: [],
        manual: [], accounts: [], kept: 0 };
      const items = inv && Array.isArray(inv.items) ? [...inv.items] : [];
      let reworded = false;
      for (const d of decisions) {
        const { row } = fresh.find((f) => f.id === d.id);
        if (d.action === "manual") { out.manual.push(d.id); continue; }
        if ((d.action === "keep" && !d.account) || !approved(d) ||
            (onlyIds && d.action !== "unpost")) { out.kept++; continue; }
        const bill = bills.get(d.id);
        if (bill && bill.hold) {
          out.accounts.push(d.id);
          // The row only remembers that its invoice was deleted: once
          // Accounts has dealt with the bill, Review can put it back.
          if (deleted) {
            tx.update(db.collection("postingRows").doc(d.id),
              { "posting.invoiceDeleted": at });
          }
          continue;
        }
        const wasAgent = sp.accountOf(row, inv).name;
        const wasAmount = Number(row.posting.amountPkr) ||
          Number((row.fields || {}).salePkr) || 0;
        const paidNote = d.paidPkr > 0
          ? ` Money had been received on ${number} (PKR ${d.paidPkr}); ` +
            "Accounts must move it to the right account — sync did " +
            "not move that receipt."
          : "";
        if (d.action === "amount" || d.account) {
          const priced = d.action === "amount";
          const was = { agentId: row.agentId || "", agentName: wasAgent };
          const now = d.account ? { agentId: d.account.id,
            agentName: d.account.name } : was;
          const reason = (!priced ? "Account" : d.account
            ? "Selling amount and account" : "Selling amount") +
            ` synced from invoice ${number} by ${who.name}.` +
            `${priced ? paidNote : ""}`;
          tx.update(db.collection("postingRows").doc(d.id), {
            ...(priced ? {
              fields: { ...(row.fields || {}), salePkr: d.amountPkr },
              // The old sum goes with the old amount.
              pricedAt: null, ...(row.pricing ? { pricing: null } : {}),
              posting: { ...row.posting, amountPkr: d.amountPkr } } : {}),
            ...(d.account ? { ...now, allocatedBy: who.email,
              allocatedAt: at } : {}),
            edits: [...(Array.isArray(row.edits) ? row.edits : []),
              { by: who.email, byName: who.name, at, reason,
                changed: [...(priced ? ["Sale amount (PKR)"] : []),
                  ...(d.account ? ["Account"] : [])],
                from: { ...was, invoice: number, amountPkr: wasAmount },
                to: { ...now, invoice: number,
                  amountPkr: priced ? d.amountPkr : wasAmount } }] });
          if (d.account) out.accountSynced.push(d.id);
          if (!priced) continue;
          // The words of the old price, which Post wrote on its line, go
          // too. Not on a line made in the invoice editor, nor on one that
          // several entries share.
          if (row.posting.via !== "invoice" &&
              decisions.filter((x) => x.line === d.line).length === 1) {
            const line = sp.atNewPrice(items[d.line], d.amountPkr);
            reworded = reworded || JSON.stringify(line) !==
              JSON.stringify(items[d.line]);
            items[d.line] = line;
          }
          out.amountSynced.push(d.id);
          continue;
        }
        // Unpost: the line is gone (or the invoice is cancelled).
        const reason = (inv && inv.status === "cancelled"
          ? `Invoice ${number} was cancelled`
          : !inv
            ? `Invoice ${number} was deleted`
            : `Removed from invoice ${number}`) +
          ` by ${who.name}; back to Unposted, account cleared, ` +
          `selling amount retained.${paidNote}`;
        backToUnposted(tx, sp, { id: d.id, row, inv, number, bill, who, at,
          amountPkr: d.amountPkr, reason,
          action: "Posting row unposted by invoice sync" });
        out.unposted.push(d.id);
      }
      if (reworded) tx.update(invRef, { items });
      return out;
    });
  };

  /**
   * The console calls this after every invoice save and cancel, so
   * the Posting Center follows the invoice at once. Anyone who may
   * edit invoices may call it: it only makes rows match the invoice
   * as saved, and uncertain rows are never touched.
   */
  app.post("/admin/posting/sync-invoice", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req,
        ["invoices.edit", "invoices.create", "accounts.post",
          "bookings.update"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const number = sp.clip((req.body || {}).number, 80);
      if (!number) {
        res.status(400).json({ error: "Which invoice?" });
        return;
      }
      const staff = SUPER_ADMINS.includes(gate.email)
        ? { name: "CEO" }
        : ((await db.collection("staff").doc(gate.email).get()).data() || {});
      const out = await postingSyncApply(number,
        { email: gate.email, name: String(staff.name || gate.email) },
        null, { deleted: (req.body || {}).deleted === true });
      res.status(200).json({ ok: true, invoice: number, ...out });
    } catch (e) {
      next(e);
    }
  });

  /**
   * The lines a row without one of its own may be on ([d] is its answer
   * from syncDecisions), as the manual-check card shows them: those that
   * carry its name first.
   */
  const linesToShow = (d) => {
    const his = new Set((d.named || []).map((l) => l.line));
    return (d.open || []).map(({ line, title, amountPkr, single }) =>
      ({ line, title, amountPkr, single, named: his.has(line) }))
      .sort((a, b) => Number(b.named) - Number(a.named) || a.line - b.line);
  };

  /**
   * One-time reconcile preview: posted rows of one service whose line
   * is no longer on their invoice (or whose invoice is cancelled) —
   * the stuck rows from before invoice sync existed. Read only;
   * nothing changes until Accounts approves the list below. In
   * `manual`, a row with `needsAccounts` is certain too, but its
   * vendor bill is paid or in a closed month, so nothing here moves it.
   * Every row names the vendor bill that goes when it is put back
   * (`bill`, `billPkr`, `vendorName`, and `billHold` when it is Accounts'
   * to decide about); a row that is not certain the lines that may be
   * its own (`openLines`), those that carry its name first. Last, a row
   * with `notPosted`: a traveller of its name is on `invoice`, and only
   * a person can say whether it is the same one.
   */
  app.get("/admin/posting/stuck-rows", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canPost) {
        res.status(403).json({ error:
          "Only Accounts staff, the Accounts Manager or the CEO can " +
          "check stuck rows." });
        return;
      }
      const service = postingService(who, res, req.query.service);
      if (!service) return;
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      // eslint-disable-next-line global-require
      const ta = require("../functions/traveller-allocation.js");
      const [rowSnap, books] = await Promise.all([
        db.collection("postingRows").where("service", "==", service).get(),
        // eslint-disable-next-line global-require
        require("../functions/safeguards.js").readBooks(db)]);
      const byInvoice = new Map();
      const put = (id, row) => {
        const n = (row.posting || {}).invoice;
        if (!n) return;
        if (!byInvoice.has(n)) byInvoice.set(n, []);
        const rows = byInvoice.get(n);
        if (!rows.some((x) => x.id === id)) rows.push({ id, row });
      };
      const marked = [];
      for (const d of rowSnap.docs) {
        const row = d.data() || {};
        if (!(row.posting || {}).reserved) put(d.id, row);
        if (row.linkCheck) marked.push({ id: d.id, row });
      }
      const invoices = await ta.invoicesByNumber(db, [...byInvoice.keys(),
        ...marked.map(({ row }) => row.linkCheck.invoice)]);
      // Decide with EVERY service's rows on an invoice, exactly as the
      // automatic sync does: a mixed invoice also carries hotel/ticket
      // lines, and judging one service alone left those lines
      // unclaimed, so rows fell into "manual" (or the preview
      // disagreed with the sync) although nothing was uncertain. Only
      // this service's rows are listed. The other rows are read only
      // where they can change the answer: not when the invoice is gone
      // or cancelled, nor when every row here has its own stamped line.
      const open = [...byInvoice].filter(([n, rows]) => {
        const inv = invoices.get(n);
        const items = inv && Array.isArray(inv.items) ? inv.items : [];
        return inv && inv.status !== "cancelled" && !rows.every(({ id }) =>
          items.some((i) => sp.stampedFor(i, id)));
      }).map(([n]) => n);
      const others = await Promise.all(ta.inGroups(open).map((some) =>
        db.collection("postingRows").where("posting.invoice", "in", some)
          .get()));
      for (const snap of others) {
        for (const d of snap.docs) put(d.id, d.data() || {});
      }
      const stuck = [];
      const manual = [];
      await Promise.all([...byInvoice].map(async ([n, rows]) => {
        const inv = invoices.get(n) || null;
        await Promise.all(sp.syncDecisions(rows, inv).map(async (d) => {
          if (d.action !== "unpost" && d.action !== "manual") return;
          const { row } = rows.find((r) => r.id === d.id);
          if (row.service !== service) return;
          const account = sp.accountOf(row, inv).name;
          // Its vendor bill goes with it, unless it is Accounts' to
          // decide about: paid, or dated in a closed month.
          const bill = await sp.vendorBillOf(db, (r) => r.get(),
            (row.cost || {}).bill, books);
          const entry = { id: d.id,
            name: String((row.fields || {}).name || ""),
            passport: String((row.fields || {}).passportNumber || ""),
            agentName: account,
            amountPkr: d.amountPkr || Number(row.posting.amountPkr) ||
              Number((row.fields || {}).salePkr) || 0,
            invoice: n, paidPkr: d.paidPkr,
            invoiceStatus: inv ? String(inv.status || "") : "",
            reasonCode: d.reason,
            bill: bill.standing ? bill.ref : "", billPkr: bill.amountPkr,
            vendorName: bill.standing
              ? String((row.cost || {}).vendorName || "") : "",
            billHold: bill.hold ? bill.hold.words : "" };
          if (d.action === "manual") {
            // The card says exactly why this row is here and what its
            // real state is (owner, 22 Dec), never just "check
            // manually", and which lines may still charge for it.
            manual.push({ ...entry, openLines: linesToShow(d),
              reason: sp.manualReason(d, { account, invoice: n,
                line: ((inv || {}).items || [])[d.line] }) });
            return;
          }
          const why = !inv ? "Invoice deleted"
            : inv.status === "cancelled" ? "Invoice cancelled"
              : "Taken off the invoice";
          if (bill.hold) {
            manual.push({ ...entry, needsAccounts: true,
              reason: `${why}. ${bill.hold.words}.` });
          } else {
            stuck.push({ ...entry, reason: why });
          }
        }));
      }));
      // Rows that are not posted, whose name is on an invoice already.
      for (const { id, row } of marked) {
        const inv = invoices.get(row.linkCheck.invoice);
        const reason = sp.linkWords(row, inv);
        if (!reason) continue;
        manual.push({ id, notPosted: true, reason, reasonCode: "same-name",
          name: String((row.fields || {}).name || ""),
          passport: String((row.fields || {}).passportNumber || ""),
          agentName: row.agentName || "",
          amountPkr: Number((row.fields || {}).salePkr) || 0,
          invoice: row.linkCheck.invoice, paidPkr: 0,
          invoiceStatus: String(inv.status || "") });
      }
      const byName = (a, b) => a.name.localeCompare(b.name);
      res.status(200).json({ ok: true, service,
        stuck: stuck.sort(byName), manual: manual.sort(byName) });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Applies an approved reconcile preview: only the named rows, and
   * only while they are still certainly stuck (rechecked inside the
   * transaction), go back to Unposted.
   */
  app.post("/admin/posting/reconcile", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canPost) {
        res.status(403).json({ error:
          "Only Accounts staff, the Accounts Manager or the CEO can " +
          "reconcile stuck rows." });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const ids = [...new Set((Array.isArray((req.body || {}).ids)
        ? req.body.ids : []).map((i) => sp.clip(i, 40)).filter(Boolean))]
        .slice(0, 500);
      if (!ids.length) {
        res.status(400).json({ error: "No rows were approved." });
        return;
      }
      const snaps = await Promise.all(ids.map((id) =>
        db.collection("postingRows").doc(id).get()));
      const byInvoice = new Map();
      for (const snap of snaps) {
        const row = snap.exists ? snap.data() || {} : null;
        if (!row || !row.posting || !row.posting.invoice ||
            !who.services.includes(row.service)) continue;
        const n = row.posting.invoice;
        if (!byInvoice.has(n)) byInvoice.set(n, []);
        byInvoice.get(n).push(snap.id);
      }
      let unposted = 0;
      const manual = [];
      for (const [n, approved] of byInvoice) {
        // eslint-disable-next-line no-await-in-loop
        const out = await postingSyncApply(n, who, approved);
        unposted += out.unposted.length;
        manual.push(...out.manual);
      }
      res.status(200).json({ ok: true, unposted, manual });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Sort out one manual-check row inside the card itself (owner,
   * 22 Dec): "confirm" — a person checked and it IS posted correctly
   * on its invoice, so it leaves manual check until that invoice
   * changes; "unpost" — it is wrong, put it back to Unposted (account
   * cleared, selling amount retained, vendor bill voided, history
   * kept, no money moved) ready to post to the right account; "line" —
   * `line` of the invoice is his: it is stamped with the row, so that
   * the sync and the entry window know it from then on. `invoice` is
   * the number the card shows: what is said about one invoice is never
   * carried over to another.
   */
  app.post("/admin/posting/manual-resolve", async (req, res, next) => {
    try {
      const who = await postingCaller(req, res);
      if (!who) return;
      if (!who.canPost) {
        res.status(403).json({ error:
          "Only Accounts staff, the Accounts Manager or the CEO can " +
          "sort out manual-check rows." });
        return;
      }
      // eslint-disable-next-line global-require
      const sp = require("../functions/service-posting.js");
      const body = req.body || {};
      const id = sp.clip(body.id, 40);
      const action = String(body.action || "");
      if (!id || !["confirm", "unpost", "line"].includes(action)) {
        res.status(400).json({ error: "Which row, and confirm or unpost?" });
        return;
      }
      const shown = sp.clip(body.invoice, 80);
      const at = new Date().toISOString();
      // eslint-disable-next-line global-require
      const books = await require("../functions/safeguards.js").readBooks(db);
      const out = await db.runTransaction(async (tx) => {
        const rows = db.collection("postingRows");
        const ref = rows.doc(id);
        const snap = await tx.get(ref);
        const row = snap.exists ? snap.data() || {} : null;
        if (!row || !row.posting || !row.posting.invoice ||
            row.posting.reserved || !who.services.includes(row.service)) {
          return { error: "This row is no longer posted; refresh." };
        }
        const number = row.posting.invoice;
        const q = await tx.get(db.collection("invoices")
          .where("number", "==", number).limit(1));
        const invSnap = q.empty ? await tx.get(
          db.collection("invoices").doc(number || "-")) : q.docs[0];
        const inv = invSnap.exists ? invSnap.data() || {} : null;
        const cancelled = !!inv && inv.status === "cancelled";
        const name = String((row.fields || {}).name || id);
        const wasAgent = sp.accountOf(row, inv).name;
        const wasAmount = Number(row.posting.amountPkr) ||
          Number((row.fields || {}).salePkr) || 0;
        const again = "Nothing was changed. Look at the list again.";
        if (shown && shown !== number) {
          return { error: `${name} is on ${number} now, not on ${shown}. ` +
            again };
        }
        // What stands on the invoice now decides, with every row on it as
        // the automatic sync reads them, not the list the card showed.
        const all = (await tx.get(rows.where("posting.invoice", "==",
          number))).docs.map((d) => ({ id: d.id, row: d.data() || {} }));
        const decisions = sp.syncDecisions(all, inv);
        const mine = decisions.find((d) => d.id === id) || {};
        const items = inv && Array.isArray(inv.items) ? inv.items : [];
        const own = items[mine.line];
        // The lines nobody else is matched to: any of them may still
        // charge for this traveller. None on a cancelled or lost invoice.
        const open = linesToShow(mine);
        if (action === "line") {
          if (!inv || cancelled) {
            return { error: `Invoice ${number} ` +
              `${inv ? "is cancelled" : "was not found"}. ` +
              "Nothing was changed." };
          }
          if (own) {
            return { error: `${name} has his line on ${number} already: ` +
              `"${own.title}". ${again}` };
          }
          const said = body.line || {};
          const his = open.find((l) => l.line === said.line &&
            l.title === said.title &&
            Math.abs(l.amountPkr - Number(said.amountPkr)) < 0.005);
          if (!his) {
            return { error: `That line of ${number} has changed, or it is ` +
              `another traveller's. ${again}` };
          }
          if (!his.single) {
            return { error: `"${his.title}" is not a line for one entry. ` +
              `If ${name} is on it, press "Posted correctly" instead. ` +
              "Nothing was changed." };
          }
          // The row remembers the title: the console's invoice editor
          // drops the stamp. And its amount follows its line at once, as
          // it does after every save of the invoice.
          const amountPkr = his.amountPkr;
          const follows = Math.abs(amountPkr - wasAmount) >= 0.005;
          const reason = `${who.name} said in the manual-check card that ` +
            `"${his.title}" on invoice ${number} is ${name}'s line.` +
            (follows ? " The selling amount follows it: " +
              `${sp.pkr(amountPkr)} instead of ${sp.pkr(wasAmount)}.` : "");
          tx.update(invSnap.ref, { items: items.map((i, n) =>
            (n === his.line ? { ...i, postingRowId: id } : i)) });
          tx.update(ref, {
            posting: { ...row.posting, amountPkr, lineTitle: his.title },
            ...(follows ? { pricedAt: null,
              ...(row.pricing ? { pricing: null } : {}),
              fields: { ...(row.fields || {}), salePkr: amountPkr } } : {}),
            edits: [...(Array.isArray(row.edits) ? row.edits : []),
              { by: who.email, byName: who.name, at, reason,
                changed: ["Invoice line",
                  ...(follows ? ["Sale amount (PKR)"] : [])],
                from: { agentId: row.agentId || "", agentName: wasAgent,
                  invoice: number, amountPkr: wasAmount },
                to: { agentId: row.agentId || "", agentName: wasAgent,
                  invoice: number, amountPkr } }] });
          tx.set(db.collection("activity").doc(), { user: who.email,
            action: "Manual-check row given its invoice line",
            detail: `${name}: ${wasAgent} PKR ${amountPkr} (${number}). ` +
              reason, at, module: "posting" });
          return { ok: true, action, name, agentName: wasAgent,
            invoice: number, line: his.title, amountPkr, wasPkr: wasAmount };
        }
        if (action === "confirm") {
          if (!inv || cancelled) {
            return { error: `Invoice ${number} is ` +
              `${inv ? "cancelled" : "not found"} — this cannot be ` +
              "confirmed as posted. Unpost it instead." };
          }
          if (!own && !open.length) {
            return { error: `Every line of ${number} is another ` +
              `traveller's, so ${name} is not on it. Put the entry back ` +
              "to Unposted instead." };
          }
          if (!own && !sp.roomToConfirm(decisions, id)) {
            return { error: "Another entry was confirmed as posted on " +
              `${open.length > 1 ? "each line" : "the only line"} left on ` +
              `${number}, so ${name} cannot be on it too. Put the entry ` +
              "back to Unposted, or add his line to the invoice. " +
              "Nothing was changed." };
          }
          const reason = `Checked by ${who.name} in the manual-check ` +
            `card: posted correctly to ${wasAgent} on invoice ` +
            `${number}.`;
          tx.update(ref, {
            posting: { ...row.posting, manualConfirmed: {
              at, by: who.email, byName: who.name,
              fingerprint: sp.invoiceFingerprint(inv) } },
            edits: [...(Array.isArray(row.edits) ? row.edits : []),
              { by: who.email, byName: who.name, at, reason,
                changed: ["Manual check"],
                from: { agentName: wasAgent, invoice: number,
                  amountPkr: wasAmount },
                to: { agentName: wasAgent, invoice: number,
                  amountPkr: wasAmount } }] });
          tx.set(db.collection("activity").doc(), { user: who.email,
            action: "Manual-check row confirmed posted",
            detail: `${name}: ${wasAgent} PKR ${wasAmount} ` +
              `(${number}). ${reason}`,
            at, module: "posting" });
          return { ok: true, action, name, agentName: wasAgent,
            invoice: number, amountPkr: wasAmount };
        }
        // Unposted while his line stays on the invoice, he would be
        // charged twice: there now, and where he is posted next.
        if (own) {
          return { error: `${name} is on ${number}: "${own.title}", ` +
            `${sp.pkr(sp.lineTotal(own))}. Open the entry and change the ` +
            "account, or take the line off the invoice. Nothing was " +
            "changed." };
        }
        if (mine.reason === "confirmed") {
          return { error: `${name} was confirmed as posted correctly on ` +
            `${number} by ${row.posting.manualConfirmed.byName}. ${again}` };
        }
        if (open.length && body.notOnInvoice !== true) {
          return { openLines: open, error: `Say that ${name} is not on ` +
            `${number} any more, or change the account in the entry.` };
        }
        const bill = await sp.vendorBillOf(db, (r) => tx.get(r),
          (row.cost || {}).bill, books);
        if (bill.hold) {
          return { error: `${bill.hold.words}. Nothing was changed: ` +
            "Accounts decides what happens to that vendor bill first." };
        }
        const paidPkr = inv ? Number(inv.paidPkr) || 0 : 0;
        backToUnposted(tx, sp, { id, row, inv, number, bill, who, at,
          amountPkr: wasAmount, action: "Manual-check row unposted",
          reason: `Sorted out by ${who.name} in the manual-check ` +
            `card: back to Unposted from ${wasAgent || "the account"} ` +
            `(invoice ${number}), account cleared, selling amount ` +
            "retained." + (open.length
            ? ` ${who.name} said that ${name} is not on ${number} any more.`
            : "") + (paidPkr > 0
            ? ` Money had been received on ${number} (PKR ${paidPkr}); ` +
              "Accounts must move it to the right account — this " +
              "did not move any money."
            : "") });
        return { ok: true, action, name, agentName: wasAgent,
          invoice: number, amountPkr: wasAmount };
      });
      res.status(out.error ? 400 : 200).json(out);
    } catch (e) {
      next(e);
    }
  });

  /** Takes travellers off a list. One already posted stays. */
  app.post("/admin/travellers/remove", async (req, res, next) => {
    try {
      const gate = await travellerGate(req, res, "bookings.update");
      if (!gate.ok) return;
      const ids = Array.isArray((req.body || {}).ids)
        ? req.body.ids.map((i) => String(i).slice(0, 40)).slice(0, 500) : [];
      let removed = 0;
      let kept = 0;
      const wall = await travellerWall(gate.email);
      for (const id of ids) {
        const ref = db.collection("accountTravellers").doc(id);
        // eslint-disable-next-line no-await-in-loop
        const snap = await ref.get();
        // eslint-disable-next-line no-await-in-loop
        if (!snap.exists || !(await wall.sees(snap.data() || {}))) continue;
        if (((snap.data() || {}).posted || []).length) {
          kept++;
          continue;
        }
        // Shared with another department: it leaves this one's list only.
        // eslint-disable-next-line no-await-in-loop
        const depts = await wall.deptsOf(snap.data() || {});
        if (!wall.all && depts.length > 1 &&
            depts.includes(wall.department)) {
          // eslint-disable-next-line no-await-in-loop
          await ref.update({
            depts: depts.filter((d) => d !== wall.department) });
          removed++;
          continue;
        }
        // eslint-disable-next-line no-await-in-loop
        await ref.delete();
        removed++;
      }
      res.status(200).json({ ok: true, removed, kept });
    } catch (e) {
      next(e);
    }
  });

  /*
   * The service catalogue (functions/service-catalogue.js).
   * `serviceCatalogue` is opened by no Firestore rule; these routes are
   * its only door. A login with rates.view alone receives published
   * rates only; uploading, approving and publishing are separate
   * permissions, each checked here.
   */
  const rateCaller = async (req, res) => {
    // eslint-disable-next-line global-require
    const sc = require("../functions/service-catalogue.js");
    let first = await requireStaffAny(req, sc.PERMS);
    if (!first.ok) {
      // Accounts & Finance reads the catalogue with its vendor and
      // source details, whether or not rates.view was ticked for it.
      const acc = await requireStaffAny(req, ["accounts.view",
        "accounts.post", "accounts.reports"]);
      if (!acc.ok) {
        res.status(first.status).json({ error: first.error });
        return null;
      }
      first = acc;
    }
    const held = await Promise.all(
      sc.PERMS.map((p) => requireStaff(req, p).then((g) => g.ok)));
    const owner = SUPER_ADMINS.includes(first.email);
    const staff = owner ? { name: "CEO", department: "super" }
      : ((await db.collection("staff").doc(first.email).get()).data() || {});
    // The never-configured legacy blanket does not reach company rates:
    // it takes a ticked permission, the department default or the
    // manager role.
    const named = (p) => owner || staff.role === "systemAdmin" ||
      (staff.perms || {})[p] === true || deptDefaultHolds(staff, p);
    const can = {};
    // The Sales department's admin adds group tickets and offers to
    // the catalogue; approving and publishing stay with the rate desk.
    const salesAdmin = staff.department === "sales" &&
      staff.role === "deptAdmin" && staff.enabled === true;
    sc.PERMS.forEach((p, i) => { can[p] = (held[i] && named(p)) ||
      (salesAdmin && sc.SALES_ADMIN_PERMS.includes(p)); });
    if (worksAccounts(staff) && staff.enabled === true) {
      can["rates.view"] = true;
    }
    if (!sc.PERMS.some((p) => can[p])) {
      res.status(403).json({ error: "not authorised" });
      return null;
    }
    return { sc, email: first.email, can,
      has: (p) => can[p] === true,
      desk: sc.DESK_PERMS.some((p) => can[p]),
      name: String(staff.name || first.email),
      department: String(staff.department || "") };
  };
  const pkToday = () =>
    new Date(Date.now() + 5 * 3600 * 1000).toISOString().slice(0, 10);
  const rateLog = (tx, who, what, name) => {
    tx.set(db.collection("activity").doc(), {
      user: who.email, action: `Service catalogue: ${what}`,
      detail: name, at: new Date().toISOString(), module: "rates" });
  };

  /** Published rates for a selling desk; drafts too for a rate desk. */
  app.get("/admin/catalogue", async (req, res, next) => {
    try {
      const who = await rateCaller(req, res);
      if (!who) return;
      const today = pkToday();
      const snap = await db.collection("serviceCatalogue").get();
      const items = [];
      const desk = [];
      snap.docs.forEach((d) => {
        const doc = d.data() || {};
        const pub = who.sc.publicView(d.id, doc, today, { sourcing:
          who.desk || ["accounts", "super", "superAdmin"]
            .includes(who.department) });
        if (pub) items.push(pub);
        if (who.desk) desk.push(who.sc.deskView(d.id, doc, today));
      });
      items.sort((a, b) => a.name.localeCompare(b.name));
      res.status(200).json({ ok: true, today, can: who.can,
        categories: who.sc.CATEGORIES, items, desk });
    } catch (e) {
      next(e);
    }
  });

  /** Earlier published versions of one service, newest first. */
  app.get("/admin/catalogue/versions", async (req, res, next) => {
    try {
      const who = await rateCaller(req, res);
      if (!who) return;
      if (!who.desk) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      const id = String(req.query.id || "").slice(0, 60);
      const snap = id ? await db.collection("serviceCatalogue").doc(id)
        .collection("versions").get() : { docs: [] };
      const versions = snap.docs.map((d) => d.data() || {})
        .sort((a, b) => (b.version || 0) - (a.version || 0));
      res.status(200).json({ ok: true, versions });
    } catch (e) {
      next(e);
    }
  });

  /** Creates a service as a draft, or changes its working copy. */
  app.post("/admin/catalogue/save", async (req, res, next) => {
    try {
      const who = await rateCaller(req, res);
      if (!who) return;
      const body = req.body || {};
      const id = String(body.id || "").slice(0, 60);
      if (!who.has(id ? "rates.edit" : "rates.add")) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      const v = who.sc.validateContent(body);
      if (!v.ok) {
        res.status(400).json({ error: v.error });
        return;
      }
      const col = db.collection("serviceCatalogue");
      const ref = id ? col.doc(id) : col.doc();
      const now = new Date().toISOString();
      const out = await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        if (id && !snap.exists) return { status: 404, error: "Not found." };
        const doc = snap.exists ? snap.data() || {} : {};
        if (doc.archived) {
          return { status: 400, error: "Restore the service first." };
        }
        // Two services with one name in one category would be sold as
        // each other.
        if (!id) {
          const same = await tx.get(col.where("nameKey", "==",
            `${v.content.category}|${v.content.name.toLowerCase()}`));
          if (!same.empty) {
            return { status: 400, error:
              "A service with this name is already in this category." };
          }
        }
        const prevFiles = (doc.draft || doc.live || {}).files || [];
        const draft = { ...v.content, files: prevFiles };
        const history = [...(doc.history || []), who.sc.historyEntry(
          id ? "Draft changed" : "Created", who.name, now)].slice(-80);
        const write = {
          draft, draftStatus: "draft", returnNote: "",
          nameKey: `${v.content.category}|${v.content.name.toLowerCase()}`,
          updatedAt: now, updatedBy: who.name, history,
          ...(id ? {} : { createdAt: now, createdBy: who.email,
            createdByName: who.name, sourceDept: who.department,
            version: 0, archived: false, live: null }),
        };
        tx.set(ref, write, { merge: true });
        rateLog(tx, who, id ? "draft changed" : "created", v.content.name);
        return { status: 200 };
      });
      if (out.status !== 200) {
        res.status(out.status).json({ error: out.error });
        return;
      }
      res.status(200).json({ ok: true, id: ref.id });
    } catch (e) {
      next(e);
    }
  });

  /** Submit, approve, send back, publish, archive or restore. */
  app.post("/admin/catalogue/action", async (req, res, next) => {
    try {
      const who = await rateCaller(req, res);
      if (!who) return;
      const body = req.body || {};
      const id = String(body.id || "").slice(0, 60);
      const action = String(body.action || "");
      const note = who.sc.clip(body.note, 300);
      if (!id) {
        res.status(400).json({ error: "Choose a service." });
        return;
      }
      const ref = db.collection("serviceCatalogue").doc(id);
      const now = new Date().toISOString();
      const out = await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        if (!snap.exists) return { status: 404, error: "Not found." };
        const doc = snap.data() || {};
        const t = who.sc.transition(doc, action, who.has);
        if (!t.ok) return { status: t.status, error: t.error };
        const history = [...(doc.history || []),
          who.sc.historyEntry(t.what, who.name, now, note)].slice(-80);
        const write = { history, updatedAt: now, updatedBy: who.name };
        if (t.draftStatus) {
          write.draftStatus = t.draftStatus;
          write.returnNote = t.draftStatus === "returned" ? note : "";
          if (t.draftStatus === "submitted") {
            write.submittedBy = who.name;
            write.submittedAt = now;
          }
          if (t.draftStatus === "approved") {
            write.approvedBy = who.name;
            write.approvedAt = now;
          }
        }
        if (t.publish) {
          const version = (doc.version || 0) + 1;
          if (doc.live) {
            tx.set(ref.collection("versions").doc(`v${doc.version || 1}`), {
              version: doc.version || 1, content: doc.live,
              publishedAt: doc.publishedAt || "",
              publishedBy: doc.publishedBy || "",
              replacedAt: now, replacedBy: who.name });
          }
          write.live = doc.draft;
          write.draft = null;
          write.draftStatus = "none";
          write.version = version;
          write.publishedAt = now;
          write.publishedBy = who.name;
        }
        if (typeof t.archived === "boolean") write.archived = t.archived;
        tx.set(ref, write, { merge: true });
        rateLog(tx, who, t.what.toLowerCase(),
          (doc.draft || doc.live || {}).name || id);
        return { status: 200 };
      });
      if (out.status !== 200) {
        res.status(out.status).json({ error: out.error });
        return;
      }
      res.status(200).json({ ok: true });
    } catch (e) {
      next(e);
    }
  });

  /** Attaches a PDF or picture to the working copy of a service. */
  app.post("/admin/catalogue/file", async (req, res, next) => {
    try {
      const who = await rateCaller(req, res);
      if (!who) return;
      if (!who.has("rates.upload")) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      const body = req.body || {};
      const id = String(body.id || "").slice(0, 60);
      const ref = db.collection("serviceCatalogue").doc(id || "-");
      const now = new Date().toISOString();
      const removeId = String(body.removeFileId || "").slice(0, 40);
      const v = removeId ? null : who.sc.validateFile(body);
      if (v && !v.ok) {
        res.status(400).json({ error: v.error });
        return;
      }
      const out = await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        if (!snap.exists) return { status: 404, error: "Not found." };
        const doc = snap.data() || {};
        if (doc.archived) {
          return { status: 400, error: "Restore the service first." };
        }
        // A file goes on the working copy. A published service with no
        // working copy gets one, so the change is approved like a rate.
        const base = doc.draft || doc.live || {};
        let files = [...(base.files || [])];
        let what;
        if (removeId) {
          files = files.filter((f) => f.id !== removeId);
          what = "File removed";
        } else {
          if (files.length >= who.sc.MAX_FILES) {
            return { status: 400, error:
              `At most ${who.sc.MAX_FILES} files on one service.` };
          }
          files.push({ ...v.file, uploadedBy: who.name, uploadedAt: now });
          tx.set(ref.collection("files").doc(v.file.id), {
            data: v.dataUri, name: v.file.name, mime: v.file.mime });
          what = `File added: ${v.file.name}`;
        }
        tx.set(ref, {
          draft: { ...base, files },
          draftStatus: doc.draft ? (doc.draftStatus || "draft") : "draft",
          updatedAt: now, updatedBy: who.name,
          history: [...(doc.history || []),
            who.sc.historyEntry(what, who.name, now)].slice(-80),
        }, { merge: true });
        return { status: 200 };
      });
      if (out.status !== 200) {
        res.status(out.status).json({ error: out.error });
        return;
      }
      res.status(200).json({ ok: true });
    } catch (e) {
      next(e);
    }
  });

  /** The CEO's one press: stamp a department on every lead without one. */
  app.post("/admin/leads/stamp-departments", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req, ["crm.view", "bookings.view"]);
      if (!gate.ok || !SUPER_ADMINS.includes(gate.email)) {
        res.status(gate.ok ? 403 : gate.status).json({
          error: gate.ok ? "not authorised" : gate.error });
        return;
      }
      const { stampLeadDepartments } = require("../functions/lead-dept.js");
      res.status(200).json({ ok: true, ...(await stampLeadDepartments(db)) });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Lead ownership: claim, release, reassign. One owner at a time,
   * decided in a transaction (functions/lead-ownership.js).
   */
  app.post("/admin/leads/ownership", async (req, res, next) => {
    try {
      const b = req.body || {};
      const collection = String(b.collection || "");
      const gate = await requireStaff(req,
        collection === "bookings" ? "bookings.update" : "crm.edit");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const lo = require("../functions/lead-ownership.js");
      const staff = (await db.collection("staff").doc(gate.email).get())
        .data() || null;
      const who = lo.leadCaller(gate.email, staff);
      const args = { collection, id: String(b.id || ""), who };
      let out;
      if (b.action === "claim") out = await lo.claimLead(db, args);
      else if (b.action === "release") {
        out = await lo.releaseLead(db, { ...args, reason: b.reason });
      } else if (b.action === "reassign") {
        out = await lo.reassignLead(db,
          { ...args, to: b.to, reason: b.reason });
      } else out = { ok: false, status: 400, error: "unknown action" };
      if (!out.ok) {
        res.status(out.status).json({ error: out.error });
        return;
      }
      res.status(200).json(out);
    } catch (e) {
      next(e);
    }
  });

  /**
   * A full copy of the database for the CEO to keep before a change,
   * as one JSON file (functions/backup-file.js), with the count of each
   * collection so the copy can be checked against `?counts=1`
   * afterwards. Read-only; nothing is written but the activity line and,
   * for the automatic copies, how many records were read for it today.
   */
  app.get("/admin/backup", async (req, res, next) => {
    let read = 0;
    try {
      const gate = await requireStaff(req, "users.manage");
      if (!gate.ok || !SUPER_ADMINS.includes(gate.email)) {
        res.status(gate.ok ? 403 : gate.status).json({
          error: gate.ok ? "not authorised" : gate.error });
        return;
      }
      const at = new Date().toISOString();
      if (req.query.counts === "1") {
        // eslint-disable-next-line global-require
        const { countCollections } = require("../functions/live-facts.js");
        // eslint-disable-next-line global-require
        const { NESTED } = require("../functions/backup-file.js");
        const { counts, total } = await countCollections(db, { nested: NESTED });
        res.status(200).json({ ok: true, at, counts, total });
        return;
      }
      res.status(200);
      res.setHeader("Content-Type", "application/json; charset=utf-8");
      res.setHeader("Content-Disposition",
        `attachment; filename="mavensfly-backup-${at.slice(0, 10)}.json"`);
      // Packed on the way when the browser can unpack it: the file holds
      // every attachment, and it may be on its way to a phone.
      const out = /\bgzip\b/.test(req.headers["accept-encoding"] || "")
        ? zlib.createGzip() : res;
      if (out !== res) {
        res.setHeader("Content-Encoding", "gzip");
        out.pipe(res);
      }
      // Nobody listening any more: stop reading the database.
      const closed = new AbortController();
      res.on("close", () => closed.abort());
      // eslint-disable-next-line global-require
      const { writeBackup } = require("../functions/backup-file.js");
      const { records, counts, oneMoment } = await writeBackup(db, async (text) => {
        closed.signal.throwIfAborted();
        if (!out.write(text)) {
          await once(out, "drain", { signal: closed.signal });
        }
      }, { at, by: gate.email, onPage: (n) => { read += n; } });
      out.end();
      log.info("full backup downloaded", { records, oneMoment });
      await db.collection("activity").doc().set({ user: gate.email,
        action: "Full backup downloaded",
        detail: `${records} documents in ${Object.keys(counts).filter((n) =>
          counts[n] && !n.startsWith("nested.")).length} collections`,
        at, module: "settings" });
    } catch (e) {
      // A file cut short does not parse, so the console refuses it.
      if (res.headersSent) res.destroy();
      else next(e);
    } finally {
      // The CEO's own copy is never refused, but it is paid from the same
      // day as the next night's (functions/offsite-backup.js).
      if (read) {
        // eslint-disable-next-line global-require
        const { spend } = require("../functions/offsite-backup.js");
        await spend(db, read).catch((e) =>
          log.error("backup reads not noted", { error: String(e) }));
      }
    }
  });

  /**
   * Invoices and confirmed bookings saved before the department walls
   * may carry no department (functions/record-dept.js). The CEO reads
   * what would be set, then asks for it; only a missing department is
   * written.
   */
  app.post("/admin/records/stamp-departments", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req, ["users.manage", "bookings.view"]);
      if (!gate.ok || !SUPER_ADMINS.includes(gate.email)) {
        res.status(gate.ok ? 403 : gate.status).json({
          error: gate.ok ? "not authorised" : gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const rd = require("../functions/record-dept.js");
      const plan = await rd.planRecordDepartments(db);
      let stamped = 0;
      if (req.body && req.body.apply === true) {
        stamped = await rd.applyRecordDepartments(db, plan);
        if (stamped) {
          await db.collection("activity").doc().set({ user: gate.email,
            action: "Older invoices and bookings given their department",
            detail: `${stamped} record(s)`, at: new Date().toISOString(),
            module: "settings" });
        }
      }
      res.status(200).json({ ok: true, stamped, looked: plan.looked,
        set: plan.set.slice(0, 300), setCount: plan.set.length,
        left: plan.left.slice(0, 300), leftCount: plan.left.length });
    } catch (e) {
      next(e);
    }
  });

  // ── Brochure library: PDFs and posters Sales sends to customers ──
  const brochureCaller = async (req, res) => {
    const who = await rateCaller(req, res);
    if (!who) return null;
    const bl = require("../functions/brochure-library.js");
    const owner = SUPER_ADMINS.includes(who.email);
    const staff = owner ? null
      : ((await db.collection("staff").doc(who.email).get()).data() || {});
    who.bl = bl;
    who.canUpload = bl.canUpload({ owner, staff });
    return who;
  };

  /** Every brochure, newest first, for any desk that opens the catalogue. */
  app.get("/admin/catalogue/brochures", async (req, res, next) => {
    try {
      const who = await brochureCaller(req, res);
      if (!who) return;
      const snap = await db.collection("catalogueBrochures")
        .where("complete", "==", true).get();
      const items = snap.docs
        .map((d) => who.bl.publicBrochure(d.id, d.data()))
        .sort((a, b) => b.uploadedAt.localeCompare(a.uploadedAt));
      res.status(200).json({ ok: true, items, canUpload: who.canUpload,
        categories: who.bl.CATEGORIES, maxBytes: who.bl.MAX_BYTES,
        partChars: who.bl.PART_CHARS });
    } catch (e) {
      next(e);
    }
  });

  /** One part of a brochure's bytes. */
  app.get("/admin/catalogue/brochures/part", async (req, res, next) => {
    try {
      const who = await brochureCaller(req, res);
      if (!who) return;
      const id = String(req.query.id || "").slice(0, 40);
      const n = Number(req.query.n);
      const ref = db.collection("catalogueBrochures").doc(id || "-");
      const doc = (await ref.get()).data();
      const part = doc && doc.complete && Number.isInteger(n)
        ? (await ref.collection("parts").doc(String(n)).get()).data() : null;
      if (!part) {
        res.status(404).json({ error: "Not found." });
        return;
      }
      res.status(200).json({ ok: true, data: part.data });
    } catch (e) {
      next(e);
    }
  });

  /** Adds a brochure (start, then its parts) or removes one. */
  app.post("/admin/catalogue/brochures", async (req, res, next) => {
    try {
      const who = await brochureCaller(req, res);
      if (!who) return;
      if (!who.canUpload) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      const body = req.body || {};
      const action = String(body.action || "");
      const col = db.collection("catalogueBrochures");
      const now = new Date().toISOString();
      const log = (what, name) => db.collection("activity").doc().set({
        user: who.email, action: `Brochure library: ${what}`, detail: name,
        at: now, module: "rates" });
      if (action === "start") {
        const v = who.bl.validateStart(body);
        if (!v.ok) {
          res.status(400).json({ error: v.error });
          return;
        }
        await col.doc(v.id).set({ ...v.record, uploadedBy: who.name,
          uploadedByEmail: who.email, uploadedDept: who.department,
          uploadedAt: now });
        res.status(200).json({ ok: true, id: v.id, parts: v.record.parts });
        return;
      }
      const id = String(body.id || "").slice(0, 40);
      const ref = col.doc(id || "-");
      const doc = (await ref.get()).data();
      if (action === "part") {
        const v = who.bl.validatePart(doc, body);
        if (!v.ok) {
          res.status(400).json({ error: v.error });
          return;
        }
        await ref.collection("parts").doc(String(v.n)).set({ data: v.data });
        if (v.last) {
          const have = (await ref.collection("parts").get()).size;
          if (have !== doc.parts) {
            res.status(400).json({
              error: "The upload was interrupted. Try again." });
            return;
          }
          await ref.set({ complete: true }, { merge: true });
          await log("added", doc.title);
        }
        res.status(200).json({ ok: true, complete: v.last });
        return;
      }
      if (action === "remove") {
        if (!doc) {
          res.status(404).json({ error: "Not found." });
          return;
        }
        const parts = await ref.collection("parts").get();
        const batch = db.batch();
        parts.docs.forEach((d) => batch.delete(d.ref));
        batch.delete(ref);
        await batch.commit();
        await log("removed", doc.title);
        res.status(200).json({ ok: true });
        return;
      }
      res.status(400).json({ error: "Unknown action." });
    } catch (e) {
      next(e);
    }
  });

  /** The bytes of one attached file. */
  app.get("/admin/catalogue/file", async (req, res, next) => {
    try {
      const who = await rateCaller(req, res);
      if (!who) return;
      const id = String(req.query.id || "").slice(0, 60);
      const fileId = String(req.query.fileId || "").slice(0, 40);
      const ref = db.collection("serviceCatalogue").doc(id || "-");
      const doc = (await ref.get()).data();
      // A selling desk opens only what is on the published copy.
      const onLive = !!doc && !doc.archived &&
        ((doc.live || {}).files || []).some((f) => f.id === fileId);
      const onDraft = !!doc &&
        ((doc.draft || {}).files || []).some((f) => f.id === fileId);
      if (!(onLive || (who.desk && (onDraft || doc)))) {
        res.status(404).json({ error: "Not found." });
        return;
      }
      const blob = (await ref.collection("files").doc(fileId || "-").get())
        .data();
      if (!blob) {
        res.status(404).json({ error: "Not found." });
        return;
      }
      res.status(200).json({ ok: true, dataUri: blob.data, name: blob.name,
        mime: blob.mime });
    } catch (e) {
      next(e);
    }
  });

  /*
   * Payments submitted for verification, and the status of a
   * transaction (functions/payment-submissions.js). `paymentSubmissions`
   * and `transactionRecon` are opened by no Firestore rule.
   */
  const payCaller = async (req, res, perms) => {
    const gate = await requireStaffAny(req, perms);
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    const owner = SUPER_ADMINS.includes(gate.email);
    const staff = owner ? { name: "CEO", department: "super" }
      : ((await db.collection("staff").doc(gate.email).get()).data() || {});
    const accounts = owner || worksAccounts(staff);
    const manager = staff.role === "systemAdmin";
    const costs = owner || (accounts &&
      (await requireStaff(req, "accounts.costing")).ok);
    return { email: gate.email, name: String(staff.name || gate.email),
      department: String(staff.department || ""), owner, accounts, manager,
      // Profit: the CEO, and whoever the CEO ticked by name. No
      // department or role carries it (owner decision 2026-12-17).
      see: { finance: accounts || manager, costs,
        profit: owner || (staff.perms || {})["accounts.profit"] === true } };
  };
  const invoiceByNumber = async (number) => {
    const n = String(number || "").slice(0, 80);
    if (!n) return null;
    const snap = await db.collection("invoices").doc(n).get();
    return snap.exists ? { id: snap.id, ...(snap.data() || {}) } : null;
  };
  const subsOf = async (invoice) =>
    (await db.collection("paymentSubmissions")
      .where("invoice", "==", invoice).get())
      .docs.map((d) => ({ id: d.id, ...(d.data() || {}) }));
  const txnsOf = async (invoiceId) =>
    (await db.collection("finTxns").where("invoiceId", "==", invoiceId).get())
      .docs.map((d) => d.data() || {});
  // An invoice is its department's and its maker's, as in the rules
  // (canSeeInvoiceDoc); Accounts, the CEO and a manager see every one.
  const seesInvoice = (who, i) => !!i && (who.see.finance ||
    (!!i.dept && i.dept === who.department) ||
    String(i.createdBy || "").toLowerCase() === who.email);
  // A selling desk sees its own submissions and its department's.
  const mine = (who, s) => who.see.finance || s.submittedBy === who.email ||
    (!!s.dept && s.dept === who.department);

  /** Sales hands in a payment. Nothing is posted. */
  app.post("/admin/payments/submit", async (req, res, next) => {
    try {
      const who = await payCaller(req, res,
        ["invoices.create", "invoices.edit", "accounts.post"]);
      if (!who) return;
      // eslint-disable-next-line global-require
      const ps = require("../functions/payment-submissions.js");
      const found = await invoiceByNumber((req.body || {}).invoice);
      // Another department's invoice is "not there".
      const invoice = seesInvoice(who, found) ? found : null;
      const subs = invoice ? await subsOf(invoice.id) : [];
      const pendingPkr = subs
        .filter((s) => s.status === "pending" || s.status === "evidence")
        .reduce((a, s) => a + Number(s.amountPkr), 0);
      const v = ps.validateSubmission(req.body, invoice, pendingPkr, pkToday());
      if (!v.ok) {
        res.status(400).json({ error: v.error });
        return;
      }
      // The same reference twice on one invoice is the same payment.
      if (v.value.reference && subs.some((s) => s.status !== "rejected" &&
          s.reference === v.value.reference)) {
        res.status(400).json({ error:
          "A payment with this reference is already submitted on this invoice." });
        return;
      }
      const id = ps.newSubmissionId();
      const now = new Date().toISOString();
      const ref = db.collection("paymentSubmissions").doc(id);
      const batch = db.batch();
      batch.set(ref, { ...v.value, invoice: invoice.id,
        customer: String(invoice.customerName || ""),
        status: "pending", submittedBy: who.email, submittedByName: who.name,
        dept: who.department, submittedAt: now,
        receiptName: v.receipt ? v.receipt.name : "",
        history: [{ what: "Payment submitted", by: who.name, at: now }] });
      if (v.receipt) {
        batch.set(ref.collection("files").doc("receipt"), {
          data: v.receipt.dataUri, name: v.receipt.name, mime: v.receipt.mime });
      }
      // Accounts hear about it at once (the bell, and a desktop alert).
      batch.set(db.collection("notifications").doc(), {
        title: "Payment waiting to verify",
        body: `PKR ${Number(v.value.amountPkr).toLocaleString("en-PK")} on ${invoice.id} (${String(invoice.customerName || "")}), submitted by ${who.name}.`,
        type: "payment", event: "payment.submitted", priority: "high",
        dept: "accounts", toEmail: "", byEmail: who.email, at: now,
        readBy: [], refPath: `invoices/${invoice.id}` });
      batch.set(db.collection("activity").doc(), { user: who.email,
        action: "Payment submitted for verification",
        detail: `${invoice.id} PKR ${v.value.amountPkr} (${id})`,
        at: now, module: "payments" });
      await batch.commit();
      res.status(200).json({ ok: true, id });
    } catch (e) {
      next(e);
    }
  });

  /** Submissions: of one invoice, or everything still to decide. */
  app.get("/admin/payments", async (req, res, next) => {
    try {
      const who = await payCaller(req, res,
        ["invoices.view", "accounts.view"]);
      if (!who) return;
      // eslint-disable-next-line global-require
      const ps = require("../functions/payment-submissions.js");
      const invoice = String(req.query.invoice || "").slice(0, 80);
      const snap = invoice
        ? await db.collection("paymentSubmissions")
          .where("invoice", "==", invoice).get()
        : await db.collection("paymentSubmissions").get();
      const open = String(req.query.open || "") === "1";
      const payments = snap.docs
        .map((d) => ps.publicSubmission(d.id, d.data() || {}))
        .filter((s) => mine(who, s))
        .filter((s) => !open || s.status === "pending" ||
          s.status === "evidence")
        .sort((a, b) => b.submittedAt.localeCompare(a.submittedAt));
      res.status(200).json({ ok: true, payments,
        canVerify: who.accounts });
    } catch (e) {
      next(e);
    }
  });

  /** The receipt attached to a submission. */
  app.get("/admin/payments/receipt", async (req, res, next) => {
    try {
      const who = await payCaller(req, res,
        ["invoices.view", "accounts.view"]);
      if (!who) return;
      const id = String(req.query.id || "").slice(0, 40);
      const ref = db.collection("paymentSubmissions").doc(id || "-");
      const sub = (await ref.get()).data();
      const blob = sub && mine(who, sub)
        ? (await ref.collection("files").doc("receipt").get()).data() : null;
      if (!blob) {
        res.status(404).json({ error: "Not found." });
        return;
      }
      res.status(200).json({ ok: true, dataUri: blob.data, name: blob.name,
        mime: blob.mime });
    } catch (e) {
      next(e);
    }
  });

  /** The submitter answers a request for more evidence. */
  app.post("/admin/payments/evidence", async (req, res, next) => {
    try {
      const who = await payCaller(req, res,
        ["invoices.create", "invoices.edit", "accounts.post"]);
      if (!who) return;
      // eslint-disable-next-line global-require
      const ps = require("../functions/payment-submissions.js");
      const id = String((req.body || {}).id || "").slice(0, 40);
      const ref = db.collection("paymentSubmissions").doc(id || "-");
      const sub = (await ref.get()).data();
      if (!sub || !mine(who, sub)) {
        res.status(404).json({ error: "Not found." });
        return;
      }
      if (sub.status !== "evidence") {
        res.status(400).json({ error: "No evidence was asked for." });
        return;
      }
      const r = ps.validateReceipt(req.body);
      if (!r.ok || !r.receipt) {
        res.status(400).json({ error: r.error || "Attach the receipt." });
        return;
      }
      const now = new Date().toISOString();
      const batch = db.batch();
      batch.set(ref.collection("files").doc("receipt"), {
        data: r.receipt.dataUri, name: r.receipt.name, mime: r.receipt.mime });
      batch.set(ref, { status: "pending", receiptName: r.receipt.name,
        history: [...(sub.history || []),
          { what: "Evidence added", by: who.name, at: now }] },
      { merge: true });
      await batch.commit();
      res.status(200).json({ ok: true });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Accounts verifies, rejects or asks for evidence. Verify succeeds
   * only when the ledger already holds the receipt voucher carrying
   * this submission's number; otherwise the answer is `needsPosting`
   * and the console posts the receipt first.
   */
  app.post("/admin/payments/decide", async (req, res, next) => {
    try {
      const who = await payCaller(req, res, ["accounts.post"]);
      if (!who) return;
      if (!who.accounts) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const ps = require("../functions/payment-submissions.js");
      const body = req.body || {};
      const id = String(body.id || "").slice(0, 40);
      const action = String(body.action || "");
      const note = ps.clip(body.note, 300);
      const ref = db.collection("paymentSubmissions").doc(id || "-");
      const now = new Date().toISOString();
      const out = await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        if (!snap.exists) return { status: 404, error: "Not found." };
        const sub = { id, ...(snap.data() || {}) };
        const d = ps.decide(sub, action, note);
        if (!d.ok) return { status: d.status, error: d.error };
        if (d.already) return { status: 200, body: { verified: true } };
        const write = { status: d.status, decidedBy: who.name,
          decidedByEmail: who.email, decidedAt: now, note,
          history: [...(sub.history || []), { what: d.what, by: who.name,
            at: now, ...(note ? { note } : {}) }] };
        if (action === "verify") {
          const txns = await txnsOf(sub.invoice);
          const voucher = ps.voucherFor(sub, txns);
          if (!voucher) return { status: 200, body: { needsPosting: true } };
          write.receiptNumber = String(voucher.refNo || "");
        }
        tx.set(ref, write, { merge: true });
        tx.set(db.collection("activity").doc(), { user: who.email,
          action: d.what, detail: `${sub.invoice} PKR ${sub.amountPkr} (${id})`,
          at: now, module: "payments" });
        if (sub.submittedBy && sub.submittedBy !== who.email) {
          tx.set(db.collection("notifications").doc(`pay_${id}_${d.status}`), {
            title: `${d.what}: ${sub.invoice}`,
            body: `Rs ${Number(sub.amountPkr).toLocaleString("en-US")} ` +
              `from ${sub.customer || "the customer"}` +
              `${note ? `. ${note}` : ""}`,
            type: "general", dept: "", toEmail: sub.submittedBy,
            byEmail: who.email, at: now, readBy: [],
            refPath: `invoices/${sub.invoice}` });
        }
        return { status: 200, body: { verified: action === "verify" } };
      });
      if (out.status !== 200) {
        res.status(out.status).json({ error: out.error });
        return;
      }
      res.status(200).json({ ok: true, ...out.body });
    } catch (e) {
      next(e);
    }
  });

  /** One transaction's badges, read from the records. */
  app.get("/admin/transaction-status", async (req, res, next) => {
    try {
      const who = await payCaller(req, res,
        ["invoices.view", "accounts.view", "bookings.view"]);
      if (!who) return;
      // eslint-disable-next-line global-require
      const ps = require("../functions/payment-submissions.js");
      const invoice = await invoiceByNumber(req.query.invoice);
      if (!seesInvoice(who, invoice) || invoice.kind === "receipt") {
        res.status(404).json({ error: "Not found." });
        return;
      }
      const [txns, subs, reconSnap] = await Promise.all([
        txnsOf(invoice.id), subsOf(invoice.id),
        db.collection("transactionRecon").doc(invoice.id).get()]);
      const status = await ps.statusWithApplied(db, invoice, txns, subs,
        reconSnap.exists ? reconSnap.data() : null, who.see);
      if (status.vendors) {
        const names = {};
        await Promise.all([...new Set(status.vendors.map((v) => v.partyId))]
          .filter(Boolean).map(async (pid) => {
            names[pid] = String(((await db.collection("parties").doc(pid)
              .get()).data() || {}).name || "");
          }));
        status.vendors.forEach((v) => { v.vendor = names[v.partyId] || ""; });
      }
      res.status(200).json({ ok: true, status,
        payments: subs.filter((s) => mine(who, s))
          .map((s) => ps.publicSubmission(s.id, s))
          .sort((a, b) => b.submittedAt.localeCompare(a.submittedAt)),
        can: { verify: who.accounts, reconcile: who.accounts,
          submit: true } });
    } catch (e) {
      next(e);
    }
  });

  /** Accounts marks a transaction reconciled, or records an exception. */
  app.post("/admin/transaction-reconcile", async (req, res, next) => {
    try {
      const who = await payCaller(req, res, ["accounts.post"]);
      if (!who) return;
      if (!who.accounts) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const ps = require("../functions/payment-submissions.js");
      const body = req.body || {};
      const invoice = await invoiceByNumber(body.invoice);
      const action = String(body.action || "");
      const note = ps.clip(body.note, 300);
      if (!invoice || !["reconcile", "exception", "reopen"].includes(action)) {
        res.status(400).json({ error: "Choose the invoice and the action." });
        return;
      }
      if (action === "exception" && !note) {
        res.status(400).json({ error: "Say what does not match." });
        return;
      }
      if (action === "reconcile") {
        const [txns, subs] = await Promise.all([
          txnsOf(invoice.id), subsOf(invoice.id)]);
        const st = await ps.statusWithApplied(db, invoice, txns, subs, null,
          { finance: true, costs: false });
        const blocking = st.problems.filter((p) =>
          !p.startsWith("No vendor cost"));
        if (blocking.length) {
          res.status(400).json({ error:
            `Cannot reconcile yet. ${blocking.join(" ")}` });
          return;
        }
      }
      const now = new Date().toISOString();
      const ref = db.collection("transactionRecon").doc(invoice.id);
      const prev = (await ref.get()).data() || {};
      const status = action === "reconcile" ? "reconciled"
        : action === "exception" ? "exception" : "open";
      const batch = db.batch();
      batch.set(ref, { status, by: who.name, byEmail: who.email, at: now, note,
        history: [...(prev.history || []), { status, by: who.name, at: now,
          ...(note ? { note } : {}) }].slice(-60) });
      batch.set(db.collection("activity").doc(), { user: who.email,
        action: `Reconciliation: ${status}`, detail: invoice.id, at: now,
        module: "payments" });
      await batch.commit();
      res.status(200).json({ ok: true });
    } catch (e) {
      next(e);
    }
  });

  /*
   * One quotation and what came from it (functions/quotation-link.js):
   * badges for the list, the detail page, the vendor costs Operations
   * enters and the conversion figures. `quotationCosts` is opened by no
   * Firestore rule.
   */
  const OPS_DESKS = ["operations", "umrah", "visas", "hotels", "ticketing",
    "groupTickets", "transport", "tours"];
  /*
   * A whole-collection read for a list screen, shared: several people
   * opening the same screen within a few seconds are served by one
   * read instead of one each. Memory and Firestore load stay flat when
   * the office opens at once. Never used where a posting decides.
   */
  const scans = new Map();
  const sharedScan = (name, ttlMs = 3000) => {
    const hit = scans.get(name);
    if (hit && Date.now() - hit.at < ttlMs) return hit.promise;
    const promise = db.collection(name).get();
    scans.set(name, { at: Date.now(), promise });
    promise.catch(() => scans.delete(name));
    return promise;
  };

  const linkCaller = async (req, res, perms) => {
    const who = await payCaller(req, res, perms || ["quotations.view",
      "quotations.manage", "invoices.view", "accounts.view", "bookings.view"]);
    if (!who) return null;
    who.opsDesk = OPS_DESKS.includes(who.department);
    who.see.ops = who.see.finance || who.opsDesk;
    // What a vendor charges us is entered and read by Accounts and
    // the CEO only (owner decision 2026-12-12); Operations desks keep
    // the work list, without the costs.
    // 2026-12-16: the Operations manager enters them too. Posting
    // to the vendor ledger stays with Accounts.
    who.opsManager = who.department === "operations" &&
      (((await db.collection("staff").doc(who.email).get()).data() || {})
        .role === "deptAdmin");
    // 2026-12-18: no role carries it. The CEO, Accounts, and what the
    // CEO granted this login by name (staff.costAccess).
    who.cost = costAccessOf(who.owner ? null
      : (await db.collection("staff").doc(who.email).get()).data(),
    who.owner);
    who.see.vendorCost = who.cost.view;
    // What the customer pays is not an Operations figure: a booking
    // carries no amounts, and neither does this for a desk that may
    // not read invoices.
    who.see.money = who.see.finance || !who.opsDesk ||
      (await requireStaff(req, "invoices.view")).ok;
    // A selling desk opens its own quotations; the others open all.
    who.sees = (q) => who.see.ops ||
      String(q.preparedBy || "") === who.name;
    return who;
  };
  const whereIn = async (col, field, values) => {
    const out = [];
    for (let i = 0; i < values.length; i += 30) {
      // eslint-disable-next-line no-await-in-loop
      const snap = await db.collection(col)
        .where(field, "in", values.slice(i, i + 30)).get();
      for (const d of snap.docs) out.push({ id: d.id, ...(d.data() || {}) });
    }
    return out;
  };
  // An invoice's document id is not its number.
  const invNo = (i) => String(i.doc.number || i.doc.id);
  /** Everything linked to these quotation numbers, grouped by number. */
  const linkedTo = async (numbers, who) => {
    // eslint-disable-next-line global-require
    const ps = require("../functions/payment-submissions.js");
    const quotes = (await Promise.all(numbers.map((n) =>
      db.collection("quotations").doc(n).get())))
      .filter((s) => s.exists)
      .map((s) => ({ number: s.id, ...(s.data() || {}) }))
      .filter((q) => who.sees(q));
    const mine = quotes.map((q) => q.number);
    if (!mine.length) return [];
    const invoices = (await whereIn("invoices", "quotationNumber", mine))
      .filter((i) => i.kind !== "receipt");
    const ids = invoices.map((i) => i.id);
    const [txns, subs, recons, costs, bookings] = await Promise.all([
      whereIn("finTxns", "invoiceId", ids),
      whereIn("paymentSubmissions", "invoice", ids),
      Promise.all(ids.map(async (id) => {
        const s = await db.collection("transactionRecon").doc(id).get();
        return s.exists ? { invoice: id, ...(s.data() || {}) } : null;
      })),
      who.see.vendorCost ? whereIn("quotationCosts", "quotation", mine) : [],
      whereIn("quotationBookings", "quotationNo", mine),
    ]);
    return quotes.map((q) => {
      const inv = invoices.filter((i) => i.quotationNumber === q.number)
        .sort((a, b) => String(a.createdAt || "")
          .localeCompare(String(b.createdAt || "")))
        .map((i) => {
          const t = txns.filter((x) => x.invoiceId === i.id);
          const s = subs.filter((x) => x.invoice === i.id);
          const recon = recons.find((r) => r && r.invoice === i.id) || null;
          return { doc: i, txns: t, subs: s, recon,
            status: ps.transactionStatus(i, t, s, recon, who.see) };
        });
      return { q, invoices: inv,
        costs: costs.filter((c) => c.quotation === q.number),
        booking: bookings.find((b) => b.quotationNo === q.number) || null };
    });
  };

  /** Badges for the rows of the quotation list. */
  app.get("/admin/quotation-badges", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res);
      if (!who) return;
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      const numbers = [...new Set(String(req.query.numbers || "").split(",")
        .map((n) => n.trim()).filter((n) => n && n.length <= 80 &&
          !n.includes("/")))].slice(0, 120);
      const badges = {};
      for (const l of await linkedTo(numbers, who)) {
        badges[l.q.number] = { ...ql.quotationBadges(l.q, l.invoices, l.costs,
          l.booking, who.see),
        invoiceNumber: l.invoices.length ? invNo(l.invoices[0]) : "" };
      }
      res.status(200).json({ ok: true, badges });
    } catch (e) {
      next(e);
    }
  });

  /**
   * The confirmed quotations Operations and Accounts work on: newest
   * first, each with its badges. A selling desk is refused; its own
   * quotations are on its Quotations list.
   */
  app.get("/admin/quotation-work", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res, ["bookings.view",
        "bookings.update", "accounts.view", "accounts.post"]);
      if (!who) return;
      if (!who.see.ops) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      const snap = await db.collection("quotations").where("status", "in",
        ["Confirmed", "Partially Paid", "Fully Paid", "Paid Closed"]).get();
      const rows = snap.docs.map((d) => ({ number: d.id, ...(d.data() || {}) }))
        .filter((q) => q.isTest !== true)
        .sort((a, b) => String(b.date || "").localeCompare(String(a.date || "")))
        .slice(0, 200);
      const linked = await linkedTo(rows.map((q) => q.number), who);
      // eslint-disable-next-line global-require
      const qn = require("../functions/quotation-native.js");
      // Every line of the quotation with the costs entered on it.
      const costing = (l) => {
        const lines = ql.quotationLines(qn.explodeServices(
          (l.q.quotation && typeof l.q.quotation === "object")
            ? l.q.quotation : {}));
        const live = l.costs.filter((c) => c.status !== "withdrawn");
        const keys = new Set(lines.map((x) => x.key));
        return { lines: lines.map((x) => ({ ...x,
          costs: live.filter((c) => c.lineKey === x.key)
            .map((c) => ql.publicCost(c.id, c)) })),
        otherCosts: live.filter((c) => !keys.has(c.lineKey))
          .map((c) => ql.publicCost(c.id, c)) };
      };
      res.status(200).json({ ok: true, canEnterCost: who.cost.add,
        rows: linked.map((l) => ({
        ...(who.see.vendorCost ? costing(l) : {}),
        number: l.q.number, customer: String(l.q.customer || ""),
        type: String(l.q.type || ""), date: String(l.q.date || "").slice(0, 10),
        preparedBy: String(l.q.preparedBy || ""),
        takeOff: String(((l.q.quotation || {}).trip || {}).takeOff || ""),
        invoiceNumber: l.invoices.length ? invNo(l.invoices[0]) : "",
        badges: ql.quotationBadges(l.q, l.invoices, l.costs, l.booking,
          who.see) })) });
    } catch (e) {
      next(e);
    }
  });

  /**
   * What each confirmed quotation earned: invoiced against the vendor
   * bills posted. For the CEO, and Accounts with costing; everyone else
   * is refused, since this is the margin.
   */
  /**
   * Invoices made from a quotation before the link was stored say so
   * only in their note. This finds them and, when asked, stores the
   * link, so profit and progress count them. The CEO, or Accounts
   * with costing. Never a second invoice on one quotation.
   */
  app.post("/admin/quotation-backfill", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res, ["accounts.costing"]);
      if (!who) return;
      if (!who.see.costs) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      const all = (await db.collection("invoices").get()).docs
        .map((d) => ({ id: d.id, ...(d.data() || {}) }));
      const taken = new Set(all
        .filter((i) => i.quotationNumber && i.status !== "cancelled" &&
          (i.kind || "invoice") === "invoice")
        .map((i) => i.quotationNumber));
      const found = [];
      const skipped = [];
      for (const i of all) {
        if (i.quotationNumber || (i.kind || "invoice") !== "invoice") continue;
        const q = ql.quotationFromNote(i.notes);
        if (!q) continue;
        const number = String(i.number || i.id);
        // eslint-disable-next-line no-await-in-loop
        const exists = (await db.collection("quotations").doc(q).get()).exists;
        if (!exists) skipped.push({ invoice: number, quotation: q,
          why: "The quotation is not in the system." });
        else if (i.status !== "cancelled" && taken.has(q)) {
          skipped.push({ invoice: number, quotation: q,
            why: "The quotation already has an invoice." });
        } else {
          if (i.status !== "cancelled") taken.add(q);
          found.push({ id: i.id, invoice: number, quotation: q });
        }
      }
      let linked = 0;
      if (req.body && req.body.apply === true) {
        const now = new Date().toISOString();
        for (let k = 0; k < found.length; k += 200) {
          const batch = db.batch();
          for (const f of found.slice(k, k + 200)) {
            batch.set(db.collection("invoices").doc(f.id),
              { quotationNumber: f.quotation }, { merge: true });
            linked += 1;
          }
          // eslint-disable-next-line no-await-in-loop
          await batch.commit();
        }
        if (linked) {
          await db.collection("activity").doc().set({ user: who.email,
            action: "Older invoices linked to their quotations",
            detail: `${linked} invoice(s)`, at: now, module: "quotations" });
        }
      }
      res.status(200).json({ ok: true, linked,
        found: found.map(({ invoice, quotation }) => ({ invoice, quotation })),
        skipped });
    } catch (e) {
      next(e);
    }
  });

  /**
   * Erases all leads, bookings, quotations and the invoices, receipts
   * and ledger entries (functions/erase-data.js). The CEO only, never a
   * staff permission, and only with the word typed. It cannot be undone.
   */
  app.post("/admin/erase-trading-data", async (req, res, next) => {
    try {
      const gate = await requireStaff(req, "users.manage");
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      if (!SUPER_ADMINS.includes(gate.email)) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const er = require("../functions/erase-data.js");
      if (String((req.body || {}).confirm || "") !== er.CONFIRM_WORD) {
        res.status(400).json({ error: `Type ${er.CONFIRM_WORD} to confirm.` });
        return;
      }
      const restartNumbers = (req.body || {}).restartNumbers === true;
      const erased = await er.eraseTradingData(db, { restartNumbers });
      const total = Object.values(erased).reduce((a, b) => a + b, 0);
      await db.collection("activity").doc().set({ user: gate.email,
        action: "All leads, bookings, quotations and money records erased",
        detail: Object.entries(erased).filter(([, n]) => n > 0)
          .map(([k, n]) => `${k}: ${n}`).join(", ") || "nothing to erase",
        ...(restartNumbers ? { note: "Document numbers restarted" } : {}),
        at: new Date().toISOString(), module: "system" });
      res.status(200).json({ ok: true, erased, total });
    } catch (e) {
      next(e);
    }
  });

  app.get("/admin/quotation-profit", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res,
        ["accounts.costing", "accounts.view", "quotations.view"]);
      if (!who) return;
      if (!who.see.profit) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      const snap = await db.collection("quotations").where("status", "in",
        ["Confirmed", "Partially Paid", "Fully Paid", "Paid Closed"]).get();
      const from = String(req.query.from || "").slice(0, 10);
      const to = String(req.query.to || "").slice(0, 10);
      const by = String(req.query.by || "").trim().slice(0, 120);
      const inDates = snap.docs
        .map((d) => ({ number: d.id, ...(d.data() || {}) }))
        .filter((q) => q.isTest !== true)
        .filter((q) => {
          const d = String(q.date || "").slice(0, 10);
          return (!from || d >= from) && (!to || d <= to);
        });
      // Everyone with a quotation in the period, whoever is picked.
      const people = [...new Set(inDates.map((q) =>
        String(q.preparedBy || "").trim()).filter(Boolean))].sort();
      const qs = inDates
        .filter((q) => !by || String(q.preparedBy || "").trim() === by)
        .sort((x, y) => String(y.date || "").localeCompare(String(x.date || "")))
        .slice(0, 200);
      const rows = (await linkedTo(qs.map((q) => q.number), who)).map((l) => ({
        number: l.q.number, customer: String(l.q.customer || ""),
        date: String(l.q.date || "").slice(0, 10),
        preparedBy: String(l.q.preparedBy || ""),
        invoiceNumber: l.invoices.length ? invNo(l.invoices[0]) : "",
        ...ql.profitSnapshot(l.invoices, l.costs) }));
      res.status(200).json({ ok: true, rows, total: ql.profitTotal(rows),
        people });
    } catch (e) {
      next(e);
    }
  });

  /** The whole record of one quotation. */
  app.get("/admin/quotation-detail", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res);
      if (!who) return;
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      // eslint-disable-next-line global-require
      const ps = require("../functions/payment-submissions.js");
      // eslint-disable-next-line global-require
      const qn = require("../functions/quotation-native.js");
      const number = String(req.query.number || "").trim().slice(0, 80);
      const [l] = number && !number.includes("/")
        ? await linkedTo([number], who) : [];
      // One answer for "not there" and "not yours".
      if (!l) {
        res.status(404).json({ error: "This quotation is not available to " +
          "you." });
        return;
      }
      const q = l.q;
      const payload = (q.quotation && typeof q.quotation === "object")
        ? q.quotation : {};
      const lines = ql.quotationLines(qn.explodeServices(payload));
      const docNumbers = [number, ...l.invoices.map(invNo)];
      const [auditSnap, emails] = await Promise.all([
        db.collection("quotationAudit").where("number", "==", number).get(),
        whereIn("documentEmails", "number", docNumbers),
      ]);
      const payments = who.see.money ? l.invoices.flatMap((i) => i.subs)
        .filter((s) => mine(who, s)) : [];
      const invoices = await Promise.all(l.invoices.map(async (i) => ({
        number: invNo(i), id: i.doc.id,
        createdAt: String(i.doc.createdAt || ""),
        createdBy: String(i.doc.createdBy || ""),
        status: who.see.money
          ? await ps.statusWithApplied(db, i.doc, i.txns, i.subs, i.recon,
            who.see)
          : { invoice: i.status.invoice, badges: i.status.badges } })));
      const events = ql.timeline({
        audit: auditSnap.docs.map((d) => d.data() || {}),
        invoices: l.invoices.map((i) => {
          const live = i.txns.filter((t) => t.voided !== true);
          const sale = live.find((t) => t.voucher === "sale");
          return { number: invNo(i), createdAt: i.doc.createdAt,
            createdBy: i.doc.createdBy,
            sale: who.see.finance && sale ? { at: sale.createdAt,
              date: sale.date, by: sale.createdBy, ref: sale.refNo } : null,
            receipts: who.see.finance ? live
              .filter((t) => t.voucher === "receipt")
              .map((t) => ({ at: t.createdAt, date: t.date, by: t.createdBy,
                ref: t.refNo, amountPkr: t.amountPkr })) : [] };
        }),
        payments,
        costs: l.costs,
        recons: who.see.finance ? l.invoices.map((i) => i.recon)
          .filter(Boolean) : [],
        emails: emails.map((e) => ({ at: e.at, kind: e.kind,
          by: e.byName || e.by, number: e.number, to: e.to })),
        booking: l.booking,
      });
      const b = l.booking;
      res.status(200).json({ ok: true,
        quotation: { number, status: String(q.status || ""),
          customer: String(q.customer || ""), type: String(q.type || ""),
          clientType: String(q.clientType || ""),
          date: String(q.date || "").slice(0, 10),
          preparedBy: String(q.preparedBy || ""),
          netTotalPkr: who.see.money
            ? Math.round((Number(q.netTotalPkr) || 0) * 100) / 100 : null,
          revision: Number(q.revision) || 0,
          totalPax: Number(q.totalPax) || 0,
          agent: String((payload.agent || {}).name || ""),
          agentCode: String((payload.agent || {}).code || ""),
          hasPdf: !!q.pdfUrl },
        lines,
        badges: ql.quotationBadges(q, l.invoices, l.costs, b, who.see),
        invoices,
        payments: payments.map((s) => ps.publicSubmission(s.id, s))
          .sort((x, y) => y.submittedAt.localeCompare(x.submittedAt)),
        costs: who.see.vendorCost ? l.costs.map((c) => ql.publicCost(c.id, c))
          .sort((x, y) => x.enteredAt.localeCompare(y.enteredAt)) : null,
        vendors: who.see.vendorCost ? ql.vendorSummary(l.costs) : null,
        // Sale against cost: the CEO, and whoever holds profit.
        profit: who.see.profit ? ql.profitSnapshot(l.invoices, l.costs) : null,
        booking: b ? { number: String(b.number || ""),
          status: String(b.status || ""),
          paymentStatus: String(b.paymentStatus || ""),
          voucherStatus: String(b.voucherStatus || ""),
          lastVoucherNo: String(b.lastVoucherNo || ""),
          takeOff: String(b.takeOff || ""),
          returnDate: String(b.returnDate || ""),
          confirmationDate: String(b.confirmationDate || "").slice(0, 10),
          services: (Array.isArray(b.services) ? b.services : []).map((s) => ({
            category: String(s.category || ""), service: String(s.service || ""),
            checkIn: String(s.checkIn || ""), checkOut: String(s.checkOut || ""),
            confirmationNo: String(s.confirmationNo || "") })) } : null,
        emails: emails.map((e) => ({ at: String(e.at || ""),
          kind: String(e.kind || ""), number: String(e.number || ""),
          to: String(e.to || ""), by: String(e.byName || e.by || "") }))
          .sort((x, y) => y.at.localeCompare(x.at)),
        timeline: events,
        can: { enterCost: who.cost.add,
          postCost: who.accounts && who.cost.post,
          verify: who.accounts, money: who.see.money,
          invoice: !who.opsDesk || who.see.finance } });
    } catch (e) {
      next(e);
    }
  });

  /** The vendors a cost can be owed to: id and name. */
  app.get("/admin/quotation-vendors", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res, ["bookings.update",
        "accounts.post", "procurement.vendors"]);
      if (!who) return;
      if (!who.cost.add && !who.cost.view) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      const snap = await db.collection("parties")
        .where("type", "==", "vendor").get();
      res.status(200).json({ ok: true, vendors: snap.docs
        .map((d) => ({ id: d.id, ...(d.data() || {}) }))
        .filter((p) => p.enabled !== false && String(p.name || "").trim())
        .map((p) => ({ id: p.id, name: String(p.name).trim(),
          services: Array.isArray(p.services)
            ? p.services.filter((x) => typeof x === "string") : [] }))
        .sort((a, b) => a.name.localeCompare(b.name)) });
    } catch (e) {
      next(e);
    }
  });

  /**
   * The Vendor Master by name, for every form that names a supplier.
   * Names and services only: no balance, no cost.
   */
  const VENDOR_ADDERS = ["accounts.post", "procurement.vendors"];
  const VENDOR_SERVICES = ["ticketing", "hotels", "transport", "visas",
    "umrah", "tours"];
  app.get("/admin/vendor-names", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req, ["bookings.view",
        "bookings.update", "accounts.post", "accounts.view",
        "quotations.manage", "invoices.create"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      const snap = await db.collection("parties")
        .where("type", "==", "vendor").get();
      // Adding a vendor is for Accounts, the vendor desk, an admin and
      // the CEO; the CEO may give "Manage vendors" to anyone else.
      const canAdd = (await requireStaffAny(req, VENDOR_ADDERS)).ok;
      res.status(200).json({ ok: true, canAdd, vendors: snap.docs
        .map((d) => ({ id: d.id, ...(d.data() || {}) }))
        .filter((p) => p.enabled !== false && String(p.name || "").trim())
        .map((p) => ({ id: p.id, name: String(p.name).trim(),
          code: String(p.code || ""),
          city: String(p.address || "").slice(0, 60),
          services: Array.isArray(p.services)
            ? p.services.filter((x) => typeof x === "string") : [] }))
        .sort((a, b) => a.name.localeCompare(b.name)) });
    } catch (e) {
      next(e);
    }
  });

  /** A new vendor added from a form goes into the one Vendor Master. */
  app.post("/admin/vendor-names", express.json(), async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req, VENDOR_ADDERS);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.status === 403
          ? "Your login cannot add a vendor. Ask Accounts or the CEO."
          : gate.error });
        return;
      }
      const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
      const name = clip((req.body || {}).name, 80);
      const asked = clip((req.body || {}).service, 30).toLowerCase();
      // A booking says hotel, flight or hajj; the Vendor Master keeps
      // its own six services.
      const service = VENDOR_SERVICES.includes(asked) ? asked
        : ({ hotel: "hotels", flight: "ticketing", groupticket: "ticketing",
          ticket: "ticketing", visa: "visas", hajj: "umrah",
          tour: "tours" })[asked] || "";
      if (name.length < 2) {
        res.status(400).json({ error: "Write the vendor's name." });
        return;
      }
      const nameKey = name.toLowerCase().replace(/[^a-z0-9 ]/g, " ")
        .replace(/\s+/g, " ").trim();
      const same = (await db.collection("parties")
        .where("type", "==", "vendor").get()).docs.find((d) => {
        const p = d.data() || {};
        return (p.nameKey || String(p.name || "").toLowerCase().trim()) === nameKey;
      });
      let id = same ? same.id : "";
      // A vendor already in the master that is used for a new service
      // is marked as supplying it.
      if (same && service) {
        const has = Array.isArray((same.data() || {}).services)
          ? same.data().services : [];
        if (!has.includes(service)) {
          await same.ref.update({ services: [...has, service] });
        }
      }
      if (!same) {
        const phone = clip((req.body || {}).phone, 30);
        const digits = phone.replace(/[^0-9]/g, "");
        const at = new Date().toISOString();
        const ref = await db.collection("parties").add({ name, type: "vendor",
          phone, email: "", address: clip((req.body || {}).city, 60),
          cnic: "", note: "",
          phoneKey: digits.length > 10 ? digits.slice(-10) : digits, nameKey,
          openingPkr: 0, order: 0, enabled: true,
          services: service ? [service] : [],
          createdBy: gate.email, createdAt: at });
        id = ref.id;
        await db.collection("activity").add({ user: gate.email,
          action: "vendor added from a booking form", detail: name, at,
          module: "vendors" });
      }
      // eslint-disable-next-line global-require
      const code = await require("../functions/party-codes.js")
        .ensurePartyCode(db, id);
      res.status(200).json({ ok: true, id, existed: !!same, code,
        name: same ? String((same.data() || {}).name || name) : name });
    } catch (e) {
      next(e);
    }
  });

  /** Accounts enters what a line costs and whom it is owed to. */
  app.post("/admin/hcn-sync", async (req, res, next) => {
    try {
      const edit = await requireStaff(req, "bookings.update");
      if (!edit.ok) {
        res.status(edit.status).json({ error: edit.error });
        return;
      }
      const booking = String((req.body || {}).booking || "").trim();
      if (!booking || booking.length > 80 || booking.includes("/")) {
        res.status(400).json({ error: "The booking has no number." });
        return;
      }
      // eslint-disable-next-line global-require
      const out = await require("../functions/hcn-link.js")
        .syncHcn(db, { booking, from: "booking" });
      res.status(200).json(out);
    } catch (e) {
      next(e);
    }
  });

  app.post("/admin/quotation-costs/save", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res, ["bookings.update",
        "accounts.post"]);
      if (!who) return;
      if (!(String((req.body || {}).id || "") ? who.cost.edit
        : who.cost.add)) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      // eslint-disable-next-line global-require
      const qn = require("../functions/quotation-native.js");
      const body = req.body || {};
      const number = String(body.quotation || "").trim().slice(0, 80);
      const qSnap = number && !number.includes("/")
        ? await db.collection("quotations").doc(number).get() : null;
      if (!qSnap || !qSnap.exists) {
        res.status(404).json({ error: "Quotation not found." });
        return;
      }
      const q = qSnap.data() || {};
      if (["Cancelled", "Expired"].includes(String(q.status || ""))) {
        res.status(400).json({ error:
          `This quotation is ${String(q.status).toLowerCase()}.` });
        return;
      }
      const vid = String(body.vendorId || "").slice(0, 80);
      const vSnap = vid && !vid.includes("/")
        ? await db.collection("parties").doc(vid).get() : null;
      const vp = vSnap && vSnap.exists ? vSnap.data() || {} : null;
      const vendor = vp && vp.type === "vendor" && vp.enabled !== false
        ? { id: vid, name: String(vp.name || "") } : null;
      // eslint-disable-next-line global-require
      const fx = require("../functions/fx.js");
      let fxStamp = null;
      if (["SAR", "USD"].includes(body.currency) || (body.currency &&
          body.currency !== "PKR")) {
        const out = await fx.resolve(db, { currency: body.currency,
          date: pkToday(), override: body.rate ? { rate: body.rate,
            reason: body.rateReason || body.note ||
              "Rate agreed with the vendor" } : null,
          who, mayOverride: true, document: `${number} vendor cost` });
        if (!out.ok) {
          res.status(out.status).json({ error: out.error,
            missingRate: out.missingRate === true });
          return;
        }
        fxStamp = out.value;
        body.rate = Number(fxStamp.fxRate);
      }
      const v = ql.validateCost(body, ql.quotationLines(qn.explodeServices(
        (q.quotation && typeof q.quotation === "object") ? q.quotation : {})),
      vendor, (await fx.listCurrencies(db)).filter((c) => c.active)
        .map((c) => c.code));
      if (!v.ok) {
        res.status(400).json({ error: v.error });
        return;
      }
      const id = ql.newCostId();
      const now = new Date().toISOString();
      const batch = db.batch();
      batch.set(db.collection("quotationCosts").doc(id), { ...v.value,
        ...(fxStamp ? { rateSource: fxStamp.rateSource,
          autoRate: fxStamp.autoRate || "" } : {}),
        quotation: number, status: "entered", enteredBy: who.email,
        enteredByName: who.name, dept: who.department, enteredAt: now,
        history: [{ what: "Vendor cost entered", by: who.name, at: now }] });
      batch.set(db.collection("activity").doc(), { user: who.email,
        action: "Vendor cost entered",
        detail: `${number} ${v.value.vendorName} PKR ${v.value.amountPkr} ` +
          `(${id})`, at: now, module: "quotationCosts" });
      await batch.commit();
      res.status(200).json({ ok: true, id });
    } catch (e) {
      next(e);
    }
  });

  /**
   * `withdraw`: whoever may enter costs takes an unposted entry back.
   * `posted`: Accounts, and only when the ledger already holds the
   * vendor bill carrying this entry's number; otherwise the answer is
   * `needsPosting` and the console posts the bill on the invoice first.
   */
  /**
   * Set a staff member's temporary password (functions/staff-login.js).
   * Creates the login when there is none, replaces the password when
   * there is, marks the address verified and asks for a new password at
   * the next sign-in.
   */
  app.post("/admin/staff-login", async (req, res, next) => {
    try {
      const gate = await requireStaffAny(req,
        ["users.create", "users.resetPassword"]);
      if (!gate.ok) {
        res.status(gate.status).json({ error: gate.error });
        return;
      }
      // eslint-disable-next-line global-require
      const { maySetLogin } = require("../functions/staff-login.js");
      const body = req.body || {};
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const staff = db.collection("staff");
      const [caller, target] = await Promise.all([
        staff.doc(gate.email).get(),
        email ? staff.doc(email).get() : null,
      ]);
      const may = maySetLogin({
        callerIsSuper: SUPER_ADMINS.includes(gate.email),
        caller: caller.exists ? caller.data() : null,
        callerHolds: true,
        email,
        target: target && target.exists ? target.data() : null,
        superAdmins: SUPER_ADMINS,
        password,
      });
      if (!may.ok) {
        res.status(may.status).json({ error: may.error });
        return;
      }
      let created = false;
      try {
        const user = await auth.getUserByEmail(email);
        await auth.updateUser(user.uid, { password, emailVerified: true });
        // Whoever was signed in on the old password is signed out.
        await auth.revokeRefreshTokens(user.uid);
      } catch (e) {
        if (!e || e.code !== "auth/user-not-found") throw e;
        await auth.createUser({ email, password, emailVerified: true });
        created = true;
      }
      await staff.doc(email).set({ mustChangePassword: true },
        { merge: true });
      log.info("staff login set", { by: gate.email, email, created });
      res.json({ ok: true, created });
    } catch (e) {
      next(e);
    }
  });

  app.post("/admin/quotation-costs/action", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res, ["bookings.update",
        "accounts.post"]);
      if (!who) return;
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      const body = req.body || {};
      const id = String(body.id || "").slice(0, 40);
      const action = String(body.action || "");
      if (!["withdraw", "posted"].includes(action) ||
          (action === "posted" ? !(who.accounts && who.cost.post)
            : !who.cost.edit)) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      const ref = db.collection("quotationCosts").doc(id || "-");
      const snap = await ref.get();
      if (!snap.exists) {
        res.status(404).json({ error: "Not found." });
        return;
      }
      const cost = { id, ...(snap.data() || {}) };
      if (cost.status === "posted") {
        res.status(action === "posted" ? 200 : 400).json(action === "posted"
          ? { ok: true, posted: true }
          : { error: "This cost is posted. Accounts reverses it on the " +
            "invoice." });
        return;
      }
      if (cost.status !== "entered") {
        res.status(400).json({ error: "This cost was withdrawn." });
        return;
      }
      const now = new Date().toISOString();
      let write;
      if (action === "withdraw") {
        write = { status: "withdrawn",
          history: [...(cost.history || []),
            { what: "Vendor cost withdrawn", by: who.name, at: now }] };
      } else {
        const invoices = (await db.collection("invoices")
          .where("quotationNumber", "==", cost.quotation).get()).docs
          .map((d) => d.id);
        const bill = ql.billFor(cost,
          await whereIn("finTxns", "invoiceId", invoices));
        if (!bill) {
          res.status(200).json({ ok: true, needsPosting: true });
          return;
        }
        write = { status: "posted", postedRef: String(bill.refNo || ""),
          postedBy: who.name, postedAt: now,
          history: [...(cost.history || []),
            { what: "Vendor cost posted", by: who.name, at: now }] };
      }
      const batch = db.batch();
      batch.set(ref, write, { merge: true });
      batch.set(db.collection("activity").doc(), { user: who.email,
        action: write.history[write.history.length - 1].what,
        detail: `${cost.quotation} ${cost.vendorName} PKR ${cost.amountPkr} ` +
          `(${id})`, at: now, module: "quotationCosts" });
      await batch.commit();
      res.status(200).json({ ok: true, posted: action === "posted" });
    } catch (e) {
      next(e);
    }
  });

  /** Quotations and what became of them, per person. */
  /**
   * Confirm a quotation: one invoice, posted to the agent's or the
   * customer's ledger, and the quotation set to Confirmed. Pressing
   * it again answers with the invoice already standing.
   */
  app.post("/admin/quotation-confirm", express.json({ limit: "1mb" }),
    async (req, res, next) => {
      try {
        const who = await linkCaller(req, res, ["quotations.manage",
          "invoices.create"]);
        if (!who) return;
        const gate = await requireStaff(req, "invoices.create");
        if (!gate.ok) {
          res.status(403).json({ error: "Your login may not confirm a " +
            "quotation: it needs permission to raise invoices." });
          return;
        }
        // Operations fulfils a sale; it does not make or change one.
        if (who.department === "operations" && !who.see.finance) {
          res.status(403).json({ error: "not authorised" });
          return;
        }
        const body = req.body || {};
        const number = String(body.number || "").trim().slice(0, 80);
        const snap = number && !number.includes("/")
          ? await db.collection("quotations").doc(number).get() : null;
        if (!snap || !snap.exists || !who.sees(snap.data() || {})) {
          res.status(404).json({ error: "This quotation is not available " +
            "to you." });
          return;
        }
        // eslint-disable-next-line global-require
        const qn = require("../functions/quotation-native.js");
        // eslint-disable-next-line global-require
        const { nextInvoiceNumber } = require("../functions/doc-number.js");
        // eslint-disable-next-line global-require
        const { postInvoiceSale } = require("../functions/invoice-ledger.js");
        const staff = ((await db.collection("staff").doc(gate.email).get())
          .data()) || {};
        const out = await require("../functions/quotation-confirm.js")
          .confirmQuotation(db, { number, invoice: body.invoice,
            by: gate.email }, {
            nextInvoiceNumber,
            setConfirmed: async (n) => {
              const cur = String(((await db.collection("quotations").doc(n)
                .get()).data() || {}).status || "");
              if (qn.bkIsConfirmed(cur)) return {};
              const r = await qn.runNativeQuotationAction({ db, log,
                action: "quotationStatus",
                params: { quotationNo: n, status: "Confirmed" },
                by: gate.email, viewer: { email: gate.email, staff } });
              return r.status === "done" ? (r.result || {})
                : { error: r.error || "status not changed" };
            },
            postSale: async (id) => {
              const o = await postInvoiceSale(db, id,
                { email: gate.email, all: true });
              if (o.status === 200) {
                try {
                  await require("../functions/invoice-booking.js")
                    .ensureInvoiceBooking(db, id, new Date(), gate.email);
                } catch (e) {
                  console.error("invoice booking failed",
                    String(e).slice(0, 300));
                }
              }
              return o;
            },
            audit: (a) => qn.writeQuotationAudit(db,
              { ...a, actor: gate.email, now: new Date() }, log),
          });
        res.status(out.status).json(out.body);
      } catch (e) {
        next(e);
      }
    });

  /** A confirmed quotation was changed: its invoice is brought to match. */
  app.post("/admin/quotation-amend", express.json({ limit: "1mb" }),
    async (req, res, next) => {
      try {
        const who = await linkCaller(req, res, ["quotations.manage",
          "invoices.create"]);
        if (!who) return;
        const gate = await requireStaff(req, "invoices.create");
        if (!gate.ok) {
          res.status(403).json({ error: "Your login may not change an " +
            "invoice: it needs permission to raise invoices." });
          return;
        }
        // Operations fulfils a sale; it does not make or change one.
        if (who.department === "operations" && !who.see.finance) {
          res.status(403).json({ error: "not authorised" });
          return;
        }
        const body = req.body || {};
        const number = String(body.number || "").trim().slice(0, 80);
        const snap = number && !number.includes("/")
          ? await db.collection("quotations").doc(number).get() : null;
        if (!snap || !snap.exists || !who.sees(snap.data() || {})) {
          res.status(404).json({ error: "This quotation is not available " +
            "to you." });
          return;
        }
        // eslint-disable-next-line global-require
        const qn = require("../functions/quotation-native.js");
        // eslint-disable-next-line global-require
        const { postInvoiceSale } = require("../functions/invoice-ledger.js");
        // eslint-disable-next-line global-require
        const out = await require("../functions/quotation-amend.js")
          .amendQuotation(db, { number, invoice: body.invoice,
            reason: body.reason, by: gate.email }, {
            postSale: (id) => postInvoiceSale(db, id,
              { email: gate.email, all: true }),
            audit: (a) => qn.writeQuotationAudit(db,
              { ...a, actor: gate.email, now: new Date() }, log),
          });
        res.status(out.status).json(out.body);
      } catch (e) {
        next(e);
      }
    });

  /*
   * Currencies and the daily rate of exchange (functions/fx.js). Every
   * signed-in staff member reads them. Only the CEO and the Accounts
   * manager add or change the daily rates, for every currency (owner,
   * 19 Dec). Anyone who may make an entry may type its own rate for that
   * entry, with a reason kept in `fxOverrides`. `fxCurrencies`,
   * `fxDailyRates` and `fxOverrides` are opened by no Firestore rule.
   */
  const fxCaller = async (req, res) => {
    const gate = await requireStaffAny(req, ["accounts.view",
      "invoices.view", "quotations.view", "bookings.view", "rates.view",
      "crm.view"]);
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    const owner = SUPER_ADMINS.includes(gate.email);
    const staff = owner ? { name: "CEO", department: "super" }
      : ((await db.collection("staff").doc(gate.email).get()).data() || {});
    const deptAdmin = staff.role === "deptAdmin";
    // The daily rates, for every currency: the CEO and the Accounts
    // manager only (owner, 19 Dec).
    const manage = owner || (deptAdmin && staff.department === "accounts");
    // Who reads the override history and the currency report: as
    // before the change, so nobody loses a report.
    const oversee = manage || staff.role === "systemAdmin" ||
      (staff.perms || {})["fx.manage"] === true ||
      (deptAdmin && staff.department === "operations") ||
      worksAccounts(staff);
    // A rate typed over the daily one on an entry: anyone who may make
    // the entry (each entry keeps its own gate). functions/fx.js still
    // asks for a reason and records name, both rates and why.
    const override = true;
    return { email: gate.email, name: String(staff.name || gate.email),
      department: String(staff.department || ""), manage, override, oversee,
      seeAll: owner || staff.role === "systemAdmin" ||
        worksAccounts(staff) };
  };

  app.get("/admin/fx/overview", async (req, res, next) => {
    try {
      const who = await fxCaller(req, res);
      if (!who) return;
      // eslint-disable-next-line global-require
      const fx = require("../functions/fx.js");
      const day = fx.isDate(req.query.date) ? String(req.query.date)
        : pkToday();
      const [currencies, snap, ov] = await Promise.all([
        fx.listCurrencies(db), db.collection("fxDailyRates").get(),
        who.oversee
          ? db.collection("fxOverrides").get() : { docs: [] }]);
      const rates = snap.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }))
        .sort((a, b) => String(b.date).localeCompare(String(a.date)) ||
          String(a.from).localeCompare(String(b.from)));
      const current = [];
      const missing = [];
      for (const c of currencies.filter((x) => x.active &&
        x.code !== fx.BASE)) {
        const r = fx.pickRate(rates, c.code, day);
        if (r) current.push({ currency: c.code, ...r });
        else {
          // eslint-disable-next-line no-await-in-loop
          const s = await fx.standingRate(db, c.code);
          if (s) current.push({ currency: c.code, rate: s,
            source: "standing", date: "" });
          else missing.push(c.code);
        }
      }
      res.status(200).json({ ok: true, base: fx.BASE, date: day, currencies,
        current, missing, rates: rates.slice(0, 500),
        overrides: ov.docs.map((d) => d.data() || {})
          .sort((a, b) => String(b.at).localeCompare(String(a.at)))
          .slice(0, 200),
        can: { manage: who.manage, override: who.override } });
    } catch (e) {
      next(e);
    }
  });

  /** The rate a transaction in this currency on this date would use. */
  app.get("/admin/fx/rate", async (req, res, next) => {
    try {
      const who = await fxCaller(req, res);
      if (!who) return;
      // eslint-disable-next-line global-require
      const fx = require("../functions/fx.js");
      const out = await fx.resolve(db, { currency: req.query.currency,
        date: fx.isDate(req.query.date) ? req.query.date : pkToday(), who });
      if (!out.ok) {
        res.status(200).json({ ok: true, missing: out.missingRate === true,
          error: out.error, can: { manage: who.manage,
            override: who.override } });
        return;
      }
      res.status(200).json({ ok: true, missing: false, ...out.value,
        can: { manage: who.manage, override: who.override } });
    } catch (e) {
      next(e);
    }
  });

  /**
   * The rate stamped on a document being saved: the daily rate, or the
   * one typed over it by someone allowed to, with the reason on record.
   */
  app.post("/admin/fx/apply", express.json(), async (req, res, next) => {
    try {
      const who = await fxCaller(req, res);
      if (!who) return;
      // eslint-disable-next-line global-require
      const fx = require("../functions/fx.js");
      const b = req.body || {};
      const out = await fx.resolve(db, { currency: b.currency,
        date: fx.isDate(b.date) ? b.date : pkToday(),
        override: b.rate != null && b.rate !== ""
          ? { rate: b.rate, reason: b.reason } : null,
        who, mayOverride: who.override,
        document: String(b.document || "").slice(0, 120) });
      if (!out.ok) {
        res.status(out.status).json({ error: out.error,
          missingRate: out.missingRate === true });
        return;
      }
      res.status(200).json({ ok: true, ...out.value });
    } catch (e) {
      next(e);
    }
  });

  /** A payment received in a foreign invoice's own currency. */
  app.post("/admin/fx/settle", express.json(), async (req, res, next) => {
    try {
      const who = await fxCaller(req, res);
      if (!who) return;
      const gate = await requireStaff(req, "accounts.post");
      if (!gate.ok && !who.seeAll) {
        res.status(403).json({ error: "Only Accounts records a payment." });
        return;
      }
      const b = req.body || {};
      // eslint-disable-next-line global-require
      const sg = require("../functions/safeguards.js");
      const books = await sg.readBooks(db);
      // eslint-disable-next-line global-require
      const out = await require("../functions/fx-ledger.js").settleInvoice(db,
        { invoiceId: b.invoiceId, receivedFx: b.receivedFx, method: b.method,
          rate: b.rate, reason: b.reason, who, mayOverride: who.override,
          accountId: b.accountId,
          // The console's key for one press of the button: pressed again
          // after a lost answer, the first receipt is the answer.
          pressKey: typeof b.pressKey === "string" ? b.pressKey : "",
          // The day the money came in, when the operator chose one.
          ...(/^\d{4}-\d{2}-\d{2}$/.test(String(b.date || "")) &&
            Number.isFinite(Date.parse(`${b.date}T07:00:00Z`)) &&
            Date.parse(`${b.date}T07:00:00Z`) <= Date.now() + 86400000
            ? { now: new Date(`${b.date}T07:00:00Z`) } : {}) },
        { isClosed: (d) => sg.isClosed(books, d),
          // eslint-disable-next-line global-require
          partyIdFor: require("../functions/invoice-ledger.js").partyIdFor });
      res.status(out.status).json(out.body);
    } catch (e) {
      next(e);
    }
  });

  /** Everything recorded in a foreign currency, and the exchange result. */
  app.get("/admin/fx/report", async (req, res, next) => {
    try {
      const who = await fxCaller(req, res);
      if (!who) return;
      if (!who.oversee) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const fx = require("../functions/fx.js");
      // eslint-disable-next-line global-require
      const out = await require("../functions/fx-ledger.js").currencyReport(db,
        { from: fx.isDate(req.query.from) ? String(req.query.from) : "",
          to: fx.isDate(req.query.to) ? String(req.query.to) : "" });
      res.status(200).json({ ok: true, ...out });
    } catch (e) {
      next(e);
    }
  });

  app.post("/admin/fx/rates", express.json(), async (req, res, next) => {
    try {
      const who = await fxCaller(req, res);
      if (!who) return;
      if (!who.manage) {
        res.status(403).json({ error: "Your login may not change the " +
          "daily rates." });
        return;
      }
      // eslint-disable-next-line global-require
      const fx = require("../functions/fx.js");
      const v = fx.validateRate(req.body, await fx.listCurrencies(db));
      if (!v.ok) {
        res.status(400).json({ error: v.error });
        return;
      }
      const id = fx.rateId(v.value);
      const ref = db.collection("fxDailyRates").doc(id);
      const prev = (await ref.get()).data();
      const at = new Date().toISOString();
      const withdraw = (req.body || {}).withdraw === true;
      const doc = { ...v.value, status: withdraw ? "withdrawn" : "approved",
        createdBy: prev ? prev.createdBy : who.email,
        createdByName: prev ? prev.createdByName : who.name,
        createdAt: prev ? prev.createdAt : at,
        updatedBy: who.email, updatedByName: who.name, updatedAt: at,
        history: [...((prev || {}).history || []), { rate: v.value.rate,
          remarks: v.value.remarks, by: who.name, at,
          what: withdraw ? "withdrawn" : prev ? "changed" : "added",
          ...(prev ? { was: prev.rate } : {}) }].slice(-50) };
      const batch = db.batch();
      batch.set(ref, doc);
      batch.set(db.collection("activity").doc(), { user: who.email,
        action: `Daily rate ${doc.history[doc.history.length - 1].what}`,
        detail: `${v.value.from} to ${v.value.to} ${v.value.rate} from ` +
          `${v.value.date}${prev ? ` (was ${prev.rate})` : ""}`,
        at, module: "fx" });
      await batch.commit();
      res.status(200).json({ ok: true, id });
    } catch (e) {
      next(e);
    }
  });

  app.post("/admin/fx/currencies", express.json(), async (req, res, next) => {
    try {
      const who = await fxCaller(req, res);
      if (!who) return;
      if (!who.manage) {
        res.status(403).json({ error: "Your login may not change the " +
          "currency list." });
        return;
      }
      // eslint-disable-next-line global-require
      const fx = require("../functions/fx.js");
      const v = fx.validateCurrency(req.body);
      if (!v.ok) {
        res.status(400).json({ error: v.error });
        return;
      }
      const at = new Date().toISOString();
      const { code: c, ...rest } = v.value;
      const batch = db.batch();
      batch.set(db.collection("fxCurrencies").doc(c),
        { ...rest, updatedBy: who.email, updatedAt: at });
      batch.set(db.collection("activity").doc(), { user: who.email,
        action: "Currency saved", detail: `${c} ${rest.name} ` +
          `${rest.active ? "on" : "off"}`, at, module: "fx" });
      await batch.commit();
      res.status(200).json({ ok: true });
    } catch (e) {
      next(e);
    }
  });

  app.get("/admin/quotation-performance", async (req, res, next) => {
    try {
      const who = await linkCaller(req, res, ["quotations.view",
        "quotations.manage", "accounts.reports"]);
      if (!who) return;
      // Sales figures are not an Operations desk's to read.
      if (who.opsDesk && !who.see.finance && !who.opsManager) {
        res.status(403).json({ error: "not authorised" });
        return;
      }
      // eslint-disable-next-line global-require
      const ql = require("../functions/quotation-link.js");
      // eslint-disable-next-line global-require
      const ps = require("../functions/payment-submissions.js");
      const from = String(req.query.from || "").slice(0, 10);
      const to = String(req.query.to || "").slice(0, 10);
      const [qs, inv] = await Promise.all([
        db.collection("quotations").get(), db.collection("invoices").get()]);
      const all = who.see.finance;
      const quotations = qs.docs
        .map((d) => ({ number: d.id, ...(d.data() || {}) }))
        .filter((q) => q.isTest !== true &&
          (all || String(q.preparedBy || "") === who.name))
        .filter((q) => {
          const d = String(q.date || "").slice(0, 10);
          return (!from || d >= from) && (!to || d <= to);
        })
        .map((q) => ({ number: q.number, status: q.status,
          preparedBy: q.preparedBy, netTotalPkr: q.netTotalPkr,
          type: ql.typeLabel(q.type), clientType: q.clientType }));
      // The lists to pick from come from the whole period; the
      // figures from what is picked.
      const uniq = (f) => [...new Set(quotations.map((q) =>
        String(q[f] || "").trim()).filter(Boolean))].sort();
      const options = { people: uniq("preparedBy"), types: uniq("type") };
      const pick = { by: "preparedBy", type: "type", client: "clientType" };
      const picked = quotations.filter((q) => Object.keys(pick).every((k) => {
        const want = String(req.query[k] || "").trim().slice(0, 120);
        return !want || String(q[pick[k]] || "").trim() === want;
      }));
      const invoices = inv.docs.map((d) => d.data() || {})
        .filter((i) => i.quotationNumber)
        .map((i) => ({ quotationNumber: i.quotationNumber, kind: i.kind,
          status: i.status, totalPkr: ps.invoiceTotal(i),
          paidPkr: Number(i.paidPkr) || 0 }));
      res.status(200).json({ ok: true, everyone: all,
        ...options,
        rows: ql.performance(picked, invoices),
        byType: ql.conversionBy(picked, "type", invoices),
        byClient: ql.conversionBy(picked, "clientType", invoices) });
    } catch (e) {
      next(e);
    }
  });

  /**
   * The booking voucher itself — same delivery rail as every other
   * customer document: an unguessable 128-bit key, no login, and a key
   * that is this component's alone.
   */
  app.get("/booking-voucher-pdf/:number/:componentId", async (req, res,
    next) => {
    try {
      const snap = await db.collection("confirmedBookings")
        .doc(String(req.params.number || "")).get();
      const data = snap.data();
      // eslint-disable-next-line global-require
      const bv = require("../functions/booking-voucher.js");
      const componentId = String(req.params.componentId || "");
      const component = data ? bv.componentOf(data, componentId) : null;
      const filed = bv.voucherOf(data, componentId);
      const key = String((req.query && req.query.k) || "");
      if (!component || !filed.key || !key || key !== String(filed.key)) {
        res.status(404).json({ error: "not found" });
        return;
      }
      // eslint-disable-next-line global-require
      const { buildVoucherModel } = require("../functions/voucher-model.js");
      // eslint-disable-next-line global-require
      const { loadRegistry } = require("../functions/service-registry.js");
      const [branding, registry] = await Promise.all([
        db.doc("settings/docs").get().then((d) => d.data() || null)
          .catch(() => null),
        loadRegistry(db).catch(() => null),
      ]);
      const model = buildVoucherModel(
        bv.bookingVoucherRequest(data, componentId), { registry, branding });
      if (!model.issuable) {
        res.status(409).json({ error: "voucher not ready",
          blockers: model.blockers });
        return;
      }
      // eslint-disable-next-line global-require
      const { buildVoucherPdf } = require("../functions/voucher-pdf.js");
      const pdf = await buildVoucherPdf(model, { branding: branding || {} });
      res.set("Content-Type", "application/pdf");
      res.set("Cache-Control", "private, max-age=300");
      res.set("Content-Disposition", "inline; filename=" +
        `"MavensFly-voucher-${String(model.number || "voucher")
          .replace(/[^A-Za-z0-9-]/g, "")}.pdf"`);
      res.send(pdf);
    } catch (e) {
      next(e);
    }
  });

  /**
   * §14 — the voucher itself.
   *
   * Same delivery rail as the quotation: an unguessable 128-bit key on
   * the request, so the link works in an email, in a WhatsApp media
   * fetch and on a phone with no login, and nowhere else. Deliberately
   * separate from `pdfKey` — see above.
   *
   * `Cache-Control: private` and an ETag because this document is
   * fetched three times for every one that is read: Twilio pulls the
   * media, the customer opens it, then they forward it.
   */
  app.get("/voucher-pdf/:id", async (req, res, next) => {
    try {
      const snap = await db.collection("hotelRequests")
        .doc(String(req.params.id || "")).get();
      const data = snap.data();
      const key = String((req.query && req.query.k) || "");
      if (!data || !data.voucherKey || !key ||
          key !== String(data.voucherKey)) {
        res.status(404).json({ error: "not found" });
        return;
      }
      // eslint-disable-next-line global-require
      const { buildVoucherModel } = require("../functions/voucher-model.js");
      // eslint-disable-next-line global-require
      const { loadRegistry } = require("../functions/service-registry.js");
      const [branding, registry] = await Promise.all([
        db.doc("settings/docs").get().then((d) => d.data() || null)
          .catch(() => null),
        loadRegistry(db).catch(() => null),
      ]);
      const model = buildVoucherModel(data, { registry, branding });
      if (!model.issuable) {
        res.status(409).json({ error: "voucher not ready",
          blockers: model.blockers });
        return;
      }
      // eslint-disable-next-line global-require
      const { buildVoucherPdf } = require("../functions/voucher-pdf.js");
      const pdf = await buildVoucherPdf(model, { branding: branding || {} });
      res.set("Content-Type", "application/pdf");
      res.set("Cache-Control", "private, max-age=300");
      res.set("Content-Disposition", "inline; filename=" +
        `"MavensFly-voucher-${String(model.number || "voucher")
          .replace(/[^A-Za-z0-9-]/g, "")}.pdf"`);
      res.send(pdf);
    } catch (e) {
      next(e);
    }
  });

  /**
   * Admin → Gateway proxy (§2, §3b buttons). The browser never holds the
   * sheet token or the Gateway URL: the admin signs in with Firebase
   * Auth, sends their ID token, and this route checks it is a staff
   * member with procurement.manage (or a super admin) before forwarding
   * a WHITELISTED action to the Gateway with the server-held token.
   *
   * rotateToken is the special case: the Gateway's Script Property and
   * Firestore's settings/integrations.sheetToken change in the SAME
   * request — the two ends can never be left out of sync, which is
   * exactly the failure that cost a day of deliveries.
   */
  app.post("/admin/gateway", async (req, res, next) => {
    try {
      if (!auth) {
        res.status(503).json({ error: "auth unavailable" });
        return;
      }
      const header = String(req.headers.authorization || "");
      const idToken = header.startsWith("Bearer ") ? header.slice(7) : "";
      if (!idToken) {
        res.status(401).json({ error: "sign in required" });
        return;
      }
      let email = "";
      let verified = false;
      try {
        const decoded = await auth.verifyIdToken(idToken);
        email = String(decoded.email || "").toLowerCase();
        verified = decoded.email_verified === true;
      } catch {
        res.status(401).json({ error: "invalid token" });
        return;
      }
      // Same reasoning as requireStaff: an unproven address is not an
      // identity, whatever staff/{email} says.
      if (!verified) {
        log.warn("admin gateway denied: email not verified", { email });
        res.status(403).json({
          error: "email not verified — sign in with Google" });
        return;
      }
      let allowed = SUPER_ADMINS.includes(email);
      // Whether THIS caller holds a given key. readLeadsSheet asks it a
      // second time further down, because which register a sheet id
      // belongs to decides which permission may open it. A super admin
      // holds everything, so the default answers for that case.
      let holdsPerm = () => allowed;
      // The caller's staff document, kept for the quotation runner:
      // list scoping (M7) resolves the viewer's name/department/role
      // from it (functions/staff-scope.js) instead of re-reading it.
      // Null for a super admin, who needs no staff document.
      let callerStaff = null;
      if (!allowed && email) {
        const staff = (await db.collection("staff").doc(email).get()).data();
        callerStaff = staff || null;
        const perms = (staff || {}).perms || {};
        const act = String((req.body || {}).action);
        // Each action family needs ITS OWN key. procurement.manage is
        // the vendor-management permission, and it used to open EVERY
        // whitelisted action — including readLeadsSheet, which returns
        // campaign leads rows (customer names and phone numbers). The
        // CRM-side actions are CRM work: crm.edit opens them, and only
        // them; the vendor-sheet actions stay on procurement.manage.
        const crmActions = [
          "syncLeadSheet", "readLeadsSheet",
          "createCentralLeadsSheet", "setCentralLeadsSheet",
          "appendCentralLead", "updateCentralLeads",
          "createBookingSheet", "setBookingSheet", "refreshBookingSheet",
        ];
        // The Sheets screen is reached on sheets.view and its buttons
        // are the sheets.* rights the catalogue advertises ("Run
        // syncs"); firestore.rules already accepts sheets.manage,
        // sheets.sync or crm.edit on a connection. Only this gate
        // insisted on crm.edit, so an account ticked for sheets.sync
        // pressed Sync now, got a 403, and fell through to the legacy
        // browser importer — which works only on a link-shared sheet,
        // the one thing a sheet of customer names must never be.
        const sheetActions = ["syncLeadSheet", "readLeadsSheet"];
        // Quotation actions (Phase 1): reads are `quotations.view`,
        // writes are `quotations.manage` — their own keys, not
        // procurement.manage (a vendor-sheet right must never open the
        // quotation book) and not crm.edit (a leads right must not
        // either). Super admins hold everything via `allowed` above.
        const quotationReadActions = ["quotationBookings", "quotationMasters",
          "quotationList"];
        // `=== true`, not `!== false`. firestore.rules reads
        // `enabled == true` and StaffMember.fromMap defaults it to
        // false, so a staff document written without the field — an
        // import, a script, the Firebase console — was locked out
        // everywhere a human looked and still passed this gate.
        const signedIn = !!staff && staff.enabled === true;
        const blanket = signedIn &&
          (staff.role === "systemAdmin" || legacyStaff(staff));
        const holds = (...keys) =>
          blanket || (signedIn && keys.some((k) =>
            perms[k] === true || deptDefaultHolds(staff, k)));
        holdsPerm = holds;
        allowed = sheetActions.includes(act)
          ? holds("crm.edit", "sheets.sync", "sheets.manage")
          : crmActions.includes(act)
            ? holds("crm.edit")
            : QUOTATION_GATEWAY_ACTIONS.includes(act)
              ? holds(quotationReadActions.includes(act)
                  ? "quotations.view"
                  : "quotations.manage")
              : holds("procurement.manage");
      }
      if (!allowed) {
        log.warn("admin gateway denied", { email });
        res.status(403).json({ error: "not authorised" });
        return;
      }

      const { action, ...params } = req.body || {};
      if (!ADMIN_GATEWAY_ACTIONS.includes(String(action))) {
        res.status(400).json({ error: `unsupported action: ${action}` });
        return;
      }
      const settings =
        (await db.doc("settings/integrations").get()).data() || {};
      // Quotation actions do NOT need the vendor Gateway: they ride the
      // quotation web app (vault secrets/quotation), checked inside
      // runQuotationAction. Everything else still needs gatewayUrl.
      if (!settings.gatewayUrl &&
          !NON_GATEWAY_ACTIONS.includes(String(action)) &&
          !QUOTATION_GATEWAY_ACTIONS.includes(String(action))) {
        res.status(409).json({
          error: "no Gateway configured — set the Gateway URL in " +
            "Admin -> Integrations first",
        });
        return;
      }

      // ── Per-target serialization ─────────────────────────────────────
      // See SERIALIZED_GATEWAY_ACTIONS: a second mutating press on the
      // same sheet answers 409 instead of racing the one in flight.
      const lockKeyOf = SERIALIZED_GATEWAY_ACTIONS[String(action)];
      const lockKey = lockKeyOf ? lockKeyOf(params) : null;
      if (lockKey && runningGatewayJobs.has(lockKey)) {
        res.status(409).json({
          error: "that job is already running for this target — " +
            "let it finish first",
          jobId: runningGatewayJobs.get(lockKey),
        });
        return;
      }

      // ── Async job (DEFECT C) ──────────────────────────────────────────
      // Apps Script legitimately takes 14-18s (syncVendorTabs repaints a
      // whole sheet); the proxy in front of this route gave up first and
      // answered 502 for work that SUCCEEDED — the exact system-lies-to-
      // the-operator failure this pipeline exists to remove. So the route
      // answers 202 {jobId} immediately, runs the Gateway call unhurried,
      // and writes the truthful result to gatewayJobs/{jobId}; the admin
      // watches that document. No long-hanging HTTP request anywhere.
      const jobRef = db.collection("gatewayJobs").doc();
      await jobRef.set({
        action: String(action), by: email, status: "running",
        at: new Date().toISOString(),
      });
      if (lockKey) runningGatewayJobs.set(lockKey, jobRef.id);
      // A quotation action is a few database calls, not an Apps Script
      // run: its outcome is sent back in THIS response, so the console
      // does not wait on a poll. Anything slower than six seconds, and
      // every other action, is answered 202 and watched as before.
      const inline = QUOTATION_GATEWAY_ACTIONS.includes(String(action));
      let answered = false;
      const answer202 = () => {
        if (answered) return;
        answered = true;
        res.status(202).json({ ok: true, jobId: jobRef.id });
      };
      const inlineTimer = inline ? setTimeout(answer202, 6000) : null;
      if (!inline) answer202();

      // The ONLY way an outcome reaches the operator. A swallowed
      // failure here leaves the job reading "running" for ever, and the
      // client then tells them it "has NOT failed: check again shortly,
      // do not re-click" — about a send that failed, or a vendor sheet
      // that was created and must not be created twice. Retried, and
      // logged when it still will not write.
      //
      // ── AND IT MUST BE STORABLE BEFORE IT IS STORED ────────────────
      //
      // Firestore cannot hold an array inside an array. A sheet read
      // answers with exactly that — `rows: [[…], […]]` — so this write
      // was REJECTED on every readLeadsSheet since the async job
      // shipped, the rejection was swallowed by the old `.catch(() =>
      // {})`, and the job read "running" for ever. The console waited
      // three minutes (kGatewayWait), said "it has NOT failed: check
      // again shortly", then fell back to the public CSV export, which
      // 404s on a private sheet — and told the operator to share a
      // sheet of leads as "Anyone with the link". Every symptom of that
      // chain came from one unstorable value.
      //
      // Any array of arrays is stored as its JSON text and the client
      // decodes it; nothing else changes shape. An answer too large for
      // a document says so, rather than being lost.
      // 256 KB, not the document limit. The Logs screen tails the LAST
      // 120 gatewayJobs documents whole — Firestore's client SDK has no
      // field projection — so every byte stored here is a byte that
      // screen downloads 120 times over. Almost every action answers
      // with counts and ids; only a sheet read is bulk, and the
      // server-side importer ("Sync now") has no such ceiling because
      // it never passes the rows through a browser at all. Splitting
      // the payload into a subcollection so the ledger stops carrying
      // it is the real fix, and is on the owner's list rather than in
      // a change that is holding up a production deploy.
      const MAX_RESULT_BYTES = 256 * 1024;
      const firestoreSafe = (v) => {
        if (Array.isArray(v)) {
          return v.some((x) => Array.isArray(x))
            ? JSON.stringify(v)
            : v.map((x) => firestoreSafe(x));
        }
        if (v && typeof v === "object") {
          const out = {};
          for (const [k, x] of Object.entries(v)) out[k] = firestoreSafe(x);
          return out;
        }
        return v;
      };
      const finish = async (raw) => {
        let result = raw;
        if (raw && raw.result !== undefined) {
          const safe = firestoreSafe(raw.result);
          const size = JSON.stringify(safe || {}).length;
          result = size > MAX_RESULT_BYTES
            ? { status: "failed",
                error: `the Gateway's answer is ${Math.round(size / 1024)} ` +
                  "KB, too large to record as a job result. Use Sync now " +
                  "on the Google Sheets screen — the server imports it " +
                  "without passing the rows through the browser." }
            : { ...raw, result: safe };
        }
        const body = { ...result, finishedAt: new Date().toISOString() };
        // Answered once the outcome is recorded, so a caller that
        // re-reads the job document after a failure finds it there.
        const answerNow = () => {
          if (inlineTimer) clearTimeout(inlineTimer);
          if (answered) return;
          answered = true;
          res.json({ ok: true, jobId: jobRef.id, job: body });
        };
        for (let attempt = 1; attempt <= 3; attempt++) {
          try {
            await jobRef.set(body, { merge: true });
            answerNow();
            return;
          } catch (e) {
            if (attempt === 3) {
              log.error("gateway job outcome not recorded", {
                jobId: jobRef.id, action: String(action || ""),
                status: body.status, error: String(e).slice(0, 200),
              });
              answerNow();
              return;
            }
            await new Promise((r) => setTimeout(r, attempt * 250));
          }
        }
      };

      try {
        if (action === "vendorOtpSend" || action === "vendorOtpCheck" ||
            action === "testWaTemplate" || action === "testWhatsApp" ||
            action === "validateWaTemplate" ||
            action === "validateWaTemplates" ||
            action === "previewWaVariables" ||
            action === "createWaTemplates") {
          // eslint-disable-next-line global-require
          const { twilioConfig, normalizePhone, sendWhatsApp,
            twilioErrorLine } = require("../functions/twilio");
          const cfg = await twilioConfig(db);
          if (!cfg.sid || !cfg.token || !cfg.from) {
            await finish({ status: "failed",
              error: "Twilio not configured — Admin → Twilio / WhatsApp " +
                "Setup" });
            return;
          }
          if (action === "testWhatsApp") {
            // The Twilio setup screen's test button. The RESULT is the
            // product: the operator gets the message SID and Twilio's
            // status inline, or the exact Twilio error — not a bell
            // count. Recipient is the stored CEO number, never
            // client-supplied.
            const ceoTo = normalizePhone(((await db
              .doc("settings/notifications").get()).data() || {})
              .ceoWhatsApp);
            if (!ceoTo) {
              await finish({ status: "failed",
                error: "no CEO WhatsApp number set (Settings → " +
                  "notifications)" });
              return;
            }
            const r = await sendWhatsApp(cfg.sid, cfg.token, cfg.from,
              ceoTo,
              "Twilio test — MavensFly portal. If you are reading " +
              "this on WhatsApp, delivery is fully working.");
            log.info("testWhatsApp", { email, ok: r.ok,
              status: r.status, code: r.code });
            await finish(r.ok
              ? { status: "done",
                  result: { sent: true, sid: r.sid || "",
                    twilioStatus: r.status } }
              : { status: "failed",
                  // The REAL Twilio message first — the generic hint
                  // once replaced error 63016's actual cause and cost a
                  // diagnosis cycle.
                  error: twilioErrorLine(r) +
                    (r.code === 63016
                      ? " — hint: freeform outside the 24h window; " +
                        "use an approved template"
                      : "") });
            return;
          }
          if (action === "createWaTemplates") {
            // Build the vendor templates that have no coverage, over
            // Twilio's Content API, and register the SIDs.
            //
            // This used to be a twenty-step console walkthrough handed
            // to the owner. The credentials are already here and Twilio
            // exposes the operation as an API — asking a human to
            // retype two message bodies into a form was a chore we
            // invented, not a setup step.
            //
            // Idempotent by EVENT: an event already covered by an
            // enabled template is skipped, so pressing this twice
            // creates nothing and disturbs no hand-registered template.
            // eslint-disable-next-line global-require
            const { ensureVendorTemplates } =
              require("../functions/wa-content-api");
            const results = await ensureVendorTemplates(db, cfg, {
              only: Array.isArray(params.events) ? params.events : null,
            });
            const created = results.filter((r) => r.ok);
            const failed = results.filter((r) => r.ok === false);
            log.info("createWaTemplates", { email,
              created: created.length, failed: failed.length });
            await finish(failed.length && !created.length
              ? { status: "failed",
                  error: failed.map((f) => `${f.event}: ${f.error}`)
                    .join("; ") }
              : { status: "done", result: { results } });
            return;
          }
          if (action === "previewWaVariables") {
            // Exactly what a live send would put in the variables, for
            // the chosen service. Nothing is sent.
            //
            // The admin's preview dialog used to carry its own
            // hardcoded samples — a flight-shaped block shown for every
            // service, including hotels and visas. It was the only
            // place anybody looked to answer "what does the supplier
            // actually receive", and it answered from a different
            // source than the sender. So it has no source of its own
            // any more; it asks.
            // eslint-disable-next-line global-require
            const { testTemplateVariables } =
              require("../functions/wa-templates");
            const svc = String(params.service || "flight");
            const reg = (await db.doc("settings/serviceRegistry").get())
              .data() || {};
            await finish({ status: "done",
              result: { service: svc,
                variables: testTemplateVariables(svc, reg[svc] || null) } });
            return;
          }
          if (action === "testWaTemplate") {
            // What would a vendor receive? Send the registered template
            // to the CEO number with sample variables — the one honest
            // way to check a Content SID is approved and live.
            const tSnap = await db.collection("vendorWaTemplates")
              .doc(String(params.templateId || "")).get();
            const t = tSnap.data();
            if (!t || !t.sid) {
              await finish({ status: "failed",
                error: "template not found" });
              return;
            }
            const ceo = normalizePhone(((await db
              .doc("settings/notifications").get()).data() || {})
              .ceoWhatsApp);
            if (!ceo) {
              await finish({ status: "failed",
                error: "no CEO WhatsApp number set (Settings → " +
                  "notifications)" });
              return;
            }
            // The SAME builder the real send uses, on a sample request
            // for the service being tested.
            //
            // These three values used to be assembled inline, right
            // here, with a literal newline in {{3}} — which Meta
            // forbids in a variable. So every Test returned Twilio
            // 21656 while the real path, which has always gone through
            // templateVariables and has always been flattened, worked
            // fine. A test that does not exercise the code it is
            // testing is worse than no test: this one reported a
            // catastrophic failure that was not happening, and could
            // never have caught one that was.
            //
            // `service` lets the admin test any of the eight services;
            // the template's own service wins when it has one, since
            // that is what it would really be sent for.
            // eslint-disable-next-line global-require
            const { testTemplateVariables, variableProblems } =
              require("../functions/wa-templates");
            const svcKey = String(params.service || t.service || "flight");
            const registry = (await db.doc("settings/serviceRegistry")
              .get()).data() || {};
            const vars = testTemplateVariables(svcKey,
              registry[svcKey] || null);
            // Everything Meta will refuse, named, before we spend the
            // call. A 21656 body says only "The Content Variables
            // parameter is invalid" — true, and identical for six
            // different causes.
            const bad = variableProblems(vars);
            if (bad.length) {
              await finish({ status: "failed",
                error: `variables would be refused by Meta: ` +
                  `${bad.join("; ")}` });
              return;
            }
            const r = await sendWhatsApp(cfg.sid, cfg.token, cfg.from,
              ceo, "", { contentSid: String(t.sid),
                contentVariables: vars });
            log.info("testWaTemplate", { email, ok: r.ok, service: svcKey,
              status: r.status, code: r.code, sid: r.sid });
            await finish(r.ok
              ? { status: "done",
                  result: { sent: true, to: "CEO", sid: r.sid || "",
                    service: svcKey, twilioStatus: r.status,
                    // What actually went out, so the admin can read the
                    // message the supplier would get without waiting
                    // for the phone.
                    variables: vars } }
              : { status: "failed",
                  // Verbatim Twilio code + message — a synchronous 400
                  // creates no message resource, so this body is the
                  // ONLY record of why. Hints only when they match the
                  // code.
                  error: twilioErrorLine(r) +
                    (r.code === 21655 || r.code === 21656
                      ? " — hint: check the Content SID / variables " +
                        "against the approved template"
                      : "") });
            return;
          }
          if (action === "validateWaTemplate" ||
              action === "validateWaTemplates") {
            // Registered and will-deliver are different facts. Twilio
            // says whether the SID exists on THIS account; Meta says
            // whether it will be delivered business-initiated. The
            // verdict is stamped on the template document so the admin
            // list, the send-time guard and the daily cron all read the
            // same answer instead of each asking separately.
            // eslint-disable-next-line global-require
            const { validateTemplate, validateAllTemplates } =
              require("../functions/wa-validate");
            if (action === "validateWaTemplates") {
              const results = await validateAllTemplates(db, cfg, { log });
              await finish({ status: "done",
                result: { results, checked: results.length,
                  approved: results.filter((r) => r.status === "approved")
                    .length } });
              return;
            }
            const tRef = db.collection("vendorWaTemplates")
              .doc(String(params.templateId || ""));
            const t = (await tRef.get()).data();
            if (!t || !t.sid) {
              await finish({ status: "failed",
                error: "template not found" });
              return;
            }
            const check = await validateTemplate(cfg, t.sid);
            await tRef.set({ check }, { merge: true }).catch(() => {});
            log.info("validateWaTemplate", { email,
              status: check.status, approval: check.approval || "" });
            await finish({ status: "done", result: check });
            return;
          }
          // OTP pair. The code lives on the vendor doc server-side and
          // expires in 10 minutes; three fields, cleared on success.
          // Same vendors -> hotelVendors fallback the delivery paths use.
          let vRef = db.collection("vendors")
            .doc(String(params.vendorId || ""));
          let vSnap = await vRef.get();
          if (!vSnap.exists) {
            vRef = db.collection("hotelVendors")
              .doc(String(params.vendorId || ""));
            vSnap = await vRef.get();
          }
          const v = vSnap.data();
          if (!v) {
            await finish({ status: "failed", error: "vendor not found" });
            return;
          }
          if (action === "vendorOtpSend") {
            const to = normalizePhone(v.phone);
            if (!to) {
              await finish({ status: "failed",
                error: "vendor has no usable WhatsApp number" });
              return;
            }
            const code = String(Math.floor(100000 + Math.random() * 900000));
            await vRef.set({ waOtp: code,
              waOtpAt: new Date().toISOString() }, { merge: true });
            const r = await sendWhatsApp(cfg.sid, cfg.token, cfg.from, to,
              `MavensFly Travel & Tours — your WhatsApp verification ` +
              `code is ${code}. Share it with the MavensFly team to ` +
              "activate request notifications.");
            await finish(r.ok
              ? { status: "done", result: { sent: true } }
              : { status: "failed", error: twilioErrorLine(r) });
            return;
          }
          // vendorOtpCheck
          const fresh = v.waOtpAt &&
            Date.now() - Date.parse(v.waOtpAt) < 10 * 60 * 1000;
          if (!v.waOtp || !fresh) {
            await finish({ status: "failed",
              error: "no active code — send a new one" });
            return;
          }
          if (String(params.code || "").trim() !== String(v.waOtp)) {
            await finish({ status: "failed", error: "wrong code" });
            return;
          }
          await vRef.set({
            whatsappVerified: true,
            whatsappVerifiedAt: new Date().toISOString(),
            whatsappVerifiedBy: email,
            waOtp: null, waOtpAt: null,
          }, { merge: true });
          await finish({ status: "done", result: { verified: true } });
          return;
        }
        if (action === "testEmail") {
          // Exercises the real email chain (SMTP vault -> Gateway ->
          // legacy) with a server-authoritative recipient: the signed-in
          // admin's OWN mailbox. Never client-supplied — this route must
          // not be an email relay.
          // eslint-disable-next-line global-require
          const { sendEmail } = require("../functions/email-channel");
          const er = await sendEmail(db, settings, {
            to: email,
            subject: "MavensFly email channel test",
            text: "This is a test email from the MavensFly admin panel." +
              "\n\nIf you are reading it, the email channel is armed and" +
              " customer quotations will deliver.",
          });
          log.info("testEmail", { email, ok: er.ok, via: er.via });
          await finish(er.ok
            ? { status: "done", result: { sent: true, via: er.via } }
            : { status: "failed",
                error: `${er.via}: ${er.error || "send failed"}` });
          return;
        }
        if (action === "testGateway") {
          // The Gateway's health GET with the server-held token: its
          // `auth` field (valid/invalid) is the diagnostic that was
          // missing the night the admin token was blank and the health
          // check stayed green while every write bounced.
          //
          // Retried like postGateway: ~1 in 6 Apps Script answers is
          // Google's transient HTML page, and a Test now that flaps
          // "unreachable" on a healthy Gateway is the operator-lying
          // failure mode all over again. Measured live: two of three
          // presses reported false-unreachable before this retry.
          let parsed = null;
          let ok = false;
          for (let attempt = 0; attempt < 3 && !parsed; attempt++) {
            if (attempt) await new Promise((r2) => setTimeout(r2, 1500));
            try {
              const hr = await fetch(
                `${settings.gatewayUrl}?token=` +
                  encodeURIComponent(settings.sheetToken || ""),
                { redirect: "follow" });
              const body = await hr.json().catch(() => null);
              if (body) { parsed = body; ok = hr.ok; }
            } catch { /* retry */ }
          }
          await finish({
            status: "done",
            result: {
              reachable: !!(ok && parsed && parsed.ok === true),
              auth: (parsed && parsed.auth) || "unknown",
              version: (parsed && parsed.version) ?? null,
            },
          });
          return;
        }
        if (action === "needBooking" || action === "paymentReceived") {
          // §5 and §9. The client accepted the price and wants the
          // reservation held before paying; or the money has arrived and
          // the supplier may issue. Everything is server-authoritative:
          // the vendor is the one the desk already selected (recorded on
          // the request), never client-supplied, so this route cannot be
          // used to WhatsApp an arbitrary supplier — and "issue it" is
          // the one instruction that must never be addressable.
          // eslint-disable-next-line global-require
          const { announceNeedBooking, announcePaymentReceived } =
            require("../functions/quote-outcome");
          // eslint-disable-next-line global-require
          const { twilioConfig, sendWhatsApp } =
            require("../functions/twilio");
          const id = String(params.requestId || "");
          const snap = await db.collection("hotelRequests").doc(id).get();
          const reqData = snap.data();
          if (!reqData) {
            await finish({ status: "failed", error: "request not found" });
            return;
          }
          const announce = action === "paymentReceived"
            ? announcePaymentReceived : announceNeedBooking;
          const r = await announce(db, id, reqData, {
            log, sendWhatsApp, twilioConfig,
            note: String(params.note || "").slice(0, 400),
          });
          log.info(action, { email, id,
            sheet: (r.sheet || {}).ok === true,
            whatsapp: (r.whatsapp || {}).ok === true });
          if (r.skipped) {
            await finish({ status: "failed", error: r.skipped });
            return;
          }
          // Both legs are reported. An operator told "sent" when only
          // the sheet moved will assume the supplier has been reached,
          // and a supplier who was never reached does not book.
          await finish({
            status: (r.sheet || {}).ok === true ? "done" : "failed",
            ...((r.sheet || {}).ok === true ? {} : {
              error: `sheet not updated: ${(r.sheet || {}).error ||
                "unknown"}`,
            }),
            result: {
              vendor: r.vendorName || r.vendor || "",
              sheetUpdated: (r.sheet || {}).ok === true,
              whatsappSent: (r.whatsapp || {}).ok === true,
              whatsappError: (r.whatsapp || {}).error ||
                (r.whatsapp || {}).skipped || "",
            },
          });
          return;
        }
        if (action === "emailQuote") {
          // The desk's "Email quotation" button. Everything that matters
          // is SERVER-authoritative: the recipient is the request's own
          // stored customer email (never client-supplied — this route
          // must not be an email relay), the price is the selling chain
          // the approval stamped, and the body is the same composer the
          // automatic approval email uses, so the two channels can never
          // quote different terms.
          const reqSnap = await db.collection("hotelRequests")
            .doc(String(params.requestId || "")).get();
          const reqData = reqSnap.data();
          if (!reqData) {
            await finish({ status: "failed", error: "request not found" });
            return;
          }
          const to = validEmail(reqData.email);
          if (!to) {
            await finish({ status: "failed",
              error: "this request has no customer email address" });
            return;
          }
          const rate = Number(reqData.sellingPkr || 0) ||
            Number(reqData.confirmedRatePkr || 0) ||
            Number(reqData.tentativeRatePkr || 0);
          if (!rate) {
            await finish({ status: "failed",
              error: "no selling rate on the request yet — approve a " +
                "quotation first" });
            return;
          }
          // The FULL document, not a text digest: the same reviewed
          // ticket, service-aware doc model, HTML body and PDF
          // attachment the automatic approval email carries — and the
          // same channel chain (SMTP first, Gateway MailApp second),
          // so the button works when SMTP is armed and no Gateway is
          // configured at all. The audit caught this path sending a
          // plain-text, ticketless, attachment-less mail through the
          // Gateway only; "the same composer" was a comment, not a
          // fact.
          let ticket = null;
          let selectedQuote = null;
          try {
            const q = await db.collection("hotelQuotes")
              .doc(String(reqData.selectedQuoteId || "")).get();
            selectedQuote = q.data() || null;
            ticket = (selectedQuote || {}).ticket || null;
          } catch { /* renders without the flight table */ }
          let payment = null;
          try {
            payment = (await db.doc("settings/payment").get())
              .data() || null;
          } catch { /* no payment block */ }
          let branding = null;
          try {
            branding = (await db.doc("settings/docs").get())
              .data() || null;
          } catch { /* built-in wording */ }
          let registry = null;
          try {
            // eslint-disable-next-line global-require
            const { loadRegistry } =
              require("../functions/service-registry.js");
            registry = await loadRegistry(db);
          } catch { /* hardcoded labels */ }
          let docModel = null;
          try {
            // eslint-disable-next-line global-require
            const { buildDocModel, bookingFromRequest } =
              require("../functions/quote-doc-model.js");
            docModel = buildDocModel(reqData, rate,
              { ticket, quote: selectedQuote, registry,
                booking: bookingFromRequest(reqData) });
          } catch { /* bare-ticket email still goes */ }
          const { subject, body, html } =
            composeEmail(reqData, rate, ticket, docModel);
          let attachments;
          try {
            // eslint-disable-next-line global-require
            const { buildQuotationPdf } = require("../functions/quote-pdf");
            // The same numbered document the WhatsApp link renders —
            // see the /quote-pdf route and customer-email.js.
            // eslint-disable-next-line global-require
            const { stampQuotation } =
              require("../functions/quotation-number.js");
            const stamp = await stampQuotation(db, String(params.requestId),
              reqData, rate, { log });
            const pdf = await buildQuotationPdf(reqData, rate, ticket,
              { quote: selectedQuote, payment, branding, registry,
                quotationLabel: stamp.revision ? stamp.label : "" });
            attachments = [{
              filename: "MavensFly-quotation-" +
                `${reqData.number || params.requestId}.pdf`,
              content: pdf,
              contentType: "application/pdf",
            }];
          } catch { /* the branded HTML email is still the quotation */ }
          // eslint-disable-next-line global-require
          const { sendEmail } = require("../functions/email-channel");
          const er = await sendEmail(db, settings,
            { to, subject, text: body, html,
              ...(attachments ? { attachments } : {}) }, {});
          log.info("emailQuote", { email, requestId: params.requestId,
            ok: er.ok, via: er.via });
          await finish(er.ok
            ? { status: "done",
                result: { sent: true, subject, via: er.via } }
            : { status: "failed",
                error: String(er.error || "email send failed")
                  .slice(0, 300) });
          return;
        }
        if (action === "syncLeadSheet") {
          // The full import (or, with dryRun, the connection test):
          // orchestrated here rather than forwarded raw, because the
          // Gateway only READS — mapping, dedupe and the CRM writes are
          // this server's job, and the same engine runs on the cron.
          // eslint-disable-next-line global-require
          const { syncLeadSheet } = require("./sheets-import");
          const connSnap = await db.collection("sheetConnections")
            .doc(String(params.connectionId || "")).get();
          if (!connSnap.exists) {
            await finish({ status: "failed",
              error: "no such sheet connection" });
            return;
          }
          const result = await syncLeadSheet(db, settings,
            { id: connSnap.id, ...connSnap.data() },
            { postGateway, dryRun: params.dryRun === true });
          log.info("syncLeadSheet", { email,
            connection: connSnap.id, dryRun: params.dryRun === true,
            ok: result.ok, imported: result.imported });
          await finish(result.ok
            ? { status: "done", result }
            : { status: "failed",
                error: String(result.error || "sync failed") });
          return;
        }
        // The booking register's per-service tabs are DERIVED from the
        // one service registry and sent with the request, rather than
        // being a list the Apps Script carries. The Gateway is deployed
        // by hand; a list living there goes stale the moment a service
        // is added and nobody remembers to redeploy — which is exactly
        // how the live sheet ended up with no `Tours` tab while tour
        // bookings were already landing on Services. Sending it means
        // adding a service to SERVICE_LABELS adds its tab on the next
        // refresh, with no second edit and no Apps Script deployment.
        // Adopting an existing sheet as a customer register: refused
        // when any vendor record holds that sheet. Every lead's name,
        // phone and email would otherwise land in a sheet a supplier
        // has Editor access to, with no error anywhere — the register
        // works, the supplier reads it.
        if (action === "setCentralLeadsSheet" ||
            action === "setBookingSheet") {
          const holder = await vendorHoldingSheet(db, params.sheetId);
          if (holder) {
            await finish({ status: "failed",
              error: `that is ${holder}'s vendor sheet — a supplier can ` +
                "read it. The " +
                (action === "setBookingSheet"
                  ? "Confirmed Booking Data register"
                  : "Central Leads register") +
                " must be a sheet no vendor has been given." });
            return;
          }
        }
        // ── A ROUTE THAT OPENED ANY SPREADSHEET IT WAS HANDED ──────
        //
        // readLeadsSheet forwarded a client-supplied `sheetId` and the
        // Gateway opened it with no allow-list check at all — so anyone
        // who could reach this action could read up to 5,000 rows of
        // ANY spreadsheet the company Google account can open: a
        // supplier's confidential rate sheet, the Confirmed Booking
        // Data register, the Central Leads register with every
        // customer's name and phone number. The /vendors collection is
        // gated on procurement.view precisely because a vendor record
        // carries that sheet's credential; this route went around it.
        //
        // The id must now name a sheet the CRM already knows about, and
        // WHICH register it is in decides who may open it:
        //
        //   sheetConnections  a campaign lead sheet — customer names and
        //                     numbers. The sheets/CRM keys, as above.
        //   hotelVendors      a LEGACY vendor's own quote sheet, read by
        //                     the desk's quote pull and by the vendor
        //                     diagnostics through the same action. That
        //                     is supplier pricing, so procurement.manage
        //                     — the key that opens the vendor record
        //                     holding the id in the first place.
        //
        // Anything else is refused. Leaving the vendor case out is not
        // "safer": fetchRows falls back to the public CSV export, which
        // 404s on a private sheet, and the desk then asks the operator
        // to publish a supplier's rates to the open web.
        if (action === "readLeadsSheet") {
          const wanted = String(params.sheetId || "");
          const byId = String(params.connectionId || "");
          const conns = await db.collection("sheetConnections").get()
            .catch(() => null);
          const conn = (conns ? conns.docs : []).find((d) => byId
            ? d.id === byId
            : String((d.data() || {}).sheetId || "") === wanted);
          if (conn) {
            // Whatever the client sent, the STORED id is what goes on.
            const c = conn.data() || {};
            params.sheetId = String(c.sheetId || "");
            if (c.tabName) params.tab = String(c.tabName);
            if (c.gid) params.gid = String(c.gid);
            delete params.connectionId;
          } else {
            // The same helper the register guard below uses, so "a
            // vendor's sheet" means one thing in this file.
            const holder = await vendorHoldingSheet(db, wanted);
            if (!holder) {
              await finish({ status: "failed",
                error: "that sheet is not a registered lead connection " +
                  "or vendor sheet — connect it under Google Sheets, or " +
                  "save it on the vendor, first" });
              return;
            }
            if (!holdsPerm("procurement.manage")) {
              await finish({ status: "failed",
                error: `that is ${holder}'s own quote sheet — reading ` +
                  "it needs the Procurement · Manage permission" });
              return;
            }
            delete params.connectionId;
          }
        }
        const bookingSheetActions = ["createBookingSheet",
          "setBookingSheet", "refreshBookingSheet"];
        const extra = bookingSheetActions.includes(String(action))
          // eslint-disable-next-line global-require
          ? { serviceViews: require("../functions/booking-mirror")
              .bookingServiceViews() }
          : {};
        // ── Quotation actions: a DIFFERENT upstream ──────────────────
        // Not the vendor Gateway (settings.gatewayUrl) and not the
        // vendor sheetToken: the quotation web app, with the vault-held
        // per-workspace token. runQuotationAction composes the web-app
        // calls (quotationSave: next -> upsert -> mirror write in ONE
        // job; quotationPdfStore is refused since the 2026-12-05
        // Drive removal — PDFs are download/print only)
        // and returns the finish() outcome directly. The `return` skips
        // the vendor-only handling below; the finally still releases
        // the per-quotation lock.
        if (QUOTATION_GATEWAY_ACTIONS.includes(String(action))) {
          // Quotations run on this system's own database only. The
          // Google Sheet engine is no longer reachable from here
          // (owner decision 2026-12-11).
          // Confirmed is reached through Confirm quotation only: that
          // step raises the one invoice. A bare status change would
          // leave a "confirmed" quotation with no sale behind it.
          if (action === "quotationStatus" &&
              ["Confirmed", "Partially Paid", "Fully Paid", "Paid Closed",
                "Closed"].includes(String(params.status || ""))) {
            await finish({ status: "failed", code: "use_confirm",
              error: "Use Confirm quotation: it raises the invoice and " +
                "sets the quotation to Confirmed." });
            return;
          }
          let out;
          {
            // eslint-disable-next-line global-require
            const { runNativeQuotationAction } =
              require("../functions/quotation-native");
            // Drive PDF storage was REMOVED 2026-12-05 (owner
            // decision: PDFs are download/print only). No storage
            // adapter is wired any more; the native engine refuses
            // quotationPdfStore with pdf_store_disabled, and the
            // DRIVE_* env vars are now read by nobody (owner may
            // delete them in Coolify at leisure).
            out = await runNativeQuotationAction({
              db, log, postGateway, action, params, by: email,
              // M7 staff scoping: the verified identity + the staff
              // document loaded for the permission check above.
              // List actions filter to this viewer's own rows
              // server-side (functions/staff-scope.js); the sheet
              // engine below has no list action and needs none.
              viewer: { email, staff: callerStaff },
            });
          }
          log.info("admin gateway quotation", {
            email, action, ok: out.status === "done",
            code: out.code || "",
          });
          await finish(out);
          return;
        }
        const r = await postGateway(settings.gatewayUrl, {
          token: settings.sheetToken || "",
          action,
          ...params,
          ...extra,
        });
        if (action === "rotateToken" && r.ok) {
          // The Gateway has already rotated. If this write fails, the
          // two ends part: every later call authenticates with the
          // token Firestore still holds, which the Gateway no longer
          // accepts — and the rotate button cannot repair it, because
          // it authenticates the same way. Someone then has to edit a
          // Script Property by hand. Retried, and if it still will not
          // write the operator is told WHICH end moved.
          let stored = false;
          for (let attempt = 1; attempt <= 3 && !stored; attempt++) {
            try {
              await db.doc("settings/integrations")
                .set({ sheetToken: String(params.newToken || "") },
                  { merge: true });
              stored = true;
            } catch (e) {
              if (attempt === 3) {
                log.error("token rotated on the Gateway only", {
                  error: String(e).slice(0, 200) });
                await finish({ status: "failed",
                  error: "the Gateway now holds the NEW token and this " +
                    "server could not store it — every sheet call will " +
                    "fail until it is saved. Press Rotate again with " +
                    "the same new token." });
                return;
              }
              await new Promise((rs) => setTimeout(rs, attempt * 250));
            }
          }
          // Every supplier endpoint re-proves itself against the NEW
          // token: tokenOk flips false HERE, server-side, and the next
          // successful pull flips it back per vendor. The client used
          // to own this flagging and skipped it whenever the operator
          // closed the rotate dialog before the sweep finished.
          try {
            for (const colName of ["vendors", "hotelVendors"]) {
              const vs = await db.collection(colName)
                .where("enabled", "==", true).get();
              for (const d of vs.docs) {
                await d.ref.update({ tokenOk: false }).catch(() => {});
              }
            }
          } catch { /* best-effort — the rotation itself stands */ }
        }
        // The register's identity is server state, not a browser field:
        // the fan-out and the cron read it from settings, so it is
        // stored the moment the Gateway confirms the sheet exists.
        if ((action === "createCentralLeadsSheet" ||
             action === "setCentralLeadsSheet") &&
            r.ok && r.parsed && r.parsed.sheetId) {
          await db.doc("settings/integrations").set({
            centralLeadsSheetId: String(r.parsed.sheetId),
            centralLeadsUrl: String(r.parsed.url || ""),
            centralLeadsEnabled: true,
          }, { merge: true });
        }
        // Same reasoning for the booking register: the mirror listener
        // and the heal cron read the id from settings, so it is stored
        // the moment the Gateway confirms the sheet exists rather than
        // being typed into a browser field.
        if ((action === "createBookingSheet" ||
             action === "setBookingSheet") &&
            r.ok && r.parsed && r.parsed.sheetId) {
          await db.doc("settings/integrations").set({
            bookingSheetId: String(r.parsed.sheetId),
            bookingSheetUrl: String(r.parsed.url || ""),
            bookingMirrorEnabled: true,
          }, { merge: true });
        }
        log.info("admin gateway", { email, action, ok: r.ok,
          status: r.status });
        await finish(r.ok
          ? { status: "done", result: r.parsed || {} }
          : { status: "failed",
              error: (r.parsed && r.parsed.error) || r.body ||
                "gateway unreachable" });
      } catch (e) {
        await finish({ status: "failed", error: String(e).slice(0, 300) });
      } finally {
        // Only the run that HOLDS the lock may release it: jobs on
        // different targets never share a key, and a 409'd press never
        // reaches this code.
        if (lockKey && runningGatewayJobs.get(lockKey) === jobRef.id) {
          runningGatewayJobs.delete(lockKey);
        }
      }
    } catch (e) {
      next(e);
    }
  });

  /**
   * Campaign analytics (Marketing Pages CMS). Public and unauthenticated
   * on purpose — a page view IS anonymous — but it can only increment
   * three known counters on an existing campaign document; it can never
   * create documents or write anything else.
   */
  app.post("/campaign/track", async (req, res, next) => {
    try {
      const slug = String((req.body || {}).slug || "").slice(0, 80);
      const type = String((req.body || {}).type || "");
      const field = { view: "views", wa: "waClicks", lead: "leads" }[type];
      if (!slug || !field) {
        res.status(400).json({ error: "slug and type required" });
        return;
      }
      // 60 events a minute per IP is far above any human browsing a
      // promo page; a curl loop hits the wall in one second. The map
      // is cleared, not pruned, at 5,000 entries — losing every bucket
      // once in a while merely lets everyone start a fresh minute.
      const nowMs = Date.now();
      const ip = String(req.ip || "");
      const bucket = trackBuckets.get(ip) || { n: 0, at: nowMs };
      if (nowMs - bucket.at > 60000) { bucket.n = 0; bucket.at = nowMs; }
      bucket.n++;
      if (trackBuckets.size > 5000) trackBuckets.clear();
      trackBuckets.set(ip, bucket);
      if (bucket.n > 60) {
        res.status(429).json({ error: "too many events" });
        return;
      }
      // Slug -> docRef, cached 60s with misses included: a busy page
      // costs ONE query a minute instead of one per view, and a bad
      // slug hammered in a loop bills one query a minute, not one per
      // attempt. The increment below stays per-hit and atomic.
      let hit = trackSlugCache.get(slug);
      if (!hit || nowMs - hit.at > 60000) {
        const snap = await db.collection("marketingPages")
          .where("slug", "==", slug).limit(1).get();
        if (trackSlugCache.size > 500) trackSlugCache.clear();
        hit = { ref: snap.empty ? null : snap.docs[0].ref, at: nowMs };
        trackSlugCache.set(slug, hit);
      }
      if (!hit.ref) {
        // No campaign doc yet (seeded-default period): count nothing,
        // fail nothing — the page must never care.
        res.json({ ok: true, counted: false });
        return;
      }
      // FieldValue.increment: atomic, one write, and two concurrent
      // page views both count — the old read-modify-write lost one of
      // them, and this endpoint fires on EVERY promo page view.
      // Injected like startListeners' FieldValue; the test rig's fake
      // db has no sentinel support, so it keeps the read-modify-write.
      if (FieldValue) {
        await hit.ref.update({ [field]: FieldValue.increment(1) })
          .catch(() => {});
      } else {
        const cur = (await hit.ref.get()).data() || {};
        await hit.ref.update({
          [field]: (Number(cur[field]) || 0) + 1,
        }).catch(() => {});
      }
      res.json({ ok: true, counted: true });
    } catch (e) {
      next(e);
    }
  });

  // Closed months, approvals, record history, overdue list, nightly
  // backups and the WhatsApp sender.
  // eslint-disable-next-line global-require
  const { runDriveBackup } = require("../functions/offsite-backup.js");
  const { drive, driveState } = documents;
  app.locals.driveBackup = (o) => runDriveBackup(db,
    { drive, driveState, ...o });
  // eslint-disable-next-line global-require
  require("./safeguards-routes.js")(app,
    { db, express, requireStaffAny, SUPER_ADMINS, log, driveState,
      driveBackup: app.locals.driveBackup });

  app.use((req, res) => res.status(404).json({ error: "not found" }));

  // Global error handler: log the details server-side, tell the caller
  // nothing about internals.
  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => {
    log.error("request failed", {
      path: req.path,
      error: String(err && err.stack ? err.stack : err).slice(0, 800),
    });
    // "lookup failed" is not an error message.
    //
    // Diagnostics showed the operator "Sheet Gateway: ERROR — lookup
    // failed", which names neither the cause nor the target, and cost
    // hours on 14 Aug. Classify the failure so the panel can say which
    // thing is unreachable. Nothing internal leaks: these are transport
    // facts about OUR dependencies, not about the caller's request.
    const raw = String(err && err.message ? err.message : err);
    const classify = () => {
      if (/timed out after|DEADLINE_EXCEEDED|ETIMEDOUT/i.test(raw)) {
        return {
          error: "config read timed out — cannot load gateway URL/token",
          cause: "config_timeout",
        };
      }
      if (/ENOTFOUND|EAI_AGAIN|getaddrinfo/i.test(raw)) {
        const host = (raw.match(/([a-z0-9.-]+\.[a-z]{2,})/i) || [])[1] || "";
        return { error: `DNS lookup failed${host ? ` for ${host}` : ""}`,
          cause: "dns" };
      }
      if (/ECONNREFUSED|ECONNRESET|EHOSTUNREACH|socket hang up/i.test(raw)) {
        return { error: `connection failed: ${raw.slice(0, 120)}`,
          cause: "connect" };
      }
      if (/RESOURCE_EXHAUSTED|Quota exceeded/i.test(raw)) {
        return { error: "Firestore daily quota exhausted — resets at " +
          "midnight Pacific", cause: "quota" };
      }
      if (/PERMISSION_DENIED|UNAUTHENTICATED/i.test(raw)) {
        return { error: "credentials rejected by Firestore",
          cause: "auth" };
      }
      return { error: raw.slice(0, 200) || "request failed",
        cause: "unknown" };
    };
    if (!res.headersSent) res.status(500).json(classify());
  });

  return app;
}

module.exports = { createApp };
