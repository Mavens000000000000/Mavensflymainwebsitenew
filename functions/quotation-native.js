/**
 * Quotation NATIVE engine — the Firestore + Node replacement for the
 * deployed Apps Script quotation web app (functions/quotation-channel.js
 * is the sheet engine; this file is its web-native twin).
 *
 * Governing plan: web-native-quotation-plan-2026-11-26/PLAN.md — "flip
 * the engine, not the screen". The wizard UI, the Dart adapter
 * interface, the gateway transport and the local PDF renderers do not
 * change; only the backend behind the adapter does.
 *
 * ── SHIPS DARK ──────────────────────────────────────────────────────────
 *
 * `quotationEngine(env)` returns "native" ONLY when
 * QUOTATION_ENGINE=native is set explicitly (Coolify env). Unset or
 * anything else = "sheet" — the Apps Script web app stays the engine
 * until the Phase C cutover. server/app.js branches on this flag at
 * the quotation job runner; with the flag off, this module is never
 * called and live behaviour is byte-identical to today.
 *
 * ── NUMBERING (the 9-UNKNOWN-numbers lesson, closed by construction) ───
 *
 * The sheet issues the number in a separate `next` call BEFORE the
 * save, with NO audit entry if the save then fails — the proven cause
 * of 9 unexplained gaps. The native issuer keeps the same semantics
 * (issue -> save in ONE server job, same-number retry via
 * `quotationNo`) and ADDS an issue-event audit write the sheet lacks:
 * every native issue writes `quotationAudit` BEFORE the document
 * write, so a stranded number is explained in the log the day it
 * happens. Counters are Firestore transactions on
 * `counters/<series>-<YEAR>` (the doc-number.js pattern, yearly
 * instead of daily), seeded from the sheet's QUOTATION NUMBER CONTROL
 * at cutover (Phase C) — never incremented while the sheet is the
 * issuer (single-writer rule). A candidate number whose document
 * already exists is skipped (the sheet's `issueNumber_` guard).
 *
 * ── THE DOCUMENT ────────────────────────────────────────────────────────
 *
 * `quotations/{number}` upgrades from the summary-only mirror to the
 * FULL record: the complete client payload verbatim under `quotation`
 * (the frozen snapshot — lines with their rates, ROE, discount,
 * payments), the mirror-compatible summary fields at top level (the
 * Dart list mapper reads exactly those names), itemised `payments[]`
 * lifted out, and computed received/remaining. Totals
 * (`netTotalPkr` etc.) are stored ONLY when the client payload
 * carries them (`totalsSource: "client"` — Batch 3: the Dart client
 * sends the four totals it computed with the same grammar the PDF
 * prints); when absent they stay 0/null with
 * `totalsSource: "absent"` — the server NEVER computes money
 * from an unproven pricing grammar (the sheet's rounding/allocation
 * rules are UNVERIFIED, V-19; the snapshot preserves everything
 * needed to compute later). A re-save never blanks the PDF pointer
 * or the creation stamps (the sheet's central "Last PDF link"
 * persists across saves; the old mirror blanked it).
 *
 * ── AUDIT ───────────────────────────────────────────────────────────────
 *
 * Every native write lands a `quotationAudit` entry (append-only,
 * server-written): ISSUE, CREATE, UPDATE, PDF_STORED, STATUS,
 * VOUCHER, EXPIRE. Entries carry the number, the actor (staff email
 * from the verified gateway call) and a timestamp — never customer
 * data, never money detail beyond the action itself.
 *
 * ── BATCH 2 (status + voucher) ──────────────────────────────────────────
 *
 * `quotationStatus` changes the status and creates/refreshes the
 * booking in ONE Firestore transaction (idempotent, keyed on the
 * quotation number — the plan's design; M-8 resolved by definition).
 * `quotationVoucher` ports the sheet's money-leak refusal: an
 * allow-list view-model is built with number "PENDING" and scanned
 * recursively for currency+amount patterns and financial words; a
 * leak refuses BEFORE any number is consumed. The verbatim sheet
 * internals (BK_VOUCHER_FIELDS, bkMoneyLeak_, bkSyncFromDb_,
 * bkBuildBooking_, bkApplyEdits_) were pulled 2026-11-28
 * (GS-PULL-RUN2) and ported; the third pull the same day
 * (GS-PULL-RUN3) closed bkPaymentWord_, bkIsConfirmed_/bkIsCancelled_
 * (BK_CONFIRMED/BK_CANCELLED), bkIssueVoucher_/bkVoucherViewModel_
 * (stamp, scope, empty-scope, booking-required, titles),
 * BK_SCOPE_CATS/TITLES, bkParts_ and bkAgentFor_ — see
 * V28-V30-PARITY.md for the assumption-by-assumption verdicts and
 * the helper bodies still absent (bkTxt_, bkVoucherCat_,
 * bkPhoneKey_, upsertAgentMaster_, BK_SCOPE_LABELS,
 * defaultClientType_). PDF storage: REMOVED 2026-12-05 (owner
 * decision — PDFs are download/print only, rendered on demand by
 * the client). `quotationPdfStore` validates and refuses with
 * `pdf_store_disabled`; pre-removal quotations keep their
 * pdfUrl/driveFileId pointers as a read path.
 */

const crypto = require("crypto");
const {
  validatePdfBase64,
  // Sheet-path lookup heuristic only (see BK_CONFIRMED): the native
  // booking-CREATION rule is the verbatim BK_CONFIRMED below.
  CONFIRMED_FAMILY,
} = require("./quotation-channel");

/** The 8 quotation type codes (S1 §36 — data rows in the workbook). */
const TYPE_CODES = ["UMR", "HAJ", "HTL", "VSA", "TRN", "TUR", "VIS", "TKT",
  "GRP", "OTH"];

/** Client types as the Dart payload sends them (`clientType.label`). */
const CLIENT_TYPES = ["B2B", "B2C"];

/**
 * Status vocabulary. The Dart enum sends "Paid Closed"; the workbook
 * LISTS read (S1 §29) shows "Closed". Both are accepted so migrated
 * rows and wizard saves validate alike; the stored value is whatever
 * the caller sent, verbatim.
 */
const STATUSES = [
  "Draft", "Sent", "Follow-up", "Under Discussion", "Revised", "Confirmed",
  "Partially Paid", "Fully Paid", "Paid Closed", "Closed", "Rejected",
  "Cancelled", "Expired",
];

/** The 5 workbook masters (S1 §18-§22). Dart asks for 4 kinds;
 * `ziyarat` is its own master server-side (migration fidelity). */
const MASTER_KINDS = ["hotel", "visa", "transport", "ziyarat", "service"];

/** Counter series -> the collection its numbers live in (skip guard). */
const SERIES_COLLECTION = {
  quotation: "quotations",
  booking: "quotationBookings",
  voucher: "voucherLog",
};

/**
 * The quotation engine. Always "native": quotations live in this
 * system's own database and nothing can route them to the Google
 * Sheet any more (owner decision 2026-12-11). QUOTATION_ENGINE is no
 * longer read; the variable may be deleted from the host.
 */
// eslint-disable-next-line no-unused-vars
function quotationEngine(env = process.env) {
  return "native";
}

/** Business year (Asia/Karachi — the sheet's own timezone, S1 header). */
function karachiYear(now = new Date()) {
  return Number(new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Karachi", year: "numeric",
  }).format(now));
}

/** Business date `yyyy-MM-dd` (Asia/Karachi). */
function karachiDate(now = new Date()) {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Karachi",
    year: "numeric", month: "2-digit", day: "2-digit",
  }).format(now);
}

/**
 * `MFLY-<TYPE>-<YEAR>-<NNNN>` / `MFLY-BKG-<YEAR>-<NNNN>` /
 * `MFLY-VCH-<YEAR>-<NNNN>`. Four digits, deliberately not truncated
 * past 9999 (doc-number.js convention).
 */
function formatMflyNumber(series, typeCode, year, sequence) {
  const n = String(sequence).padStart(4, "0");
  if (series === "quotation") return `MFLY-${typeCode}-${year}-${n}`;
  if (series === "booking") return `MFLY-BKG-${year}-${n}`;
  return `MFLY-VCH-${year}-${n}`;
}

/**
 * Allocates the next MFLY number of [series] INSIDE an existing
 * transaction: reads `counters/<series>-<YEAR>`, skips candidates
 * whose document already exists (the sheet's `issueNumber_` guard —
 * a seeded counter can never re-issue a migrated number), writes the
 * advanced counter, returns the number. Reads-then-write, so it
 * composes with the status transaction (Batch 2), where the booking
 * number must be allocated in the SAME transaction as the status
 * change. Throws on failure.
 */
async function allocateNumberInTx(tx, db,
  { series, typeCode = "", now = new Date() }) {
  const year = karachiYear(now);
  const counterRef = db.collection("counters").doc(`${series}-${year}`);
  const targetCol = SERIES_COLLECTION[series];
  const snap = await tx.get(counterRef);
  let n = Number(((snap.exists && snap.data()) || {}).n || 0) || 0;
  for (let attempt = 0; attempt < 1000; attempt++) {
    n += 1;
    const number = formatMflyNumber(series, typeCode, year, n);
    const existing = await tx.get(db.collection(targetCol).doc(number));
    if (!existing.exists) {
      tx.set(counterRef,
        { n, year, updatedAt: new Date().toISOString() }, { merge: true });
      return number;
    }
  }
  throw new Error(`counter ${series}-${year}: skip loop exhausted`);
}

/**
 * Allocates the next MFLY number of [series] for the current Karachi
 * year in its own transaction. `n` is the last number ISSUED
 * (doc-number.js convention). Throws on failure; the caller turns
 * that into an honest `number_not_issued` (a failed transaction
 * issued nothing, unlike the sheet's lost-reply case).
 */
async function nextMflyNumber(db, { series, typeCode = "", now = new Date() }) {
  return db.runTransaction((tx) =>
    allocateNumberInTx(tx, db, { series, typeCode, now }));
}

const failed = (code, message, issuedNumber = null, field = null) => {
  const out = { status: "failed", error: message, code };
  if (issuedNumber) out.issuedNumber = issuedNumber;
  if (field) out.field = field;
  return out;
};

const done = (result) => ({ status: "done", result });

/**
 * Structural validation of the §3 payload — the same invariants the
 * wizard's readiness gating enforces client-side, re-checked here
 * (validation both sides). Returns `{ field, message }` on the first
 * failure, or null when valid. Nothing is priced or computed here.
 */
function validateQuotationPayload(q) {
  if (!q || typeof q !== "object") {
    return { field: "quotation", message: "The quotation data is missing." };
  }
  if (!TYPE_CODES.includes(String(q.typeCode || ""))) {
    return {
      field: "typeCode",
      message: `Unknown quotation type "${String(q.typeCode || "").slice(0, 20)}".`,
    };
  }
  if (!CLIENT_TYPES.includes(String(q.clientType || ""))) {
    return {
      field: "clientType",
      message: `Unknown client type "${String(q.clientType || "").slice(0, 20)}" — use B2B or B2C.`,
    };
  }
  const customer = q.customer || {};
  if (!String(customer.name || "").trim()) {
    return { field: "customer.name", message: "Customer name is required." };
  }
  const lines = q.lines || {};
  const lineCount = ["hotels", "visas", "transport", "services"]
    .reduce((sum, k) => sum + (Array.isArray(lines[k]) ? lines[k].length : 0), 0);
  if (lineCount === 0) {
    return {
      field: "lines",
      message: "Add at least one hotel, visa, transport or service line.",
    };
  }
  if (q.status !== undefined && q.status !== "" &&
      !STATUSES.includes(String(q.status))) {
    return {
      field: "status",
      message: `Unknown status "${String(q.status).slice(0, 30)}".`,
    };
  }
  const pricing = q.pricing || {};
  if (pricing.roe !== undefined &&
      !(Number(pricing.roe) > 0)) {
    return { field: "pricing.roe", message: "ROE must be more than 0." };
  }
  const payments = Array.isArray(q.payments) ? q.payments : [];
  for (const p of payments) {
    if (!(Number((p || {}).amountPkr) > 0)) {
      return {
        field: "payments",
        message: "Every payment needs an amount more than 0, in PKR.",
      };
    }
  }
  return null;
}

