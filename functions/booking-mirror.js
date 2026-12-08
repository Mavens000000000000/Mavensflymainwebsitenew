/**
 * "MavensFLY Confirmed Booking Data": the owner's booking register in
 * Google Sheets.
 *
 * ── ONE ROW PER BOOKING, FOREVER ───────────────────────────────────────
 *
 * The whole point of this file is the sentence the brief puts in
 * capitals: NO DUPLICATE ROWS. A booking is written when it is created,
 * rewritten on every change, and occupies exactly one row for its whole
 * life. So the write is an UPSERT keyed on Booking ID — never an append
 * — and the Gateway refuses a row that carries no Booking ID at all.
 *
 * A booking edited forty times is forty writes and one row. That
 * property does not depend on the caller being careful; it is the
 * Gateway's behaviour, pinned by tool/rules/bookingmirror.test.mjs.
 *
 * ── TWO TABS, BECAUSE A BOOKING IS NOT A SERVICE ───────────────────────
 *
 * An Umrah booking is a flight, two hotels and a visa. Flattening that
 * into one row means either fifty columns of "Hotel 2: …" that are empty
 * on 90% of rows, or a second row per hotel — which breaks the rule
 * above.
 *
 * So: `Bookings` carries one row per booking with the columns every
 * service shares, and `Services` carries one row per COMPONENT with that
 * service's own fields. The per-service tabs the brief asks for are
 * FILTER() views over `Services`, which is why they can never disagree
 * with it and cost nothing to keep in step.
 *
 * ── THE SHEET IS A MIRROR, NOT AN INPUT ────────────────────────────────
 *
 * Nothing here reads the sheet back. An edit made in a machine-written
 * cell is overwritten on the booking's next change, which is why those
 * columns are protected in the Gateway and `Internal Remarks` — the one
 * column the team owns — is never machine-written.
 */

"use strict";

const { pktDisplay } = require("./central-leads.js");

/** The Bookings tab. Mirrored in mavensfly-gateway.gs (BOOKING_COLUMNS)
 *  and pinned byte for byte by tool/rules/bookingmirror.test.mjs. */
const BOOKING_COLUMNS = [
  "Booking ID", "Booked On", "Status", "Customer Name", "Phone", "Email",
  "Department", "Assigned To", "Services", "Travellers",
  "Travel Start", "Travel End", "Days To Travel",
  // Derived, so the owner can pivot without writing a formula. Sortable
  // text, not a date the spreadsheet's locale can re-render.
  "Travel Month", "Booked Month",
  "Request Number", "Quotation Number", "Invoice Number",
  "Selling (PKR)", "Cost (PKR)", "Margin (PKR)", "Margin %",
  "Travel Ready", "Open Tasks", "Overdue Tasks", "Awaiting Supplier",
  "Next Deadline", "Vouchers Issued",
  "Cancelled On", "Cancelled By", "Cancellation Reason",
  "Supplier Penalty (PKR)", "Refund Due (PKR)", "Refund Paid",
  "Notes", "Last Updated", "Internal Remarks",
];

/** The Services tab: one row per component. */
const SERVICE_COLUMNS = [
  "Row Key", "Booking ID", "Service", "Service Status", "Customer Name",
  "Supplier", "Supplier Reference", "Starts", "Ends", "Nights/Days",
  "Travellers", "Cost (PKR)", "Selling (PKR)", "Next Deadline",
  "Details", "Booking Status", "Last Updated",
];

/** The one column a machine must never write after the row exists. */
const BOOKING_TEAM_COLUMNS = ["Internal Remarks"];

/** Human labels, kept in step with lib/data/models/booking_spec.dart. */
const SERVICE_LABELS = {
  flight: "Air ticket", groupTicket: "Air ticket",
  hotel: "Hotel", visa: "Visa",
  umrah: "Umrah package", hajj: "Umrah package",
  tour: "Tour", transport: "Transport",
  other: "Other service",
};

