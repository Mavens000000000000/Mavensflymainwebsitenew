/**
 * The follow-up reminder, raised by the server instead of by whoever
 * happens to open the console (M16).
 *
 * ── WHAT THIS REPLACES ─────────────────────────────────────────────────
 *
 * `sendFollowUpReminders` in lib/features/admin/admin_providers.dart
 * notifies the assignee of every open lead whose follow-up is due
 * today or overdue — but it runs client-side, once per session, when
 * the admin console opens (admin_dashboard.dart). If nobody opens the
 * console, no reminder fires. `followUpAt` existed nowhere in
 * server/ or functions/. This module is the same reminder, swept on
 * a timer by server/crons.js, so a follow-up is announced on the day
 * it falls due whether or not a browser was opened.
 *
 * ── SAME ALERT, SAME WORDS ─────────────────────────────────────────────
 *
 * The event is the catalogue's `lead.followup` (assignee, high,
 * inApp+push) and the title/body are built exactly as the console
 * builds them: "Follow-up due: {name}", body = phone · service ·
 * "OVERDUE since {d}/{m}" with empty parts dropped. Status, name,
 * phone, service, department and assignee are resolved the way
 * `_leadFromInquiry` / `_leadFromBooking` resolve them, including
 * the department-for-service fallback and the sales triage default,
 * so the server tells the same people the console would have.
 *
 * ── ONE REMINDER PER LEAD PER DAY, ACROSS BOTH EMITTERS ───────────────
 *
 * The console already stamps `followupNotified: "YYYY-MM-DD"` on the
 * lead before notifying, and skips any lead already stamped for
 * today. That stamp is the shared sent-marker: this module claims
 * the same field (in a transaction when the db offers one, so two
 * sweeps — or a sweep and a console that both read yesterday's
 * stamp — cannot both win the day) and only then queues. Whichever
 * emitter stamps first owns the day; the other sees the stamp and
 * stays silent. The notification also carries a derived key
 * (leadfollowup_{collection}_{id}_{day}), so even a replayed sweep
 * updates one bell/outbox document instead of posting a second —
 * the booking-alerts rule, and queueStaffNotification refuses to
 * re-deliver a key that already went out.
 *
 * The day is the Asia/Karachi day, because the stamp is shared with
 * consoles running on Pakistan clocks: a UTC day key (the
 * booking-alerts convention) would disagree with the console's
 * stamp between midnight and 05:00 PKT and double-send in that
 * window. Follow-ups are picked from a date picker as local
 * midnights, so the PKT calendar day is the only day that exists.
 *
 * ── CLAIM FIRST, THEN QUEUE ────────────────────────────────────────────
 *
 * The console stamps first and notifies second; so does this. The
 * reverse order would let a console opening between the queue write
 * and the stamp read the old stamp and send a second copy. The cost
 * of claim-first is the console's cost too: a crash between the two
 * loses that day's reminder (the next day re-arms it, because the
 * stamp no longer matches). A queue failure that is *seen* rolls
 * the stamp back, so the next sweep — or the next console open —
 * retries the same day.
 *
 * ── BOUNDS ─────────────────────────────────────────────────────────────
 *
 * One range query per lead collection (`followUpAt` before next PKT
 * midnight; single-field, so no composite index — the reminders.js
 * rule), re-checked in code because Firestore's type ordering lets
 * nulls and Timestamps ride along in a string range. At most
 * MAX_PER_RUN reminders per sweep — the console's own cap of 15 —
 * so the first deploy after a quiet month drains its backlog over
 * several sweeps instead of flooding every phone at once. Leads
 * over the cap stay unstamped and are picked up by the next sweep.
 *
 * The owner can stand the sweep down with
 * `followupRemindersEnabled: false` on settings/notifications (the
 * remindVendors pattern); delivery settings (muted types, the
 * per-event matrix, quiet hours) still apply on top, at delivery,
 * exactly as they do for the console's copy.
 */

"use strict";

