/**
 * Quotation channel — web admin -> deployed Apps Script quotation web app.
 *
 * The deployed web app ("MavensFLY Quotations Automation") is the system
 * of record: it issues `MFLY-<TYPE>-<YEAR>-<NNNN>` under its script lock,
 * saves the central-database row + snapshot + line items, stores a
 * locally-rendered PDF (sent to it as base64 by the Dart client) into
 * the workspace's Drive folder, and creates bookings / vouchers. This
 * module is the ONLY place that knows the web-app wire shape, and the
 * ONLY place that holds the workspace token.
 *
 * D-09 (owner decision 2026-11-10 23:47 PKT — local code rendering
 * only): the server-side render step is REMOVED from this flow. The
 * Dart client renders the PDF locally with its own code renderers and
 * sends the bytes to the server; the server stores them via the
 * `storePdf` web-app action (`quotationPdfStore` gateway action).
 * Nothing in this file renders a PDF any more.
 *
 * ── WHAT THE BROWSER NEVER SEES ──────────────────────────────────────────
 *
 * The per-workspace token lives in the Firestore vault
 * `secrets/quotation` (fields below) — or, as a fallback, in Coolify env
 * vars — and is attached to the /exec POST here, server-side. The Dart
 * client sends only its Firebase ID token to /admin/gateway; the token
 * never appears in a report, a test fixture (tests use
 * "test-token-placeholder"), or a browser bundle. The "API Secret"
 * setting in the Admin workbook is DECORATIVE (no code path in the
 * deployed script reads or checks it) and is never used here.
 *
 * ── WIRE SHAPE: PROPOSED, NOT CONFIRMED (D-03 follow-up) ────────────────
 *
 * The browser `.gs` read closed the ACTION list + auth semantics
 * (per-workspace tokens via authenticateWorkspace_), but it did NOT record
 * the literal doPost JSON keys. The shape below follows the ONE proven
 * Apps Script wire shape in this repo (the vendor gateway: postGateway
 * sends `{token, action, ...}` as JSON). Every key is a constant in
 * QUOTATION_WIRE, so a correction after the ping probe is a one-line
 * change. PROBE DONE 2026-11-10 22:05 PKT (Morphi, live /exec): the
 * proposed `{token, action: "ping", workspaceId}` was REJECTED with
 * "Missing workspace / token"; `{token, action: "ping", ws: "MFLY-Q-01"}`
 * answered ok:true (staff EMP-001 Areeba, rateVersion d729b5a038). So the
 * wire key is `ws`, NOT `workspaceId` — workspaceField corrected below.
 *
 * ── NUMBERING: THE 9-UNKNOWN-NUMBERS LESSON ──────────────────────────────
 *
 * The script issues the number in a SEPARATE `next` call BEFORE the
 * central save (`upsert`). If the save then fails, the number is reserved
 * with NO audit entry — that gap is the mechanism behind the 9 UNKNOWN
 * numbers. So `quotationSave` runs next -> upsert -> mirror write inside
 * ONE server job (no browser round-trip between next and upsert, no gap
 * the user can interrupt), `next` is NEVER retried after a timeout
 * (GATEWAY_ACTION_POLICY: retries: 1), and an `upsert` failure is
 * reported HONESTLY with the issued number attached so the retry reuses
 * the SAME number (the server accepts `quotationNo` and skips `next`).
 * The PDF is NOT part of the save any more (D-09): the Dart client
 * renders it locally AFTER the save and stores it with the separate
 * `quotationPdfStore` action. A lost `next` reply (transport garbage
 * AFTER the script ran — measured ~1 in 6 POSTs to script.google.com)
 * is reported as `number_state_unknown`: the operator checks QUOTATION
 * NUMBER CONTROL / ACTIVITY before saving again, and NEVER presses
 * Save blindly.
 *
 * ── RENDER / STORE FAILURE IS NOT A SAVE FAILURE ─────────────────────
 *
 * The save returns `{quotationNo, theme}` with NO pdf fields: the PDF
 * does not exist yet at save time. The Dart client renders it locally
 * and stores it afterwards with `quotationPdfStore` (web-app action
 * `storePdf`). If that store fails, the job returns `pdf_store_failed`
 * on a quotation that is ALREADY SAVED — the UI surfaces it as a
 * pdfError on the saved quotation ("Saved as MFLY-… but the PDF could
 * not be stored in Drive: <message>. Tap Save PDF to Drive to try
 * again.") and the operator retries the STORE, never the save. A
 * render/store failure is a warning on a landed save, never a failed
 * save, and never silent success either: the save result carries no
 * pdfUrl precisely so the UI cannot present a quotation as "PDF ready"
 * when no PDF was stored. There is NO server-side render any more and
 * NO fallback to a different renderer presented as the system PDF: the
 * locally-rendered PDF is the system PDF, stored in Drive by `storePdf`.
 */

