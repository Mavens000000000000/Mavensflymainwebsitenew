/**
 * The handling-lock alerts: who is working a lead, and who just stopped.
 *
 * ── WHAT THIS IS FOR ───────────────────────────────────────────────────
 *
 * v1.3.0 Wave G (P2). The staff app gave every inquiry an exclusive
 * handling lock (`handledBy` on the inquiry doc, written only by
 * InquiryRepository.claim / release / overrideClaim and the
 * terminal-status release in updateStatus). The lock is visible on the
 * lead list — but only to somebody looking at the list. These four
 * events say it out loud:
 *
 *   lead.handled      a claim — the department sees who holds the lead
 *   lead.released     the lock ended — the lead is available again
 *   lead.reassigned   an admin moved the lock — the NEW holder is told
 *   lead.sentToSheet  a lead landed on somebody's My Sheet
 *
 * The SERVER is the emitter and the authority. The app writes the lock
 * and an `activity` row in the same transaction; this module reads the
 * transition and raises the notification through the one entry point
 * (queueStaffNotification). Spec: staff-app-rebuild
 * upgrade-1.3.0/server-changes.md §§2–3.
 *
 * ── CLAIM OR OVERRIDE? THE ACTIVITY ROW KNOWS ──────────────────────────
 *
 * A `handledBy` diff alone cannot tell a plain claim from an admin
 * override that SETS a handler — both are empty → set. The `activity`
 * row written in the same transaction can: action `handle` is a claim,
 * `override` is an admin transfer (which must emit lead.reassigned,
 * NOT lead.handled), `release` / terminal `status` end a lock. The
 * newest row for the inquiry is read and trusted only when its action
 * is CONSISTENT with the diff's direction; otherwise (old rows,
 * web-side writes, a row not yet visible) the diff alone decides —
 * empty → set = handled, set → empty = released, set → other set =
 * reassigned. One transition, one event, never two.
 *
 * ── FIRST SIGHT SAYS NOTHING ───────────────────────────────────────────
 *
 * The listener holds the previous version IN MEMORY (the bookingPrev
 * pattern in server/triggers.js), so after a restart every inquiry
 * arrives with before == null. A lead already handled at boot must not
 * announce "started handling" — the transition happened before this
 * process was watching, and the honest answer is no event. The
 * activity feed and the monitoring screen still show it.
 *
 * ── KEYS ───────────────────────────────────────────────────────────────
 *
 * Every alert carries a derived id, so a replayed snapshot updates one
 * notification instead of posting a second copy (the booking-alerts
 * rule). When the activity row is trusted its doc id is in the key —
 * one row per mutation, so one key per mutation. Without a row, the
 * key carries the transition's own stamp (handledAt for a claim,
 * updatedAt otherwise), which the lock writers refresh on every
 * mutation.
 */

"use strict";

const clip = (v, n = 160) => {
  const s = v === null || v === undefined ? "" : String(v);
  return s.length > n ? `${s.slice(0, n)}…` : s;
};

const lower = (v) => String(v || "").trim().toLowerCase();

/**
 * Milliseconds for a stamp that may be an ISO string (web writers) or a
 * Firestore Timestamp (the staff app's serverTimestamp lock fields).
 * NaN when there is nothing readable — callers treat that as "no date".
 */
function stampMs(v) {
  if (!v) return NaN;
  if (typeof v.toMillis === "function") return v.toMillis();
  if (typeof v.toDate === "function") return v.toDate().getTime();
  return Date.parse(String(v));
}

/** The same six hours fanOut allows before a document is history. */
const STALE_MS = 6 * 60 * 60 * 1000;

/**
 * Is this activity row plausibly THE row for this transition?
 *
 * The row is written in the same transaction as the lock change, so it
 * is normally the newest row for the inquiry. But a row can be stale
 * (the real one not yet visible) or unrelated (a note landed after).
 * Only an action that matches the diff's direction is trusted for
 * attribution; anything else falls back to the diff alone.
 */