const DAY = 24 * 3600000;

const clip = (v, n = 160) => {
  const s = v === null || v === undefined ? "" : String(v);
  return s.length > n ? `${s.slice(0, n)}…` : s;
};

/** Dart `_s` / `_sn`: a value is a string or it is nothing. */
const str = (v) => (typeof v === "string" ? v : "");
const strOrNull = (v) => (typeof v === "string" ? v : null);

/**
 * Milliseconds for a stamp that may be an ISO string (the console's
 * setFollowUp), a Firestore Timestamp, or epoch millis — the three
 * shapes Dart's `_dt` accepts. NaN when there is nothing readable.
 */
function stampMs(v) {
  if (!v) return NaN;
  if (typeof v === "number") return v;
  if (typeof v.toMillis === "function") return v.toMillis();
  if (typeof v.toDate === "function") return v.toDate().getTime();
  return Date.parse(String(v));
}

// ── The Pakistan calendar day ─────────────────────────────────────────

const PKT_PARTS = new Intl.DateTimeFormat("en-CA", {
  timeZone: "Asia/Karachi", year: "numeric", month: "2-digit",
  day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit",
  hourCycle: "h23",
});

function pktParts(ms) {
  const parts = {};
  for (const p of PKT_PARTS.formatToParts(new Date(ms))) {
    parts[p.type] = p.value;
  }
  return {
    y: Number(parts.year), m: Number(parts.month), d: Number(parts.day),
    hh: Number(parts.hour), mm: Number(parts.minute),
    ss: Number(parts.second),
  };
}

/** `2026-12-07` — the day key the console stamps, in PKT. */
function pktDayKey(ms) {
  const p = pktParts(ms);
  return `${p.y}-${String(p.m).padStart(2, "0")}-` +
    `${String(p.d).padStart(2, "0")}`;
}

/** The instant PKT midnight began the day containing `ms`. */
function pktDayStartMs(ms) {
  const p = pktParts(ms);
  const utcMidnight = Date.UTC(p.y, p.m - 1, p.d);
  // The zone's offset at that date: read the PKT wall clock at UTC
  // midnight, take it as UTC, and the difference is the offset.
  const q = pktParts(utcMidnight);
  const wallAsUtc = Date.UTC(q.y, q.m - 1, q.d, q.hh, q.mm, q.ss);
  return utcMidnight - (wallAsUtc - utcMidnight);
}

// ── Lead resolution, mirroring the console's Lead model ───────────────

/**
 * Department for a service string — `departmentForService` in
 * cms_models.dart, precedence list and all. Only consulted when the
 * document carries no `dept`, which is the console's rule too.
 */
const SERVICE_DEPARTMENTS = {
  umrah: "umrah", hajj: "umrah", visa: "visas", hotel: "hotels",
  flight: "ticketing", ticket: "ticketing", airticket: "ticketing",
  air: "ticketing", groupticket: "groupTickets", group: "groupTickets",
  transport: "transport", transfer: "transport", tour: "tours",
  holiday: "tours",
};
const SERVICE_PRECEDENCE = [
  "groupticket", "group", "umrah", "hajj", "visa", "transport",
  "transfer", "hotel", "flight", "airticket", "ticket", "air",
  "tour", "holiday",
];
const UNROUTED_DEPARTMENT = "sales"; // kUnroutedDepartment

function departmentForService(service) {
  const raw = String(service || "").toLowerCase();
  if (!raw.trim()) return null;
  const squashed = raw.replace(/[^a-z0-9]/g, "");
  for (const k of SERVICE_PRECEDENCE) {
    const dept = SERVICE_DEPARTMENTS[k];
    if (!dept) continue;
    if (squashed.includes(k) || raw.includes(k)) return dept;
  }
  return null;
}

/**
 * The lead as the console sees it. Status parity matters most:
 * inquiries read `status` (falling back to handled → won), bookings
 * read `crmStatus`, and LeadStatus.byId maps anything unknown to
 * "new" — so only an exact won/lost closes a lead here, exactly as
 * in sendFollowUpReminders.
 */