/** Append-only audit entry. Never throws into the caller's flow: an
 * audit failure is logged loudly, the business write stands (the
 * mirror-write discipline) — but it is NEVER silent. */
async function writeQuotationAudit(db, { action, number, actor = "",
  detail = "", now = new Date() }, log = null) {
  try {
    await db.collection("quotationAudit").add({
      action,
      number,
      actor: String(actor || ""),
      at: now.toISOString(),
      engine: "native",
      detail: String(detail || "").slice(0, 300),
    });
  } catch (e) {
    if (log) {
      log.error("quotation audit write FAILED", {
        action, number,
        error: String((e && e.message) || e).slice(0, 200),
      });
    }
  }
}

/**
 * The full-document writer (the mirror upgrade). Stores the complete
 * payload verbatim + the mirror-compatible summary the Dart list
 * reads. Re-saves preserve `createdAt`, `createdBy`, `pdfUrl`,
 * `driveFileId` (merge semantics + read-first for the stamps).
 */
async function writeQuotation(db, { number, quotation, theme = "premium",
  by = "", now = new Date() }) {
  const ref = db.collection("quotations").doc(number);
  const existing = await ref.get();
  const prev = (existing.exists && existing.data()) || {};
  const trip = quotation.trip || {};
  const pricing = quotation.pricing || {};
  const payments = Array.isArray(quotation.payments) ? quotation.payments : [];
  const paymentReceivedPkr = payments
    .reduce((sum, p) => sum + (Number((p || {}).amountPkr) || 0), 0);
  const hasTotals = pricing.netTotalPkr !== undefined &&
    pricing.netTotalPkr !== null;
  const netTotalPkr = hasTotals ? Number(pricing.netTotalPkr) || 0 : 0;
  // C1 guard (2026-12-06): a plain re-save must never downgrade a
  // non-Draft stored status back to Draft. Older clients sent
  // "Draft" on every save, which silently un-sent / un-confirmed
  // the quotation. Explicit status changes go through the separate
  // quotationStatus action. The effective status is written to BOTH
  // the top-level summary and the nested payload, so the reopen
  // path (which reads the payload) cannot drift from the list.
  const incomingStatus = String(quotation.status || "").trim();
  const prevStatus = String(
    prev.status || (prev.quotation || {}).status || "").trim();
  const effectiveStatus = incomingStatus === "Draft" && prevStatus &&
    prevStatus !== "Draft"
    ? prevStatus
    : (incomingStatus || prevStatus || "Draft");
  // The person who made it stays on it, whoever saves it next; updatedBy
  // says who changed it. The payload says the same name, because the
  // paper and the reopened quotation read it there.
  const preparedBy = String(prev.preparedBy || trip.preparedBy || "");
  const storedQuotation = { ...quotation, status: effectiveStatus,
    ...(quotation.trip ? { trip: { ...trip, preparedBy } } : {}) };
  const doc = {
    // ── Mirror-compatible summary (Dart list mapper reads these) ──
    number,
    date: prev.date || karachiDate(now),
    customer: String((quotation.customer || {}).name || ""),
    type: String(quotation.typeCode || ""),
    clientType: String(quotation.clientType || ""),
    totalPax: Number(trip.adults || 0) + Number(trip.children || 0) +
      Number(trip.infants || 0),
    netTotalPkr,
    status: effectiveStatus,
    preparedBy,
    theme: theme || prev.theme || "premium",
    pdfUrl: prev.pdfUrl || "",
    driveFileId: prev.driveFileId || "",
    updatedAt: now.toISOString(),
    source: "native",
    // ── The full record ──
    quotation: storedQuotation,
    payments,
    paymentReceivedPkr,
    remainingPkr: hasTotals ? netTotalPkr - paymentReceivedPkr : null,
    totalsSource: hasTotals ? "client" : "absent",
    workspaceCode: prev.workspaceCode || "ADMIN",
    isTest: prev.isTest === true,
    createdBy: prev.createdBy || String(by || ""),
    createdAt: prev.createdAt || now.toISOString(),
    updatedBy: String(by || ""),
  };
  // Lift-if-present computed totals (Batch 3 additive Dart keys).
  // All three are written on EVERY save (value or null) so a
  // totals-less re-save can never leave stale totals beside
  // totalsSource "absent" under merge semantics.
  for (const k of ["netTotalSar", "grossTotalPkr", "grossTotalSar"]) {
    doc[k] = hasTotals && pricing[k] !== undefined && pricing[k] !== null
      ? Number(pricing[k]) || 0
      : null;
  }
  // A quotation that has left Draft and is saved with different
  // content is a REVISION: what the customer was sent is kept whole,
  // numbered, and the change is written to the audit trail. A Draft
  // is still being written, so its saves are not revisions.
  let revision = Number(prev.revision) || 0;
  const before = prev.quotation && typeof prev.quotation === "object"
    ? prev.quotation : null;
  const same = (a, b) => JSON.stringify(sortKeysDeep({ ...a, status: "" }))
    === JSON.stringify(sortKeysDeep({ ...b, status: "" }));
  if (before && prevStatus && prevStatus !== "Draft" &&
      !same(before, storedQuotation)) {
    revision += 1;
    await db.collection("quotationRevisions").doc(`${number}__r${revision}`)
      .set({ number, revision, replacedAt: now.toISOString(),
        replacedBy: String(by || ""), status: prevStatus,
        netTotalPkr: Number(prev.netTotalPkr) || 0,
        savedAt: String(prev.updatedAt || ""),
        savedBy: String(prev.updatedBy || prev.createdBy || ""),
        quotation: before });
    doc.revision = revision;
    // A shared quotation that is changed is a revised offer.
    if (["Sent", "Follow-up", "Under Discussion", "Revised"]
      .includes(prevStatus)) {
      doc.status = "Revised";
      doc.quotation = { ...storedQuotation, status: "Revised" };
    }
    const rs = (n) => `Rs ${Math.round(Number(n) || 0)
      .toLocaleString("en-US")}`;
    await writeQuotationAudit(db, { action: `Revision ${revision}`, number,
      actor: by, now,
      detail: (Number(prev.netTotalPkr) || 0) === netTotalPkr
        ? "Details changed; the total is the same. The earlier version is kept."
        : `Total changed from ${rs(prev.netTotalPkr)} to ${rs(netTotalPkr)}. ` +
          "The earlier version is kept." });
    // The invoice was raised from the earlier version and is not
    // rewritten here: it is amended in Invoices & Receipts.
    if (prev.invoiceNumber) {
      doc.amendedAfterInvoice = true;
      await writeQuotationAudit(db, { action: "AMENDED", number, actor: by,
        now, detail: `Changed after invoice ${prev.invoiceNumber} was ` +
          "raised. The invoice is unchanged: amend it in Invoices & " +
          "Receipts if the sale changed." });
    }
  }
  await ref.set(doc, { merge: true });
  // A hotel confirmation number typed after the invoice was raised goes
  // on the invoice line and the booking too.
  if (existing.exists && (existing.data() || {}).invoiceNumber) {
    try {
      // eslint-disable-next-line global-require
      await require("./hcn-link.js").syncHcn(db, { quotation: number,
        from: "quotation", now });
    } catch (e) {
      console.error("hcn sync failed", String(e).slice(0, 200));
    }
  }
  return { created: !existing.exists, status: doc.status, revision };
}

/**
 * PDF-pointer update after a landed store. Touches ONLY the PDF
 * fields (+ theme/updatedAt) — a store must never rewrite the
 * quotation itself. A failure here is logged and the store stands
 * (writeMirrorPdf discipline).
 *
 * Retained after the 2026-12-05 Drive removal: no action calls it
 * any more (quotationPdfStore refuses), but the pointer writer
 * stays exported for data-repair tooling.
 */
async function writeQuotationPdf(db, { number, theme, pdfUrl, driveFileId,
  now = new Date() }, log = null) {
  try {
    await db.collection("quotations").doc(number).set({
      pdfUrl: pdfUrl || "",
      driveFileId: driveFileId || "",
      theme: theme || "premium",
      updatedAt: now.toISOString(),
    }, { merge: true });
  } catch (e) {
    if (log) {
      log.warn("quotation pdf pointer update failed (store stands)", {
        number, error: String((e && e.message) || e).slice(0, 160),
      });
    }
  }
}

/**
 * The ONLY fields the quotations list reads from a row (audited
 * 2026-12-05 against `admin_quotation_list.dart` + the adapter's
 * `_quotationRow` mapper): the table columns (number, date,
 * customer, type, client, pax, net total, status, PDF chip), the
 * status/type/client filters, the KPI + segmented counts, the
 * table search (which reads the same column texts), and the
 * ADMIN-all / STAFF-own scope (`preparedBy`). `theme` rides for
 * the row's PDF theme; `updatedAt` is the mapper's date fallback.
 * Everything else on the stored doc — the full `quotation`
 * payload (lines with rates, ROE, discount), payments, audit
 * stamps — never leaves the server on a list read.
 */
const QUOTATION_LIST_FIELDS = [
  "number", "date", "customer", "type", "clientType", "totalPax",
  "netTotalPkr", "status", "preparedBy", "theme", "pdfUrl",
  "driveFileId", "updatedAt",
];

/** List-date normalisation: stored dates are `yyyy-MM-dd` strings;
 * a migrated Timestamp is rendered as its ISO date so the gateway
 * JSON transport never hands the client an unparseable shape. */
function listDateString(v) {
  if (typeof v === "string") return v;
  if (v && typeof v.toDate === "function") {
    return v.toDate().toISOString().slice(0, 10);
  }
  if (v && typeof v.toISOString === "function") return v.toISOString();
  return "";
}

/**
 * Summary projection of one `quotations/{number}` doc for the
 * list read. Mirrors the Dart mapper's THREE payload fallbacks
 * exactly — customer from `quotation.customer.name` when the
 * top-level field is empty, `netTotalPkr` from
 * `quotation.pricing.netTotalPkr` when the top level reads 0,
 * `totalPax` from `quotation.trip` (adults+children+infants) when
 * the top level reads 0 — so a pre-Batch-3 doc shows the same
 * figures the old full-collection read showed. Type / client /
 * status / preparedBy are top-level verbatim (the mapper skips a
 * row whose codes it cannot parse; the server never invents a
 * fallback the mapper does not have, so counts cannot drift).
 * Stored data shape is untouched — this is a read projection.
 */
function quotationListSummary(doc, id) {
  const d = doc || {};
  const payload = (d.quotation && typeof d.quotation === "object")
    ? d.quotation : {};
  const pricing = (payload.pricing && typeof payload.pricing === "object")
    ? payload.pricing : {};
  const trip = (payload.trip && typeof payload.trip === "object")
    ? payload.trip : {};
  const num = (v) => {
    const n = Number(v);
    return Number.isFinite(n) ? n : 0;
  };
  let netTotalPkr = num(d.netTotalPkr);
  if (netTotalPkr === 0) netTotalPkr = num(pricing.netTotalPkr);
  let totalPax = num(d.totalPax);
  if (totalPax === 0) {
    totalPax = num(trip.adults) + num(trip.children) + num(trip.infants);
  }
  let customer = String(d.customer || "");
  if (!customer) {
    customer = String(((payload.customer || {}).name) || "");
  }
  return {
    number: String(d.number || id || ""),
    date: listDateString(d.date),
    customer,
    type: String(d.type || ""),
    clientType: String(d.clientType || ""),
    totalPax,
    netTotalPkr,
    status: String(d.status || ""),
    preparedBy: String(d.preparedBy || ""),
    theme: String(d.theme || ""),
    pdfUrl: String(d.pdfUrl || ""),
    driveFileId: String(d.driveFileId || ""),
    updatedAt: listDateString(d.updatedAt),
  };
}

/**
 * The caller's staff scope for list reads (M7, 2026-12-07 — see
 * functions/staff-scope.js). The gateway passes `viewer` ({email,
 * staff} — the staff document it already loaded for its permission
 * check); a direct caller may pass only `by` (the verified email)
 * and the staff document is loaded here. No identity at all
 * (internal jobs, test rigs) resolves to null, which the filters
 * read as "unfiltered" — the browser can never reach that branch
 * because the gateway always carries a verified email.
 */
