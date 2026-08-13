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

/**
 * @param db    Firestore
 * @param deps  { sendWhatsApp, twilioConfig, now } (now defaults to Date.now)
 * @returns { released, internal } counts of attempted sends
 */
async function flushDeferredMessages(db, deps) {
  const { sendWhatsApp, twilioConfig, now = Date.now } = deps;
  const { sid, token, from } = await twilioConfig(db);
  if (!sid || !token || !from) return { released: 0, internal: 0 };

  let released = 0;
  const nowMs = now();
  const held = await db
    .collection("vendorMessages")
    .where("sent", "==", false)
    .get();
  for (const doc of held.docs) {
    const msg = doc.data() || {};
    if (msg.sendAfter && Date.parse(msg.sendAfter) > nowMs) continue;
    if (!msg.sendAfter) continue; // create-path territory
    let v = await db.collection("vendors").doc(msg.vendorId).get();
    if (!v.exists) {
      v = await db.collection("hotelVendors").doc(msg.vendorId).get();
    }
    const to = normalizePhone((v.data() || {}).phone);
    if (!to) {
      await doc.ref.update({ sent: false, error: "no number" });
      continue;
    }
    // A queued message that was resolved to an approved template at
    // queue time keeps that decision — the template rides on the doc.
    const r = await sendWhatsApp(sid, token, from, to, msg.body || "",
      msg.contentSid
        ? { contentSid: msg.contentSid,
            contentVariables: msg.contentVariables || undefined }
        : {});
    released++;
    await doc.ref.update({
      sent: !!r.ok,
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
    const to = normalizePhone(msg.to);
    if (!to) {
      await doc.ref.update({ sent: false, error: "bad number" });
      continue;
    }
    const r = await sendWhatsApp(sid, token, from, to, msg.body || "");
    internal++;
    await doc.ref.update({
      sent: !!r.ok,
      deliveredAt: new Date().toISOString(),
      ...(r.ok ? { error: "" } : { error: twilioErrorLine(r) }),
    });
  }

  return { released, internal };
}

module.exports = { flushDeferredMessages };
