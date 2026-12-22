/**
 * What a confirmed booking has to say, and when.
 *
 * ── TWO KINDS OF NEWS ──────────────────────────────────────────────────
 *
 * A CHANGE (somebody confirmed it, cancelled it, reassigned it) is news
 * once, at the moment it happens. [bookingChangeEvents] derives those by
 * comparing the document before and after.
 *
 * A STATE (a deadline is nine hours away, a task is overdue, the flight
 * is tomorrow and the passport copy is still missing) is news repeatedly
 * and from nothing happening at all. Nobody edits a booking into being
 * late. [bookingDueAlerts] is swept on a timer.
 *
 * ── WHY THE KEYS MATTER MORE THAN THE MESSAGES ─────────────────────────
 *
 * The sweep runs every fifteen minutes and the same ticketing deadline
 * is still there on the next pass. Every alert therefore carries a
 * DERIVED id containing the thing and the day it is about, so a repeat
 * updates one notification instead of posting the ninety-sixth copy of
 * it. That single decision is the difference between an alert system
 * and a reason to mute the app.
 */

"use strict";

const HOUR = 3600000;
const DAY = 24 * HOUR;

const clip = (v, n = 160) => {
  const s = v === null || v === undefined ? "" : String(v);
  return s.length > n ? `${s.slice(0, n)}…` : s;
};

const DORMANT = new Set(["cancelled", "completed", "onHold"]);
const live = (b) => !DORMANT.has(String((b || {}).stage || "confirmed"));

/** How many hours before its instant each deadline kind gets loud. */
const CRITICAL_HOURS = {
  ticketing: 24, voidWindow: 6, freeCancel: 24, visaEnter: 72,
  supplierPrepay: 24, visaSubmit: 24, serviceStart: 48, payment: 24,
  other: 24,
};

const DEADLINE_LABELS = {
  ticketing: "Ticketing time limit", voidWindow: "Void window",
  freeCancel: "Free cancellation ends",
  supplierPrepay: "Supplier prepayment due",
  visaSubmit: "Visa submission due", visaEnter: "Visa entry deadline",
  serviceStart: "Service starts", payment: "Payment due",
  other: "Deadline",
};

/** `2026-08-22`, for a key that changes once a day and not per sweep. */
function dayKey(ms) {
  return new Date(ms).toISOString().slice(0, 10);
}

/** "2026-08-12 18:00 PKT" — the deadline as the desk's clock reads it.
 *  This printed the UTC clock with a "PKT" label after it, so an 18:00
 *  PKT ticketing limit was announced as "13:00 PKT". */
const PKT_WHEN = new Intl.DateTimeFormat("en-CA", {
  timeZone: "Asia/Karachi", year: "numeric", month: "2-digit", day: "2-digit",
  hour: "2-digit", minute: "2-digit", hourCycle: "h23",
});
function whenPkt(ms) {
  // en-CA renders "2026-08-12, 18:00"; the comma goes.
  return `${PKT_WHEN.format(new Date(ms)).replace(",", "")} PKT`;
}

function label(b) {
  const n = clip((b || {}).number, 40);
  const who = clip((b || {}).customerName, 60);
  return who ? `${who} · ${n}` : n;
}

/**
 * The events one change to a booking implies.
 *
 * ── WHY `newSince` EXISTS ──────────────────────────────────────────────
 *
 * The listener holds the previous version of each booking IN MEMORY, so
 * a booking it has never seen arrives with `before == null` — and that
 * is true of a brand new booking AND of a three-month-old one somebody
 * edited a minute after a deploy. Treating both as "new" announced
 * "Booking confirmed" for a booking confirmed in June, re-queued the
 * WhatsApp, and reset the notification's read state on the way past.
 *
 * So a first sighting is only a CREATION when the booking was created
 * since [newSince] — the moment this process started watching.
 * Otherwise the sighting tells us nothing about what changed, and the
 * honest answer is to raise no change events at all. The state alerts
 * in [bookingDueAlerts] still run: those are derived from the booking
 * as it stands and need no history.
 */
