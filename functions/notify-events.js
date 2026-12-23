/**
 * THE EVENT CATALOGUE — one definition of what this business notifies
 * about, who hears it, how loudly, and on which channel.
 *
 * ── WHAT THIS REPLACES ─────────────────────────────────────────────────
 *
 * Twelve call sites, each inventing its own `type` string ("status",
 * "lead", "assignment", "followup", "invoice", "payment", "sheet",
 * "request", "quote"…), each choosing its own recipients inline, and
 * none of them carrying a priority. The admin screen could mute a type
 * by name, which meant the mute list and the senders agreed only by
 * accident.
 *
 * Every event now has an entry here: a stable id, a human label, the
 * channels it may use, its priority, and the RULE for who receives it.
 * A screen that wants to notify names an event; it does not choose
 * recipients, channels or loudness. That is the whole point — those are
 * policy, they belong to the owner, and they belong in one place.
 *
 * ── THE ALARM BUDGET IS PART OF THE DESIGN ─────────────────────────────
 *
 * Somewhere between 80% and 99% of clinical monitor alarms are false or
 * insignificant, and the documented result is desensitisation and missed
 * real alarms. The same arithmetic applies to a travel desk's phone. So
 * WhatsApp is switched ON by default for a deliberately short list —
 * the things that cost money within a day — and everything else starts
 * in-app only. The owner can widen it; nothing here widens itself.
 */

"use strict";

const { isAccounts, worksIn } = require("./access.js");
const { SUPER_ADMINS } = require("./staff-scope.js");

/** Loudest first. The order matters: it is the comparison. */
const PRIORITIES = ["urgent", "high", "normal", "low"];

/** Who an event is for. Resolved against the staff list at send time. */
const AUDIENCE = {
  /// The one person the work is assigned to. Falls back to the
  /// department when nobody is assigned — an unassigned overdue task is
  /// exactly the one somebody has to notice.
  ASSIGNEE: "assignee",
  /// Everyone in the owning department.
  DEPARTMENT: "department",
  /// Accounts & Finance, whatever department raised it.
  ACCOUNTS: "accounts",
  /// The owner only.
  OWNER: "owner",
};

/**
 * One event.
 *
 * `channels` is what this event is ALLOWED to use and what it uses by
 * default; the admin matrix narrows it and the user's own preferences
 * narrow it again. Nothing widens it — see resolveChannels.
 */
function ev(id, label, {
  audience = AUDIENCE.DEPARTMENT,
  priority = "normal",
  channels = ["inApp"],
  group = "General",
  about = "",
} = {}) {
  return { id, label, audience, priority, channels, group, about };
}