async function listScopeFor(db, { viewer = null, by = "" } = {}) {
  // eslint-disable-next-line global-require
  const { viewerScope, loadViewerScope } = require("./staff-scope");
  if (viewer && (viewer.email || viewer.staff)) {
    return viewerScope({ email: viewer.email || by, staff: viewer.staff });
  }
  if (by) return loadViewerScope(db, by);
  return null;
}

/**
 * Masters read: `quotationMasters/{kind}` holds `{ rows: [...] }` in
 * workbook order. Wizard reads get Active rows only (the sheet's
 * _HELPERS active-only feeds); the editor passes includeInactive.
 * A missing doc reads as empty — never invented rows.
 */
async function readMasters(db, kind, { includeInactive = false } = {}) {
  const snap = await db.collection("quotationMasters").doc(kind).get();
  const rows = ((snap.exists && snap.data()) || {}).rows || [];
  const list = Array.isArray(rows) ? rows : [];
  if (includeInactive) return list;
  // The desk is offered only what is on offer today: switched on, not
  // archived, inside its validity dates; and nothing internal (who
  // changed it and when, supplier, notes).
  // eslint-disable-next-line global-require
  const sr = require("./service-rates.js");
  const today = karachiDate(new Date());
  return list.filter((r) => sr.isCurrent(r, today))
    .map((r) => sr.publicRow(kind, r));
}

/** Recursively key-sorted copy, for a deterministic fingerprint. */
function sortKeysDeep(v) {
  if (Array.isArray(v)) return v.map(sortKeysDeep);
  if (v && typeof v === "object") {
    const out = {};
    for (const k of Object.keys(v).sort()) out[k] = sortKeysDeep(v[k]);
    return out;
  }
  return v;
}

/**
 * Rate Version fingerprint: SHA-256 over the canonical masters JSON
 * (kinds in fixed order, rows sorted by id/name, keys sorted). The
 * sheet's fingerprint (`d729b5a038`) uses its own canonicalisation —
 * the two are compared ROW-wise during parallel run, never hash-wise
 * (plan §3.1).
 */
function computeRateVersion(mastersByKind) {
  const canonical = {};
  for (const kind of MASTER_KINDS) {
    const rows = [...((mastersByKind || {})[kind] || [])];
    rows.sort((a, b) => String((a && (a.id || a.name)) || "")
      .localeCompare(String((b && (b.id || b.name)) || "")));
    canonical[kind] = rows.map(sortKeysDeep);
  }
  return crypto.createHash("sha256")
    .update(JSON.stringify(canonical)).digest("hex");
}

/** Recomputes the fingerprint from the store and stamps
 * `settings/quotation`. Called by every masters-write path. */
async function recomputeRateVersion(db, { now = new Date() } = {}) {
  const byKind = {};
  for (const kind of MASTER_KINDS) {
    byKind[kind] = await readMasters(db, kind, { includeInactive: true });
  }
  const rateVersion = computeRateVersion(byKind);
  await db.collection("settings").doc("quotation").set({
    rateVersion, rateVersionAt: now.toISOString(),
  }, { merge: true });
  return rateVersion;
}

/**
 * Quotation settings with proven defaults (S1 §27: ROE 77, validity
 * 3 days; brand #0F2547/#C9A961 per owner decision 12). The shared-
 * cost allocation rule is UNSET (null): the live value "Adults &
 * children" (S1 §27) conflicts with the guide default "All
 * travellers" — never guessed; set at migration once confirmed.
 */
async function readQuotationSettings(db) {
  let d = {};
  try {
    d = (await db.collection("settings").doc("quotation").get()).data() || {};
  } catch { /* defaults below */ }
  return {
    roeDefault: Number(d.roeDefault) > 0 ? Number(d.roeDefault) : 77,
    validityDays: Number(d.validityDays) > 0 ? Number(d.validityDays) : 3,
    allocationRule: d.allocationRule || null,
    brand: d.brand || { navy: "#0F2547", gold: "#C9A961" },
    rateVersion: String(d.rateVersion || ""),
  };
}

/* ── Batch 2: status -> booking + voucher ────────────────────────────
 *
 * Proven behaviour (study docs + the 2026-11-28 verbatim pulls,
 * GS-PULL-RUN2/RUN3): a BK_CONFIRMED status (Bookings.gs 83:
 * Confirmed / Partially Paid / Fully Paid / Closed) creates or
 * refreshes a booking (bkSyncFromDb_); bookings carry NO money by
 * design (S3 A.2 step 6) — only the bkPaymentWord_ word; an existing
 * booking is rebuilt on every status change — Cancelled/Expired
 * (BK_CANCELLED, 84) mark it, un-confirm mirrors the status
 * (bkSyncFromDb_ 699–746); the voucher view-model is built from
 * BK_VOUCHER_FIELDS + BK_VOUCHER_SVC_FIELDS, filtered by
 * BK_SCOPE_CATS (1287), titled by BK_SCOPE_TITLES (1288) / the FULL
 * rule (1332), stamped by bkStampFor_ (1306–1310) and scanned by the
 * verbatim bkMoneyLeak_ patterns — all validated with number
 * "PENDING" first so a refused voucher never consumes a number
 * (bkIssueVoucher_ 1417). bkIssueVoucher_ requires an existing
 * booking (1408). Still UNVERIFIED (helper bodies absent from every
 * pull): bkTxt_, bkVoucherCat_, bkPhoneKey_, upsertAgentMaster_,
 * BK_SCOPE_LABELS, defaultClientType_, BK_SERVICE_TYPES — see
 * V28-V30-PARITY.md. Nothing is guessed.
 */

/** The sheet's confirmed family, verbatim (Bookings.gs 83). A booking
 * exists / is valid for these statuses. NOTE: the Dart enum word
 * "Paid Closed" is NOT in this list (the workbook word is "Closed")
 * — in the live sheet, "Paid Closed" creates no booking (it only
 * mirrors onto an existing one). The native engine reproduces that
 * exactly; the sheet-path channel keeps its own CONFIRMED_FAMILY
 * (incl. "Paid Closed") for its post-status booking-number lookup —
 * a lookup heuristic, not a creation rule. */
const BK_CONFIRMED = ["Confirmed", "Partially Paid", "Fully Paid",
  "Closed"];

/** The sheet's cancelled family, verbatim (Bookings.gs 84): a
 * voucher on these prints CANCELLED, never APPROVED. */
const BK_CANCELLED = ["Cancelled", "Expired", "Rejected"];

/** bkIsConfirmed_ (Bookings.gs 101). bkTxt_'s body is absent from
 * every pull; it is read as String + trim (the sheet's statuses are
 * exact enum words, so the trim is inert in practice). */
function bkIsConfirmed(status) {
  return BK_CONFIRMED.includes(String(status || "").trim());
}

/** bkIsCancelled_ (Bookings.gs 102). */
function bkIsCancelled(status) {
  return BK_CANCELLED.includes(String(status || "").trim());
}

/** The 7 voucher scopes (S3 A.4; Dart `VoucherScope` labels). */
const VOUCHER_SCOPES = ["FULL", "HOTEL", "TRANSPORT", "ZIYARAT", "VISA",
  "FLIGHT", "TOUR"];

/** Scope -> service categories it prints, verbatim BK_SCOPE_CATS
 * (Bookings.gs 1287). */
const BK_SCOPE_CATS = {
  FULL: ["HOTEL", "VISA", "TRANSPORT", "ZIYARAT", "FLIGHT", "TOUR",
    "OTHER"],
  HOTEL: ["HOTEL"],
  TRANSPORT: ["TRANSPORT"],
  ZIYARAT: ["ZIYARAT"],
  VISA: ["VISA"],
  FLIGHT: ["FLIGHT"],
  TOUR: ["TOUR"],
};

/** Scoped voucher titles, verbatim BK_SCOPE_TITLES (Bookings.gs
 * 1288). FULL titles derive in buildVoucherViewModel (1332). */
const BK_SCOPE_TITLES = {
  HOTEL: "HOTEL ACCOMMODATION VOUCHER",
  TRANSPORT: "TRANSPORT VOUCHER",
  ZIYARAT: "ZIYARAT VOUCHER",
  VISA: "VISA CONFIRMATION VOUCHER",
  FLIGHT: "FLIGHT VOUCHER",
  TOUR: "TOUR VOUCHER",
};

/** Currencies the leak scanner watches (bkMoneyLeak_ verbatim,
 * Bookings.gs 1293 — the before-amount pattern also takes Rs.? and
 * the ₨ sign; the after-amount pattern takes neither). */
const VOUCHER_CURRENCIES = ["SAR", "PKR", "USD", "AED", "EUR", "GBP", "Rs", "₨"];

/**
 * Financial words the leak scanner refuses — the FULL bkMoneyLeak_
 * list (Bookings.gs 1293, pulled verbatim 2026-11-28; the Batch 2
 * shell carried only the 16-word GS-READ prefix).
 */
const VOUCHER_FINANCIAL_WORDS = ["price", "prices", "pricing", "rate",
  "rates", "tariff", "total", "subtotal", "discount", "margin",
  "received", "remaining", "balance", "invoice", "amount", "payment",
  "payments", "paid", "unpaid", "cost", "fare", "charge", "charges",
  "ROE", "exchange"];

/** Nights between two `yyyy-MM-dd` dates (the Dart derivation), or
 * null when either date is missing/invalid — never invented. */
function nightsBetween(checkIn, checkOut) {
  const a = Date.parse(`${String(checkIn || "")}T00:00:00Z`);
  const b = Date.parse(`${String(checkOut || "")}T00:00:00Z`);
  if (!Number.isFinite(a) || !Number.isFinite(b)) return null;
  const d = Math.round((b - a) / 86400000);
  return d >= 0 ? d : null;
}

/**
 * Explodes a quotation payload's lines into BOOKING SERVICES rows
 * (S1 §14 columns) — money-free BY CONSTRUCTION: rate/currency/basis
 * keys are never copied, so a price cannot reach a booking or a
 * voucher through this path. `confirmationNo` starts empty (staff
 * fill it on the booking; refresh preserves it — see buildBooking).
 *
 * Follows bkParts_ (Bookings.gs 330–339, GS-PULL-RUN3): blank lines
 * are dropped (a hotel with no name, a visa with no name, a
 * transport/service with no service text never reaches a booking);
 * the transport + services arrays are pooled and split by voucher
 * category; rows are emitted in bkBuildBooking_'s order (411–422):
 * hotels, visas, TRANSPORT, ZIYARAT, FLIGHT, TOUR, HOTEL (catalog
 * lines whose category is HOTEL), VISA (catalog), OTHER — so
 * Service No assignment matches the sheet's.
 *
 * bkVoucherCat_ (the per-line categorizer bkParts_ calls) is absent
 * from every pull: the payload's own `category` is uppercased and
 * kept when it is one of the seven sheet categories, else the
 * array default applies (TRANSPORT for transport lines, OTHER for
 * service lines — bkParts_'s 'TRANS'/'OTHER' arguments). A
 * bkVoucherCat_ 'NONE' (fee) outcome is therefore never produced
 * natively — flagged in V28-V30-PARITY.md.
 */
const SERVICE_CATEGORIES = ["HOTEL", "VISA", "TRANSPORT", "ZIYARAT",
  "FLIGHT", "TOUR", "OTHER"];