function leadView(collection, data) {
  const m = data || {};
  const booking = collection === "bookings";
  const statusId = booking
    ? (strOrNull(m.crmStatus) ?? "new")
    : (strOrNull(m.status) ?? (m.handled === true ? "won" : "new"));
  const service = strOrNull(m.service) ?? strOrNull(m.packageTitle) ?? "";
  const dept = strOrNull(m.dept) ??
    (departmentForService(booking
      ? `${m.packageTitle ?? ""} ${m.service ?? ""}`
      : strOrNull(m.service)) ?? UNROUTED_DEPARTMENT);
  return {
    name: booking ? str(m.customerName) : str(m.name),
    phone: str(m.phone),
    service,
    dept,
    // A lead somebody typed in or claimed is his: handledBy says so, also
    // on the leads of before assignedTo was written.
    assignedTo: str(m.assignedTo) || str(m.handledBy),
    open: statusId !== "won" && statusId !== "lost",
  };
}

// ── The event ─────────────────────────────────────────────────────────

/**
 * The reminder one lead implies at `nowMs` — or null.
 *
 * Pure, and the whole due rule in one place: open lead, follow-up
 * set, due before next PKT midnight (today or overdue), and not
 * already stamped for today by either emitter.
 */
function followupDueEvent(collection, leadId, data, { nowMs = Date.now() } = {}) {
  const m = data || {};
  const dueMs = stampMs(m.followUpAt);
  if (!Number.isFinite(dueMs)) return null;
  const dayStart = pktDayStartMs(nowMs);
  if (dueMs >= dayStart + DAY) return null; // not yet due
  const dayKey = pktDayKey(nowMs);
  if (String(m.followupNotified || "") === dayKey) return null;
  const lead = leadView(collection, m);
  if (!lead.open) return null;

  const id = clip(leadId, 80);
  const overdue = dueMs < dayStart;
  const dueParts = pktParts(dueMs);
  const body = [
    ...(lead.phone ? [lead.phone] : []),
    ...(lead.service ? [lead.service] : []),
    ...(overdue ? [`OVERDUE since ${dueParts.d}/${dueParts.m}`] : []),
  ].join(" · ");
  return {
    event: "lead.followup",
    key: `leadfollowup_${collection}_${id}_${dayKey}`,
    dayKey,
    title: `Follow-up due: ${lead.name}`,
    body,
    type: "followup",
    dept: lead.dept,
    toEmail: lead.assignedTo,
    byEmail: "system",
    refPath: `${collection}/${id}`,
  };
}

/**
 * Claim today's stamp for one lead. Returns false when somebody —
 * the console, or another sweep — already owns today. A transaction
 * when the db offers one (the notify-outbox claim pattern); a plain
 * update otherwise, which still closes the common race because the
 * pure check above already read the stamp.
 */
async function claimDay(db, ref, dayKey) {
  if (typeof db.runTransaction === "function" &&
      ref && typeof ref.get === "function") {
    return db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists) return false;
      const cur = snap.data() || {};
      if (String(cur.followupNotified || "") === dayKey) return false;
      tx.update(ref, { followupNotified: dayKey });
      return true;
    });
  }
  await ref.update({ followupNotified: dayKey });
  return true;
}

/**
 * Raise the reminder for one lead, if it is due.
 *
 * Never throws: a lead must not fail a sweep because a notification
 * could not be written. Returns {raised, dropped} like the other
 * raisers, plus skipped: "already-notified" when the claim was lost.
 * A queue failure rolls the stamp back (best effort) so the day is
 * not silently lost — the console's stamp-then-send has no rollback
 * because its send is the same await chain; here the retry owner is
 * the next sweep.
 */
