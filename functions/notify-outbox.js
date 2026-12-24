/**
 * Delivers one `notificationOutbox` document externally.
 *
 * The Flutter app mirrors every in-app notification into the outbox (see
 * lib/data/notifications.dart, which writes `delivered: false` on every
 * document). This module sends it out:
 *
 *  - WhatsApp via the Twilio API (recommended channel)
 *  - FCM push to staff device tokens (staff/{email}.fcmTokens array)
 *
 * Recipients are resolved by department and permission scope:
 *  - notification.toEmail set  -> only that user
 *  - notification.dept set     -> enabled staff of that department
 *                                 + System Admins
 *  - always                    -> the CEO WhatsApp number configured in
 *                                 settings/notifications.ceoWhatsApp
 *  WhatsApp goes only to users whose mobile number is VERIFIED
 *  (staff.phoneVerified == true).
 *
 * `delivered: true` is the processed marker: the Coolify server listens
 * on `where delivered == false`, so a document handled once never
 * re-enters the queue — including across restarts.
 *
 * Extracted verbatim from the deliverNotification Cloud Function so the
 * functions shell and the Coolify server share one implementation.
 */

const { copyForDesk } = require("./desk-notices.js");
const { normalizePhone } = require("./twilio");
const {
  eventFor, resolveChannels, resolvePriority, resolveRecipients,
} = require("./notify-events.js");
const { inQuietHours, quietHoursEndMs } = require("./notify-policy.js");

/**
 * The `type` strings twelve call sites invented, mapped to catalogue
 * events.
 *
 * Kept rather than rewritten at every call site, because a notification
 * already in the queue when this ships still carries the old word and
 * must still be delivered. New callers pass `event` and skip this
 * entirely.
 */
const LEGACY_TYPES = {
  lead: "lead.new",
  assignment: "lead.assigned",
  status: "lead.status",
  followup: "lead.followup",
  sheet: "lead.imported",
  request: "request.new",
  quote: "vendor.quote",
  booking: "vendor.booking",
  invoice: "invoice.created",
  payment: "payment.received",
  general: "general",
};

/** The catalogue event a queued document belongs to. */
function eventIdOf(n) {
  const explicit = String((n || {}).event || "").trim();
  if (explicit) return eventFor(explicit).id;
  return LEGACY_TYPES[String((n || {}).type || "")] || "general";
}

/** Attempts before a document leaves the queue as failed. */
const MAX_DELIVERY_ATTEMPTS = 5;

/**
 * @param db         Firestore (Admin SDK or emulator)
 * @param messaging  admin.messaging() or null to skip FCM entirely
 * @param n          the outbox document's data
 * @param ref        the outbox document's ref (markers land here)
 * @param deps       { sendWhatsApp, twilioConfig } injected for tests
 */