function explodeServices(quotation) {
  const lines = (quotation && quotation.lines) || {};
  const out = [];
  const base = {
    serviceNo: 0,
    category: "", service: "", details: "", city: "", roomType: "",
    rooms: 0, pax: 0, checkIn: "", checkOut: "", nights: null,
    vehicle: "", stars: "", distance: "", confirmationNo: "",
    package: "",
  };
  const push = (svc) => { svc.serviceNo = out.length + 1; out.push(svc); };
  const named = (v) => String(v || "").trim() !== "";
  for (const h of (Array.isArray(lines.hotels) ? lines.hotels : [])) {
    if (!named((h || {}).hotel)) continue; // bkParts_: blank lines dropped
    push({
      ...base,
      category: "HOTEL",
      service: String((h || {}).hotel || ""),
      city: String((h || {}).city || ""),
      roomType: String((h || {}).roomType || ""),
      rooms: Number((h || {}).rooms || 0),
      pax: Number((h || {}).pax || 0),
      checkIn: String((h || {}).checkIn || ""),
      checkOut: String((h || {}).checkOut || ""),
      nights: nightsBetween((h || {}).checkIn, (h || {}).checkOut),
      stars: String((h || {}).stars || ""),
      distance: String((h || {}).metersFromHaram || ""),
    });
  }
  for (const v of (Array.isArray(lines.visas) ? lines.visas : [])) {
    if (!named((v || {}).visaType)) continue;
    push({
      ...base,
      category: "VISA",
      service: String((v || {}).visaType || ""),
      details: String((v || {}).duration || ""),
      passengerCategory: String((v || {}).category || ""),
      pax: Number((v || {}).pax || 0),
    });
  }
  // bkParts_: transport + other pooled, tagged by voucher category.
  const pooled = [];
  const catOf = (raw, fallback) => {
    const c = String(raw || "").trim().toUpperCase();
    return SERVICE_CATEGORIES.includes(c) ? c : fallback;
  };
  for (const t of (Array.isArray(lines.transport) ? lines.transport : [])) {
    if (!named((t || {}).service)) continue;
    pooled.push({
      ...base,
      category: catOf((t || {}).category, "TRANSPORT"),
      service: String((t || {}).service || ""),
      details: String((t || {}).route || ""),
      vehicle: String((t || {}).vehicle || ""),
      checkIn: String((t || {}).date || ""),
      pax: Number((t || {}).qty || 0),
    });
  }
  for (const s of (Array.isArray(lines.services) ? lines.services : [])) {
    if (!named((s || {}).service)) continue;
    pooled.push({
      ...base,
      category: catOf((s || {}).category, "OTHER"),
      service: String((s || {}).service || ""),
      details: String((s || {}).details || (s || {}).route || ""),
      vehicle: String((s || {}).vehicle || ""),
      checkIn: String((s || {}).date || ""),
      pax: Number((s || {}).qty || 0),
    });
  }
  // bkBuildBooking_ emission order (411–422): transfers, ziyarat,
  // flights, tours, catalog hotels, catalog visas, extras.
  for (const cat of ["TRANSPORT", "ZIYARAT", "FLIGHT", "TOUR",
    "HOTEL", "VISA", "OTHER"]) {
    for (const svc of pooled) {
      if (svc.category === cat) push(svc);
    }
  }
  return out;
}

/**
 * The booking's payment WORD — bkPaymentWord_ verbatim
 * (Bookings.gs 341–346, GS-PULL-RUN3): 'Fully Paid' -> Paid,
 * 'Partially Paid' -> Partially Paid, else any money received ->
 * Paid when nothing remains, Partially Paid otherwise; no money ->
 * Pending. The sheet reads received/remaining from the CENTRAL
 * 'Payment Received' / 'Remaining' columns (bkSyncFromDb_ 712),
 * written by computeQuotation_ (received = Σ payments, remaining =
 * netPkr - received); the native doc's top-level
 * paymentReceivedPkr / remainingPkr are the exact analogue (written
 * at upsert / migration). num_ coercion: a blank/null figure reads
 * as 0, as the sheet's numeric helper does.
 */
function paymentWordFor(status, received, remaining) {
  const num = (v) => {
    const n = Number(v);
    return Number.isFinite(n) ? n : 0;
  };
  if (status === "Fully Paid") return "Paid";
  if (status === "Partially Paid") return "Partially Paid";
  if (num(received) > 0) {
    return num(remaining) <= 0 ? "Paid" : "Partially Paid";
  }
  return "Pending";
}

/** Received/remaining for bkPaymentWord_: the doc's stored figures
 * (the CENTRAL-column analogue) when present, else derived from the
 * payload exactly as computeQuotation_ derives them (received =
 * Σ payments[].amountPkr; remaining = netTotalPkr - received, 0
 * when no net is known — num_(null) semantics). */
function paymentFiguresFor(quotationDoc) {
  const q = (quotationDoc && quotationDoc.quotation) || {};
  const num = (v) => {
    const n = Number(v);
    return Number.isFinite(n) ? n : 0;
  };
  let received = quotationDoc &&
    typeof quotationDoc.paymentReceivedPkr === "number"
    ? quotationDoc.paymentReceivedPkr : null;
  if (received === null) {
    received = (Array.isArray(q.payments) ? q.payments : [])
      .reduce((sum, p) => sum + num((p || {}).amountPkr), 0);
  }
  let remaining = quotationDoc &&
    typeof quotationDoc.remainingPkr === "number"
    ? quotationDoc.remainingPkr : null;
  if (remaining === null) {
    const net = q.pricing && typeof q.pricing.netTotalPkr === "number"
      ? q.pricing.netTotalPkr
      : (quotationDoc && typeof quotationDoc.netTotalPkr === "number"
        ? quotationDoc.netTotalPkr : null);
    remaining = net === null ? 0 : net - received;
  }
  return { received, remaining };
}

/** Sheet keep() (bkBuildBooking_ 380): a non-empty previous value
 * wins over the freshly derived one — operator edits survive a
 * refresh; an empty previous value falls back. */
function keepPrev(prev, key, fallback) {
  const v = prev ? prev[key] : undefined;
  return (v !== undefined && String(v).trim() !== "") ? v : fallback;
}

/**
 * bkClientType_ (Bookings.gs 328): the payload's clientType,
 * uppercased, validated against the client-type list, else the
 * default. CFG.CLIENT_TYPES and defaultClientType_ are absent from
 * every pull: the list is read as the Dart pair B2B/B2C (the only
 * values the wizard sends and upsert validation accepts) and the
 * default as 'B2C' (the direct-client default — ASSUMPTION,
 * unreachable through the validated upsert path; see
 * V28-V30-PARITY.md).
 */
function clientTypeOf(quotationDoc) {
  const q = (quotationDoc && quotationDoc.quotation) || {};
  const ct = String(q.clientType || (quotationDoc || {}).clientType ||
    "").trim().toUpperCase();
  return CLIENT_TYPES.includes(ct) ? ct : "B2C";
}

/**
 * Builds (or refreshes) a `quotationBookings/{number}` doc from a
 * quotation doc (S1 §10 columns; money-free) — the bkBuildBooking_
 * port (Bookings.gs 364–426, pulled 2026-11-28). Refresh preserves
 * the operator-edited fields exactly as the sheet's keep() does:
 * Confirmation Date, Agent ID, Customer WhatsApp/Email, Passenger
 * Names, Voucher Status, Last Voucher No, Special Instructions,
 * Created Date, Reference No (+ Voucher Count carried), and
 * per-service `confirmationNo` (bkCarryConfirmations_; matched by
 * category+service+date — that body's exact match rule was not in
 * the pull). Agent fields follow the v3.7 rule: B2B takes the
 * quotation's agent (customer name only as the pre-master
 * fallback); B2C carries no agent. `agentId` is the register id
 * resolved by the caller (bkAgentFor_ read-side — see
 * resolveAgentIdInTx); the payload's own agent id rides as the
 * fallback. The payment word derives from (status, received,
 * remaining) per bkPaymentWord_.
 */
function buildBooking({ number, quotationDoc, status, now = new Date(),
  prev = null, agentId = "" }) {
  const q = (quotationDoc && quotationDoc.quotation) || {};
  const trip = q.trip || {};
  const customer = q.customer || {};
  const qa = q.agent || {};
  const clientType = clientTypeOf(quotationDoc);
  const isB2B = clientType === "B2B";
  const prevServices = (prev && Array.isArray(prev.services))
    ? prev.services : [];
  const services = explodeServices(q).map((svc) => {
    const kept = prevServices.find((p) =>
      p && p.category === svc.category && p.service === svc.service &&
      p.checkIn === svc.checkIn && String(p.confirmationNo || ""));
    return kept ? { ...svc, confirmationNo: String(kept.confirmationNo) } : svc;
  });
  const figures = paymentFiguresFor(quotationDoc);
  return {
    number,
    quotationNo: String(quotationDoc.number || ""),
    type: String(quotationDoc.type || q.typeCode || ""),
    clientType,
    customer: String(quotationDoc.customer || customer.name || ""),
    customerPhone: String(customer.contact || ""),
    customerWhatsApp: keepPrev(prev, "customerWhatsApp",
      String(customer.whatsapp || "")),
    customerEmail: keepPrev(prev, "customerEmail",
      String(customer.email || "")),
    agentName: isB2B
      ? (String(qa.name || "") || String(customer.name || "")) : "",
    agentId: isB2B
      ? String(keepPrev(prev, "agentId",
        agentId || String(qa.id || ""))) : "",
    agentCode: isB2B
      ? (String(qa.code || "") || String((prev && prev.agentCode) || ""))
      : "",
    // The agent's account in Agent Management (the ledger party).
    agentAccountId: isB2B
      ? (String(qa.accountId || "") ||
        String((prev && prev.agentAccountId) || "")) : "",
    passengerNames: keepPrev(prev, "passengerNames", ""),
    adults: Number(trip.adults || 0),
    children: Number(trip.children || 0),
    infants: Number(trip.infants || 0),
    totalPax: Number(quotationDoc.totalPax || 0),
    takeOff: String(trip.takeOff || ""),
    returnDate: String(trip.return || ""),
    confirmationDate: keepPrev(prev, "confirmationDate", now.toISOString()),
    status,
    paymentStatus: paymentWordFor(status, figures.received,
      figures.remaining),
    services,
    voucherStatus: keepPrev(prev, "voucherStatus", "Not issued"),
    lastVoucherNo: keepPrev(prev, "lastVoucherNo", ""),
    voucherCount: Number((prev && prev.voucherCount) || 0),
    referenceNo: keepPrev(prev, "referenceNo", ""),
    specialInstructions: keepPrev(prev, "specialInstructions", ""),
    preparedBy: String(quotationDoc.preparedBy || trip.preparedBy || ""),
    workspaceCode: String(quotationDoc.workspaceCode || "ADMIN"),
    quotationDate: String(quotationDoc.date || ""),
    isTest: quotationDoc.isTest === true,
    createdAt: (prev && prev.createdAt) || now.toISOString(),
    updatedAt: now.toISOString(),
    source: "native",
  };
}

/**
 * Finds the booking for a quotation inside a transaction: the
 * `bookingNo` stamp on the quotation doc first (keyed by
 * construction), else a `quotationNo` query (migrated docs that
 * were never stamped). Returns `{ number, data }` or null.
 */
async function findBookingInTx(tx, db, quotationDoc) {
  const stamped = String((quotationDoc && quotationDoc.bookingNo) || "");
  if (stamped) {
    const snap = await tx.get(db.collection("quotationBookings").doc(stamped));
    if (snap.exists) return { number: stamped, data: snap.data() || {} };
  }
  const snap = await tx.get(db.collection("quotationBookings")
    .where("quotationNo", "==", String(quotationDoc.number || ""))
    .limit(1));
  const doc = (snap.docs || [])[0];
  return doc ? { number: doc.id, data: doc.data() || {} } : null;
}

/**
 * bkAgentFor_ read-side (Bookings.gs 640–687, GS-PULL-RUN3): the
 * AGENT REGISTER id (AGT-####) for a B2B quotation's agency,
 * resolved against the migrated `agents` collection (master docs
 * keyed by Agent Code, register rows attached as `registerRows`).
 * Match order mirrors the sheet: (1) Agent Code — identity first
 * (655); (2) Agent Name, case-insensitive (657) — the register
 * entry's name, then the master doc's agencyName (the sheet's
 * register row for a master-linked agency carries the agency name).
 * The phone-key match (656) and all register WRITES (row creation,
 * contact fill, Last Booking, master upsert) are NOT ported:
 * bkPhoneKey_ and upsertAgentMaster_ are absent from every pull, so
 * their rules are not guessed (V28-V30-PARITY.md). Returns "" when
 * nothing matches — the booking then carries the payload's agent id
 * verbatim, as before.
 */