/**
 * The service tabs the booking register carries.
 *
 * ── ONE REGISTRY, NOT TWO ──────────────────────────────────────────────
 *
 * These are DERIVED from `SERVICE_LABELS` above. The Gateway used to
 * carry its own hand-written list of tabs, and on 23 August 2026 the
 * live register had nine tabs and no `Tours` — `tour` had been a
 * service in the CRM for weeks, its rows were landing on Services, and
 * the tab that should have filtered them did not exist. Nothing was
 * broken; the second list had simply never been edited.
 *
 * So there is no second list any more. Adding a service to
 * `SERVICE_LABELS` adds its tab, with no other change anywhere: the
 * server sends this list with every create/adopt/refresh, and the
 * Gateway builds exactly the tabs it is given.
 *
 * The names below are OVERRIDES, and only for tabs that already exist
 * on the live sheet under a name that is not `label + "s"`. A new
 * service needs no entry here — it gets the plural and that is that. A
 * name is never changed for an existing tab, because renaming a tab in
 * a spreadsheet somebody has bookmarked, filtered and linked is a
 * different and much ruder operation than adding one.
 */
const SERVICE_TAB_NAMES = {
  "Air ticket": "Air Tickets",
  "Umrah package": "Umrah",
  "Transport": "Transport",
  "Other service": "Other Services",
};

/** `[[tab name, the Service value it filters], …]`, in registry order. */
function bookingServiceViews() {
  const out = [];
  const seen = new Set();
  for (const label of Object.values(SERVICE_LABELS)) {
    // Two kinds can share one label — `hajj` files under Umrah package,
    // `groupTicket` under Air ticket — and that is one tab, not two.
    if (!label || seen.has(label)) continue;
    seen.add(label);
    out.push([SERVICE_TAB_NAMES[label] || `${label}s`, label]);
  }
  return out;
}

const STAGE_LABELS = {
  confirmed: "Confirmed", processing: "Processing", ready: "Ready for travel",
  travelling: "Travelling", travelled: "Travel completed",
  completed: "Completed", onHold: "On hold", cancelled: "Cancelled",
};

const DORMANT_STAGES = new Set(["cancelled", "completed", "onHold"]);

const clip = (v, n = 300) => {
  const s = v === null || v === undefined ? "" : String(v);
  // A data URI is a customer's document, not a cell value.
  if (s.startsWith("data:")) return "";
  return s.length > n ? `${s.slice(0, n)}…` : s;
};

/** ISO → `2026-10-01`, the one date shape that sorts as text and cannot
 *  be re-rendered as "1 okt." by a spreadsheet in another locale — on
 *  the PAKISTAN calendar. The console stores a local pick as UTC, so
 *  2 Oct 03:00 PKT is 2026-10-01T22:00Z; slicing the string put every
 *  early departure, and every bare date (local midnight = 19:00Z the
 *  evening before), on the previous day of the owner's register. */
const PKT_DAY = new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Karachi" });
function isoDay(v) {
  const ms = Date.parse(String(v || ""));
  if (!Number.isFinite(ms)) return "";
  return PKT_DAY.format(new Date(ms));
}

function isoMonth(v) {
  const d = isoDay(v);
  return d ? d.slice(0, 7) : "";
}

/** Whole days from `now` to `iso`, negative once it is past — counted
 *  on the PAKISTAN calendar on both sides, the one `isoDay` writes
 *  Travel Start on in the cell beside it. Both sides used to be cut on
 *  the UTC calendar: a bare date (local midnight = 19:00Z the evening
 *  before) read one day short from 05:00 Lahore time until midnight,
 *  which is the whole working day, and a departure at 05:00 or later
 *  read one day long before 05:00. */
function daysBetween(iso, now) {
  const day = isoDay(iso);
  // An unreadable `now` would make the formatter throw, and a row must
  // not fail to build over one derived cell.
  if (!day || !Number.isFinite(now.getTime())) return "";
  const a = Date.parse(`${day}T00:00:00Z`);
  const b = Date.parse(`${PKT_DAY.format(now)}T00:00:00Z`);
  // A year the day string cannot carry in four digits. No picker
  // stores one; blank is truer than a number nobody can check.
  if (!Number.isFinite(a) || !Number.isFinite(b)) return "";
  return String(Math.round((a - b) / 86400000));
}