async function deliverOutbox(db, messaging, n, ref, deps) {
  const { sendWhatsApp, twilioConfig, now = () => new Date() } = deps;
  const at = now();
  // First of all, and whatever the channels say: the bell of whoever works
  // as Accounts from another department (functions/desk-notices.js). A bell
  // that fails must not stop the delivery.
  await copyForDesk(db, ref.id, n).catch(() => {});
  const settings =
    (await db.doc("settings/notifications").get()).data() || {};
  // Quiet hours live wherever the owner set them. The only screen that
  // writes quietFrom/quietTo is the Vendor pipeline dialog, which saves
  // to settings/integrations — this read only settings/notifications,
  // so staff kept getting 02:40 WhatsApps while the docs said quiet
  // hours applied to the team. Either document counts; the
  // notifications one wins if both are set.
  let quiet = settings;
  if (settings.quietFrom === undefined && settings.quietTo === undefined) {
    try {
      const integ =
        (await db.doc("settings/integrations").get()).data() || {};
      if (integ.quietFrom !== undefined || integ.quietTo !== undefined) {
        quiet = { ...settings, quietFrom: integ.quietFrom,
          quietTo: integ.quietTo };
      }
    } catch { /* no integrations document: no quiet hours */ }
  }
  const eventId = eventIdOf(n);
  const def = eventFor(eventId);
  // The owner's override, from the matrix, at DELIVERY. Every writer
  // stamps the catalogue priority on the queued document, and this
  // used to read that stamp first — so resolvePriority, the only place
  // the override is read, was never reached and the matrix's priority
  // dropdown did nothing: an event raised to urgent was still held
  // overnight, one lowered to normal still woke people at 4am.
  const override = String((((settings.events || {})[eventId]) || {})
    .priority || "").trim();
  const priority = override
    ? resolvePriority(eventId, { matrix: settings })
    : (String(n.priority || "") ||
      resolvePriority(eventId, { matrix: settings }));

  // The old per-type mute list still works. It was the only control the
  // owner had, and removing it would silently un-mute whatever they had
  // muted.
  const mutedTypes = settings.mutedTypes || [];
  if (mutedTypes.includes(n.type) || mutedTypes.includes(eventId)) {
    await ref.update({ delivered: true, skipped: "muted" });
    return { skipped: "muted" };
  }
  if (((settings.events || {})[eventId] || {}).enabled === false) {
    // In-app only: the bell document was written before this ever ran,
    // so the news is not lost — only the interruption is.
    await ref.update({ delivered: true, skipped: "event disabled" });
    return { skipped: "event disabled" };
  }

  // ── Quiet hours ────────────────────────────────────────────────────
  //
  // A desk that gets pinged at 02:40 mutes the notification, and a muted
  // notification is worse than a late one. URGENT is the exception and
  // the only one: a ticketing time limit expiring at 4am is exactly the
  // thing worth waking somebody for.
  const urgent = priority === "urgent";
  // ALREADY HELD — checked FIRST, and the order is load-bearing.
  //
  // Writing `sendAfter` changes the document, which fires the very
  // listener that put it there. Recomputing quiet hours before this
  // check would write the same stamp again, fire again, and spin
  // forever on a document nobody was even trying to deliver. Returning
  // without a write is what breaks the cycle.
  const sendAfter = Date.parse(String(n.sendAfter || ""));
  if (Number.isFinite(sendAfter) && sendAfter > at.getTime()) {
    return { deferred: "not yet due" };
  }
  if (!urgent && inQuietHours(quiet, at.getTime())) {
    await ref.update({
      sendAfter: new Date(quietHoursEndMs(quiet, at.getTime()))
        .toISOString(),
      heldFor: "quiet hours",
    });
    return { deferred: "quiet hours" };
  }

  // Per-event WhatsApp template, editable in Admin -> WhatsApp
  // Templates (settings/waTemplates). Placeholders: {title} {body}
  // {department} {by} {date}.
  const templates =
    ((await db.doc("settings/waTemplates").get()).data() || {})
      .events || {};
  const tpl = templates[eventId] || templates[n.type || ""] ||
    templates.general || {};
  // The switch beside a template reads "Send on WhatsApp", and the
  // Settings card says it silences that one channel. It used to end
  // delivery here — push and email too — so turning WhatsApp off for
  // "Everything else" dropped every channel for every booking alert.
  // Off means no WhatsApp; the other channels are decided below.
  const templateOff = tpl.enabled === false;

  // ── Recipients, from the catalogue ─────────────────────────────────
  const staffSnap = await db
    .collection("staff")
    .where("enabled", "==", true)
    .get();
  // Known by the name the record is filed under, as everywhere on the
  // server: never by an address that stands in one of its fields.
  const staff = staffSnap.docs.map((d) => ({ ...d.data(), email: d.id }));
  const targets = resolveRecipients(eventId, staff,
    { dept: n.dept, toEmail: n.toEmail });

  const dateLabel = at.toLocaleString("en-GB", {
    timeZone: "Asia/Karachi",
    day: "numeric",
    month: "short",
    hour: "numeric",
    minute: "2-digit",
    hour12: true,
  });
  const deptNames = {
    super: "Super Admin", sales: "Sales Department",
    umrah: "Umrah Packages", visas: "Visa Department",
    hotels: "Hotels Department", ticketing: "Ticketing Department",
    groupTickets: "Group Tickets", transport: "Transport Department",
    tours: "International Tours", accounts: "Accounts & Finance",
    hr: "HR Department",
  };
  const text = (tpl.template ||
    "\u{1F514} *MavensFly Portal*\n{title}\n{body}\n{date}")
    .replaceAll("{title}", n.title || "")
    .replaceAll("{body}", n.body || "")
    .replaceAll("{department}", deptNames[n.dept] || n.dept || "")
    .replaceAll("{by}", n.byEmail || "the portal")
    .replaceAll("{date}", dateLabel)
    .split("\n")
    .filter((l) => l.trim() !== "")
    .join("\n");

  // ── WhatsApp, per recipient ────────────────────────────────────────
  //
  // Per RECIPIENT and not per event: the admin's matrix is an upper
  // bound and each person's own preferences narrow it inside that. The
  // one thing a person cannot do is switch a channel back ON that the
  // owner turned off — see resolveChannels.
  const waResults = [];
  const numbers = new Map(); // number -> who, so a log line names them
  for (const s of targets) {
    const channels = resolveChannels(eventId,
      { matrix: settings, user: s });
    if (!channels.includes("whatsapp")) continue;
    // An unverified number is not a channel. A WhatsApp to a number
    // nobody proved belongs to this member of staff is a customer
    // detail sent to a stranger.
    if (s.phoneVerified !== true) continue;
    const p = normalizePhone(s.phone);
    if (p) numbers.set(p, s.email);
  }
  // The owner's own number, on the events that reach the owner at all.
  const ownerWantsIt = resolveChannels(eventId, { matrix: settings })
    .includes("whatsapp");
  if (ownerWantsIt) {
    const ceo = normalizePhone(settings.ceoWhatsApp);
    if (ceo && !numbers.has(ceo)) numbers.set(ceo, "owner");
  }

  let hardFailure = false;
  // Numbers already reached on an earlier attempt of THIS document. A
  // partial failure retries the whole document, and without this every
  // number that had succeeded was messaged again — one bad number
  // turned one lead into five WhatsApps to everyone else.
  // ── CLAIM BEFORE SENDING ─────────────────────────────────────────
  //
  // Two consumers deliver this queue: the listener (server/triggers.js)
  // the moment a document lands, and sweepOutbox every three minutes
  // for anything the listener missed. Nothing was written to the
  // document until AFTER the sends — four or five reads, a Twilio
  // POST per number, an FCM multicast, SMTP — three to fifteen
  // seconds in which the sweep's `delivered == false` query still
  // returned it with an empty whatsappSentTo. A lead that landed a
  // few seconds before a sweep tick reached the department, every
  // admin and the owner's number twice, on every channel.
  //
  // So the document is claimed first. A claim younger than CLAIM_MS
  // belongs to whoever is mid-send; everyone else steps back. Under
  // the Admin SDK the claim is a transaction (two workers cannot both
  // win it); a fake without one falls back to a plain write, which
  // still closes the three-minute window the sweep opens.
  const CLAIM_MS = 5 * 60000;
  const priorClaim = Date.parse(String(n.claimedAt || ""));
  if (Number.isFinite(priorClaim) && at.getTime() - priorClaim < CLAIM_MS) {
    return { skipped: "claimed by another worker" };
  }
  const claimedAt = at.toISOString();
  try {
    let won = true;
    if (typeof db.runTransaction === "function" &&
        ref && typeof ref.get === "function") {
      won = await db.runTransaction(async (tx) => {
        const cur = (await tx.get(ref)).data() || {};
        const c = Date.parse(String(cur.claimedAt || ""));
        if (cur.delivered === true ||
            (Number.isFinite(c) && at.getTime() - c < CLAIM_MS)) {
          return false;
        }
        tx.update(ref, { claimedAt });
        return true;
      });
    } else if (ref && typeof ref.update === "function") {
      await ref.update({ claimedAt });
    }
    if (!won) return { skipped: "claimed by another worker" };
  } catch {
    // A claim that cannot be written must not stop what may be the
    // only delivery; the worst case is the race this closes.
  }

  const alreadySent = new Set(Array.isArray(n.whatsappSentTo)
    ? n.whatsappSentTo.map(String) : []);
  const sentTo = new Set(alreadySent);
  if (templateOff) {
    if (numbers.size > 0) {
      waResults.push({ ok: false, skipped: "template disabled" });
    }
    numbers.clear();
  }
  if (numbers.size > 0) {
    const { sid, token, from } = await twilioConfig(db);
    if (sid && token && from) {
      for (const [to, who] of numbers) {
        if (alreadySent.has(to)) {
          waResults.push({ ok: true, to, who, skipped: "sent earlier" });
          continue;
        }
        try {
          const r = await sendWhatsApp(sid, token, from, to, text);
          waResults.push({ ...r, to, who });
          if (r && r.ok === false) hardFailure = true;
          else sentTo.add(to);
        } catch (e) {
          waResults.push({ to, who, ok: false, error: String(e) });
          hardFailure = true;
        }
      }
    } else {
      waResults.push({
        ok: false,
        error: "Twilio not configured — Admin → Twilio / WhatsApp Setup",
      });
      // NOT a retryable failure: no number of attempts will configure
      // Twilio, and re-queueing forever hides the one thing that would
      // fix it.
    }
  }

  // ── FCM push (tokens registered by the mobile app) ─────────────────
  const pushResults = [];
  if (messaging) {
    const tokens = [];
    for (const s of targets) {
      const channels = resolveChannels(eventId,
        { matrix: settings, user: s });
      if (!channels.includes("push")) continue;
      for (const t of (s.fcmTokens || [])) tokens.push(t);
    }
    if (tokens.length > 0) {
      try {
        const res = await messaging.sendEachForMulticast({
          tokens,
          notification: { title: n.title, body: n.body || "" },
          data: { type: n.type || "general", event: eventId,
            dept: n.dept || "", priority },
          android: {
            priority: urgent || priority === "high" ? "high" : "normal",
            notification: { sound: "default", defaultVibrateTimings: true },
          },
          apns: { payload: { aps: { sound: "default", badge: 1 } } },
        });
        pushResults.push({
          sent: res.successCount, failed: res.failureCount,
        });
        if (res.successCount === 0 && res.failureCount > 0) {
          hardFailure = true;
        }
      } catch (e) {
        pushResults.push({ sent: 0, failed: tokens.length,
          error: String(e).slice(0, 200) });
        hardFailure = true;
      }
    }
  }

  // ── Email, through the channel the quotations already use ──────────
  //
  // Default-off in the catalogue and switched on per event by the
  // owner. It goes to the staff address the account is keyed on, which
  // is the one address in this system that is known to be theirs — no
  // separate "notification email" field to fall out of step with the
  // login.
  const emailResults = [];
  const emailTo = [];
  for (const s of targets) {
    const channels = resolveChannels(eventId, { matrix: settings, user: s });
    if (!channels.includes("email")) continue;
    const addr = String(s.email || "").trim();
    if (addr.includes("@")) emailTo.push(addr);
  }
  if (emailTo.length) {
    try {
      // eslint-disable-next-line global-require
      const { sendEmail } = require("./email-channel.js");
      const integrations =
        (await db.doc("settings/integrations").get()).data() || {};
      for (const to of emailTo) {
        const r = await sendEmail(db, integrations, {
          to,
          subject: `[MavensFly] ${n.title || "Portal notification"}`,
          text: text,
        });
        emailResults.push({ to, ok: r.ok === true, via: r.via,
          ...(r.error ? { error: String(r.error).slice(0, 200) } : {}) });
        // An unconfigured mailbox is not a retryable failure, for the
        // same reason an unconfigured Twilio is not.
        if (r.ok !== true && r.via !== "none") hardFailure = true;
      }
    } catch (e) {
      emailResults.push({ ok: false, error: String(e).slice(0, 200) });
    }
  }

  // ── The outcome, and whether to try again ──────────────────────────
  //
  // A send that failed used to be marked delivered anyway, which is the
  // same as not having a queue. It now stays in it, with the count, and
  // leaves after MAX_DELIVERY_ATTEMPTS marked `failed` so a permanently
  // bad number cannot occupy the sweep forever.
  const attempts = Number(n.attempts || 0) + 1;
  const givingUp = attempts >= MAX_DELIVERY_ATTEMPTS;
  const base = {
    // The claim is released with the outcome, whatever it was.
    claimedAt: "",
    event: eventId,
    priority,
    recipients: targets.map((s) => s.email),
    whatsapp: waResults,
    push: pushResults,
    email: emailResults,
    attempts,
    lastAttemptAt: at.toISOString(),
    whatsappSentTo: [...sentTo],
  };
  if (hardFailure && !givingUp) {
    await ref.update({
      ...base,
      // Backoff in minutes, so a Twilio wobble is not hammered.
      sendAfter: new Date(at.getTime() + attempts * 5 * 60000)
        .toISOString(),
    });
    return { ...base, retrying: true };
  }
  await ref.update({
    ...base,
    delivered: true,
    deliveredAt: at.toISOString(),
    ...(hardFailure ? { failed: true } : {}),
  });
  return { ...base, failed: hardFailure, group: def.group };
}