async function resolveAgentIdInTx(tx, db, quotationDoc) {
  const q = (quotationDoc && quotationDoc.quotation) || {};
  const qa = q.agent || {};
  const customer = q.customer || {};
  const code = String(qa.code || "").trim();
  const name = String(qa.name || "").trim() ||
    String(customer.name || "").trim();
  if (!code && !name) return "";
  const snap = await tx.get(db.collection("agents"));
  const docs = (snap.docs || []).map((d) => ({
    id: d.id, data: d.data() || {},
  }));
  const firstRegisterId = (data) => {
    const rows = Array.isArray(data.registerRows) ? data.registerRows : [];
    return rows.length ? String(rows[0].agentId || "") : "";
  };
  if (code) {
    const hit = docs.find((d) => d.id === code ||
      String(d.data.code || "") === code);
    if (hit) return firstRegisterId(hit.data);
  }
  if (name) {
    const lower = name.toLowerCase();
    for (const d of docs) {
      const rows = Array.isArray(d.data.registerRows)
        ? d.data.registerRows : [];
      const entry = rows.find((r) =>
        String((r || {}).agentName || "").trim().toLowerCase() === lower);
      if (entry) return String(entry.agentId || "");
    }
    const byAgency = docs.find((d) =>
      String(d.data.agencyName || "").trim().toLowerCase() === lower);
    if (byAgency) return firstRegisterId(byAgency.data);
  }
  return "";
}

/**
 * Builds the voucher view-model from the sheet's ALLOW-LIST only —
 * BK_VOUCHER_FIELDS (Bookings.gs 1282–1284, pulled verbatim
 * 2026-11-28): Booking ID, Quotation No, Booking Type, Booking
 * Status, Confirmation Date, Agent Name/ID/Code, Customer
 * Name/Phone/WhatsApp/Email, Passenger Names, Adults, Children,
 * Infants, Total Pax, Service Type, Hotel Name(s), City, Room
 * Type, Rooms, Check-in Date, Check-out Date, Nights, Travel Date,
 * Return Date, Special Instructions, Staff / Prepared By, Voucher
 * Count, Reference No. Payment Status and Notes are deliberately
 * absent (the sheet's own comment) — nothing money-adjacent or
 * internal can reach a voucher through this model. Services carry
 * BK_VOUCHER_SVC_FIELDS (1285–1286): Service No, Category, Service,
 * Details, City, Room Type, Rooms, Pax / Qty, Check-in / Date,
 * Check-out, Nights, Vehicle, Stars, Distance, Confirmation No,
 * Package. Hotel aggregates (joined names/cities/room types, room
 * sum, earliest check-in, latest check-out, nights) derive from
 * the services exactly as bkBuildBooking_ derives the booking row.
 * Sources the booking when one exists (money-free by construction),
 * else explodes the quotation payload through the same money-free
 * projection. `voucherNo` starts as "PENDING" — validation runs
 * before any number exists. Services are filtered by BK_SCOPE_CATS
 * (Bookings.gs 1287) and the document title derives per
 * bkVoucherViewModel_ 1332 (FULL: 'UMRAH PACKAGE VOUCHER' when
 * umrah, else 'SERVICE VOUCHER'; scoped: BK_SCOPE_TITLES). The
 * sheet's isUmrah tests the booking's 'Service Type' text
 * (BK_SERVICE_TYPES — absent from every pull) or any service name;
 * natively the UMR type code is the grounded proxy for the first
 * test, the service-name test is verbatim.
 */
function buildVoucherViewModel({ quotationDoc, booking = null, scope }) {
  const q = (quotationDoc && quotationDoc.quotation) || {};
  const trip = q.trip || {};
  const customer = q.customer || {};
  const all = booking && Array.isArray(booking.services)
    ? booking.services : explodeServices(q);
  const cats = BK_SCOPE_CATS[scope] || BK_SCOPE_CATS.FULL;
  const services = all.filter((s) =>
    cats.includes(String((s || {}).category || "").toUpperCase()));
  const typeCode = String(quotationDoc.type || q.typeCode || "");
  const isUmrah = typeCode === "UMR" || services.some((s) =>
    /umrah/i.test(String((s || {}).service || "")));
  const title = scope === "FULL"
    ? (typeCode === "HAJ" ? "HAJJ PACKAGE VOUCHER"
      : isUmrah ? "UMRAH PACKAGE VOUCHER" : "SERVICE VOUCHER")
    : (BK_SCOPE_TITLES[scope] || "SERVICE VOUCHER");
  const hotels = services.filter((s) =>
    String((s || {}).category || "").toUpperCase() === "HOTEL");
  const join = (vals) => vals.filter((v) => String(v || "") !== "")
    .join(", ");
  const checkIns = hotels.map((h) => String(h.checkIn || ""))
    .filter(Boolean).sort();
  const checkOuts = hotels.map((h) => String(h.checkOut || ""))
    .filter(Boolean).sort();
  const checkInDate = checkIns.length ? checkIns[0] : "";
  const checkOutDate = checkOuts.length ? checkOuts[checkOuts.length - 1] : "";
  const b = booking || {};
  return {
    voucherNo: "PENDING",
    title,
    quotationNo: String(quotationDoc.number || ""),
    bookingNo: booking ? String(booking.number || "") : "",
    scope,
    clientType: String(b.clientType || quotationDoc.clientType || ""),
    bookingStatus: String(b.status || quotationDoc.status || ""),
    confirmationDate: String(b.confirmationDate || ""),
    agentName: String(b.agentName || (q.agent || {}).name || ""),
    agentId: String(b.agentId || (q.agent || {}).id || ""),
    agentCode: String(b.agentCode || (q.agent || {}).code || ""),
    customer: String(quotationDoc.customer || customer.name || ""),
    customerPhone: String(b.customerPhone || customer.contact || ""),
    customerWhatsApp: String(b.customerWhatsApp || customer.whatsapp || ""),
    customerEmail: String(b.customerEmail || customer.email || ""),
    passengerNames: String(b.passengerNames || ""),
    adults: Number(b.adults !== undefined ? b.adults : (trip.adults || 0)),
    children: Number(b.children !== undefined
      ? b.children : (trip.children || 0)),
    infants: Number(b.infants !== undefined
      ? b.infants : (trip.infants || 0)),
    totalPax: Number(quotationDoc.totalPax || 0),
    type: String(quotationDoc.type || ""),
    hotelNames: join(hotels.map((h) => h.service)),
    city: join(hotels.map((h) => h.city)),
    roomType: join(hotels.map((h) => h.roomType)),
    rooms: hotels.reduce((sum, h) => sum + (Number(h.rooms) || 0), 0),
    checkInDate,
    checkOutDate,
    nights: nightsBetween(checkInDate, checkOutDate),
    takeOff: String(b.takeOff || trip.takeOff || ""),
    returnDate: String(b.returnDate || trip.return || ""),
    specialInstructions: String(b.specialInstructions || ""),
    preparedBy: String(b.preparedBy || quotationDoc.preparedBy ||
      trip.preparedBy || ""),
    voucherCount: Number(b.voucherCount || 0),
    referenceNo: booking ? String(booking.referenceNo || "") : "",
    services: services.map((s, i) => ({
      serviceNo: Number((s || {}).serviceNo) || (i + 1),
      category: String((s || {}).category || ""),
      service: String((s || {}).service || ""),
      details: String((s || {}).details || ""),
      city: String((s || {}).city || ""),
      roomType: String((s || {}).roomType || ""),
      rooms: Number((s || {}).rooms || 0),
      pax: Number((s || {}).pax || 0),
      checkIn: String((s || {}).checkIn || ""),
      checkOut: String((s || {}).checkOut || ""),
      nights: (s || {}).nights === undefined ? null : s.nights,
      vehicle: String((s || {}).vehicle || ""),
      stars: String((s || {}).stars || ""),
      distance: String((s || {}).distance || ""),
      confirmationNo: String((s || {}).confirmationNo || ""),
      package: String((s || {}).package || ""),
    })),
  };
}

/**
 * The money-leak scanner — bkMoneyLeak_ ported verbatim
 * (Bookings.gs 1291–1304, pulled 2026-11-28): recursively scans
 * string VALUES (numbers are never scanned) for (a) a currency
 * token before an amount, (b) an amount before a currency token,
 * (c) whole-word financial words. First hit wins, depth-first.
 * Returns `{ field, match }` — field is the full path the sheet
 * reports (`vm.services[0].service`), match the offending text
 * (60 chars, as the sheet slices it) — or null when clean.
 */
const VOUCHER_LEAK_PATTERNS = [
  /\b(SAR|PKR|USD|AED|EUR|GBP|Rs\.?|₨)\s?[\d][\d,]*(\.\d+)?/i,
  /[\d][\d,]*(\.\d+)?\s?(SAR|PKR|USD|AED|EUR|GBP)\b/i,
  /\b(price|prices|pricing|rate|rates|tariff|total|subtotal|discount|margin|received|remaining|balance|invoice|amount|payment|payments|paid|unpaid|cost|fare|charge|charges|ROE|exchange)\b/i,
];

function voucherMoneyLeak(model) {
  let hit = null;
  const walk = (v, path) => {
    if (hit) return;
    if (v === null || v === undefined) return;
    if (typeof v === "string") {
      for (const re of VOUCHER_LEAK_PATTERNS) {
        if (re.test(v)) {
          hit = { field: path, match: v.slice(0, 60) };
          return;
        }
      }
    } else if (Array.isArray(v)) {
      v.forEach((x, i) => walk(x, `${path}[${i}]`));
    } else if (typeof v === "object") {
      Object.keys(v).forEach((k) => walk(v[k], `${path}.${k}`));
    }
  };
  walk(model, "vm");
  return hit;
}

/** Tagged error so the status transaction can fail honestly. */
class QuotationNativeError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

/**
 * Runs one quotation gateway action on the NATIVE engine. Same
 * outcome envelope as runQuotationAction. `storage` is accepted for
 * call-site compatibility but no longer used: Drive PDF storage was
 * removed 2026-12-05 (owner decision), so `quotationPdfStore`
 * validates and refuses with `pdf_store_disabled`.
 */