const components = (b) => (b && Array.isArray(b.components))
  ? b.components : [];
const tasks = (b) => (b && Array.isArray(b.tasks)) ? b.tasks : [];

function isConfirmed(c) {
  return String((c || {}).status || "") === "confirmed" &&
    clip((c || {}).supplierRef) !== "";
}

/**
 * The console's rule for "awaiting a supplier" (ComponentStatus.isOpen
 * in booking_crm.dart): draft, requested or waitlisted. NOT declined
 * or cancelled legs — a leg that was replaced is not owed anything —
 * and not a confirmed leg missing its reference, which the console
 * shows as a warning rather than as "awaiting". The mirror used to
 * count everything that was not confirmed-with-reference, so a booking
 * the desk called ready for travel read "Travel Ready = No, Awaiting
 * Supplier = 1" on the register the owner reads.
 */
const OPEN_COMPONENT = new Set(["draft", "requested", "waitlisted"]);
const isOpen = (c) => OPEN_COMPONENT.has(String((c || {}).status || "draft"));
const isCancelledLeg = (c) => String((c || {}).status || "") === "cancelled";

/** The console's words for a leg's status (ComponentStatus.label). */
const COMPONENT_STATUS_LABELS = {
  draft: "Draft", requested: "On request", confirmed: "Confirmed",
  declined: "Declined", waitlisted: "Waitlisted", cancelled: "Cancelled",
  removed: "Removed",
};

function taskDue(t) {
  const ms = Date.parse(String((t || {}).dueAt || ""));
  return Number.isFinite(ms) ? ms : null;
}

const OPEN_TASK_STATES = new Set(["pending", "blocked"]);

/** Every deadline across every component, plus open task due dates. */
function nextDeadline(b, now) {
  let best = null;
  for (const c of components(b)) {
    // A cancelled leg's dates are not this booking's travel — the
    // console's roll-up skips them, and the owner sorting the register
    // by Next Deadline must not chase a supplier deadline for a leg
    // already withdrawn.
    if (isCancelledLeg(c)) continue;
    for (const d of ((c || {}).deadlines || [])) {
      const ms = Date.parse(String((d || {}).at || ""));
      if (!Number.isFinite(ms) || ms < now.getTime()) continue;
      if (best === null || ms < best) best = ms;
    }
  }
  for (const t of tasks(b)) {
    if (!OPEN_TASK_STATES.has(String((t || {}).state || "pending"))) continue;
    const ms = taskDue(t);
    if (ms === null) continue;
    if (best === null || ms < best) best = ms;
  }
  return best === null ? "" : pktDisplay(new Date(best).toISOString());
}

/** The service summary a person reads in one cell. */
function serviceSummary(b) {
  const seen = [];
  for (const c of components(b)) {
    const label = SERVICE_LABELS[String((c || {}).kind || "")] ||
      SERVICE_LABELS.other;
    seen.push(label);
  }
  const counts = {};
  for (const s of seen) counts[s] = (counts[s] || 0) + 1;
  return Object.entries(counts)
    .map(([k, n]) => (n > 1 ? `${k} ×${n}` : k))
    .join(", ");
}

function money(b, field) {
  let total = 0;
  for (const c of components(b)) {
    const v = Number((c || {})[field]);
    if (Number.isFinite(v)) total += v;
  }
  return total;
}

/**
 * What the booking cost us: every leg, plus the costs that belong to no
 * leg — a courier, a bank charge, a supplier's final invoice disagreeing
 * with its quote.
 *
 * Summed the same way `ConfirmedBooking.costPkr` does it in Dart. A
 * register whose Margin column disagrees with the console's is a
 * register the owner stops trusting, and there is no error to catch it.
 */
