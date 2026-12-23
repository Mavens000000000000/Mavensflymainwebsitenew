/**
 * The two bell alerts of the operations boards, raised by the API
 * server's crons (server/crons.js):
 *
 *   transfer.noDriver  a trip whose pick-up is two hours away or less
 *                      and that still has no driver; a trip with no
 *                      pick-up time and no driver is raised from 06:00
 *                      at its pick-up place on its day;
 *   stay.unmarked      a hotel stay whose check-in day was yesterday,
 *                      on the Pakistan calendar, and that nobody marked.
 *
 * ── A MODULE OF ITS OWN ────────────────────────────────────────────────
 *
 * functions/booking-alerts.js keeps its sweep and its listener exactly as
 * they were. These rules read another range of bookings on another
 * timetable, so they live here and the existing behaviour is untouched
 * by construction rather than by care.
 *
 * ── WHICH BOOKINGS ARE READ ────────────────────────────────────────────
 *
 * One query shape: `travelEndAt` between two bounds, ordered by the same
 * field. One field filtered and ordered needs no composite index. It is
 * read in pages of 400 (`startAfter` the last document), at most ten, so
 * a cap never silently drops the latest-ending bookings — the long
 * packages travelling right now. A run that stops at the page cap says
 * so (`full: true`) and the cron logs it as an error.
 *
 * The transfer sweep runs 96 times a day. It reads that range once in
 * three hours and remembers which bookings have a trip on which day; the
 * runs between read only what may have changed (transferBookings).
 *
 * ── THE SAME DAY AS THE BOARD ──────────────────────────────────────────
 *
 * A trip's day, hour and zone come from functions/ops-time.js, the twin
 * of the console's ops_time.dart; tripNeedsDriver and
 * stayUnmarkedYesterday answer the same fixture cases as the console's
 * tripNeedsDriverAlert and stayUnmarkedYesterday
 * (tool/rules/opstime.fixtures.json). A driver phone already on the line
 * counts as a driver. A step the board stored for another day is
 * ignored: the trip or stay was moved on the booking after it was marked.
 *
 * ── THE KEYS ───────────────────────────────────────────────────────────
 *
 * One key per line and day. The transfer sweep runs every fifteen
 * minutes and the stay job five times each morning; a repeat refreshes
 * the same bell item instead of posting another.
 *
 * Where an alert is delivered is the catalogue's decision
 * (functions/notify-events.js): both events are in-app only. Nothing here
 * names a route of delivery or reads the owner's notification settings.
 */

"use strict";

const { count } = require("./read-meter");
const t = require("./ops-time");

const MINUTE = 60000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

/** The steps a board stores for a trip. Any other word is ignored. */
const TRIP_OPS = new Set(["onTheWay", "pickedUp", "dropped", "completed",
  "noShow"]);
/** The steps a board stores for a stay. Any other word is ignored. */
const STAY_OPS = new Set(["checkedIn", "checkedOut", "noShow", "leftEarly"]);
/** Stages that raise nothing — the same set as functions/booking-alerts.js. */
const DORMANT = new Set(["cancelled", "completed", "onHold"]);

/** The board actions that put a driver on a trip or take one off. */
const DRIVER_ACTIONS = new Set(["assignDriver", "changeDriver",
  "unassignDriver"]);

const isObject = (v) => v !== null && typeof v === "object" &&
  !Array.isArray(v);

const clip = (v, n = 160) => {
  const s = v === undefined || v === null ? "" : String(v).trim();
  return s.length > n ? `${s.slice(0, n)}…` : s;
};

const dormant = (b) => DORMANT.has(String(b.stage || "confirmed"));

/** `ops.<cid>` of a line, or {} when there is none or it is not a map. */
function opsOf(b, c) {
  const all = isObject(b.ops) ? b.ops : {};
  const mine = all[c.id];
  return isObject(mine) ? mine : {};
}

/**
 * The stored step of a line, or "" when it was marked on another day than
 * the line's current one (the line was moved after it was marked). A
 * stored status that is not a string is ignored (design 1.2, lead decision
 * L4), as the console's LineOps.statusText ignores it.
 */
function liveOpsStatus(ops, day) {
  const o = isObject(ops) ? ops : {};
  const st = typeof o.status === "string" ? o.status : "";
  const at = String(o.day || "");
  return at && at !== String(day || "") ? "" : st;
}

/**
 * Whether a trip has no driver and is still to happen: a live booking, a
 * transport line neither cancelled nor declined, no driver name, no
 * driver phone of seven digits or more, and no step stored for its day.
 */