const EVENTS = [
  // ── Leads ─────────────────────────────────────────────────────────
  ev("lead.new", "New lead received", {
    group: "Leads", audience: AUDIENCE.DEPARTMENT, priority: "high",
    channels: ["inApp", "whatsapp", "push"],
    about: "A lead nobody answers is the most expensive thing this " +
      "business produces, so this one is loud by default.",
  }),
  ev("lead.assigned", "Lead assigned to you", {
    group: "Leads", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("lead.status", "Lead status changed", {
    group: "Leads", audience: AUDIENCE.DEPARTMENT, priority: "low",
  }),
  ev("lead.followup", "Follow-up due", {
    group: "Leads", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("lead.imported", "Leads imported from a sheet", {
    group: "Leads", audience: AUDIENCE.DEPARTMENT, priority: "normal",
  }),
  // v1.3.0 Wave G (P2) — handling / lock / sheet events. The staff app
  // writes the lock (`handledBy`) and the `activity` rows; the SERVER
  // emits these from the transitions (functions/lead-handling-alerts.js,
  // wired in server/triggers.js). Spec: staff-app-rebuild
  // upgrade-1.3.0/server-changes.md. handled/released are the
  // department's in-app record; reassigned is loud, to the new holder
  // only; sentToSheet is quiet, to the sheet owner only.
  ev("lead.handled", "Lead handling started", {
    group: "Leads", audience: AUDIENCE.DEPARTMENT, priority: "normal",
    channels: ["inApp"],
    about: "A staff member started handling a lead — the department " +
      "can see who holds it.",
  }),
  ev("lead.released", "Lead handling released", {
    group: "Leads", audience: AUDIENCE.DEPARTMENT, priority: "normal",
    channels: ["inApp"],
    about: "A handling lock was released — the lead is available again.",
  }),
  ev("lead.reassigned", "Lead reassigned to you", {
    group: "Leads", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("lead.sentToSheet", "Lead sent to My Sheet", {
    group: "Leads", audience: AUDIENCE.ASSIGNEE, priority: "low",
    channels: ["inApp"],
    about: "A handled lead was added to a staff member's My Sheet.",
  }),

  // ── Procurement ───────────────────────────────────────────────────
  ev("request.new", "New customer request", {
    group: "Procurement", audience: AUDIENCE.DEPARTMENT,
    priority: "high", channels: ["inApp", "whatsapp", "push"],
  }),
  ev("request.assigned", "Request assigned to you", {
    group: "Procurement", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("vendor.quote", "Supplier sent a quotation", {
    group: "Procurement", audience: AUDIENCE.DEPARTMENT,
    priority: "high", channels: ["inApp", "whatsapp", "push"],
  }),
  ev("vendor.booking", "Supplier confirmed a booking", {
    group: "Procurement", audience: AUDIENCE.DEPARTMENT,
    priority: "high", channels: ["inApp", "whatsapp", "push"],
  }),
  ev("quotation.created", "Quotation created", {
    group: "Procurement", audience: AUDIENCE.DEPARTMENT,
    priority: "normal",
  }),
  ev("quotation.sent", "Quotation sent to the customer", {
    group: "Procurement", audience: AUDIENCE.DEPARTMENT,
    priority: "normal",
  }),
  ev("client.response", "Customer replied", {
    group: "Procurement", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),

  // ── Bookings ──────────────────────────────────────────────────────
  ev("booking.confirmed", "Booking confirmed", {
    group: "Bookings", audience: AUDIENCE.DEPARTMENT, priority: "high",
    channels: ["inApp", "whatsapp", "push"],
    about: "The moment a lead becomes an obligation.",
  }),
  ev("booking.assigned", "Booking assigned to you", {
    group: "Bookings", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("booking.status", "Booking status changed", {
    group: "Bookings", audience: AUDIENCE.ASSIGNEE, priority: "low",
  }),
  ev("booking.cancelled", "Booking cancelled", {
    group: "Bookings", audience: AUDIENCE.DEPARTMENT, priority: "high",
    channels: ["inApp", "whatsapp", "push"],
  }),
  ev("booking.approaching", "Travel date approaching", {
    group: "Bookings", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("booking.deadline", "Deadline about to pass", {
    group: "Bookings", audience: AUDIENCE.ASSIGNEE, priority: "urgent",
    channels: ["inApp", "whatsapp", "push"],
    about: "A ticketing time limit cancels a confirmed sale in silence. " +
      "This is the one event that exists to be interrupted by.",
  }),
  ev("booking.docs", "Document uploaded", {
    group: "Bookings", audience: AUDIENCE.ASSIGNEE, priority: "low",
  }),
  ev("booking.docsMissing", "Documents still missing", {
    group: "Bookings", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("booking.voucher", "Voucher issued", {
    group: "Bookings", audience: AUDIENCE.ASSIGNEE, priority: "normal",
  }),
  ev("transfer.noDriver", "Trip starting soon with no driver", {
    group: "Bookings", audience: AUDIENCE.DEPARTMENT, priority: "high",
    channels: ["inApp"],
    about: "Raised by the server when a pick-up is two hours away or less " +
      "and the trip still has no driver. In-app only.",
  }),
  ev("stay.unmarked", "Stay not marked on its day", {
    group: "Bookings", audience: AUDIENCE.DEPARTMENT, priority: "normal",
    channels: ["inApp"],
    about: "Raised each morning for a hotel stay whose check-in day was " +
      "yesterday and that nobody marked. In-app only.",
  }),

  // ── Work ──────────────────────────────────────────────────────────
  ev("task.assigned", "Task assigned to you", {
    group: "Work", audience: AUDIENCE.ASSIGNEE, priority: "normal",
    channels: ["inApp", "push"],
  }),
  ev("task.overdue", "Task overdue", {
    group: "Work", audience: AUDIENCE.ASSIGNEE, priority: "urgent",
    channels: ["inApp", "whatsapp", "push"],
  }),
  ev("task.done", "Task completed", {
    group: "Work", audience: AUDIENCE.DEPARTMENT, priority: "low",
  }),

  // ── Money ─────────────────────────────────────────────────────────
  ev("invoice.created", "Invoice created", {
    group: "Money", audience: AUDIENCE.ACCOUNTS, priority: "normal",
  }),
  ev("payment.received", "Payment received", {
    group: "Money", audience: AUDIENCE.ACCOUNTS, priority: "high",
    channels: ["inApp", "whatsapp", "push"],
  }),
  ev("payment.pending", "Payment outstanding", {
    group: "Money", audience: AUDIENCE.ACCOUNTS, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("payment.submitted", "Payment waiting to be verified", {
    group: "Money", audience: AUDIENCE.ACCOUNTS, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("payment.verified", "Payment verified", {
    group: "Money", audience: AUDIENCE.ACCOUNTS, priority: "normal",
  }),
  ev("refund.due", "Refund owed to a customer", {
    group: "Money", audience: AUDIENCE.ACCOUNTS, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("approval.requested", "Approval wanted", {
    group: "Money", audience: AUDIENCE.OWNER, priority: "high",
    channels: ["inApp", "push"],
    about: "A discount, refund or receipt change above the limit waits " +
      "until the CEO or the company manager has answered.",
  }),
  ev("approval.decided", "Your request was answered", {
    group: "Money", audience: AUDIENCE.ASSIGNEE, priority: "high",
    channels: ["inApp", "push"],
  }),

  // ── System ────────────────────────────────────────────────────────
  ev("admin.action", "Administrative change", {
    group: "System", audience: AUDIENCE.OWNER, priority: "low",
  }),
  ev("system.sync", "A sync or integration failed", {
    group: "System", audience: AUDIENCE.OWNER, priority: "high",
    channels: ["inApp", "push"],
  }),
  ev("general", "Anything else", {
    group: "System", audience: AUDIENCE.DEPARTMENT, priority: "normal",
  }),
];

const EVENT_BY_ID = {};
for (const e of EVENTS) EVENT_BY_ID[e.id] = e;

/**
 * The catalogue entry for an id.
 *
 * NEVER null. An unknown id gets the generic entry rather than being
 * dropped: a notification nobody defined is still news, and silently
 * discarding it is the worse failure. The id is preserved on the
 * document so the gap is visible in the log.
 */
function eventFor(id) {
  return EVENT_BY_ID[String(id || "").trim()] || EVENT_BY_ID.general;
}

/**
 * Every channel, in the order a person would list them.
 *
 * `email` is last on purpose. It is the slowest of the four to be read
 * and the only one with an existing, working outbound path that costs
 * nothing per message, which makes it the right DEFAULT-OFF channel: a
 * desk that wants a paper trail of an event can switch it on per event
 * without anybody's phone changing.
 */
const CHANNELS = ["inApp", "whatsapp", "push", "email"];

const truthy = (v) => v === true;
const falsy = (v) => v === false;

/**
 * Which channels this event actually uses for one recipient.
 *
 * THE RULE, and it is the brief's: the admin has final authority. A
 * user may switch a channel OFF for themselves; a user may NOT switch
 * on a channel the admin disabled. So the admin's setting is an upper
 * bound and the user's is a filter inside it — never the other way
 * round, which is the mistake that lets somebody opt back into
 * something the owner turned off for the whole company.
 *
 * `inApp` is never removable. The notification centre is the record;
 * a system where an event can be dropped entirely is a system where
 * nobody can answer "was I told?".
 */
function resolveChannels(eventId, { matrix = {}, user = {} } = {}) {
  const def = eventFor(eventId);
  const admin = (matrix.events || {})[def.id] || {};
  if (falsy(admin.enabled)) return ["inApp"];
  const userPrefs = ((user.notify || {}).events || {})[def.id] || {};
  const out = [];
  for (const ch of CHANNELS) {
    if (ch === "inApp") { out.push(ch); continue; }
    // The default is the catalogue's; the admin may override either
    // way; the user may only take away.
    const byDefault = def.channels.includes(ch);
    const adminSays = admin[ch];
    const allowed = adminSays === undefined ? byDefault : truthy(adminSays);
    if (!allowed) continue;
    if (falsy(userPrefs[ch])) continue;
    // A global channel kill switch, the one the owner reaches for when
    // Twilio is billing for nothing.
    if (ch === "whatsapp" && falsy(matrix.whatsappEnabled)) continue;
    if (ch === "push" && falsy(matrix.pushEnabled)) continue;
    if (ch === "email" && falsy(matrix.emailEnabled)) continue;
    out.push(ch);
  }
  return out;
}

/** The priority this event carries, admin override honoured. */
function resolvePriority(eventId, { matrix = {} } = {}) {
  const def = eventFor(eventId);
  const admin = (matrix.events || {})[def.id] || {};
  const chosen = String(admin.priority || "").trim();
  return PRIORITIES.includes(chosen) ? chosen : def.priority;
}

/**
 * Who hears about it.
 *
 * `staff` is the enabled staff list; `context` carries whatever the
 * event knows — the assignee's email, the owning department.
 *
 * Two rules are absolute and both are the brief's:
 *
 *   · A test account never receives anything. It exists to be logged
 *     into, not to be told about a real customer.
 *   · Nobody outside the owning department receives a
 *     department-scoped event, EXCEPT a system admin and the owner —
 *     who are the two roles that exist to see everything.
 *   · A person may work in several departments, and as Accounts from
 *     another one (functions/access.js): they receive the messages of
 *     each.
 */
function resolveRecipients(eventId, staff, context = {}) {
  const def = eventFor(eventId);
  const dept = String(context.dept || "");
  const assignee = String(context.toEmail || context.assignedTo || "")
    .toLowerCase();
  const people = (staff || []).filter((s) =>
    s && s.enabled !== false && s.isTestAccount !== true);
  const isAdmin = (s) => s.role === "systemAdmin" ||
    SUPER_ADMINS.includes(String(s.email || "").toLowerCase());

  // An explicitly addressed notification goes to that person and the
  // people who see everything — not to their whole department. A
  // "your lead" message that lands on six phones is not addressed to
  // anybody.
  if (assignee) {
    return people.filter((s) =>
      String(s.email || "").toLowerCase() === assignee || isAdmin(s));
  }
  switch (def.audience) {
    case AUDIENCE.OWNER:
      return people.filter(isAdmin);
    case AUDIENCE.ACCOUNTS:
      return people.filter((s) => isAccounts(s) || isAdmin(s));
    case AUDIENCE.ASSIGNEE:
      // Nobody named: fall back to the department, because an
      // unassigned overdue task is exactly the one somebody must see.
      return people.filter((s) =>
        isAdmin(s) || !dept || worksIn(s, dept));
    case AUDIENCE.DEPARTMENT:
    default:
      return people.filter((s) =>
        isAdmin(s) || !dept || worksIn(s, dept));
  }
}

/** Ordered, de-duplicated, for the admin screen. */
function eventGroups() {
  const groups = [];
  for (const e of EVENTS) {
    let g = groups.find((x) => x.group === e.group);
    if (!g) { g = { group: e.group, events: [] }; groups.push(g); }
    g.events.push(e);
  }
  return groups;
}

module.exports = {
  EVENTS, EVENT_BY_ID, AUDIENCE, CHANNELS, PRIORITIES,
  eventFor, resolveChannels, resolvePriority, resolveRecipients,
  eventGroups,
};
