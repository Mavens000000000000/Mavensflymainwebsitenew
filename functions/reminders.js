/**
 * Chasing suppliers who have not answered (§19).
 *
 * A request goes out to ten vendors and four reply. The other six are the
 * whole reason a procurement desk has a telephone, and nothing was
 * tracking them.
 *
 * This queues reminders into `vendorMessages`, which
 * `deliverVendorMessage` already sends. Nothing here talks to Twilio: the
 * queue is the seam, so a reminder that fails to send is a visible row
 * with a reason on it rather than a silent gap.
 *
 * ── WHAT IT REFUSES TO DO ──────────────────────────────────────────────
 *
 * Reminding a supplier about a request they answered yesterday is how a
 * procurement contact starts muting you, and a muted supplier is worse
 * than a slow one. So a reminder is only ever queued when all of these
 * hold:
 *
 *   - the request actually reached that supplier (a vendor with no
 *     endpoint and no number was never asked — chasing them is chasing
 *     our own configuration)
 *   - no quote from them exists
 *   - the request is still open
 *   - the wait has passed a threshold the owner configured
 *   - that exact reminder has not already been queued
 *
 * The last one is enforced by a deterministic document id rather than a
 * flag somebody has to maintain, so a re-run cannot double-send.
 */

/** Hours to wait before each reminder, when nobody has configured any. */
const DEFAULT_SCHEDULE = [24, 72];

/**
 * Most reminders one run may queue.
 *
 * A backlog of three hundred stale requests would otherwise fire six
 * hundred WhatsApps the first time this is switched on — the same shape
 * as the Excel-import blast, and the same answer. Anything over the cap
 * waits for the next hour, which for a message that is already a day
 * late costs nothing.
 */
const MAX_PER_RUN = 40;

/** Statuses that mean the desk is still waiting on suppliers. */
const OPEN_STATUSES = [
  "NEW",
  "SENT_TO_VENDORS",
  "WAITING_FOR_RESPONSE",
  "PARTIAL_RESPONSE",
  "received",
  "sentToVendors",
  "waitingVendors",
];

/**
 * Which reminder level is due, or 0 for none.
 *
 * Levels are 1-based and correspond to positions in the schedule, so
 * "level 2 already sent" survives the owner editing the hours afterwards
 * — the alternative keys on elapsed time and re-sends everything the
 * moment somebody shortens the first threshold.
 */
function dueLevel(waitedHours, schedule) {
  let level = 0;
  for (let i = 0; i < schedule.length; i++) {
    if (waitedHours >= schedule[i]) level = i + 1;
  }
  return level;
}

/** Reads and sanitises the owner's schedule. */
function scheduleFrom(settings) {
  const raw = settings && settings.reminderHours;
  if (!Array.isArray(raw) || raw.length === 0) return DEFAULT_SCHEDULE;
  const hours = raw
    .map((h) => Number(h))
    // A zero or negative threshold would fire a reminder the instant the
    // request went out, which reads to a supplier as a system fault.
    .filter((h) => Number.isFinite(h) && h > 0)
    .sort((a, b) => a - b);
  return hours.length ? hours : DEFAULT_SCHEDULE;
}

/**
 * Queues whatever reminders are due.
 *
 * `db` and `now` are injected so this runs against a fake — see
 * tool/rules/reminders.test.mjs. Returns a report rather than throwing:
 * one unreachable supplier must not stop the other nine being chased.
 */
async function queueReminders(db, now) {
  const at = Number.isFinite(now) ? now : Date.now();
  const settings =
    (await db.doc("settings/procurement").get()).data() || {};
  if (settings.remindVendors === false) {
    return { queued: 0, skipped: "disabled" };
  }
  const schedule = scheduleFrom(settings);

  // By STATUS, not by recency. The old query read the 200 newest
  // requests every hour regardless of state — 4,800 reads a day to
  // rediscover that most of them were long closed, and a desk with 200+
  // newer closed requests would silently stop chasing an older open
  // one. `in` is equality-like, served by the automatic single-field
  // index (see tool/rules/indexes.test.mjs), so this deliberately has
  // NO orderBy: adding one would be the first query in the system to
  // require a composite index, and an undeployed index turns this cron
  // into an hourly FAILED_PRECONDITION that every emulator rig hides.
  // Open requests number in the dozens; order among them doesn't matter
  // because every due reminder is queued idempotently anyway.
  const reqSnap = await db
    .collection("hotelRequests")
    .where("status", "in", OPEN_STATUSES)
    .limit(200)
    .get();

  const queued = [];
  for (const doc of reqSnap.docs) {
    if (queued.length >= MAX_PER_RUN) break;
    const r = doc.data() || {};
    // Kept although the query already filters: the fake db in
    // reminders.test.mjs may hand back anything, and a second guard on
    // who gets a WhatsApp costs nothing.
    if (!OPEN_STATUSES.includes(r.status || "")) continue;

    const ref = String(r.requestRef || r.number || "").trim();
    if (!ref) continue;

    // Who was actually told, and when. No fan-out record means the
    // request never went anywhere — there is nobody to chase.
    const fanSnap = await db
      .collection("requestFanout")
      .doc(`hotelRequests_${doc.id}`)
      .get();
    const fan = fanSnap.exists ? fanSnap.data() || {} : null;
    if (!fan) continue;
    const sentAt = Date.parse(fan.at || r.createdAt || "");
    if (!Number.isFinite(sentAt)) continue;
    const waitedHours = (at - sentAt) / 3600000;
    // A clock skew that puts the send in the future must not read as a
    // very large wait.
    if (waitedHours <= 0) continue;
    const level = dueLevel(waitedHours, schedule);
    if (level === 0) continue;

    for (const v of fan.vendors || []) {
      if (queued.length >= MAX_PER_RUN) break;
      // Only suppliers the request actually reached.
      if (v.sheet !== "ok") continue;

      // Have they answered? One quote document per vendor per request,
      // at a deterministic id — so this is a get, not a query.
      const quote = await db
        .collection("hotelQuotes")
        .doc(`${v.vendor}_${ref}`)
        .get();
      if (quote.exists) continue;

      // Deterministic id: the same reminder can be computed a hundred
      // times and written once. A flag on the request would have to be
      // maintained, and the maintenance is what fails.
      const id = `reminder_${ref}_${v.vendor}_${level}`;
      const existing = await db.collection("vendorMessages").doc(id).get();
      if (existing.exists) continue;

      await db.collection("vendorMessages").doc(id).set({
        vendorId: v.vendor,
        requestRef: ref,
        kind: "reminder",
        level,
        body:
          `This request has been open for ${Math.floor(waitedHours)} hours ` +
          `and we have not received your quotation yet. If you cannot ` +
          `quote it, marking it "not available" in your sheet also helps.`,
        at: new Date(at).toISOString(),
        sent: false,
      });
      queued.push({ vendor: v.vendor, ref, level });
    }
  }

  return { queued: queued.length, reminders: queued, schedule };
}

module.exports = {
  queueReminders,
  dueLevel,
  scheduleFrom,
  DEFAULT_SCHEDULE,
  MAX_PER_RUN,
  OPEN_STATUSES,
};
