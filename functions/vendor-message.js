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
const { normalise, contactDetailsIn } = require("./request-fanout");

/**
 * The customer behind a queued message, for the identity half of the
 * gate. The message carries the request NUMBER (the desk queues it
 * against `requestRef`), so the lookup is by number with the legacy
 * field as fallback; a message whose request cannot be found is still
 * pattern-checked.
 */
async function customerOf(db, m) {
  const ref = String(m.requestRef || "").trim();
  if (!ref) return {};
  for (const field of ["number", "requestRef"]) {
    const snap = await db.collection("hotelRequests")
      .where(field, "==", ref).limit(1).get().catch(() => null);
    if (snap && !snap.empty) {
      const d = snap.docs[0];
      return normalise("hotelRequests", d.id, d.data() || {}).customer;
    }
  }
  return {};
}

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

    // "Nothing about the customer" — enforced, not hoped for. The desk
    // writes the operator's words straight into `body`, and the dialog's
    // helper line ("the supplier will read this, word for word") is a
    // warning, not a gate. Judged against the request's real customer
    // where the request can be found, and against the contact-detail
    // patterns regardless. A refusal counts as an attempt, so the
    // hourly flush gives up on it rather than retrying for ever, and
    // the reason stays on the document where the desk reads it.
    const found = contactDetailsIn(m.body, await customerOf(db, m));
    if (found) {
      return fail(`refused: the message carries ${found} — suppliers ` +
        "must never receive those. Reword it and send again.");
    }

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

    // The approved template rides on the DOCUMENT, and both consumers
    // of that document must honour it. message-flush.js does; this
    // path did not, so it silently sent free-form.
    //
    // That matters because a queued message is by definition being sent
    // outside the 24-hour window, where Meta drops a business-initiated
    // free-form message without telling anybody. Twilio still returns
    // 201, `sent: true` was written below, and the desk's comms log
    // showed a green delivery for a message the supplier never saw —
    // so nobody chased the quote that was never asked for.
    //
    // Reachable through the listener in server/triggers.js: a "deferred"
    // verdict is deliberately NOT added to `attempted`, so the same
    // document comes back round once sendAfter has passed.
    //
    // A message with no contentSid — an ordinary re-quote raised inside
    // the window — passes `{}` and behaves exactly as before.
    const r = await sendWhatsApp(sid, token, from, to, body,
      m.contentSid
        ? { contentSid: m.contentSid,
            contentVariables: m.contentVariables || undefined }
        : {});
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