function totalCost(b) {
  let total = money(b, "costPkr");
  const other = Array.isArray((b || {}).otherCosts) ? b.otherCosts : [];
  for (const line of other) {
    const v = Number((line || {}).amountPkr);
    if (Number.isFinite(v)) total += v;
  }
  return total;
}

/**
 * One booking as a {column: value} map.
 *
 * Every value is a STRING. The Gateway lays them onto the sheet's own
 * headers by name, so a column added later cannot shift a row one cell
 * to the left, and a display string cannot be re-parsed into another
 * locale's idea of a date.
 */
function bookingRow(booking, { now = new Date() } = {}) {
  const b = booking || {};
  const cancel = b.cancellation || {};
  const sell = money(b, "sellPkr");
  const cost = totalCost(b);
  const margin = sell - cost;
  const stage = String(b.stage || "confirmed");
  const live = !DORMANT_STAGES.has(stage);
  const open = tasks(b).filter((t) =>
    OPEN_TASK_STATES.has(String((t || {}).state || "pending")));
  const overdue = open.filter((t) => {
    const ms = taskDue(t);
    return ms !== null && ms < now.getTime();
  });
  const unconfirmed = components(b).filter(isOpen);
  const vouchers = Object.values(b.vouchers || {})
    .map((v) => clip((v || {}).number, 40))
    .filter(Boolean);

  return {
    "Booking ID": clip(b.number, 40),
    "Booked On": b.createdAt ? pktDisplay(b.createdAt) : "",
    "Status": STAGE_LABELS[stage] || stage,
    "Customer Name": clip(b.customerName, 90),
    "Phone": clip(b.phone, 40),
    "Email": clip(b.email, 90),
    "Department": clip(b.dept, 40),
    "Assigned To": clip(b.assignedTo, 90),
    "Services": serviceSummary(b),
    "Travellers": String(components(b)
      .reduce((a, c) => Math.max(a, Number((c || {}).pax) || 0), 0) || ""),
    "Travel Start": isoDay(b.travelStartAt),
    "Travel End": isoDay(b.travelEndAt),
    // Only while it is still ahead of somebody. A cancelled booking
    // counting down to a flight nobody is taking is noise on a
    // register the owner sorts by.
    "Days To Travel": live ? daysBetween(b.travelStartAt, now) : "",
    "Travel Month": isoMonth(b.travelStartAt),
    "Booked Month": isoMonth(b.createdAt),
    "Request Number": clip(b.requestRef, 40),
    "Quotation Number": clip(b.quotationNumber, 40),
    "Invoice Number": clip(b.invoiceNumber, 40),
    "Selling (PKR)": String(sell),
    "Cost (PKR)": String(cost),
    "Margin (PKR)": String(margin),
    "Margin %": sell > 0 ? `${Math.round((margin / sell) * 100)}%` : "",
    "Travel Ready": live
      ? (unconfirmed.length === 0 &&
          open.filter((t) => (t || {}).blocking === true).length === 0
        ? "Yes" : "No")
      : "",
    "Open Tasks": String(open.length),
    "Overdue Tasks": String(overdue.length),
    "Awaiting Supplier": String(unconfirmed.length),
    "Next Deadline": live ? nextDeadline(b, now) : "",
    "Vouchers Issued": vouchers.join(", "),
    "Cancelled On": isoDay(cancel.at),
    "Cancelled By": clip(cancel.by, 90),
    "Cancellation Reason": clip(cancel.reason, 300),
    "Supplier Penalty (PKR)": cancel.at ? String(cancel.penaltyPkr || 0) : "",
    "Refund Due (PKR)": cancel.at ? String(cancel.refundDuePkr || 0) : "",
    "Refund Paid": cancel.refundPaidAt ? isoDay(cancel.refundPaidAt)
      : (cancel.at && Number(cancel.refundDuePkr) > 0 ? "OUTSTANDING" : ""),
    "Notes": clip(b.notes, 300),
    "Last Updated": pktDisplay(
      b.updatedAt || now.toISOString()),
    // Never written. The team owns this column, exactly as it owns the
    // Central Leads one — see BOOKING_TEAM_COLUMNS.
  };
}