function tripNeedsDriver(b, c) {
  const bk = isObject(b) ? b : {};
  if (!isObject(c)) return false;
  if (dormant(bk)) return false;
  if (c.kind !== "transport") return false;
  const st = String(c.status || "draft");
  if (st === "cancelled" || st === "declined") return false;
  const f = isObject(c.fields) ? c.fields : {};
  if (String(f.driverName ?? "").trim()) return false;
  if (t.hasDriverPhone(f.driverContact)) return false;
  return !TRIP_OPS.has(liveOpsStatus(opsOf(bk, c), t.voucherPickup(c).day));
}

/** Yesterday on the Pakistan calendar. */
const yesterdayOf = (nowMs) => t.addDays(t.civilDateOf(nowMs, 5), -1);

/**
 * Whether a stay was due to check in yesterday (Pakistan calendar) and
 * nobody marked it: a live booking, a hotel line neither cancelled nor
 * declined, and no step stored for its check-in day.
 */
function stayUnmarkedYesterday(b, c, nowMs) {
  const bk = isObject(b) ? b : {};
  if (!isObject(c) || c.kind !== "hotel") return false;
  if (dormant(bk)) return false;
  const st = String(c.status || "draft");
  if (st === "cancelled" || st === "declined") return false;
  const { checkIn } = t.stayDays(c);
  if (!checkIn) return false;
  if (STAY_OPS.has(liveOpsStatus(opsOf(bk, c), checkIn))) return false;
  return checkIn === yesterdayOf(nowMs);
}

/** "<pick-up place> › <drop-off place>", or the route when neither is set. */
function routeOf(fields) {
  const f = isObject(fields) ? fields : {};
  const place = (v) => clip(String(v ?? "").replace(/\s+/g, " "), 80);
  const from = place(f.pickupPoint);
  const to = place(f.dropPoint);
  if (!from && !to) return place(f.route);
  return `${from || "—"} › ${to || "—"}`;
}

/** The hotel as the voucher names it: the typed name, else the supplier. */
function hotelOf(c) {
  const f = isObject(c.fields) ? c.fields : {};
  return clip(f.hotelName, 80) || clip(c.supplierName, 80);
}

function cityOf(c) {
  const f = isObject(c.fields) ? c.fields : {};
  return clip(f.city, 40);
}

/**
 * "Driver removed by a booking edit" when the board's history named a
 * driver and the line now has none: a booking saved from a console tab
 * still running an older build drops the driver's name.
 */
function driverRemovedNote(b, c) {
  const history = opsOf(b, c).history;
  let last = null;
  let lastAt = -Infinity;
  for (const e of (Array.isArray(history) ? history : [])) {
    if (!isObject(e) || !DRIVER_ACTIONS.has(e.action)) continue;
    const at = Date.parse(String(e.at ?? ""));
    const when = Number.isFinite(at) ? at : -Infinity;
    // Ordered by `at`; between equal times the later entry wins.
    if (last === null || when >= lastAt) { last = e; lastAt = when; }
  }
  return last && last.action !== "unassignDriver" &&
    String(last.driverName ?? "").trim()
    ? "Driver removed by a booking edit" : "";
}

/**
 * One document for the booking's department; one more for the desk when
 * that is another department. An empty booking department sends only the
 * desk's copy — never a department of "", which would reach everyone.
 */
function pushForDesks(out, base, dept, desk) {
  if (dept) out.push({ ...base, dept });
  if (dept !== desk) out.push({ ...base, dept: desk, key: `${base.key}_${desk}` });
}

/** The trips of one booking that start soon with no driver. Pure. */
function transferNoDriverAlerts(b, nowMs) {
  const bk = isObject(b) ? b : {};
  const number = String(bk.number ?? "");
  const out = [];
  for (const c of (Array.isArray(bk.components) ? bk.components : [])) {
    if (!tripNeedsDriver(bk, c)) continue;
    const pick = t.voucherPickup(c);
    if (!pick.day) continue;
    const z = t.zoneOf(c.fields);
    let when;
    if (pick.clock) {
      // Within two hours of a known time, both ends included.
      const left = t.instantAt(pick.day, pick.clock, z.zone) - nowMs;
      if (!(left >= 0 && left <= 2 * HOUR)) continue;
      when = `${pick.clock} pick-up (${t.ZONE_WORD[z.zone]} time` +
        `${z.source === "default" ? ", guessed" : ""})`;
    } else {
      // No time set: from 06:00 at the pick-up place until its day ends.
      const from = t.instantAt(pick.day, "06:00", z.zone);
      const until = t.instantAt(t.addDays(pick.day, 1), "00:00", z.zone);
      if (!(nowMs >= from && nowMs < until)) continue;
      when = "Pick-up time not set";
    }
    const base = {
      event: "transfer.noDriver",
      key: `trfnodriver_${number}_${c.id}_${pick.day}`,
      title: pick.clock
        ? `Trip starts soon with no driver — ${number}`
        : `Trip today with no driver and no time — ${number}`,
      body: [driverRemovedNote(bk, c), when, routeOf(c.fields),
        clip(bk.customerName, 60)]
        .filter(Boolean).join(" · "),
      toEmail: "",
    };
    pushForDesks(out, base, clip(bk.dept, 40), "transport");
  }
  return out;
}