const CONFIRMED_FAMILY = ["Confirmed", "Partially Paid", "Fully Paid",
  "Paid Closed"];

/** Wire keys for the /exec POST. PROPOSED — see the header (M-7). */
const QUOTATION_WIRE = {
  tokenField: "token",
  actionField: "action",
  workspaceField: "ws",
  quotationField: "quotation",
  numberField: "quotationNo",
  themeField: "theme",
};

/** Gateway actions (server/app.js /admin/gateway) that ride this channel.
 * `quotationMasters` is served natively (functions/quotation-native.js);
 * on this sheet channel it answers `unsupported_action`, which the Dart
 * live masters source maps to the honest deploy-gated message. */
const QUOTATION_GATEWAY_ACTIONS = [
  "quotationSave",
  "quotationPdfStore",
  "quotationVoucher",
  "quotationStatus",
  "quotationBookings",
  "quotationMasters",
];

/**
 * Largest locally-rendered PDF the server accepts for storage, in
 * decoded bytes (10 MiB; ~13.4 MiB on the wire as base64). A
 * multi-page quotation PDF renders to well under 1 MiB, so 10 MiB is
 * generous headroom; the cap bounds the in-memory base64 string and
 * the Apps Script POST / Drive upload the `storePdf` call has to carry.
 * Anything larger is rejected BEFORE any web-app call, so a bad upload
 * can never half-land in Drive.
 */
const MAX_PDF_BYTES = 10 * 1024 * 1024;

/**
 * Quotation connection, same contract as smtpCreds in email-channel.js:
 * the write-only Firestore vault (`secrets/quotation`, filled by the
 * owner/admin in Admin -> Integrations) wins, environment variables are
 * the fallback. Values are never logged. Placeholders only, anywhere:
 *   webAppUrl: "SET_IN_COOLIFY_ENV" / vault value
 *   workspaceId: "SET_IN_COOLIFY_ENV" / vault value (expected "ADMIN")
 *   workspaceToken: "SET_IN_COOLIFY_ENV" / vault value
 */
async function quotationCreds(db, env = process.env) {
  let d = {};
  try {
    d = (await db.doc("secrets/quotation").get()).data() || {};
  } catch { /* fall back to env */ }
  return {
    webAppUrl: d.webAppUrl || env.QUOTATION_WEB_APP_URL || "",
    workspaceId: d.workspaceId || env.QUOTATION_WORKSPACE_ID || "",
    workspaceToken: d.workspaceToken || env.QUOTATION_WORKSPACE_TOKEN || "",
  };
}

class QuotationChannelError extends Error {
  constructor(code, message, issuedNumber = null) {
    super(message);
    this.code = code;
    this.issuedNumber = issuedNumber;
  }
}

/**
 * One call to the quotation web app. `postGateway` is injected (the
 * shared helper from request-fanout.js, with its per-action retry
 * policy). Returns the parsed JSON body.
 *
 * A definitive JSON error (parsed.ok === false) is the script's real
 * answer and returns immediately. A lost reply (no JSON: transport
 * garbage, 5xx, abort) throws with code "transport_lost" — the caller
 * decides whether that is safe to retry (upsert: yes, it is keyed on
 * the number; next/voucher: NO, they mint numbers).
 */