/** The service-specific facts, as one readable cell. */
function serviceDetails(c) {
  const fields = (c || {}).fields || {};
  const parts = [];
  for (const [k, v] of Object.entries(fields)) {
    const text = clip(v, 120);
    if (text === "") continue;
    parts.push(`${k}: ${text}`);
  }
  return parts.join(" | ").slice(0, 1000);
}

/** One row per component, keyed so an upsert can find it again. */
function serviceRows(booking, { now = new Date() } = {}) {
  const b = booking || {};
  const stage = String(b.stage || "confirmed");
  const out = [];
  for (const c of components(b)) {
    const start = (c || {}).startAt;
    const end = (c || {}).endAt;
    const span = (isoDay(start) && isoDay(end))
      ? String(Math.round(
        (Date.parse(end) - Date.parse(start)) / 86400000))
      : "";
    let deadline = null;
    for (const d of ((c || {}).deadlines || [])) {
      const ms = Date.parse(String((d || {}).at || ""));
      if (!Number.isFinite(ms) || ms < now.getTime()) continue;
      if (deadline === null || ms < deadline) deadline = ms;
    }
    out.push({
      // Booking ID + component id. The component id is unique within
      // its booking, which is what makes two hotels two stable rows
      // rather than one row that flips between them.
      "Row Key": `${clip(b.number, 40)}#${clip((c || {}).id, 40)}`,
      "Booking ID": clip(b.number, 40),
      "Service": SERVICE_LABELS[String((c || {}).kind || "")] ||
        SERVICE_LABELS.other,
      "Service Status": COMPONENT_STATUS_LABELS[
        String((c || {}).status || "draft")] || clip((c || {}).status, 40),
      "Customer Name": clip(b.customerName, 90),
      "Supplier": clip((c || {}).supplierName, 120),
      "Supplier Reference": clip((c || {}).supplierRef, 60),
      "Starts": isoDay(start),
      "Ends": isoDay(end),
      "Nights/Days": span,
      "Travellers": String(Number((c || {}).pax) || ""),
      "Cost (PKR)": String(Number((c || {}).costPkr) || 0),
      "Selling (PKR)": String(Number((c || {}).sellPkr) || 0),
      "Next Deadline": deadline === null ? ""
        : pktDisplay(new Date(deadline).toISOString()),
      "Details": serviceDetails(c),
      "Booking Status": STAGE_LABELS[stage] || stage,
      "Last Updated": pktDisplay(b.updatedAt || now.toISOString()),
    });
  }
  return out;
}

/**
 * Mirror one booking through the Gateway.
 *
 * NEVER THROWS. A booking must not fail to save because a spreadsheet
 * is unreachable — the brief's rule, and the same rule the vendor
 * fan-out has followed since the incident that produced it. The failure
 * comes back as a value so the caller can log it where somebody sees it.
 */
async function mirrorBooking(settings, booking, { postGateway,
  now = new Date() } = {}) {
  const s = settings || {};
  const sheetId = s.bookingSheetId || "";
  if (!sheetId || s.bookingMirrorEnabled === false) {
    return { skipped: "not configured" };
  }
  const number = clip((booking || {}).number, 40);
  if (!number) return { error: "booking has no number" };
  try {
    const r = await postGateway(s.gatewayUrl, {
      token: s.sheetToken || "",
      action: "upsertBooking",
      sheetId,
      row: bookingRow(booking, { now }),
      services: serviceRows(booking, { now }),
    });
    if (!r.ok || !r.parsed || r.parsed.ok !== true) {
      return {
        error: String((r.parsed && r.parsed.error) || r.body ||
          "gateway unreachable").slice(0, 300),
      };
    }
    return {
      ok: true,
      created: r.parsed.created === true,
      updated: r.parsed.updated === true,
      services: Number(r.parsed.services || 0),
    };
  } catch (e) {
    return { error: String(e).slice(0, 300) };
  }
}