/** The stays of one booking nobody marked on their check-in day. Pure. */
function staysUnmarkedAlerts(b, nowMs) {
  const bk = isObject(b) ? b : {};
  const number = String(bk.number ?? "");
  const yesterday = yesterdayOf(nowMs);
  const out = [];
  for (const c of (Array.isArray(bk.components) ? bk.components : [])) {
    if (!stayUnmarkedYesterday(bk, c, nowMs)) continue;
    const base = {
      event: "stay.unmarked",
      key: `stayunmarked_${number}_${c.id}_${yesterday}`,
      title: `Stay not marked yesterday — ${number}`,
      body: [clip(bk.customerName, 60),
        [hotelOf(c), cityOf(c)].filter(Boolean).join(", "),
        `was due ${t.shortDate(yesterday)}`]
        .filter(Boolean).join(" · "),
      toEmail: "",
    };
    pushForDesks(out, base, clip(bk.dept, 40), "hotels");
  }
  return out;
}

/**
 * Every booking whose `travelEndAt` lies in [lo, hi], read in pages:
 * { docs, full }. `full` is true when the run stopped at the page cap
 * and later bookings were not read.
 */
async function pagedRange(db, meterName, lo, hi,
  { pageSize = 400, maxPages = 10 } = {}) {
  const docs = [];
  let last = null;
  for (let page = 0; page < maxPages; page++) {
    let q = db.collection("confirmedBookings")
      .where("travelEndAt", ">=", lo).where("travelEndAt", "<=", hi)
      .orderBy("travelEndAt");
    if (last) q = q.startAfter(last);
    const snap = count(meterName, await q.limit(pageSize).get());
    docs.push(...snap.docs);
    if (snap.size < pageSize) return { docs, full: false };
    last = snap.docs[snap.docs.length - 1];
  }
  return { docs, full: true };
}

/**
 * Queue what each live booking raises, through the one notification
 * entry point. A queue write that fails is counted and logged, never
 * thrown: the sweep must not stop because one bell item could not be
 * written, and a drop it did not mention would read as a clean nothing.
 */
async function raiseAll(db, got, alertsOf, { queue, log }) {
  let scanned = 0; let raised = 0; let dropped = 0;
  for (const doc of got.docs) {
    const data = doc.data() || {};
    const b = { ...data, number: String(data.number || doc.id || "") };
    if (dormant(b)) continue;
    scanned++;
    for (const a of alertsOf(b)) {
      try {
        await queue(db, {
          ...a,
          refPath: `confirmedBookings/${b.number}`,
          byEmail: "operations boards",
        });
        raised++;
      } catch (err) {
        dropped++;
        if (log && log.error) {
          log.error("board alert not raised", {
            booking: b.number,
            event: String(a.event || ""),
            error: String(err).slice(0, 200),
          });
        }
      }
    }
  }
  return { scanned, raised, dropped, full: got.full };
}

/** How long the transfer sweep works from one read of its whole range. */
const WIDE_EVERY = 3 * HOUR;
/** More bookings saved between two runs than this: the range is read again. */
const SAVED_LIMIT = 200;
/** `updatedAt` is a console's clock, which may be a little behind ours. */
const CLOCK_SLACK = 5 * MINUTE;
/**
 * What the transfer sweep remembers of a database until the process stops:
 * { wideAt, at, hi, full, trips }. `trips`: booking id -> the days of its
 * pick-ups, bookings with none left out.
 */
const memory = new WeakMap();

/** The voucher days on which a booking has a pick-up. */
const tripDays = (b) => (Array.isArray((b || {}).components) ? b.components : [])
  .filter((c) => isObject(c) && c.kind === "transport")
  .map((c) => t.voucherPickup(c).day).filter(Boolean);