/**
 * ENQUEUE a staff notification. The only correct way to raise one from
 * the server.
 *
 * ── WHY THIS EXISTS ────────────────────────────────────────────────────
 *
 * Three server events wrote straight into `notificationOutbox` and left
 * out one field: `delivered`. The listener that drains the queue is
 *
 *     .where("delivered", "==", false)
 *
 * and a Firestore equality filter DOES NOT MATCH A DOCUMENT WHERE THE
 * FIELD IS ABSENT. So those documents were written, matched nothing, and
 * were read by nothing — for ever. They did not reach the in-app bell
 * either, because the outbox is only the delivery queue; the bell reads
 * `notifications`, and none of the three wrote there.
 *
 * The three were: a new customer request, a vendor quote arriving, and a
 * vendor confirming or issuing a booking. Three of the four highest-value
 * things that happen in this business, silently going nowhere, while the
 * code around them was correct enough to look finished.
 *
 * A helper rather than three added lines, because three added lines is
 * how it happened: four call sites, four chances to forget one field.
 * There is now one place that knows the shape, and
 * tool/rules/staffnotify.test.mjs fails the build if a call site goes
 * around it.
 *
 * Writes BOTH documents:
 *   notifications      the in-app bell — survives a dead Twilio
 *   notificationOutbox the delivery queue — WhatsApp and push
 *
 * In that order and never conditionally. A notification the desk can see
 * when they next open the console is worth having even when every
 * external channel is down; the reverse is not true.
 */