async function raiseFollowupReminder(db, collection, leadId, data, {
  queue, nowMs = Date.now(), log = null,
} = {}) {
  const e = followupDueEvent(collection, leadId, data, { nowMs });
  if (!e) return { raised: 0, dropped: 0 };
  const ref = db.collection(collection).doc(String(leadId));
  const priorStamp = String((data || {}).followupNotified || "");
  let claimed;
  try {
    claimed = await claimDay(db, ref, e.dayKey);
  } catch (err) {
    if (log && log.error) {
      log.error("follow-up reminder not claimed", {
        collection, lead: String(leadId || ""),
        error: String(err).slice(0, 200),
      });
    }
    return { raised: 0, dropped: 1 };
  }
  if (!claimed) return { raised: 0, dropped: 0, skipped: "already-notified" };
  try {
    await queue(db, e);
    return { raised: 1, dropped: 0 };
  } catch (err) {
    await ref.update({ followupNotified: priorStamp }).catch(() => {});
    if (log && log.error) {
      log.error("follow-up reminder not raised", {
        collection, lead: String(leadId || ""),
        error: String(err).slice(0, 200),
      });
    }
    return { raised: 0, dropped: 1 };
  }
}

// ── The sweep ─────────────────────────────────────────────────────────

/** The console's own per-run cap ("don't flood after a long weekend"). */
const MAX_PER_RUN = 15;

/** The two collections the unified lead pipeline reads. */
const LEAD_COLLECTIONS = ["inquiries", "bookings"];

/**
 * One sweep: every open lead whose follow-up is due today or
 * overdue gets its one reminder for today.
 *
 * Never throws. Bounded per collection by `limit` scanned documents
 * and overall by `maxPerRun` raised reminders; anything over the cap
 * stays unstamped for the next sweep. Silent unless something was
 * raised or dropped — a quiet sweep is a quiet log.
 */
async function runFollowupReminderSweep(db, {
  queue, nowMs = Date.now(), log = null,
  limit = 500, maxPerRun = MAX_PER_RUN,
} = {}) {
  try {
    const settings =
      (await db.doc("settings/notifications").get()).data() || {};
    if (settings.followupRemindersEnabled === false) {
      return { scanned: 0, raised: 0, dropped: 0, skipped: "disabled" };
    }
  } catch { /* no settings document: the sweep runs */ }

  const cutoffIso = new Date(pktDayStartMs(nowMs) + DAY).toISOString();
  let scanned = 0; let raised = 0; let dropped = 0; let capped = false;
  for (const collection of LEAD_COLLECTIONS) {
    if (capped) break;
    let snap;
    try {
      snap = await db.collection(collection)
        .where("followUpAt", "<", cutoffIso)
        .limit(limit)
        .get();
    } catch (e) {
      if (log && log.error) {
        log.error("follow-up sweep query failed", {
          collection, error: String(e).slice(0, 300),
        });
      }
      dropped++;
      continue;
    }
    for (const doc of snap.docs) {
      const data = doc.data() || {};
      // The query is a bound, not the rule: type ordering lets
      // nulls, Timestamps and closed leads ride along, and the
      // pure check decides. Only due leads count as scanned.
      if (!followupDueEvent(collection, doc.id, data, { nowMs })) continue;
      scanned++;
      if (raised >= maxPerRun) { capped = true; break; }
      const r = await raiseFollowupReminder(db, collection, doc.id, data,
        { queue, nowMs, log });
      raised += r.raised;
      dropped += r.dropped;
    }
  }
  if (log && (raised || dropped)) {
    const line = { scanned, raised, ...(capped ? { capped: true } : {}),
      ...(dropped ? { dropped } : {}) };
    if (dropped) log.error("follow-up reminders — some were NOT raised", line);
    else log.info("follow-up reminders", line);
  }
  return { scanned, raised, dropped, ...(capped ? { capped: true } : {}) };
}

module.exports = {
  followupDueEvent, raiseFollowupReminder, runFollowupReminderSweep,
  leadView, departmentForService, pktDayKey, pktDayStartMs, stampMs,
  MAX_PER_RUN, LEAD_COLLECTIONS,
};