/**
 * Whether this stored booking still owes the sheet a write.
 *
 * `bookingMirror.for` records WHICH version of the booking reached the
 * sheet. Comparing it to `updatedAt` answers the question exactly once:
 * the mirror's own stamp does not change `updatedAt`, so the write it
 * causes fires the listener a second time, finds them equal, and stops.
 * Without this the mirror would trigger itself forever.
 */
function needsMirror(data) {
  const d = data || {};
  const updated = String(d.updatedAt || "");
  if (!updated) return true;
  const stamp = d.bookingMirror || {};
  return String(stamp.for || "") !== updated;
}

/** Attempts after which a failing booking is left alone until it
 *  changes again. With the 6 h cap below that is about a day. */
const MAX_MIRROR_ATTEMPTS = 12;

/**
 * Whether a booking whose last mirror attempt FAILED is due another.
 *
 * syncBookingToSheet counted `attempts` and nothing read it. The heal
 * pass runs every five minutes and retries every failing booking every
 * time; a definitive Gateway error (token rotated but not stored, the
 * booking sheet trashed, a bad paste) answers in a second, so each
 * failing booking cost two Firestore writes — the stamp and a log row
 * — 288 times a day: 576 writes per booking per day against a free
 * quota of 20,000. Thirty-five failing bookings and the project is out
 * of writes by mid-afternoon, every day, until somebody notices.
 *
 * Now: 5 min, 10, 20, 40 … capped at 6 h between attempts; after
 * MAX_MIRROR_ATTEMPTS nothing more until the booking itself changes
 * (an edit resets the clock — the operator fixing the problem is the
 * one thing that should always be retried at once).
 */
function retryDue(data, nowMs) {
  const stamp = (data || {}).bookingMirror || {};
  if (stamp.status !== "error") return true;
  const last = Date.parse(String(stamp.at || ""));
  if (!Number.isFinite(last)) return true;
  const changed = Date.parse(String((data || {}).updatedAt || ""));
  if (Number.isFinite(changed) && changed > last) return true;
  const n = Number(stamp.attempts || 0);
  if (n >= MAX_MIRROR_ATTEMPTS) return false;
  const waitMs = Math.min(5 * 2 ** Math.max(0, n - 1), 360) * 60000;
  return nowMs >= last + waitMs;
}

/**
 * Mirror one stored booking and record the outcome ON the booking.
 *
 * The stamp is the audit trail the brief asks for: when it last
 * reached the sheet, which version, and — when it did not — what the
 * error was and how many times it has been tried. A failure ALSO
 * writes `bookingMirrorLog`, because a per-booking field nobody
 * queries is not a place anybody notices a broken sheet.
 *
 * Never throws.
 */
async function syncBookingToSheet(db, ref, data, {
  postGateway, settings, now = new Date(), log = null,
} = {}) {
  const booking = { ...(data || {}), number: (data || {}).number ||
    (ref && ref.id) || "" };
  const result = await mirrorBooking(settings, booking,
    { postGateway, now });
  if (result.skipped) return result;
  const at = now.toISOString();
  const previous = ((data || {}).bookingMirror || {});
  if (result.ok) {
    await ref.set({
      bookingMirror: {
        for: String((data || {}).updatedAt || at),
        at,
        status: "ok",
        attempts: 0,
        error: "",
      },
    }, { merge: true }).catch(() => {});
    return result;
  }
  const attempts = Number(previous.attempts || 0) + 1;
  await ref.set({
    bookingMirror: {
      // Deliberately NOT stamping `for`: the version has not reached
      // the sheet, so the heal pass must pick it up again.
      at,
      status: "error",
      attempts,
      error: String(result.error || "").slice(0, 300),
    },
  }, { merge: true }).catch(() => {});
  // The log row is the audit trail, not a heartbeat: the first failure,
  // then the 3rd, 6th and 12th, then every 12th. The per-booking stamp
  // above carries the current count and error at all times.
  if ([1, 3, 6, 12].includes(attempts) || attempts % 12 === 0) {
    await db.collection("bookingMirrorLog").add({
      booking: booking.number,
      at,
      attempts,
      error: String(result.error || "").slice(0, 300),
    }).catch(() => {});
  }
  if (log) {
    log.error("booking mirror failed",
      { booking: booking.number, attempts, error: result.error });
  }
  return result;
}