async function runNativeQuotationAction({ db, log = null, postGateway,
  action, params = {}, by = "", env = process.env, storage = null,
  now = new Date(), viewer = null }) {
  try {
    if (action === "quotationSave") {
      const quotation = params.quotation || {};
      const theme = String(params.theme || "premium");
      const invalid = validateQuotationPayload(quotation);
      if (invalid) {
        return failed("invalid_quotation", invalid.message, null,
          invalid.field);
      }
      // A B2B quotation names its agent by the account in Agent
      // Management, not by a typed name: `accountId` must be a live agent
      // account, and the stored name is the account's.
      const agentRef = quotation.agent || {};
      if (/b2b/i.test(String(quotation.clientType || "")) &&
          agentRef.accountId) {
        const snap = await db.collection("parties")
          .doc(String(agentRef.accountId).slice(0, 120)).get();
        const party = snap.exists ? snap.data() || {} : null;
        if (!party || party.type !== "agent" || party.enabled === false) {
          return failed("invalid_quotation",
            "The selected agent account was not found in Agent " +
            "Management. Choose the agent again.", null, "agent");
        }
        // `agent.id` stays the agent-portal register id (bookings key
        // on it); the ledger account is `accountId`.
        quotation.agent = { ...agentRef,
          accountId: String(agentRef.accountId),
          name: String(party.name || agentRef.name || "").trim(),
          code: String(agentRef.code || party.code || "") };
      }
      // Retry reuses the issued number — a second issue for the same
      // quotation would orphan the first (the sheet lesson).
      let number = String(params.quotationNo || "");
      if (!number) {
        try {
          number = await nextMflyNumber(db, {
            series: "quotation",
            typeCode: String(quotation.typeCode || ""),
            now,
          });
        } catch (e) {
          return failed("number_not_issued",
            "The number could not be issued — nothing was saved. " +
            `Try again. (${String((e && e.message) || e).slice(0, 160)})`);
        }
        // Issue-event audit BEFORE the document write: if the write
        // fails, the number is still explained in the log.
        await writeQuotationAudit(db, {
          action: "ISSUE", number, actor: by,
          detail: `type ${String(quotation.typeCode || "")}`, now,
        }, log);
      }
      let written;
      try {
        written = await writeQuotation(db,
          { number, quotation, theme, by, now });
      } catch (e) {
        return failed("upsert_failed",
          `Number ${number} was issued but the save failed — the number ` +
          `is reserved, tap Retry save to try again with the SAME number. ` +
          `(${String((e && e.message) || e).slice(0, 200)})`, number);
      }
      await writeQuotationAudit(db, {
        action: written.created ? "CREATE" : "UPDATE", number, actor: by,
        // Audit the status actually stored (C1 guard may preserve a
        // non-Draft status over an incoming "Draft").
        detail: `status ${String(written.status || quotation.status || "Draft")}`,
        now,
      }, log);
      return done({ quotationNo: number, theme });
    }

    if (action === "quotationPdfStore") {
      // Drive removal (owner decision 2026-12-05: "PDF sirf
      // download/print"): PDFs are no longer stored anywhere by the
      // backend. The client renders on demand for Download / Print /
      // Preview. The action stays in the vocabulary so an older
      // client gets a plain, honest refusal instead of an unknown
      // action — validation order is unchanged (number -> theme ->
      // PDF bytes) so malformed calls still fail the same way.
      // Quotations saved before this change keep their pdfUrl /
      // driveFileId pointers untouched (read path only).
      const number = String(params.quotationNo || "");
      const theme = String(params.theme || "premium");
      if (!number) return failed("missing_number", "quotationNo is required.");
      if (theme !== "premium" && theme !== "simple") {
        return failed("invalid_theme",
          `Unknown PDF theme "${theme.slice(0, 40)}" — use "premium" or ` +
          `"simple".`);
      }
      const checked = validatePdfBase64(params.pdfBase64);
      if (checked.error) return failed("invalid_pdf", checked.error);
      return failed("pdf_store_disabled",
        "The console makes the PDF itself: use Download or Print.");
    }

    if (action === "quotationMasters") {
      const kind = String(params.kind || "");
      if (!MASTER_KINDS.includes(kind)) {
        return failed("invalid_kind",
          `Unknown master kind "${kind.slice(0, 30)}" — use one of: ` +
          `${MASTER_KINDS.join(", ")}.`, null, "kind");
      }
      // The whole catalogue, with its internal fields, is read through
      // Service Rate Management (Admin). Here even the inactive rows
      // carry nothing internal.
      // eslint-disable-next-line global-require
      const srates = require("./service-rates.js");
      const rows = (await readMasters(db, kind, {
        includeInactive: params.includeInactive === true,
      })).map((r) => srates.publicRow(kind, r));
      return done({ kind, rows });
    }

    if (action === "quotationList") {
      // Server-side summary projection (2026-12-05): the client
      // Firestore SDK has no field projection, so the list used to
      // download every full payload (343 docs) to show 13 fields.
      // Same collection, same date-desc order as the old client
      // read; each doc is projected to QUOTATION_LIST_FIELDS only.
      // On the sheet engine this action answers unsupported_action
      // and the client falls back to the old Firestore read.
      //
      // STAFF SCOPING IS SERVER-SIDE (M7, 2026-12-07): the rows are
      // filtered through functions/staff-scope.js before they leave
      // — a non-admin staffer receives only rows whose preparedBy
      // is their own staff name; admins receive all. The envelope
      // and the 13 fields are unchanged (filtering only), so the
      // Dart list, its filters and its KPI counts see the same
      // shapes over the scoped set; the Dart-side filter remains as
      // a second layer and now agrees with the server.
      const snap = await db.collection("quotations")
        .orderBy("date", "desc").get();
      const all = snap.docs.map((d) =>
        quotationListSummary(d.data() || {}, d.id));
      // eslint-disable-next-line global-require
      const { filterQuotationRows } = require("./staff-scope");
      const quotations = filterQuotationRows(
        await listScopeFor(db, { viewer, by }), all);
      return done({ quotations });
    }

    if (action === "quotationBookings") {
      const snap = await db.collection("quotationBookings")
        .orderBy("number", "desc").get();
      // Same M7 scope as quotationList: a booking carries its
      // quotation's preparedBy (buildBooking), so a non-admin
      // staffer lists only bookings from their own quotations.
      // Filtering happens on the stored doc, before projection —
      // the projected shape is unchanged.
      // eslint-disable-next-line global-require
      const { canSeeQuotation } = require("./staff-scope");
      const scope = await listScopeFor(db, { viewer, by });
      const bookings = snap.docs
        .filter((d) => canSeeQuotation(scope,
          (d.data() || {}).preparedBy))
        .map((d) => {
          const b = d.data() || {};
          return {
            number: String(b.number || d.id),
            quotationNo: String(b.quotationNo || ""),
            customer: String(b.customer || ""),
            type: String(b.type || ""),
            clientType: String(b.clientType || ""),
            totalPax: Number(b.totalPax || 0),
            takeOff: String(b.takeOff || ""),
            returnDate: String(b.returnDate || ""),
            status: String(b.status || ""),
          };
        });
      return done({ bookings });
    }

    if (action === "quotationStatus") {
      const number = String(params.quotationNo || "");
      const status = String(params.status || "");
      if (!number || !status) {
        return failed("missing_number", "quotationNo and status are required.");
      }
      if (!STATUSES.includes(status)) {
        return failed("invalid_status",
          `Unknown status "${status.slice(0, 30)}".`, null, "status");
      }
      // Status + booking in ONE transaction (the plan's design):
      // reads first (quotation, booking, counter), then writes.
      // Booking sync follows bkSyncFromDb_ (Bookings.gs 699–746,
      // pulled 2026-11-28): confirmed-family creates; an existing
      // booking is rebuilt on EVERY status change (Cancelled /
      // Expired mark it, un-confirm mirrors the status — the sheet
      // never leaves it stale); nothing is created for a
      // non-confirmed status. The sheet's B2B/B2C table MOVE has no
      // native counterpart (one collection — clientType simply
      // refreshes; no 'Moved' row).
      let outcome;
      try {
        outcome = await db.runTransaction(async (tx) => {
          const qRef = db.collection("quotations").doc(number);
          const qSnap = await tx.get(qRef);
          if (!qSnap.exists) {
            throw new QuotationNativeError("quotation_not_found",
              `Quotation ${number} was not found.`);
          }
          const qDoc = qSnap.data() || {};
          const from = String(qDoc.status || "Draft");
          const confirmed = bkIsConfirmed(status);
          const cancelledFamily = bkIsCancelled(status);
          const booking = await findBookingInTx(tx, db, qDoc);
          // bkAgentFor_ read-side (B2B only, as bkSyncFromDb_ calls
          // it): resolve the register id before the writes begin.
          // Allocating the booking number WRITES the counter, and
          // Firestore refuses a read after a write in one transaction,
          // so this read comes first: after it, confirming a B2B
          // quotation failed with "all reads before all writes".
          let resolvedAgentId = "";
          if ((booking || confirmed) &&
              clientTypeOf({ ...qDoc, number }) === "B2B") {
            resolvedAgentId = await resolveAgentIdInTx(tx, db,
              { ...qDoc, number });
          }
          let bookingNo = booking ? booking.number : "";
          let bookingCreated = false;
          if (confirmed && !booking) {
            bookingNo = await allocateNumberInTx(tx, db,
              { series: "booking", now });
            bookingCreated = true;
          }
          // ── writes ──
          const qUpdate = {
            status,
            "quotation.status": status,
            updatedAt: now.toISOString(),
            updatedBy: String(by || ""),
          };
          if (bookingNo) qUpdate.bookingNo = bookingNo;
          tx.update(qRef, qUpdate);
          let bookingStatusChanged = false;
          let prevBookingStatus = "";
          if (bookingNo) {
            const prev = booking ? booking.data : null;
            prevBookingStatus = String((prev && prev.status) || "");
            bookingStatusChanged = bookingCreated ||
              prevBookingStatus !== status;
            const doc = buildBooking({
              number: bookingNo,
              quotationDoc: { ...qDoc, number },
              status, now, prev, agentId: resolvedAgentId,
            });
            // bkSyncFromDb_ 738: a booking newly entering the
            // cancelled family re-stamps its voucher status.
            const prevCancelled = bkIsCancelled(prevBookingStatus);
            if (cancelledFamily && prev && !prevCancelled) {
              doc.voucherStatus = String(prev.lastVoucherNo || "")
                ? "Cancelled — reissue prints CANCELLED" : "Not issued";
            }
            tx.set(db.collection("quotationBookings").doc(bookingNo), doc);
          }
          return { from, bookingNo, bookingCreated, bookingStatusChanged,
            prevBookingStatus,
            bookingTouched: !!bookingNo && bookingStatusChanged };
        });
      } catch (e) {
        if (e && e.code === "quotation_not_found") {
          return failed("quotation_not_found", e.message);
        }
        return failed("status_failed",
          String((e && e.message) || e).slice(0, 300));
      }
      await writeQuotationAudit(db, {
        action: "STATUS", number, actor: by,
        detail: `${outcome.from} -> ${status}` +
          (outcome.bookingNo ? ` (booking ${outcome.bookingNo})` : ""),
        now,
      }, log);
      // bkSyncFromDb_ audits the booking on create and on a booking
      // status change only (740–741) — a same-status refresh is silent.
      if (outcome.bookingTouched && outcome.bookingNo) {
        await writeQuotationAudit(db, {
          action: "BOOKING", number: outcome.bookingNo, actor: by,
          detail: outcome.bookingCreated
            ? `${outcome.bookingNo} created from ${number} (${status})`
            : `${outcome.bookingNo} status ` +
              `${outcome.prevBookingStatus || "—"} -> ${status}`,
          now,
        }, log);
      }
      const result = { quotationNo: number, status };
      // Gateway contract (mirrors the sheet-path channel): bookingNo
      // rides when the channel's CONFIRMED_FAMILY lookup would have
      // found one. Booking CREATION above uses the verbatim
      // BK_CONFIRMED — the two sets differ only on 'Closed' (creates,
      // no lookup) vs 'Paid Closed' (lookup, no create), exactly as
      // the live sheet + channel behave today.
      if (CONFIRMED_FAMILY.includes(status) && outcome.bookingNo) {
        result.bookingNo = outcome.bookingNo;
      }
      return done(result);
    }

    if (action === "quotationVoucher") {
      const number = String(params.quotationNo || "");
      // bkIssueVoucher_ 1410 / bkVoucherViewModel_ 1317: the scope is
      // uppercased, blank means FULL; an unknown scope refuses.
      const scope = String(params.scope || "").trim().toUpperCase() ||
        "FULL";
      if (!number) return failed("missing_number", "quotationNo is required.");
      if (!VOUCHER_SCOPES.includes(scope)) {
        return failed("invalid_scope",
          `Unknown voucher scope "${scope.slice(0, 30)}" — use one of: ` +
          `${VOUCHER_SCOPES.join(", ")}.`, null, "scope");
      }
      const qSnap = await db.collection("quotations").doc(number).get();
      if (!qSnap.exists) {
        return failed("quotation_not_found",
          `Quotation ${number} was not found.`);
      }
      const qDoc = { ...(qSnap.data() || {}), number };
      let booking = null;
      const stamped = String(qDoc.bookingNo || "");
      if (stamped) {
        const bSnap = await db.collection("quotationBookings")
          .doc(stamped).get();
        if (bSnap.exists) booking = { ...(bSnap.data() || {}), number: stamped };
      }
      if (!booking) {
        const bSnap = await db.collection("quotationBookings")
          .where("quotationNo", "==", number).limit(1).get();
        const bDoc = (bSnap.docs || [])[0];
        if (bDoc) booking = { ...(bDoc.data() || {}), number: bDoc.id };
      }
      // bkIssueVoucher_ 1408: a voucher requires an existing booking.
      if (!booking) {
        return failed("booking_not_found",
          `No booking found for "${number}".`);
      }
      // bkStampFor_ (1306–1310) + bkVoucherViewModel_ 1320–1322: a
      // cancelled-family booking prints CANCELLED, a confirmed-family
      // booking prints APPROVED, anything else is not printable; an
      // empty scope has nothing to print. All refusals precede
      // numbering (bkIssueVoucher_ 1417 validates with "PENDING").
      const statusAtIssue = String(booking.status || "");
      let stamp = null;
      if (bkIsCancelled(statusAtIssue)) stamp = "CANCELLED";
      else if (bkIsConfirmed(statusAtIssue)) stamp = "APPROVED";
      if (!stamp) {
        return failed("voucher_refused",
          `Booking ${booking.number} is "${statusAtIssue}" — vouchers ` +
          `are issued for confirmed bookings only (a cancelled ` +
          `booking prints a CANCELLED voucher).`);
      }
      // Validate with number "PENDING" first (GS-READ #3): a refused
      // voucher never consumes a number.
      const model = buildVoucherViewModel({ quotationDoc: qDoc, booking, scope });
      if (!model.services.length) {
        return failed("voucher_refused",
          `Booking ${booking.number} has no ` +
          `${scope === "FULL" ? "services" : scope.toLowerCase() + " service"} ` +
          `to print.`);
      }
      const leak = voucherMoneyLeak(model);
      if (leak) {
        return failed("voucher_refused",
          `Voucher refused — financial wording found in ${leak.field} ` +
          `→ "${leak.match}".`);
      }
      let voucherNo;
      try {
        voucherNo = await db.runTransaction(async (tx) => {
          const issued = await allocateNumberInTx(tx, db,
            { series: "voucher", now });
          const frozen = { ...model, voucherNo: issued };
          tx.set(db.collection("voucherLog").doc(issued), {
            number: issued,
            bookingNo: frozen.bookingNo,
            quotationNo: number,
            type: frozen.type,
            scope,
            // The sheet log's 'Document' column = vm.doc.title
            // (bkIssueVoucher_ 1425); migrated docs carry `document`.
            document: frozen.title,
            bookingStatusAtIssue: statusAtIssue,
            stamp,
            issuedBy: String(by || ""),
            workspaceCode: String(qDoc.workspaceCode || "ADMIN"),
            issuedAt: now.toISOString(),
            // No native voucher PDF renderer yet (Voucher.html spec is
            // in V28-V30-PARITY.md) — the frozen view-model below is
            // what the renderer will print from.
            pdfUrl: "",
            // Sheet log 'Voucher Status' (1444): Valid / Cancelled.
            status: stamp === "CANCELLED" ? "Cancelled" : "Valid",
            layout: "Plain",
            referenceNo: frozen.referenceNo,
            viewModel: frozen,
            isTest: qDoc.isTest === true,
            source: "native",
          });
          const count = Number(booking.voucherCount || 0) + 1;
          tx.set(db.collection("quotationBookings").doc(booking.number), {
            lastVoucherNo: issued,
            voucherCount: count,
            // bkIssueVoucher_ 1447 composition, verbatim (usedLayout
            // is Plain natively — owner decision 6, Plain first).
            voucherStatus: (stamp === "CANCELLED"
              ? "Cancelled voucher issued"
              : (count > 1 ? "Re-issued" : "Issued")) +
              ` · ${scope} · Plain`,
            updatedAt: now.toISOString(),
          }, { merge: true });
          return issued;
        });
      } catch (e) {
        return failed("voucher_failed",
          String((e && e.message) || e).slice(0, 300));
      }
      await writeQuotationAudit(db, {
        action: "VOUCHER", number: voucherNo, actor: by,
        detail: `scope ${scope} for ${number}`, now,
      }, log);
      return done({ quotationNo: number, voucherNo, scope });
    }

    return failed("unsupported_action", `unsupported action: ${action}`);
  } catch (e) {
    return failed("quotation_failed",
      String((e && e.message) || e).slice(0, 300));
  }
}

