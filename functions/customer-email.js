/**
 * The email a customer gets when a rate has been chosen for them.
 *
 * ── WHY THROUGH THE MASTER SHEET'S APPS SCRIPT ─────────────────────────
 *
 * Sending email needs a sender. SendGrid, Mailgun and SES all mean an
 * account, an API key, a domain to verify and a monthly bill; SMTP means
 * a password stored somewhere. The agency already has an Apps Script web
 * app deployed under their own Google account for the master sheet, and
 * `MailApp.sendEmail` sends from that account with no key at all — the
 * same mailbox a customer would otherwise be replying to.
 *
 * It is the owner's own script, not a vendor's, so nothing here goes near
 * a supplier's endpoint.
 *
 * ── THIS IS OFF UNTIL SOMEBODY TURNS IT ON ─────────────────────────────
 *
 * `settings/integrations.emailCustomers` must be exactly `true`. Deploying
 * a function that emails real customers the moment it lands is not a
 * decision code gets to make — there are live requests in the database
 * right now, and a desk touching one of them should not send a stranger a
 * quotation they were not expecting.
 *
 * ── WHAT THE CUSTOMER IS NOT TOLD ──────────────────────────────────────
 *
 * Not which supplier was chosen, and not what the supplier charged. A
 * customer who learns the hotel's name goes to the hotel; a customer who
 * learns the wholesale rate never accepts the retail one. The email
 * carries the reference, the service, the dates and the rate being
 * offered.
 */

/** Sends at most one email per request. */
const NOTIFIED_FIELD = "customerNotified";

const clip = (v, n = 200) =>
  v === undefined || v === null ? "" : String(v).slice(0, n).trim();

/** A plausible email address. Deliberately loose — the sender decides. */
function validEmail(raw) {
  const s = clip(raw, 320).toLowerCase();
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s) ? s : "";
}

const money = (n) =>
  `PKR ${Number(n || 0).toLocaleString("en-PK", { maximumFractionDigits: 0 })}`;

/**
 * The message itself.
 *
 * Plain text, because a pilgrim reading this on a phone in Lahore is as
 * likely to be in Gmail's basic view as anywhere, and because an HTML
 * mail from a new sender is more likely to be filed as spam.
 */
function composeEmail(request, ratePkr) {
  const ref = clip(request.requestRef || request.number, 40);
  const name = clip(request.customerName, 80) || "Assalam o Alaikum";
  const service = clip(request.service, 40) || "travel";
  const where = clip(request.city, 120);
  const dates =
    request.checkIn && request.checkOut && request.checkIn !== request.checkOut
      ? `${clip(request.checkIn, 10)} to ${clip(request.checkOut, 10)}`
      : clip(request.checkIn, 10);

  const lines = [
    `Assalam o Alaikum ${name},`,
    "",
    `We have a confirmed rate for your ${service} request${
      where ? ` in ${where}` : ""
    }.`,
    "",
    `Reference:  ${ref}`,
    where ? `Destination: ${where}` : "",
    dates ? `Dates:      ${dates}` : "",
    `Rate:       ${money(ratePkr)}`,
    "",
    "What happens next:",
    "",
    "  1. Reply to this email, or message us on WhatsApp, to confirm.",
    "  2. We hold the booking and send you the payment details.",
    "  3. Your voucher and documents follow once payment clears.",
    "",
    `You can check the status of this request any time at`,
    `https://mavensflytravel.com/track — quote ${ref}.`,
    "",
    "Rates move with availability, so please confirm as soon as you can.",
    "",
    "JazakAllah khair,",
    "MavensFly Travel & Tours",
    "WhatsApp: +92 325 7359610",
  ];
  return {
    subject: `Your rate is ready — ${ref}`,
    body: lines.filter((l) => l !== "").join("\n").replace(/\n{3,}/g, "\n\n"),
  };
}

/**
 * Emails the customer that a rate has been selected for their request.
 *
 * Called on a `hotelRequests` update. Returns a short verdict string —
 * every early exit is named rather than being a silent `return`, because
 * "no email arrived" is otherwise indistinguishable from "the function
 * never ran".
 */
async function notifyCustomer(db, fetchImpl, requestId, before, after) {
  // Only the transition. A desk editing a note on an already-approved
  // request must not re-send.
  const justSelected =
    !!after.selectedQuoteId && after.selectedQuoteId !== before.selectedQuoteId;
  if (!justSelected) return "no selection change";
  if (after[NOTIFIED_FIELD]) return "already notified";

  const settings = (await db.doc("settings/integrations").get()).data() || {};
  if (settings.emailCustomers !== true) return "disabled";
  // The central Gateway carries a sendEmail action (v8+); the legacy
  // master-sheet script is the fallback for a not-yet-redeployed
  // Gateway. Preferring the Gateway is what makes this feature WORK on
  // a system whose master webhook was never configured — which is the
  // live system.
  const endpoint = settings.gatewayUrl || settings.masterSheetWebhook || "";
  if (!endpoint) return "no email endpoint (gateway or master sheet)";

  const to = validEmail(after.email);
  // Most requests arrive from a WhatsApp-first audience and carry a phone
  // and no email. That is normal, and not an error to report.
  if (!to) return "no email address";

  // The SELLING price, never the cost.
  //
  // `sellingPkr` is written by the desk at approval; the two mirror
  // fields are already selling prices. `costPkr` and `marginPkr` sit on
  // the same document and are deliberately absent from this list — a
  // customer who learns the wholesale rate never accepts the retail one,
  // and a fallback chain that reached for "whatever number is here"
  // would find cost the moment a selling price was missing.
  const rate =
    Number(after.sellingPkr || 0) ||
    Number(after.confirmedRatePkr || 0) ||
    Number(after.tentativeRatePkr || 0);
  if (!rate) return "no rate to quote";

  const { subject, body } = composeEmail(after, rate);
  // Gateway v8 answers "sendEmail"; the legacy master-sheet script
  // answered "email". Send the action the endpoint understands.
  const viaGateway = endpoint === settings.gatewayUrl;
  const r = await fetchImpl(endpoint, {
    method: "POST",
    redirect: "follow",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      token: settings.sheetToken || "",
      action: viaGateway ? "sendEmail" : "email",
      email: { to, subject, body },
    }),
  });
  const text = await r.text();
  if (!r.ok) throw new Error(`${r.status} ${text.slice(0, 200)}`);
  let parsed = {};
  try {
    parsed = JSON.parse(text);
  } catch {
    throw new Error(`unreadable response: ${text.slice(0, 160)}`);
  }
  if (parsed.error) throw new Error(clip(parsed.error, 200));

  // Stamped only after the send succeeded, so a failure is retried by the
  // next selection rather than being marked done and forgotten.
  await db
    .collection("hotelRequests")
    .doc(requestId)
    .update({ [NOTIFIED_FIELD]: new Date().toISOString() })
    .catch(() => {});
  return "sent";
}

module.exports = { notifyCustomer, composeEmail, validEmail, NOTIFIED_FIELD };