async function callQuotationWebApp({ postGateway, creds, action, params = {},
  log = null }) {
  // The script derives handler params from `body.payload`
  // (`const p = body.payload || {}` — verified live 2026-11-27);
  // storePdf_ is the one handler that reads `body.*` directly.
  // Send BOTH: flat keys (storePdf) and the same params nested under
  // `payload` (every other handler). Extra keys are ignored.
  const payload = {
    [QUOTATION_WIRE.tokenField]: creds.workspaceToken,
    [QUOTATION_WIRE.actionField]: action,
    [QUOTATION_WIRE.workspaceField]: creds.workspaceId,
    ...params,
    payload: params,
  };
  const r = await postGateway(creds.webAppUrl, payload);
  if (r.ok && r.parsed) return r.parsed;
  if (r.parsed && r.parsed.ok === false) {
    throw new QuotationChannelError(
      String(r.parsed.error || r.parsed.code || "webapp_error"),
      String(r.parsed.message || r.parsed.error || "quotation system error"));
  }
  // No well-formed JSON: we do NOT know whether the script ran.
  throw new QuotationChannelError("transport_lost",
    `no answer from the quotation system (HTTP ${r.status || "?"})`);
}

const issuedNumberOf = (parsed) => {
  const p = parsed || {};
  // The deployed script returns the issued number under `no`
  // (verified live 2026-11-27: `next` -> {ok:true, no:"MFLY-..."}).
  return String(p.no || p.quotationNo || p.number || p.quotationNumber || "");
};

// The script's `next` reads `p.type` as the quotation-type NAME and
// resolves the number code from QUOTATION TYPES (verified live
// 2026-11-27). The wizard sends a type CODE, so map code -> the exact
// sheet name here. Unknown codes fall through to the script default.
const TYPE_LABEL_BY_CODE = {
  UMR: "Umrah Full Package",
  HTL: "Hotel Quotation",
  VSA: "Umrah Visa",
  TRN: "Transport + Ziyarat",
  TUR: "Tour Package",
  VIS: "Visit Visa",
  TKT: "Air Ticket",
  OTH: "Custom / Other Service",
};

// The script's upsert chain (centralUpsert_ -> upsertDb_ /
// writeLineItems_ / writePaymentsLedger_) expects the STAFF
// quotation shape built by readTemplate_ (verified live 2026-11-28):
// line items FLAT at q.hotels/q.visas/q.transport/q.other, customer
// fields wa/nat/takeoff/ret/days, q.type (label), q.summary
// (discType/discValue/roe), payments {date, method, ref, amount}.
// The wizard draft nests lines under `lines`, prices under
// `pricing`, trip fields under `trip` — upsertDb_ throws on the
// missing q.hotels ("reading 'filter'"). Map the draft into the
// staff shape here; the script's own engine (normaliseIncoming_)
// recomputes canonical figures from the lines, so sent totals are
// best-effort. Original draft keys ride along as harmless extras.
const isoDay = (s) => {
  const v = String(s || "");
  return /^\d{4}-\d{2}-\d{2}$/.test(v) ? `${v}T00:00:00.000Z` : v;
};
const dayDiff = (a, b) => {
  const ta = Date.parse(String(a || ""));
  const tb = Date.parse(String(b || ""));
  if (!Number.isFinite(ta) || !Number.isFinite(tb)) return 0;
  return Math.round((tb - ta) / 86400000);
};
const num = (v) => Number(v) || 0;