/* ── Batch 4: auto-expire + integrity crons ───────────────────────────
 *
 * The native successors of the sheet's `dailyMaintenance` expiry
 * sub-step and `reconcileAllWorkspaces` (plan §2). Both jobs ship
 * DARK behind the same QUOTATION_ENGINE flag: with the flag on
 * "sheet" (default) they return immediately without touching
 * Firestore — the sheet stays the engine until the Phase C cutover.
 * Neither job reads or writes the live sheet (owner directive
 * 2026-11-26: concept only, no integration).
 *
 * AUTO-EXPIRE (proven sheet semantics, GS-READ #4 / S2 §(l).2 /
 * S3 Flow 2.7): status Sent/Follow-up + Valid Until EARLIER THAN
 * TODAY (Asia/Karachi) -> Expired, Last Updated stamped. The native
 * version adds what the sheet lacks (plan §2): an EXPIRE audit
 * entry per flip, and chunked processing (the sheet's patch 01
 * proved 100-row chunks; node-cron has no 6-minute limit, but the
 * chunking keeps write bursts bounded). Validity defaults to 3
 * days (S1 §27 COMPANY SETTINGS, read via settings/quotation).
 * Whether dailyMaintenance does anything BESIDES expiry is
 * UNVERIFIED (V-24) — only the proven sub-step is ported.
 *
 * INTEGRITY (plan §2: "counter vs docs, orphan checks" + Phase A
 * item 3 "pointer checks"): read-only consistency checks over the
 * native collections, written to `quotationIntegrityReports` for
 * the owner to read. It NEVER mutates business data — a finding is
 * a report line, not a silent fix (money data least of all).
 */

/** Statuses the sheet's expireStaleQuotations_ flips (proven). */
const EXPIRABLE_STATUSES = ["Sent", "Follow-up", "Under Discussion", "Revised"];

/** Expiry scan chunk size (the sheet's patch 01 proved 100-row
 * chunks; the native job pages the same way). */
const EXPIRE_CHUNK = 100;

/** `yyyy-MM-dd` + n days -> `yyyy-MM-dd` (UTC math on a date-only
 * string; no timezone drift). Returns null on an invalid date. */
function addDays(dateStr, n) {
  const t = Date.parse(`${String(dateStr || "")}T00:00:00Z`);
  if (!Number.isFinite(t)) return null;
  return new Date(t + Number(n || 0) * 86400000).toISOString().slice(0, 10);
}

/** True for a well-formed `yyyy-MM-dd` date string. */
function isDayString(s) {
  return /^\d{4}-\d{2}-\d{2}$/.test(String(s || "")) &&
    Number.isFinite(Date.parse(`${String(s)}T00:00:00Z`));
}

/**
 * The Valid Until of a native quotation doc (`yyyy-MM-dd`), or
 * null when it cannot be determined — never invented.
 *
 * An explicit Valid Until wins wherever the record carries one:
 * top-level `validUntil`, `quotation.validUntil`, or
 * `quotation.trip.validUntil` (the sheet's CENTRAL "Valid Until"
 * column, S1 §6 — migrated docs land it in one of these; the exact
 * landing spot is Batch 5's mapping decision, so all three are
 * checked). The Dart wizard sends NO validUntil today (verified in
 * `QuotationDraft.toJson()`), so wizard-saved docs derive it the
 * way the sheet form pre-filled it: quotation date + validityDays
 * (S2 §(a): "Pre-fills Valid Until. Default 3."). The date comes
 * from the doc's `date` stamp, else the date part of `createdAt`.
 */
function quotationValidUntil(doc, validityDays) {
  const d = doc || {};
  const q = d.quotation || {};
  const explicit = [d.validUntil, q.validUntil, (q.trip || {}).validUntil]
    .map((v) => String(v || "").slice(0, 10))
    .find((v) => isDayString(v));
  if (explicit) return explicit;
  const base = isDayString(d.date) ? String(d.date)
    : (isDayString(String(d.createdAt || "").slice(0, 10))
      ? String(d.createdAt).slice(0, 10) : null);
  return base ? addDays(base, validityDays) : null;
}

/**
 * Auto-expire (the `dailyMaintenance` expiry sub-step, native).
 * Flips Sent/Follow-up quotations whose Valid Until is earlier
 * than today (Karachi) to Expired — status written in both places
 * (Batch 2 discipline), `expiredAt` stamped, EXPIRE audit entry
 * per flip. Bookings are NOT touched: expireStaleQuotationsChunked_
 * (macros.gs 5177–5233, GS-PULL-RUN3) writes only the Status and
 * Last Updated columns — it never calls bkOnStatus_/bkSyncFromDb_,
 * so an expiring quotation's booking keeps its status (V-28 #35
 * CONFIRMED). Idempotent: flipped docs leave the candidate set, so
 * a re-run finds nothing. Candidates are read in one query (the
 * Sent/Follow-up set is small at this estate's scale) and
 * processed in EXPIRE_CHUNK slices — the sheet's patch 01 chunked
 * at 100 rows against a 270 s budget; node-cron has no such limit,
 * but the slices keep write bursts bounded. Ships dark: returns
 * `{ skipped: true }` unless QUOTATION_ENGINE=native.
 */
async function runQuotationExpire(db, { now = new Date(), log = null,
  env = process.env } = {}) {
  if (quotationEngine(env) !== "native") {
    return { skipped: true, reason: "engine_sheet", scanned: 0, expired: 0 };
  }
  const settings = await readQuotationSettings(db);
  const today = karachiDate(now);
  const snap = await db.collection("quotations")
    .where("status", "in", EXPIRABLE_STATUSES)
    .get();
  // MFLY ids sort chronologically — deterministic oldest-first.
  const candidates = [...(snap.docs || [])]
    .sort((a, b) => String(a.id).localeCompare(String(b.id)));
  const numbers = [];
  let undated = 0;
  for (let i = 0; i < candidates.length; i += EXPIRE_CHUNK) {
    for (const d of candidates.slice(i, i + EXPIRE_CHUNK)) {
      const data = d.data() || {};
      const validUntil = quotationValidUntil(data, settings.validityDays);
      if (!validUntil) { undated++; continue; }
      // Proven comparison: Valid Until EARLIER THAN today expires;
      // Valid Until == today is still valid (GS-READ #4).
      if (!(validUntil < today)) continue;
      const from = String(data.status || "");
      // update(), not set(merge): only update interprets the dotted
      // "quotation.status" path (Batch 2 discipline — set(merge)
      // would write a literal field named "quotation.status").
      await db.collection("quotations").doc(d.id).update({
        status: "Expired",
        "quotation.status": "Expired",
        expiredAt: now.toISOString(),
        updatedAt: now.toISOString(),
        updatedBy: "system:quotation-expire",
      });
      await writeQuotationAudit(db, {
        action: "EXPIRE", number: d.id, actor: "system:quotation-expire",
        detail: `${from} -> Expired (valid until ${validUntil})`, now,
      }, log);
      numbers.push(d.id);
    }
  }
  return { scanned: candidates.length, expired: numbers.length,
    undated, numbers };
}

/**
 * Parses an MFLY document id into `{ series, typeCode, year, seq }`,
 * or null when the id is not an MFLY number (mirror-era or foreign
 * ids are reported, never crashed on).
 */
function parseMflyNumber(id) {
  const s = String(id || "");
  let m = s.match(/^MFLY-BKG-(\d{4})-(\d{4,})$/);
  if (m) return { series: "booking", typeCode: "", year: Number(m[1]),
    seq: Number(m[2]) };
  m = s.match(/^MFLY-VCH-(\d{4})-(\d{4,})$/);
  if (m) return { series: "voucher", typeCode: "", year: Number(m[1]),
    seq: Number(m[2]) };
  m = s.match(/^MFLY-([A-Z]{3})-(\d{4})-(\d{4,})$/);
  if (m && TYPE_CODES.includes(m[1])) {
    return { series: "quotation", typeCode: m[1], year: Number(m[2]),
      seq: Number(m[3]) };
  }
  return null;
}

/** Findings cap per report — the report stays readable; the counts
 * still cover everything. */
const INTEGRITY_FINDINGS_CAP = 200;

/**
 * Nightly integrity (the `reconcileAllWorkspaces` successor):
 * READ-ONLY consistency checks over the native collections —
 * counters vs documents (incl. gap analysis), orphan bookings,
 * audit completeness, PDF pointers, rate-version freshness, status
 * vocabulary. Writes one `quotationIntegrityReports` doc and
 * returns it. NEVER mutates business data. Ships dark: returns
 * `{ skipped: true }` unless QUOTATION_ENGINE=native.
 *
 * Scale note: reads whole collections (~3.2k docs at sheet scale:
 * 322 quotations / 41 bookings / 15 vouchers / 2,855 audit) — one
 * nightly pass is cheap; revisit if the estate grows 10x.
 */