function activityFits(action, from, to) {
  const a = String(action || "");
  if (!from && to) return a === "handle" || a === "override";
  if (from && !to) {
    // A terminal status change (confirmed/lost) releases the lock and
    // writes action `status` — that is a release, attributed to
    // whoever set the status.
    return a === "release" || a === "override" || a === "status";
  }
  if (from && to) return a === "override" || a === "handle";
  return false;
}

/**
 * The one event a `handledBy` transition implies — or null.
 *
 * Pure: `before`/`after` are inquiry data, `activity` is the newest
 * activity row for the inquiry ({id, action, byEmail}) or null. A
 * status-only change and a note add do not move `handledBy`, so they
 * return null here by construction — lead.status already covers them.
 */
function handlingChangeEvent(inquiryId, before, after, { activity = null } = {}) {
  if (!before || !after) return null; // first sight: see header
  const from = lower(before.handledBy);
  const to = lower(after.handledBy);
  if (from === to) return null;

  const id = clip(inquiryId, 80);
  // The two writers name the field differently (staff app
  // `department`, web console `dept`); either is the inquiry's own.
  const dept = clip(after.department || after.dept ||
    before.department || before.dept, 40);
  const customer = clip(after.name || before.name, 60);
  const handlerName = clip(after.handledByName, 60) || to;
  const prevName = clip(before.handledByName, 60) || from;
  const row = activity && activityFits(activity.action, from, to)
    ? activity : null;
  const actor = row ? lower(row.byEmail) : "";
  const stamp = row && row.id
    ? clip(row.id, 80)
    : String(stampMs(!from ? after.handledAt : after.updatedAt) || "");
  const keyFor = (short) =>
    `lead${short}_${id}${stamp ? `_${stamp}` : `_${to || from}`}`;

  if (!from && to) {
    // An override that SETS a handler is a reassignment, not a claim —
    // the new holder is told, the department is not double-told.
    if (row && String(row.action) === "override") {
      return {
        event: "lead.reassigned",
        key: keyFor("reassigned"),
        title: "Lead reassigned to you",
        body: customer
          ? `Lead ${id} for ${customer} has been reassigned to you.`
          : `Lead ${id} has been reassigned to you.`,
        type: "lead",
        dept: "",
        toEmail: to,
        byEmail: actor || "system",
        refPath: `inquiries/${id}`,
      };
    }
    return {
      event: "lead.handled",
      key: keyFor("handled"),
      title: customer
        ? `${handlerName} started handling ${customer}`
        : `${handlerName} started handling lead ${id}`,
      body: `Lead ${id} is now being handled by ${handlerName}.`,
      type: "lead",
      dept,
      toEmail: "",
      byEmail: actor || to,
      refPath: `inquiries/${id}`,
    };
  }

  if (from && !to) {
    // Self-release names the handler; any other release (admin,
    // terminal status, unknown actor) says the lead is free again.
    const selfRelease = actor && actor === from;
    return {
      event: "lead.released",
      key: keyFor("released"),
      title: selfRelease
        ? (customer
          ? `${prevName} stopped handling ${customer}`
          : `${prevName} stopped handling lead ${id}`)
        : (customer ? `${customer} is available again`
          : `Lead ${id} is available again`),
      body: `Lead ${id} is no longer being handled and is available again.`,
      type: "lead",
      dept,
      toEmail: "",
      byEmail: actor || from,
      refPath: `inquiries/${id}`,
    };
  }

  // from && to && from !== to — the lock moved to a different holder.
  return {
    event: "lead.reassigned",
    key: keyFor("reassigned"),
    title: "Lead reassigned to you",
    body: customer
      ? `Lead ${id} for ${customer} has been reassigned to you.`
      : `Lead ${id} has been reassigned to you.`,
    type: "lead",
    dept: "",
    toEmail: to,
    byEmail: actor || "system",
    refPath: `inquiries/${id}`,
  };
}