function toScriptQuotation(quotation, number) {
  const q = quotation || {};
  const customer = q.customer || {};
  const trip = q.trip || {};
  const lines = q.lines || {};
  const pricing = q.pricing || {};
  const adults = num(trip.adults);
  const children = num(trip.children);
  const infants = num(trip.infants);
  const hotels = (lines.hotels || []).map((h) => {
    const nights = dayDiff(h.checkIn, h.checkOut);
    return {
      city: String(h.city || ""), hotel: String(h.hotel || ""),
      stars: num(h.stars), meters: num(h.metersFromHaram),
      room: String(h.roomType || ""), rooms: num(h.rooms),
      pax: num(h.pax), checkin: isoDay(h.checkIn),
      checkout: isoDay(h.checkOut), nights,
      rate: num(h.rateSar), total: num(h.rateSar) * nights * num(h.rooms),
      basis: String(h.basis || ""), cur: "SAR", meal: "",
      xbeds: num(h.extraBeds), xrate: num(h.extraBedRatePerNightSar),
      xtotal: num(h.extraBeds) * num(h.extraBedRatePerNightSar) * nights,
    };
  });
  const visas = (lines.visas || []).map((v) => ({
    name: String(v.visaType || ""), duration: String(v.duration || ""),
    category: String(v.category || ""), pax: num(v.pax), notes: "",
    rate: num(v.rateSar), total: num(v.rateSar) * num(v.pax), cur: "SAR",
  }));
  const transport = (lines.transport || []).map((t) => ({
    service: String(t.service || ""), details: String(t.route || ""),
    vehicle: String(t.vehicle || ""), date: isoDay(t.date),
    basis: String(t.basis || ""), qty: num(t.qty), rate: num(t.rate),
    cur: String(t.currency || "SAR"), total: num(t.rate) * num(t.qty),
    category: String(t.category || ""),
  }));
  const other = (lines.services || []).map((s) => ({
    service: String(s.service || ""),
    details: String(s.details || s.route || ""), vehicle: "",
    date: isoDay(s.date), basis: String(s.basis || ""),
    qty: num(s.qty), rate: num(s.rate),
    cur: String(s.currency || "SAR"), total: num(s.rate) * num(s.qty),
    category: String(s.category || ""),
  }));
  const payments = (q.payments || []).map((p) => ({
    date: isoDay(p.date), method: String(p.method || ""),
    ref: String(p.reference || ""), amount: num(p.amountPkr),
  }));
  return {
    ...q,
    no: number,
    date: new Date().toISOString(),
    type: TYPE_LABEL_BY_CODE[String(q.typeCode || "")] || "",
    status: String(q.status || "Draft"),
    clientType: String(q.clientType || ""),
    agent: { name: "", code: "", contact: "", terms: "" },
    customer: {
      name: String(customer.name || ""),
      contact: String(customer.contact || ""),
      wa: String(customer.whatsapp || ""),
      email: String(customer.email || ""),
      nat: String(customer.nationality || ""),
      city: String(customer.city || ""),
      adults, children, infants, pax: adults + children + infants,
      takeoff: isoDay(trip.takeOff), ret: isoDay(trip.return),
      days: dayDiff(trip.takeOff, trip.return),
      prep: String(trip.preparedBy || ""), valid: "", remarks: "",
    },
    hotels, visas, transport, other, payments,
    packages: [], activePackage: "", packageSeq: 0,
    summary: {
      roe: num(pricing.roe),
      discType: String(pricing.discountType || ""),
      // V-19 D1: a BLANK discount value must stay blank. Coercing it
      // to 0 defeated the sheet's discBlank guard (computeQuotation_
      // refuses to discount while the value is blank) and produced
      // NET 0 for "Round To Total" with no target typed yet.
      discValue: pricing.discBlank === true || pricing.discountValue == null
        ? ""
        : num(pricing.discountValue),
      discBlank: pricing.discBlank === true || pricing.discountValue == null,
    },
    received: 0, remaining: 0,
  };
}

const pdfOf = (parsed) => {
  const p = parsed || {};
  return {
    pdfUrl: String(p.pdfUrl || p.url || p.driveUrl || ""),
    driveFileId: String(p.driveFileId || p.fileId || p.driveId || ""),
  };
};