async function queueStaffNotification(db, n) {
  const eventId = eventIdOf(n);
  const def = eventFor(eventId);
  const body = {
    title: String(n.title || ""),
    body: String(n.body || ""),
    // Both, deliberately. `event` is the catalogue id everything new
    // reads; `type` is the word the bell, the admin mute list and two
    // years of stored documents already speak.
    event: eventId,
    // The legacy word, unchanged: the bell filters on it and the
    // owner's existing mute list is written in it.
    type: String(n.type || "general"),
    // The catalogue's priority. The admin's override is applied at
    // DELIVERY, not here: settings read at enqueue time would cost a
    // read per notification and would freeze the owner's choice at the
    // moment of the event rather than the moment of the send.
    priority: def.priority,
    dept: String(n.dept || ""),
    toEmail: String(n.toEmail || ""),
    refPath: String(n.refPath || ""),
    byEmail: String(n.byEmail || "system"),
    at: n.at || new Date().toISOString(),
    readBy: [],
  };
  // A derived id, when the caller can supply one, so a retry updates
  // rather than posting a second copy of the same news.
  const key = n.key ? String(n.key) : "";
  const bell = key
    ? db.collection("notifications").doc(key)
    : db.collection("notifications").doc();
  const queue = key
    ? db.collection("notificationOutbox").doc(key)
    : db.collection("notificationOutbox").doc();
  // ── A KEY IS SAID ONCE ─────────────────────────────────────────────
  //
  // The key bounds the DOCUMENT count; it did not bound the SEND count.
  // Every re-raise of a keyed event (the booking alert sweep, every
  // fifteen minutes, all night) rewrote the same outbox document with
  // delivered:false and attempts:0, and the sweep sent it again — one
  // ticketing deadline became ~96 WhatsApps to the desk, the owner and
  // every admin, each billed, and the bell entry was bumped and marked
  // unread each time (readBy: []). A key whose document has already
  // been delivered updates the bell's words and nothing else; one still
  // waiting keeps its attempt count.
  let prior = null;
  let bellExists = false;
  if (key && typeof queue.get === "function") {
    try {
      const [q, b] = await Promise.all([queue.get(), bell.get()]);
      prior = q && q.exists ? (q.data() || {}) : null;
      bellExists = !!(b && b.exists);
    } catch { /* a fake db without get(): behave as before */ }
  }
  const { readBy, at, ...news } = body;
  const bellWrite = bellExists ? news : body;
  if (prior && prior.delivered === true) {
    await bell.set(bellWrite, { merge: true });
    return { id: bell.id, repeated: true };
  }
  await Promise.all([
    bell.set(bellWrite, { merge: true }),
    queue.set({
      ...body,
      // What this event MAY use, before each recipient's own
      // preferences narrow it. Recorded so the log says what was
      // intended as well as what happened.
      channels: def.channels,
      attempts: prior ? Number(prior.attempts || 0) : 0,
      // THE FIELD. Without it this document is invisible to the
      // listener that exists to deliver it.
      delivered: false,
    }, { merge: true }),
  ]);
  return { id: bell.id };
}