/**
 * The heal pass: anything whose last successful mirror is older than
 * its last edit.
 *
 * The listener covers everything that changes while the process is up.
 * This covers the rest — a booking edited during a deploy, a Gateway
 * outage, a sheet the owner had not connected yet. Bounded by `limit`
 * and ordered by `updatedAt` so it needs no composite index (this
 * project deploys them by hand, and a missing one throws for every
 * user at once).
 */
async function runBookingMirrorHeal(db, {
  postGateway, settings, limit = 40, maxPages = 10, maxSynced = 100,
  now = () => new Date(), log = null,
} = {}) {
  const s = settings || {};
  if (!s.bookingSheetId || s.bookingMirrorEnabled === false) {
    return { skipped: "not configured" };
  }
  // PAGED. A mirrored booking's updatedAt does not change, so a single
  // window of the newest `limit` returned the same documents on every
  // tick: the first tick synced the newest 40 and every later tick
  // found those 40 current and stopped. A first connect with existing
  // bookings, or an outage that left more than 40 behind, left every
  // older booking off the register for ever — while the connection
  // screen promised "anything missed is picked up within five
  // minutes". Now the pass walks page after page until it runs out
  // of bookings or spends its budget, so the tail is reached.
  let scanned = 0; let synced = 0; let failed = 0; let backedOff = 0;
  // Three consecutive upserts failing with the SAME error is the
  // Gateway, not the bookings: the pass stops and says so once, rather
  // than stamping a hundred bookings with the same sentence.
  let streak = 0; let lastError = ""; let halted = "";
  let cursor = null;
  try {
    for (let page = 0; page < maxPages && !halted; page++) {
      let q = db.collection("confirmedBookings")
        .orderBy("updatedAt", "desc").limit(limit);
      if (cursor) q = q.startAfter(cursor);
      const snap = await q.get();
      if (!snap.size) break;
      scanned += snap.size;
      cursor = snap.docs[snap.docs.length - 1];
      for (const doc of snap.docs) {
        const data = doc.data() || {};
        if (!needsMirror(data)) continue;
        if (!retryDue(data, now().getTime())) { backedOff++; continue; }
        if (synced + failed >= maxSynced) break;
        // Serially: the Gateway is one Apps Script deployment and a
        // burst of parallel upserts against one spreadsheet is how a
        // lock timeout becomes a lost row.
        const r = await syncBookingToSheet(db, doc.ref, data,
          { postGateway, settings: s, now: now(), log });
        if (r.ok) { synced++; streak = 0; }
        else if (r.error) {
          failed++;
          const err = String(r.error || "");
          streak = err && err === lastError ? streak + 1 : 1;
          lastError = err;
          if (streak >= 3) {
            halted = err;
            if (log && log.warn) {
              log.warn("booking mirror heal halted — the Gateway is " +
                "refusing every upsert", { error: err.slice(0, 200) });
            }
            break;
          }
        }
      }
      if (synced + failed >= maxSynced || snap.size < limit) break;
    }
  } catch (e) {
    return { error: String(e).slice(0, 300), scanned, synced, failed,
      backedOff };
  }
  return { scanned, synced, failed, backedOff,
    ...(halted ? { halted } : {}) };
}

module.exports = {
  retryDue, MAX_MIRROR_ATTEMPTS,
  BOOKING_COLUMNS, SERVICE_COLUMNS, BOOKING_TEAM_COLUMNS,
  SERVICE_LABELS, SERVICE_TAB_NAMES, STAGE_LABELS, bookingServiceViews,
  bookingRow, serviceRows, serviceDetails, mirrorBooking,
  needsMirror, syncBookingToSheet, runBookingMirrorHeal,
  isoDay, isoMonth, daysBetween,
};
