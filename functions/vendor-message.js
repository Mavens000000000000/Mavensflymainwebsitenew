/**
 * A revision request reaches the supplier (§15 of the procurement brief).
 *
 * The admin writes the intent into `vendorMessages`; this delivers it.
 * The split is deliberate: Twilio's credentials live only server-side,
 * and a queued intent survives a delivery failure — the document keeps
 * the reason, so a message that did not send is a visible row rather
 * than a click that appeared to work.
 *
 * The supplier is told the reference and what to change. Nothing about
 * the customer, and nothing about what any other supplier quoted.
 *
 * Extracted from the deliverVendorMessage Cloud Function so the
 * functions shell and the Coolify server share one implementation.
 */

const { normalizePhone, twilioErrorLine } = require("./twilio");

/**
 * @param db    Firestore
 * @param m     the vendorMessages document's data
 * @param ref   its ref — sent/error markers land here
 * @param deps  { sendWhatsApp, twilioConfig, now } (now defaults to Date.now)
 * @returns a short verdict string, every skip named
 */
async function deliverVendorMessage(db, m, ref, deps) {
  const { sendWhatsApp, twilioConfig, now = Date.now } = deps;
  if (m.sent) return "already sent";
  // A message queued during quiet hours carries its release time; the
  // hourly flush sends it then. Sending it now would defeat the whole
  // point of the queue.
  if (m.sendAfter && Date.parse(m.sendAfter) > now()) return "deferred";
  // Every real failure counts an attempt; the hourly flush reads the
  // counter and gives up after MAX_DELIVERY_ATTEMPTS (message-flush.js).
  // Without it, a permanently failing message was retried forever.
  const attempts = Number(m.attempts || 0) + 1;
  const fail = async (why) => {
    await ref.update({ sent: false, attempts,
      error: String(why).slice(0, 300) })
      .catch(() => {});
    return `failed: ${String(why).slice(0, 80)}`;
  };
  try {
    // `vendors` with the same fallback the rest of the pipeline uses,
    // so a half-migrated system still reaches the supplier.
    let doc = await db.collection("vendors").doc(m.vendorId).get();
    if (!doc.exists) {
      doc = await db.collection("hotelVendors").doc(m.vendorId).get();
    }
    const v = doc.data() || {};
    const to = normalizePhone(v.phone);
    if (!to) return fail("vendor has no usable WhatsApp number");

    const { sid, token, from } = await twilioConfig(db);
    if (!sid || !token || !from) return fail("Twilio not configured");

    const body = [
      "\u{1F9FE} *MavensFly — please re-quote*",
      `Ref: ${m.requestRef || ""}`,
      "",
      m.body || "Please review your quotation for this request.",
      "",
      "Update your sheet and we will pick it up automatically.",
    ]
      .filter((l) => l !== "")
      .join("\n");

    const r = await sendWhatsApp(sid, token, from, to, body);
    await ref.update({
      sent: !!r.ok,
      attempts,
      deliveredAt: new Date().toISOString(),
      ...(r.ok ? { error: "" } : { error: twilioErrorLine(r) }),
    });
    return r.ok ? "sent" : `failed: ${twilioErrorLine(r)}`;
  } catch (e) {
    return fail(e);
  }
}

module.exports = { deliverVendorMessage };