function bookingChangeEvents(before, after, { newSince = null } = {}) {
  const b = after || {};
  const prev = before || null;
  const out = [];
  if (!prev && newSince) {
    const made = Date.parse(String(b.createdAt || ""));
    const cutoff = Date.parse(String(newSince));
    if (!Number.isFinite(made) || (Number.isFinite(cutoff) &&
        made < cutoff)) {
      return out;
    }
  }
  const dept = clip(b.dept, 40);
  const number = clip(b.number, 40);
  const who = label(b);
  const stage = String(b.stage || "confirmed");
  const was = prev ? String(prev.stage || "confirmed") : "";

  if (!prev) {
    out.push({
      event: "booking.confirmed",
      key: `bkconfirmed_${number}`,
      title: `Booking confirmed — ${number}`,
      body: [who, clip(b.phone, 40),
        `${(b.components || []).length} service(s)`]
        .filter(Boolean).join(" · "),
      dept,
      toEmail: "",
    });
  } else if (stage !== was) {
    if (stage === "cancelled") {
      const c = b.cancellation || {};
      out.push({
        event: "booking.cancelled",
        key: `bkcancelled_${number}`,
        title: `Booking cancelled — ${number}`,
        body: [who, clip(c.reason, 120),
          Number(c.refundDuePkr) > 0
            ? `Refund due PKR ${c.refundDuePkr}` : ""]
          .filter(Boolean).join(" · "),
        dept,
        toEmail: "",
      });
    } else {
      out.push({
        event: "booking.status",
        // The stage is in the key: moving forward twice is two pieces
        // of news, moving back and forth is not four.
        key: `bkstage_${number}_${stage}`,
        title: `${number} — ${stage}`,
        body: who,
        dept,
        toEmail: clip(b.assignedTo, 90),
      });
    }
  }

  const assigned = clip(b.assignedTo, 90);
  if (assigned && (!prev || clip(prev.assignedTo, 90) !== assigned)) {
    out.push({
      event: "booking.assigned",
      key: `bkassigned_${number}_${assigned}`,
      title: `Booking assigned to you — ${number}`,
      body: who,
      dept,
      toEmail: assigned,
    });
  }

  // A voucher issued is a fact the desk wants recorded, quietly.
  const vouchers = Object.keys(b.vouchers || {});
  const had = new Set(Object.keys((prev || {}).vouchers || {}));
  for (const id of vouchers) {
    if (had.has(id)) continue;
    const v = (b.vouchers || {})[id] || {};
    out.push({
      event: "booking.voucher",
      key: `bkvoucher_${number}_${id}`,
      title: `Voucher ${clip(v.number, 40)} issued`,
      body: `${who} · ${clip(v.kind, 40)}`,
      dept,
      toEmail: assigned,
    });
  }
  return out;
}

/**
 * What this booking is currently late for, or about to be.
 *
 * Deliberately conservative. Only three things speak:
 *   · a deadline inside its own critical window,
 *   · a task whose due date has passed,
 *   · travel within two days with blocking work still open.
 *
 * Everything else is a dashboard tile. An alert engine that notifies on
 * the merely-interesting teaches the desk that the feed is noise, and
 * then the ticketing limit goes unread with the rest.
 */