/**
 * The bookings the transfer sweep looks at: every booking ending between a
 * day ago and sixty days ahead. A pick-up in the next two hours is at most
 * five hours from its stored `startAt`, and a transport line ends no
 * earlier than it starts, so a day back is enough; sixty days ahead covers
 * every booking that is not itself longer than sixty days.
 *
 * They are read once in three hours. A run between reads what can change
 * what is raised now, and nothing else:
 *   - the bookings saved since the run before;
 *   - the bookings whose end came into the range since then;
 *   - each booking with a pick-up yesterday, today or tomorrow, again and by
 *     itself: a driver or a step put on the board moves no `updatedAt`.
 * What is remembered is kept only when every read of the run succeeded, so
 * a run after a failed one looks back over both.
 */
async function transferBookings(db, nowMs) {
  const site = "cron:transfer-no-driver";
  const iso = (ms) => new Date(ms).toISOString();
  const lo = iso(nowMs - DAY); const hi = iso(nowMs + 60 * DAY);
  const last = memory.get(db);
  const inRange = (d) => {
    const end = (d.data() || {}).travelEndAt;
    return typeof end === "string" && end >= lo && end <= hi;
  };
  const learn = (trips, d) => {
    const days = inRange(d) ? tripDays(d.data()) : [];
    if (days.length) trips.set(d.id, days); else trips.delete(d.id);
  };

  if (last && nowMs >= last.at && nowMs - last.wideAt < WIDE_EVERY) {
    const saved = count(site, await db.collection("confirmedBookings")
      .where("updatedAt", ">", iso(last.at - CLOCK_SLACK)).limit(SAVED_LIMIT).get());
    if (saved.docs.length < SAVED_LIMIT) {
      const came = await pagedRange(db, site, last.hi, hi);
      const read = new Map([...saved.docs, ...came.docs].map((d) => [d.id, d]));
      const trips = new Map(last.trips);
      for (const d of read.values()) learn(trips, d);
      const today = t.civilDateOf(nowMs, 5);
      const near = [-1, 0, 1].map((n) => t.addDays(today, n));
      for (const [id, days] of trips) {
        if (read.has(id) || !days.some((day) => near.includes(day))) continue;
        // eslint-disable-next-line no-await-in-loop
        const d = count(site, await db.collection("confirmedBookings").doc(id).get());
        if (d.exists) read.set(id, d); else trips.delete(id);
      }
      memory.set(db, { ...last, at: nowMs, hi, trips });
      return { docs: [...read.values()].filter(inRange), full: last.full };
    }
  }

  const got = await pagedRange(db, site, lo, hi);
  const trips = new Map();
  for (const d of got.docs) learn(trips, d);
  memory.set(db, { wideAt: nowMs, at: nowMs, hi, full: got.full, trips });
  return got;
}

/**
 * The fifteen-minute sweep over the bookings of transferBookings.
 *
 * -> { scanned, raised, dropped, full } | { error }. Never throws.
 */
async function runTransferNoDriverSweep(db,
  { queue, nowMs = Date.now(), log = null } = {}) {
  let got;
  try {
    got = await transferBookings(db, nowMs);
  } catch (e) {
    return { error: String(e).slice(0, 300) };
  }
  return raiseAll(db, got, (b) => transferNoDriverAlerts(b, nowMs),
    { queue, log });
}

/**
 * The morning stay job: every booking ending between the day before
 * yesterday (Pakistan) and sixty days ahead.
 *
 * -> { scanned, raised, dropped, full } | { error }. Never throws.
 */
async function runStayUnmarkedSweep(db,
  { queue, nowMs = Date.now(), log = null } = {}) {
  let got;
  try {
    const lo = new Date(t.startUtcOf(yesterdayOf(nowMs), 5) - DAY)
      .toISOString();
    const hi = new Date(nowMs + 60 * DAY).toISOString();
    got = await pagedRange(db, "cron:stay-unmarked", lo, hi);
  } catch (e) {
    return { error: String(e).slice(0, 300) };
  }
  return raiseAll(db, got, (b) => staysUnmarkedAlerts(b, nowMs),
    { queue, log });
}

module.exports = {
  TRIP_OPS, STAY_OPS,
  liveOpsStatus,
  tripNeedsDriver,
  stayUnmarkedYesterday,
  transferNoDriverAlerts,
  staysUnmarkedAlerts,
  pagedRange,
  runTransferNoDriverSweep,
  runStayUnmarkedSweep,
};