/**
 * Re-drain the queue: anything undelivered whose hold has expired.
 *
 * The listener in triggers.js fires on a document CHANGE, which covers
 * a fresh notification and nothing else. A message held for quiet hours
 * or backed off after a Twilio failure changes no more, so without this
 * sweep it would sit in the queue for ever — delivered:false and
 * nobody's job.
 *
 * Never throws. Bounded, and ordered by `at` so it needs no composite
 * index.
 */
async function sweepOutbox(db, messaging, deps = {}) {
  const now = deps.now || (() => new Date());
  const at = now();
  let snap;
  try {
    // Equality filter and a limit, deliberately with NO orderBy.
    //
    // `where(delivered).orderBy(at)` needs a composite index, this
    // project declares none by hand, and a missing one throws
    // FAILED_PRECONDITION in production while the emulator happily
    // allows it — so the sweep would work everywhere except where it
    // matters. The queue is small and short-lived; the window is wide
    // enough to hold a night of deferred messages, and anything it
    // does not reach is picked up three minutes later.
    snap = await db.collection("notificationOutbox")
      .where("delivered", "==", false)
      .limit(Number(deps.limit || 60))
      .get();
  } catch (e) {
    return { error: String(e).slice(0, 300) };
  }
  let sent = 0; let held = 0; let failed = 0; let skipped = 0;
  for (const doc of snap.docs) {
    const n = doc.data() || {};
    const due = Date.parse(String(n.sendAfter || ""));
    if (Number.isFinite(due) && due > at.getTime()) { held++; continue; }
    try {
      const r = await deliverOutbox(db, messaging, n, doc.ref, deps);
      if (r && r.deferred) held++;
      else if (r && r.skipped) skipped++;
      else if (r && (r.retrying || r.failed)) failed++;
      else sent++;
    } catch (e) {
      failed++;
    }
  }
  return { scanned: snap.size, sent, held, failed, skipped };
}

module.exports = {
  deliverOutbox, queueStaffNotification, sweepOutbox,
  eventIdOf, LEGACY_TYPES, MAX_DELIVERY_ATTEMPTS,
};