async function runQuotationIntegrity(db, { now = new Date(), log = null,
  env = process.env } = {}) {
  if (quotationEngine(env) !== "native") {
    return { skipped: true, reason: "engine_sheet" };
  }
  const findings = [];
  const add = (severity, kind, ref, detail) =>
    findings.push({ severity, kind, ref: String(ref || ""),
      detail: String(detail || "").slice(0, 300) });

  const [qSnap, bSnap, vSnap, aSnap, cSnap] = await Promise.all([
    db.collection("quotations").get(),
    db.collection("quotationBookings").get(),
    db.collection("voucherLog").get(),
    db.collection("quotationAudit").get(),
    db.collection("counters").get(),
  ]);
  const quotations = new Map((qSnap.docs || []).map((d) =>
    [d.id, d.data() || {}]));
  const bookings = new Map((bSnap.docs || []).map((d) =>
    [d.id, d.data() || {}]));
  const vouchers = new Map((vSnap.docs || []).map((d) =>
    [d.id, d.data() || {}]));
  const counters = new Map((cSnap.docs || []).map((d) =>
    [d.id, d.data() || {}]));

  // ── Audit index (by number; per-action sets) ──
  const audited = new Set();
  const auditedByAction = new Map();
  for (const d of (aSnap.docs || [])) {
    const a = d.data() || {};
    const num = String(a.number || "");
    if (!num) continue;
    audited.add(num);
    if (!auditedByAction.has(a.action)) {
      auditedByAction.set(a.action, new Set());
    }
    auditedByAction.get(a.action).add(num);
  }
  const issueAudited = auditedByAction.get("ISSUE") || new Set();

  // ── Documented historical gaps (plan §3.3; written at migration) ──
  let documentedGaps = new Set();
  try {
    const g = (await db.collection("settings")
      .doc("quotationNumberGaps").get()).data() || {};
    const list = Array.isArray(g.quotation) ? g.quotation
      : (Array.isArray(g.numbers) ? g.numbers : []);
    documentedGaps = new Set(list.map((x) =>
      String((x && x.number) || x || "")));
  } catch { /* no gaps doc yet — pre-migration state */ }

  // ── Counters vs documents, per series + year ──
  const seriesDocs = { quotation: quotations, booking: bookings,
    voucher: vouchers };
  const counterReport = {};
  for (const series of Object.keys(SERIES_COLLECTION)) {
    const byYear = new Map();
    for (const id of seriesDocs[series].keys()) {
      const p = parseMflyNumber(id);
      if (!p || p.series !== series) {
        add("info", "unrecognised_id", id,
          `id in ${SERIES_COLLECTION[series]} is not an MFLY ${series} number`);
        continue;
      }
      if (!byYear.has(p.year)) byYear.set(p.year, new Set());
      byYear.get(p.year).add(p.seq);
    }
    counterReport[series] = {};
    const years = new Set([...byYear.keys()]);
    for (const cid of counters.keys()) {
      const m = cid.match(new RegExp(`^${series}-(\\d{4})$`));
      if (m) years.add(Number(m[1]));
    }
    for (const year of [...years].sort()) {
      const seqs = byYear.get(year) || new Set();
      const maxSeq = seqs.size ? Math.max(...seqs) : 0;
      const counterDoc = counters.get(`${series}-${year}`);
      const counter = counterDoc ? Number(counterDoc.n || 0) || 0 : null;
      const gaps = [];
      const unexplained = [];
      if (counter !== null) {
        // Sequences explained without a document: a documented
        // historical gap (plan §3.3) or an ISSUE audit entry (the
        // native issue-before-save trail, plan R2).
        const explainedSeqs = new Set();
        for (const g of [...documentedGaps, ...issueAudited]) {
          const gp = parseMflyNumber(g);
          if (gp && gp.series === series && gp.year === year) {
            explainedSeqs.add(gp.seq);
          }
        }
        for (let s = 1; s <= counter; s++) {
          if (seqs.has(s)) continue;
          gaps.push(s);
          if (!explainedSeqs.has(s)) unexplained.push(s);
        }
      }
      counterReport[series][String(year)] = {
        counter, maxSeq, docs: seqs.size, gaps, unexplained,
      };
      if (counter === null && seqs.size) {
        add("info", "missing_counter", `${series}-${year}`,
          `${seqs.size} document(s) exist but no counter doc ` +
          "(expected before the Phase C seed)");
      }
      if (counter !== null && counter < maxSeq) {
        add("error", "counter_behind_docs", `${series}-${year}`,
          `counter n=${counter} but documents reach ${maxSeq} — the ` +
          "skip guard prevents a re-issue, but the counter is wrong");
      }
      for (const s of unexplained) {
        add("error", "unexplained_gap", `${series}-${year}-${s}`,
          "sequence issued (counter covers it) with no document, " +
          "no ISSUE audit entry and no documented-gap record");
      }
      for (const s of gaps) {
        if (!unexplained.includes(s)) {
          add("info", "explained_gap", `${series}-${year}-${s}`,
            "sequence has no document but is explained (ISSUE audit " +
            "entry or documented historical gap)");
        }
      }
    }
  }

  // ── Orphan bookings + link drift ──
  for (const [bid, b] of bookings) {
    const qNo = String(b.quotationNo || "");
    const q = qNo ? quotations.get(qNo) : null;
    if (!q) {
      add("error", "orphan_booking", bid,
        `booking points at quotation "${qNo}" which does not exist`);
      continue;
    }
    const stamp = String(q.bookingNo || "");
    if (stamp && stamp !== bid) {
      add("error", "booking_link_mismatch", bid,
        `quotation ${qNo} is stamped with booking ${stamp}, not this one`);
    }
    const qs = String(q.status || "");
    // bkSyncFromDb_ mirrors every quotation status onto its booking
    // (V-28, pulled 2026-11-28) — a mismatch is drift worth a look.
    if (qs && String(b.status || "") !== qs) {
      add("info", "booking_status_drift", bid,
        `quotation ${qNo} is "${qs}" but the booking reads ` +
        `"${String(b.status || "")}" — the status sync mirrors them`);
    }
  }
  for (const [qid, q] of quotations) {
    const stamp = String(q.bookingNo || "");
    if (stamp && !bookings.has(stamp)) {
      add("error", "missing_booking", qid,
        `quotation is stamped with booking ${stamp} which does not exist`);
    }
  }

  // ── Audit completeness (native docs must carry a trail) ──
  let mirrorWithoutAudit = 0;
  for (const [qid, q] of quotations) {
    if (audited.has(qid)) continue;
    if (q.source === "native") {
      add("error", "quotation_without_audit", qid,
        "native quotation has no quotationAudit entry");
    } else {
      mirrorWithoutAudit++;
    }
  }
  if (mirrorWithoutAudit) {
    add("info", "mirror_without_native_audit", "",
      `${mirrorWithoutAudit} sheet-engine mirror quotation(s) have no ` +
      "native audit trail (expected before cutover)");
  }
  const bookingAudited = auditedByAction.get("BOOKING") || new Set();
  for (const [bid, b] of bookings) {
    if (b.source === "native" && !bookingAudited.has(bid)) {
      add("error", "booking_without_audit", bid,
        "native booking has no BOOKING audit entry");
    }
  }
  const voucherAudited = auditedByAction.get("VOUCHER") || new Set();
  for (const vid of vouchers.keys()) {
    if (!voucherAudited.has(vid)) {
      add("error", "voucher_without_audit", vid,
        "voucherLog entry has no VOUCHER audit entry");
    }
  }

  // ── PDF pointers + status vocabulary ──
  for (const [qid, q] of quotations) {
    const hasUrl = !!String(q.pdfUrl || "");
    const hasFile = !!String(q.driveFileId || "");
    if (hasUrl !== hasFile) {
      add("info", "pdf_pointer_partial", qid,
        `pdfUrl ${hasUrl ? "set" : "empty"} / driveFileId ` +
        `${hasFile ? "set" : "empty"} — one half of the pointer is missing`);
    }
    if (q.status !== undefined && q.status !== "" &&
        !STATUSES.includes(String(q.status))) {
      add("error", "unknown_status", qid,
        `quotation status "${String(q.status).slice(0, 40)}" is outside ` +
        "the known vocabulary");
    }
  }
  for (const [bid, b] of bookings) {
    if (b.status !== undefined && b.status !== "" &&
        !STATUSES.includes(String(b.status))) {
      add("error", "unknown_status", bid,
        `booking status "${String(b.status).slice(0, 40)}" is outside ` +
        "the known vocabulary");
    }
    if (b.paymentStatus !== undefined && b.paymentStatus !== "" &&
        !["Paid", "Partially Paid", "Pending"]
          .includes(String(b.paymentStatus))) {
      add("info", "unknown_payment_word", bid,
        `booking paymentStatus "${String(b.paymentStatus).slice(0, 40)}"`);
    }
  }

  // ── Rate-version freshness ──
  let mastersRows = 0;
  const byKind = {};
  for (const kind of MASTER_KINDS) {
    byKind[kind] = await readMasters(db, kind, { includeInactive: true });
    mastersRows += byKind[kind].length;
  }
  const settings = await readQuotationSettings(db);
  if (mastersRows > 0) {
    const recomputed = computeRateVersion(byKind);
    if (!settings.rateVersion) {
      add("info", "rate_version_unset", "settings/quotation",
        "masters exist but no rateVersion stamp (pre-migration state)");
    } else if (settings.rateVersion !== recomputed) {
      add("error", "rate_version_stale", "settings/quotation",
        "stored rateVersion does not match the masters — masters were " +
        "edited outside the server path");
    }
  }

  const errors = findings.filter((f) => f.severity === "error").length;
  const infos = findings.length - errors;
  const report = {
    at: now.toISOString(),
    engine: "native",
    ok: errors === 0,
    counts: {
      quotations: quotations.size,
      bookings: bookings.size,
      vouchers: vouchers.size,
      auditEntries: (aSnap.docs || []).length,
      mastersRows,
    },
    counters: counterReport,
    findings: findings.slice(0, INTEGRITY_FINDINGS_CAP),
    findingsTruncated: findings.length > INTEGRITY_FINDINGS_CAP,
    summary: { errors, infos, total: findings.length },
  };
  const ref = await db.collection("quotationIntegrityReports").add(report);
  if (log) {
    const line = {
      quotations: report.counts.quotations,
      bookings: report.counts.bookings,
      vouchers: report.counts.vouchers,
      errors, infos,
    };
    if (errors) log.warn("quotation integrity findings", line);
    else log.info("quotation integrity clean", line);
  }
  return { ...report, reportId: ref.id };
}

module.exports = {
  TYPE_CODES,
  CLIENT_TYPES,
  STATUSES,
  MASTER_KINDS,
  VOUCHER_SCOPES,
  VOUCHER_CURRENCIES,
  VOUCHER_FINANCIAL_WORDS,
  quotationEngine,
  karachiYear,
  karachiDate,
  formatMflyNumber,
  nextMflyNumber,
  allocateNumberInTx,
  validateQuotationPayload,
  writeQuotationAudit,
  writeQuotation,
  writeQuotationPdf,
  QUOTATION_LIST_FIELDS,
  quotationListSummary,
  readMasters,
  computeRateVersion,
  recomputeRateVersion,
  readQuotationSettings,
  nightsBetween,
  explodeServices,
  paymentWordFor,
  paymentFiguresFor,
  clientTypeOf,
  buildBooking,
  buildVoucherViewModel,
  voucherMoneyLeak,
  BK_CONFIRMED,
  BK_CANCELLED,
  BK_SCOPE_CATS,
  BK_SCOPE_TITLES,
  bkIsConfirmed,
  bkIsCancelled,
  resolveAgentIdInTx,
  runNativeQuotationAction,
  // Batch 4 — crons
  EXPIRABLE_STATUSES,
  EXPIRE_CHUNK,
  addDays,
  quotationValidUntil,
  runQuotationExpire,
  parseMflyNumber,
  runQuotationIntegrity,
};