function bookingDueAlerts(booking, nowMs) {
  const b = booking || {};
  if (!live(b)) return [];
  const out = [];
  const number = clip(b.number, 40);
  const dept = clip(b.dept, 40);
  const assigned = clip(b.assignedTo, 90);
  const who = label(b);

  // Nothing is asked of a service that was cancelled, and a ticket that
  // carries its numbers has no ticketing limit any more.
  const cancelled = (c) => String((c || {}).status || "") === "cancelled";
  const services = (b.components || []).filter((c) => !cancelled(c));
  const gone = new Set((b.components || []).filter(cancelled)
    .map((c) => String(c.id || "")).filter(Boolean));
  const ofLiveService = (t) => !gone.has(String((t || {}).componentId || ""));
  const issued = (c) => clip(((c || {}).fields || {}).ticketNumbers) !== "";
  for (const c of services) {
    for (const d of ((c || {}).deadlines || [])) {
      if (String((d || {}).kind || "") === "ticketing" && issued(c)) continue;
      const at = Date.parse(String((d || {}).at || ""));
      if (!Number.isFinite(at)) continue;
      const kind = String((d || {}).kind || "other");
      const hours = CRITICAL_HOURS[kind] === undefined
        ? CRITICAL_HOURS.other : CRITICAL_HOURS[kind];
      const left = at - nowMs;
      // Already gone: said once, on the day it went. Repeating a loss
      // every fifteen minutes helps nobody.
      if (left < -DAY) continue;
      if (left > hours * HOUR) continue;
      out.push({
        event: "booking.deadline",
        // The day is in the key, so a deadline 20 hours out is one
        // notification and not eighty.
        key: `bkdeadline_${number}_${(c || {}).id || ""}_${kind}_` +
          `${dayKey(nowMs)}`,
        title: left < 0
          ? `PASSED: ${DEADLINE_LABELS[kind] || kind} — ${number}`
          : `${DEADLINE_LABELS[kind] || kind} in ` +
            `${Math.max(1, Math.round(left / HOUR))}h — ${number}`,
        body: [who, clip((c || {}).supplierName, 60),
          clip((d || {}).note, 120),
          whenPkt(at)]
          .filter(Boolean).join(" · "),
        dept,
        toEmail: assigned,
      });
    }
  }

  const overdue = [];
  for (const t of (b.tasks || [])) {
    const state = String((t || {}).state || "pending");
    if (state !== "pending" && state !== "blocked") continue;
    if (!ofLiveService(t)) continue;
    const due = Date.parse(String((t || {}).dueAt || ""));
    if (!Number.isFinite(due) || due >= nowMs) continue;
    overdue.push(t);
  }
  if (overdue.length) {
    out.push({
      event: "task.overdue",
      // One notification per booking per day, listing them — not one
      // per task, which on a fresh Umrah booking is eleven.
      key: `bkoverdue_${number}_${dayKey(nowMs)}`,
      title: `${overdue.length} overdue ` +
        `${overdue.length === 1 ? "task" : "tasks"} — ${number}`,
      body: [who, overdue.map((t) => clip(t.title, 60)).join(", ")]
        .filter(Boolean).join(" · "),
      dept,
      toEmail: assigned,
    });
  }

  const start = Date.parse(String(b.travelStartAt || ""));
  if (Number.isFinite(start)) {
    const days = Math.round((start - nowMs) / DAY);
    const blocking = (b.tasks || []).filter((t) =>
      (t || {}).blocking === true &&
      ofLiveService(t) &&
      ["pending", "blocked"].includes(String((t || {}).state || "pending")));
    const unconfirmed = services.filter((c) =>
      String((c || {}).status || "") !== "confirmed" ||
      !clip((c || {}).supplierRef));
    if (days >= 0 && days <= 2 && (blocking.length || unconfirmed.length)) {
      out.push({
        event: "booking.approaching",
        key: `bkapproach_${number}_${dayKey(nowMs)}`,
        title: days === 0
          ? `TRAVELLING TODAY and not ready — ${number}`
          : `Travelling in ${days} day${days === 1 ? "" : "s"} and not ` +
            `ready — ${number}`,
        body: [who,
          blocking.length ? `${blocking.length} blocking task(s) open` : "",
          unconfirmed.length
            ? `${unconfirmed.length} service(s) unconfirmed` : ""]
          .filter(Boolean).join(" · "),
        dept,
        toEmail: assigned,
      });
    }
  }
  return out;
}