/**
 * The newest activity row for an inquiry, or null.
 *
 * `where(refId)` only — no orderBy, because where+orderBy on different
 * fields needs a composite index this project does not declare by
 * hand. Rows per inquiry are few; the newest is picked in JS by `at`.
 */
async function newestActivity(db, inquiryId) {
  try {
    const snap = await db.collection("activity")
      .where("refId", "==", String(inquiryId))
      .limit(100)
      .get();
    let best = null;
    for (const doc of snap.docs) {
      const d = doc.data() || {};
      const at = stampMs(d.at);
      if (!best || (Number.isFinite(at) && at >= best.at)) {
        best = { id: doc.id, action: d.action, byEmail: d.byEmail, at };
      }
    }
    return best;
  } catch {
    return null; // attribution is a refinement; the diff still decides
  }
}

/**
 * Raise the handling alert one inquiry change implies, if any.
 *
 * Never throws: a lead must not fail to save because a notification
 * could not be written. Returns {raised, dropped} like the booking
 * raiser, and logs a drop — a silent drop is how an alert system
 * teaches people it does not exist.
 */
async function raiseHandlingAlerts(db, inquiryId, {
  queue, change = null, log = null,
} = {}) {
  if (!change || !change.before || !change.after) {
    return { raised: 0, dropped: 0 };
  }
  const activity = await newestActivity(db, inquiryId);
  const e = handlingChangeEvent(inquiryId, change.before, change.after,
    { activity });
  if (!e) return { raised: 0, dropped: 0 };
  try {
    await queue(db, e);
    return { raised: 1, dropped: 0 };
  } catch (err) {
    if (log && log.error) {
      log.error("lead handling alert not raised", {
        inquiry: String(inquiryId || ""),
        event: e.event,
        error: String(err).slice(0, 200),
      });
    }
    return { raised: 0, dropped: 1 };
  }
}

/**
 * A lead landed on somebody's My Sheet (`staff/{email}/mySheet/{id}`
 * created). Addressed to the sheet owner only; the key is structural —
 * one sheet row per inquiry per owner, ever — so a listener replay
 * after a restart updates the one notification instead of re-telling.
 *
 * The backfill guard mirrors fanOut's: a row added more than six hours
 * ago is history being loaded (the first deploy of this listener sees
 * every existing row as "added"), not news. No readable date means
 * assume it is real, exactly as isBackfill does.
 */
async function raiseSentToSheetAlert(db, { ownerEmail, inquiryId, entry } = {}, {
  queue, nowMs = Date.now(), log = null,
} = {}) {
  const owner = lower(ownerEmail);
  const id = clip(inquiryId, 80);
  if (!owner || !id) return { raised: 0, dropped: 0 };
  const e = entry || {};
  const added = stampMs(e.addedAt);
  if (Number.isFinite(added) && nowMs - added > STALE_MS) {
    return { raised: 0, dropped: 0, skipped: "backfill" };
  }
  const customer = clip(e.customerName, 60);
  try {
    await queue(db, {
      event: "lead.sentToSheet",
      key: `leadsenttosheet_${owner}_${id}`,
      title: customer
        ? `${customer} added to your My Sheet`
        : `Lead ${id} added to your My Sheet`,
      body: `Lead ${id} is on your My Sheet.`,
      type: "lead",
      dept: "",
      toEmail: owner,
      byEmail: lower(e.addedBy) || owner,
      refPath: `inquiries/${id}`,
    });
    return { raised: 1, dropped: 0 };
  } catch (err) {
    if (log && log.error) {
      log.error("sent-to-sheet alert not raised", {
        inquiry: id, owner, error: String(err).slice(0, 200),
      });
    }
    return { raised: 0, dropped: 1 };
  }
}

module.exports = {
  handlingChangeEvent, raiseHandlingAlerts, raiseSentToSheetAlert,
  newestActivity, activityFits, stampMs, STALE_MS,
};
