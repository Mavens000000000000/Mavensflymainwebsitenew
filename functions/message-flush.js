/**
 * Releases messages whose time has come, hourly.
 *
 * Two queues: `vendorMessages` documents that were quiet-hours deferred
 * (they carry `sendAfter`; the create path deliberately leaves them),
 * and `internalMessages` staff pings filed by the vendor pull.
 *
 * Idempotent by marker: only `sent == false` documents are considered,
 * and a successful send flips `sent` to true. A message already held for
 * the night does not mind ten more minutes, so hourly is enough.
 *
 * Extracted from the remindVendors Cloud Function so the functions shell
 * and the Coolify server share one implementation.
 */

const { normalizePhone, twilioErrorLine } = require("./twilio");
// The same rule the listener path applies, from the file that owns it.
const { stillCarriesContact } = require("./request-fanout");

/**
 * How many delivery attempts a queued message gets before the queue
 * gives up on it. Five hourly attempts is five hours of a number being
 * wrong or a template being rejected — nothing about attempt six is
 * going to differ, and a message retried forever kept a permanently
 * failing document in every future flush scan for the life of the
 * database (audit: "permanently-failed vendor messages are retried
 * forever").
 */
const MAX_DELIVERY_ATTEMPTS = 5;

/**
 * How long a message with NO sendAfter is left to the listener path
 * before the flush treats it as the listener's failure and takes it.
 *
 * The listener (server/triggers.js) gives each document ONE attempt per
 * process and then remembers it; its header says a failure "retries via
 * the hourly flush". The flush skipped every document without a
 * sendAfter — "create-path territory" — before it reached the attempt
 * cap, and only quiet-hours deferrals carry sendAfter. So every reminder
 * and every desk re-quote that met a Twilio 5xx, a network blip or an
 * unconfigured Twilio stayed sent:false for ever: no retry, no give-up,
 * and a deterministic id that could never be re-queued — until the next
 * deploy replayed them all at once. Ten minutes is far longer than the
 * listener takes to either send or stamp its failure.
 */
const CREATE_PATH_GRACE_MS = 10 * 60000;

/** A chase this old is noise, not a reminder: a supplier nagged two
 *  days late about a request the desk has long since settled. */
const STALE_AFTER_MS = 48 * 3600000;

/**
 * Stops the queue from ever considering this message again.
 *
 * `sent: true` is what does it — both the listener and this flush query
 * on `sent == false`, so flipping it is the only way out of the scan
 * without a schema change. `gaveUpAt` plus the preserved error keep the
 * document honest: the desk's comms log shows a red row with the real
 * reason, not a fake delivery.
 */
async function giveUp(doc, msg) {
  await doc.ref.update({
    sent: true,
    gaveUpAt: new Date().toISOString(),
    error: `gave up after ${MAX_DELIVERY_ATTEMPTS} attempts — last: ` +
      String(msg.error || "unknown").slice(0, 200),
  }).catch(() => {});
}

/**
 * @param db    Firestore
 * @param deps  { sendWhatsApp, twilioConfig, now } (now defaults to Date.now)
 * @returns { released, internal, abandoned } counts
 */
async function flushDeferredMessages(db, deps) {
  const { sendWhatsApp, twilioConfig, now = Date.now } = deps;
  const { sid, token, from } = await twilioConfig(db);
  if (!sid || !token || !from) {
    return { released: 0, internal: 0, abandoned: 0 };
  }

  let released = 0;
  let abandoned = 0;
  const nowMs = now();
  const held = await db
    .collection("vendorMessages")
    .where("sent", "==", false)
    .get();
  for (const doc of held.docs) {
    const msg = doc.data() || {};
    if (msg.sendAfter && Date.parse(msg.sendAfter) > nowMs) continue;
    if (!msg.sendAfter) {
      const queued = Date.parse(String(msg.at || ""));
      // Fresh: the listener is still on it.
      if (Number.isFinite(queued) && queued > nowMs - CREATE_PATH_GRACE_MS) {
        continue;
      }
      // Ancient: retire it rather than resurrect a stale chase.
      if (Number.isFinite(queued) && queued < nowMs - STALE_AFTER_MS) {
        await giveUp(doc, { ...msg,
          error: `stale — queued ${msg.at}, never delivered` +
            (msg.error ? `; last: ${msg.error}` : "") });
        abandoned++;
        continue;
      }
    }
    if (Number(msg.attempts || 0) >= MAX_DELIVERY_ATTEMPTS) {
      await giveUp(doc, msg);
      abandoned++;
      continue;
    }
    const attempts = Number(msg.attempts || 0) + 1;
    let v = await db.collection("vendors").doc(msg.vendorId).get();
    if (!v.exists) {
      v = await db.collection("hotelVendors").doc(msg.vendorId).get();
    }
    const to = normalizePhone((v.data() || {}).phone);
    if (!to) {
      // Counts as an attempt: a vendor with no number is exactly the
      // permanent failure the give-up exists for.
      await doc.ref.update({ sent: false, error: "no number", attempts });
      continue;
    }
    // ── THE GATE THE LISTENER PATH HAS AND THIS ONE DID NOT ───────
    //
    // deliverVendorMessage refuses a body carrying customer contact
    // details (vendor-message.js). A message held for quiet hours and
    // released here went out with no such check — the same text, the
    // same supplier, an hour later, through a different door. A rule
    // that only applies on one of two paths is not a rule.
    //
    // Checked as a PATTERN rather than against a particular customer,
    // because the flush has no request in hand: any phone number or
    // email in a vendor message is wrong regardless of whose it is.
    // Counts as an attempt, like every other permanent refusal here.
    const body = msg.body || "";
    const vars = msg.contentVariables
      ? Object.values(msg.contentVariables).join(" ") : "";
    if (stillCarriesContact(body) || stillCarriesContact(vars)) {
      await doc.ref.update({
        sent: false, attempts,
        error: "refused: the message carries contact details — a " +
          "supplier must never receive them",
      });
      continue;
    }
    // A queued message that was resolved to an approved template at
    // queue time keeps that decision — the template rides on the doc.
    const r = await sendWhatsApp(sid, token, from, to, body,
      msg.contentSid
        ? { contentSid: msg.contentSid,
            contentVariables: msg.contentVariables || undefined }
        : {});
    released++;
    await doc.ref.update({
      sent: !!r.ok,
      attempts,
      deliveredAt: new Date().toISOString(),
      ...(r.ok ? { error: "" } : { error: twilioErrorLine(r) }),
    });
  }

  let internal = 0;
  const internalSnap = await db
    .collection("internalMessages")
    .where("sent", "==", false)
    .get();
  for (const doc of internalSnap.docs) {
    const msg = doc.data() || {};
    if (Number(msg.attempts || 0) >= MAX_DELIVERY_ATTEMPTS) {
      await giveUp(doc, msg);
      abandoned++;
      continue;
    }
    const attempts = Number(msg.attempts || 0) + 1;
    const to = normalizePhone(msg.to);
    if (!to) {
      await doc.ref.update({ sent: false, error: "bad number", attempts });
      continue;
    }
    const r = await sendWhatsApp(sid, token, from, to, msg.body || "");
    internal++;
    await doc.ref.update({
      sent: !!r.ok,
      attempts,
      deliveredAt: new Date().toISOString(),
      ...(r.ok ? { error: "" } : { error: twilioErrorLine(r) }),
    });
  }

  return { released, internal, abandoned };
}

module.exports = { flushDeferredMessages, MAX_DELIVERY_ATTEMPTS };