// The script's `bookings` action returns two lists, `b2b` and `b2c`
// (verified live 2026-11-27); rows carry 'Booking ID' / 'Quotation No'.
const bookingsRowsOf = (listed) => {
  const p = listed || {};
  const rows = [];
  for (const key of ["b2b", "b2c", "bookings", "rows"]) {
    if (Array.isArray(p[key])) rows.push(...p[key]);
  }
  return rows;
};

/**
 * Best-effort mirror write. The Sheets central database is the system of
 * record; `quotations/{number}` in Firestore is a READ mirror so the
 * console list loads without a live script call. A mirror failure must
 * NEVER fail a save that already landed in Sheets — it is logged and the
 * save stands. (Client writes to this collection are forbidden by rules;
 * only the server writes, via the Admin SDK.)
 */
async function writeMirror(db, doc, log) {
  try {
    await db.collection("quotations").doc(doc.number).set({
      number: doc.number,
      date: doc.date || new Date().toISOString().slice(0, 10),
      customer: doc.customer || "",
      type: doc.type || "",
      clientType: doc.clientType || "",
      totalPax: doc.totalPax || 0,
      netTotalPkr: doc.netTotalPkr || 0,
      status: doc.status || "Draft",
      preparedBy: doc.preparedBy || "",
      theme: doc.theme || "premium",
      pdfUrl: doc.pdfUrl || "",
      driveFileId: doc.driveFileId || "",
      updatedAt: new Date().toISOString(),
      source: "gateway",
    }, { merge: true });
  } catch (e) {
    if (log) {
      log.warn("quotation mirror write failed (save stands)", {
        number: doc.number, error: String((e && e.message) || e).slice(0, 160),
      });
    }
  }
}

/**
 * Best-effort mirror update for a stored PDF. Unlike writeMirror it
 * touches ONLY the PDF fields (+ theme / updatedAt): a store must never
 * rewrite the quotation's status, date or customer on the mirror doc.
 * A mirror failure must NEVER fail a store that already landed in
 * Drive — it is logged and the store stands.
 */
async function writeMirrorPdf(db, { number, theme, pdfUrl, driveFileId },
  log) {
  try {
    await db.collection("quotations").doc(number).set({
      pdfUrl: pdfUrl || "",
      driveFileId: driveFileId || "",
      theme: theme || "premium",
      updatedAt: new Date().toISOString(),
      source: "gateway",
    }, { merge: true });
  } catch (e) {
    if (log) {
      log.warn("quotation mirror pdf update failed (store stands)", {
        number, error: String((e && e.message) || e).slice(0, 160),
      });
    }
  }
}

/**
 * Validate a client-rendered PDF payload. Returns `{ bytes }` on
 * success or `{ error }` (plain-words message) on failure — the caller
 * turns it into `failed("invalid_pdf", …)`. Checks, in order: present
 * and non-empty, strict base64 (charset + padding + round-trip),
 * within MAX_PDF_BYTES decoded, and actually a PDF (`%PDF` magic).
 * The decoded bytes are returned so the caller can re-encode them
 * canonically for the web app instead of forwarding client bytes
 * verbatim.
 */
function validatePdfBase64(pdfBase64) {
  const b64 = String(pdfBase64 || "").replace(/\s+/g, "");
  if (!b64) {
    return { error: "No PDF was received — render the quotation PDF " +
      "again and tap Save PDF to Drive." };
  }
  if (b64.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(b64)) {
    return { error: "The PDF data is not valid base64 — render the " +
      "quotation PDF again and tap Save PDF to Drive." };
  }
  let bytes;
  try {
    bytes = Buffer.from(b64, "base64");
  } catch {
    return { error: "The PDF data could not be read — render the " +
      "quotation PDF again and tap Save PDF to Drive." };
  }
  if (bytes.toString("base64") !== b64) {
    return { error: "The PDF data is not valid base64 — render the " +
      "quotation PDF again and tap Save PDF to Drive." };
  }
  if (bytes.length === 0) {
    return { error: "The PDF file is empty — render the quotation PDF " +
      "again and tap Save PDF to Drive." };
  }
  if (bytes.length > MAX_PDF_BYTES) {
    return { error: `The PDF is ${(bytes.length / 1024 / 1024).toFixed(1)} ` +
      `MB, over the ${MAX_PDF_BYTES / 1024 / 1024} MB limit — split the ` +
      "quotation or ask the admin before storing it." };
  }
  if (bytes.subarray(0, 4).toString("ascii") !== "%PDF") {
    return { error: "The file received is not a PDF — render the " +
      "quotation PDF again and tap Save PDF to Drive." };
  }
  return { bytes };
}