/**
 * Raise everything one booking currently owes, through the one
 * notification entry point.
 *
 * Never throws: a booking must not fail to save, and a sweep must not
 * stop, because a notification could not be written.
 */
async function raiseBookingAlerts(db, booking, {
  queue, nowMs = Date.now(), change = null, newSince = null, log = null,
} = {}) {
  const events = [
    ...(change
      ? bookingChangeEvents(change.before, change.after, { newSince })
      : []),
    ...bookingDueAlerts(booking, nowMs),
  ];
  let raised = 0; let dropped = 0;
  for (const e of events) {
    try {
      await queue(db, {
        ...e,
        // The way IN. A notification that describes a booking without
        // being able to open it makes the reader go and find it.
        refPath: `confirmedBookings/${clip((booking || {}).number, 40)}`,
        byEmail: "booking crm",
      });
      raised++;
    } catch (err) {
      // "The booking is the record; the ping is not" is true of the
      // booking and useless to the ticketing desk, which is never told
      // the time limit is twenty hours out. queueStaffNotification
      // writes BOTH the bell and the outbox, so when it throws nothing
      // at all is recorded — and this sweep exists precisely to notice
      // things nobody edited into being. A drop it cannot mention is a
      // sweep that reports a clean nothing.
      dropped++;
      if (log && log.error) {
        log.error("booking alert not raised", {
          booking: String((booking || {}).number || ""),
          event: String(e.event || e.type || ""),
          error: String(err).slice(0, 200),
        });
      }
    }
  }
  return { raised, dropped };
}

/**
 * The timed half: every live booking whose travel is not over, raising
 * what it owes.
 *
 * Read by travel end date in pages, as the boards' sweeps do, so a
 * booking nobody has touched for a month still gets its reminder; then
 * the newest `limit`, for those that carry no travel date yet. Neither
 * read needs a composite index: this project deploys them by hand and a
 * missing one throws for every user at once. Dormant bookings are
 * filtered in JS, which is cheaper than the index the alternative would
 * need.
 */
async function runBookingAlertSweep(db, {
  queue, limit = 120, nowMs = Date.now(), log = null,
} = {}) {
  const found = new Map();
  let full = false;
  try {
    // eslint-disable-next-line global-require
    const { pagedRange } = require("./board-alerts.js");
    const dated = await pagedRange(db, "cron:booking-alerts",
      new Date(nowMs - 2 * DAY).toISOString(),
      new Date(nowMs + 730 * DAY).toISOString());
    const recent = await db.collection("confirmedBookings")
      .orderBy("updatedAt", "desc").limit(limit).get();
    full = dated.full;
    for (const d of [...dated.docs, ...recent.docs]) found.set(d.id, d);
  } catch (e) {
    return { error: String(e).slice(0, 300) };
  }
  let raised = 0; let scanned = 0; let dropped = 0;
  for (const doc of found.values()) {
    const b = doc.data() || {};
    if (!live(b)) continue;
    scanned++;
    const r = await raiseBookingAlerts(db, b, { queue, nowMs, log });
    raised += r.raised;
    dropped += r.dropped || 0;
  }
  // `&& raised` used to hide the one case worth seeing: a sweep that
  // raised nothing BECAUSE every queue write failed logged nothing at
  // all, and server/crons.js ignores the return value, so the silence
  // was total.
  if (log && (raised || dropped)) {
    // `full`: the run stopped at the page cap and later trips were not
    // read this time.
    const line = { scanned, raised, ...(dropped ? { dropped } : {}),
      ...(full ? { full } : {}) };
    if (dropped) log.error("booking alerts — some were NOT raised", line);
    else log.info("booking alerts", line);
  }
  return { scanned, raised, dropped };
}

module.exports = {
  bookingChangeEvents, bookingDueAlerts, raiseBookingAlerts,
  runBookingAlertSweep,
  CRITICAL_HOURS, DEADLINE_LABELS, dayKey,
};