const failed = (code, message, issuedNumber = null) => {
  const out = { status: "failed", error: message, code };
  if (issuedNumber) out.issuedNumber = issuedNumber;
  return out;
};

const done = (result) => ({ status: "done", result });

/**
 * Runs one quotation gateway action. `params` is the gateway request
 * body minus `action`. Returns the job outcome for finish():
 * `{status: "done", result}` or `{status: "failed", error, code?,
 * issuedNumber?}`.
 */
async function runQuotationAction({ db, log = null, postGateway, action,
  params = {}, by = "" }) {
  const creds = await quotationCreds(db);
  if (!creds.webAppUrl || !creds.workspaceId || !creds.workspaceToken) {
    return failed("quotation_not_configured",
      "The quotation connection is not set up yet — ask the admin to " +
      "add it in Admin → Integrations (web app URL, workspace, token).");
  }
  const call = (webAction, p) =>
    callQuotationWebApp({ postGateway, creds, action: webAction, params: p,
      log });

  try {
    if (action === "quotationSave") {
      const quotation = params.quotation || {};
      const theme = String(params.theme || "premium");
      // Retry reuses the issued number: `next` runs ONLY when the
      // caller does not already hold one. A second `next` for the same
      // quotation would orphan the first number.
      let number = String(params.quotationNo || "");
      let freshlyIssued = false;
      if (!number) {
        let issued;
        try {
          issued = await call("next", {
            type: TYPE_LABEL_BY_CODE[String(quotation.typeCode || "")] || "",
            typeCode: String(quotation.typeCode || ""),
          });
        } catch (e) {
          if (e && e.code === "transport_lost") {
            // The script may have issued a number and the reply was
            // lost. Issuing another one here would orphan the first.
            // Honest failure: the operator checks the control tab.
            return failed("number_state_unknown",
              "The number may have been issued but the reply was lost — " +
              "check QUOTATION NUMBER CONTROL / ACTIVITY before saving " +
              "again. Do not press Save again blindly.");
          }
          throw e;
        }
        number = issuedNumberOf(issued);
        if (!number) {
          return failed("number_not_issued",
            "The quotation system did not return a number — nothing " +
            "was saved. Try again.");
        }
        freshlyIssued = true;
      }
      // The save. `upsert` is keyed on the number, so a transport retry
      // re-saves the same quotation instead of minting a second one.
      let saved;
      try {
        // The script's centralUpsert_ reads the quotation object under
        // `q` with the number at `q.no` (verified live 2026-11-27).
        saved = await call("upsert", {
          q: toScriptQuotation(quotation, number),
          event: freshlyIssued ? "CREATE" : "UPDATE",
        });
      } catch (e) {
        // The number is ISSUED but NOT SAVED. Surface both facts: the
        // UI offers "Retry save with the SAME number" and never issues
        // a second number for this quotation.
        return failed("upsert_failed",
          `Number ${number} was issued but the save failed — the number ` +
          `is reserved, tap Retry save to try again with the SAME number. ` +
          `(${String((e && e.message) || e).slice(0, 200)})`, number);
      }
      // D-09: NO render step here. The Dart client renders the PDF
      // locally after the save and stores it via `quotationPdfStore`.
      // The mirror therefore carries no pdfUrl yet — the store updates
      // just the PDF fields (writeMirrorPdf) when it lands.
      const snapshotId = String(
        (saved && (saved.snapshotId || saved.snapshot || "")) || "");
      const customer = (quotation.customer || {}).name || "";
      const trip = quotation.trip || {};
      const pricing = quotation.pricing || {};
      await writeMirror(db, {
        number,
        customer,
        type: String(quotation.typeCode || ""),
        clientType: String(quotation.clientType || ""),
        totalPax: Number(trip.adults || 0) + Number(trip.children || 0) +
          Number(trip.infants || 0),
        netTotalPkr: Number(pricing.netTotalPkr || 0),
        status: String(quotation.status || "Draft"),
        preparedBy: String(trip.preparedBy || ""),
        theme,
        pdfUrl: "",
        driveFileId: "",
      }, log);
      const result = { quotationNo: number, theme };
      if (snapshotId) result.snapshotId = snapshotId;
      return done(result);
    }

    if (action === "quotationPdfStore") {
      const number = String(params.quotationNo || "");
      const theme = String(params.theme || "premium");
      if (!number) return failed("missing_number", "quotationNo is required.");
      if (theme !== "premium" && theme !== "simple") {
        return failed("invalid_theme",
          `Unknown PDF theme "${theme.slice(0, 40)}" — use "premium" or ` +
          `"simple".`);
      }
      // Validate BEFORE any web-app call: a bad payload must never
      // reach the script, and must never half-land in Drive.
      const checked = validatePdfBase64(params.pdfBase64);
      if (checked.error) return failed("invalid_pdf", checked.error);
      const fileName = String(params.fileName || "").trim()
        .replace(/[\\/]+/g, "-") || `${number}.pdf`;
      const safeFileName = /\.pdf$/i.test(fileName)
        ? fileName : `${fileName}.pdf`;
      let stored;
      try {
        stored = await call("storePdf", {
          [QUOTATION_WIRE.numberField]: number,
          [QUOTATION_WIRE.themeField]: theme,
          fileName: safeFileName,
          pdfBase64: checked.bytes.toString("base64"),
        });
      } catch (e) {
        // The quotation is ALREADY SAVED — this failure is a pdfError
        // on it, never a failed save. A lost reply is reported
        // honestly: the file may already be in Drive, so the operator
        // checks Drive before storing again instead of blindly
        // re-storing (a re-store can duplicate the Drive file).
        if (e && e.code === "transport_lost") {
          return failed("pdf_store_failed",
            "The PDF may already be stored but the reply was lost — " +
            "check the Drive PDF folder before tapping Save PDF to " +
            "Drive again.");
        }
        return failed("pdf_store_failed",
          String((e && e.message) || e).slice(0, 300));
      }
      const { pdfUrl, driveFileId } = pdfOf(stored);
      if (!pdfUrl && !driveFileId) {
        return failed("pdf_store_failed",
          "The quotation system stored the PDF but did not return a " +
          "Drive link — check the Drive PDF folder before storing again.");
      }
      // Best-effort mirror update only: a mirror failure must NEVER
      // fail a store that landed in Drive (writeMirrorPdf logs it).
      await writeMirrorPdf(db, {
        number, theme, pdfUrl, driveFileId,
      }, log);
      const result = { quotationNo: number, theme };
      if (pdfUrl) result.pdfUrl = pdfUrl;
      if (driveFileId) result.driveFileId = driveFileId;
      return done(result);
    }

    if (action === "quotationVoucher") {
      const number = String(params.quotationNo || "");
      const scope = String(params.scope || "FULL");
      if (!number) return failed("missing_number", "quotationNo is required.");
      let out;
      try {
        // The script's voucher handler reads the reference under `ref`
        // (a Booking ID or Quotation No — both accepted).
        out = await call("voucher", { ref: number, scope });
      } catch (e) {
        const msg = String((e && e.message) || e);
        // The script refuses with "Voucher refused — …" BEFORE numbering;
        // a refused voucher never consumes a number. Surface the reason
        // verbatim, never a number.
        if (/voucher refused/i.test(msg)) {
          return failed("voucher_refused", msg.slice(0, 300));
        }
        if (e && e.code === "transport_lost") {
          return failed("voucher_state_unknown",
            "The voucher reply was lost — check the VOUCHER LOG before " +
            "trying again, so a second voucher number is not issued.");
        }
        return failed("voucher_failed", msg.slice(0, 300));
      }
      const voucherNo = String(
        (out && (out.no || out.voucherNo || out.number ||
          out.voucherNumber)) || "");
      if (!voucherNo) {
        return failed("voucher_failed",
          "The quotation system did not return a voucher number.");
      }
      const { pdfUrl } = pdfOf(out);
      const result = { quotationNo: number, voucherNo, scope };
      if (pdfUrl) result.pdfUrl = pdfUrl;
      return done(result);
    }

    if (action === "quotationStatus") {
      const number = String(params.quotationNo || "");
      const status = String(params.status || "");
      if (!number || !status) {
        return failed("missing_number", "quotationNo and status are required.");
      }
      let changed;
      try {
        // The script's centralStatus_ reads the number under `no`.
        changed = await call("status", { no: number, status });
      } catch (e) {
        return failed("status_failed",
          String((e && e.message) || e).slice(0, 300));
      }
      let bookingNo = String(
        (changed && (changed.bookingNo || changed.bookingNumber)) || "");
      // M-8 ANSWERED (verified live 2026-11-27): centralStatus_ calls
      // bkOnStatus_, which creates/refreshes the booking server-side —
      // but the status response carries no booking number. So read the
      // bookings mirror and pick this quotation's booking from it.
      // (`bookingUpdate` cannot create: it edits by Booking ID.)
      if (!bookingNo && CONFIRMED_FAMILY.includes(status)) {
        try {
          const listed = await call("bookings", {});
          const rows = bookingsRowsOf(listed);
          const found = rows.find((b) =>
            String((b && (b["Quotation No"] || b.quotationNo ||
              b.quotationNumber)) || "") === number);
          bookingNo = found
            ? String(found["Booking ID"] || found.number ||
              found.bookingNo || "")
            : "";
        } catch (e) {
          if (log) {
            log.warn("quotation bookings guard read failed", {
              number, error: String((e && e.message) || e).slice(0, 160),
            });
          }
        }
        if (!bookingNo) {
          // The status change itself landed and the script creates the
          // booking; only the number lookup came back empty. Report it
          // honestly on a successful status change.
          return done({ quotationNo: number, status,
            bookingError: "Status updated. The booking number was not " +
              "found in the bookings list yet — check Bookings & " +
              "Vouchers before issuing anything." });
        }
      }
      const result = { quotationNo: number, status };
      if (bookingNo) result.bookingNo = bookingNo;
      return done(result);
    }

    if (action === "quotationBookings") {
      const listed = await call("bookings", {});
      return done({ bookings: bookingsRowsOf(listed) });
    }

    return failed("unsupported_action", `unsupported action: ${action}`);
  } catch (e) {
    return failed("quotation_failed",
      String((e && e.message) || e).slice(0, 300));
  }
}

/** Read-only probe for the go-live check (not a gateway action). */
async function quotationPing({ db, postGateway, log = null }) {
  const creds = await quotationCreds(db);
  if (!creds.webAppUrl || !creds.workspaceId || !creds.workspaceToken) {
    return { ok: false, error: "quotation_not_configured" };
  }
  try {
    const r = await callQuotationWebApp({ postGateway, creds,
      action: "ping", params: {}, log });
    return { ok: true, parsed: r };
  } catch (e) {
    return { ok: false, error: String((e && e.message) || e).slice(0, 200),
      code: (e && e.code) || null };
  }
}

module.exports = {
  QUOTATION_WIRE,
  QUOTATION_GATEWAY_ACTIONS,
  CONFIRMED_FAMILY,
  quotationCreds,
  QuotationChannelError,
  callQuotationWebApp,
  toScriptQuotation,
  runQuotationAction,
  quotationPing,
  validatePdfBase64,
};
