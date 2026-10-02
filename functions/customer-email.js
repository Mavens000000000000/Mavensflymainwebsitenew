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
/** WHICH quote the customer was told about, beside the when. A second
 *  approval within the first's send window is a different quotation
 *  and must go out; a legacy stamp with no quote id is read as "told
 *  about whatever is selected", so a boot replay never re-sends. */
const NOTIFIED_QUOTE_FIELD = "customerNotifiedQuote";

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
function composeEmail(request, ratePkr, ticket = null, model = null) {
  // Delegated to the shared premium template (email-template.js): one
  // composer for the automatic approval email, the desk's manual send,
  // and the WhatsApp twin, so no two channels can quote different
  // terms. Returns {subject, body (plain text), html}.
  // eslint-disable-next-line global-require
  const { quotationEmail } = require("./email-template");
  return quotationEmail(request, ratePkr, ticket, model);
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
  const notedFor = after[NOTIFIED_QUOTE_FIELD];
  if (after[NOTIFIED_FIELD] &&
      (notedFor === undefined ||
        String(notedFor) === String(after.selectedQuoteId))) {
    return "already notified";
  }

  const settings = (await db.doc("settings/integrations").get()).data() || {};
  if (settings.emailCustomers !== true) return "disabled";
  // Channel chain lives in email-channel.js: company SMTP mailbox
  // (Hostinger, env-configured) first, Gateway MailApp second, legacy
  // master-sheet webhook last. Named verdict when NOTHING is armed.
  // eslint-disable-next-line global-require
  const { sendEmail, smtpCreds } = require("./email-channel");
  const creds = await smtpCreds(db);
  if (!(creds.host && creds.user && creds.pass) && !settings.gatewayUrl &&
      !settings.masterSheetWebhook) {
    return "no email endpoint (gateway or master sheet)";
  }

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

  // The desk-reviewed ticket details ride on the SELECTED quote — the
  // AI extraction after any corrections. Absent for non-flight
  // services; the template simply renders without the flight table.
  let ticket = null;
  let selectedQuote = null;
  try {
    const q = await db.collection("hotelQuotes")
      .doc(String(after.selectedQuoteId)).get();
    selectedQuote = q.data() || null;
    ticket = (selectedQuote || {}).ticket || null;
  } catch { /* a missing quote never blocks the email */ }
  let payment = null;
  try {
    payment = (await db.doc("settings/payment").get()).data() || null;
  } catch { /* the PDF renders without the payment block */ }
  // Admin-controlled document wording (settings/docs): quotation
  // terms, validity fallback, footer lines. Missing doc = built-in
  // defaults, never a blocked email.
  let branding = null;
  try {
    branding = (await db.doc("settings/docs").get()).data() || null;
  } catch { /* defaults */ }

  // The same document model the PDF renders — the email can never say
  // less than (or differ from) the attached document.
  // The admin's service registry names the service on the document and
  // routes group tickets to their own composer (the audit found every
  // caller omitting it, leaving dead composers and hardcoded labels).
  let registry = null;
  try {
    // eslint-disable-next-line global-require
    const { loadRegistry } = require("./service-registry.js");
    registry = await loadRegistry(db);
  } catch { /* hardcoded labels still work */ }
  let docModel = null;
  try {
    // eslint-disable-next-line global-require
    const { buildDocModel, bookingFromRequest } =
      require("./quote-doc-model.js");
    docModel = buildDocModel(after, rate,
      { ticket, quote: selectedQuote, registry,
        booking: bookingFromRequest(after) });
  } catch { /* bare-ticket email still goes */ }
  const { subject, body, html: baseHtml } = composeEmail(after, rate,
    ticket, docModel);

  // §11 — the two read-markers. Minted per request and stored in their
  // own tiny document, because the pixel is fetched by a mail client
  // that knows nothing about us: the token is the whole lookup, so it
  // must be unguessable and must not be the request number, which is
  // printed on everything the customer forwards.
  let html = baseHtml;
  let viewToken = "";
  try {
    // eslint-disable-next-line global-require
    const { mintViewToken, injectMarkers, ensurePdfKey } =
      require("./quote-view");
    viewToken = String(after.quoteViewToken || "") || mintViewToken();
    // MINT it, do not snapshot it. `after.pdfKey` is empty on a first
    // approval — the only other minting site is the WhatsApp cover
    // note, which server/triggers.js defers while a quoteFallback timer
    // exists, and this function arms that timer two lines below. The
    // empty string then failed the /q/v handler's `&& r.pdfKey` and
    // every "View your quotation (PDF)" link served the expired page.
    const pdfKey = await ensurePdfKey(db, requestId, after);
    await db.collection("quoteViews").doc(viewToken).set({
      requestId, reference: after.number || after.requestRef || requestId,
      sentAt: new Date().toISOString(),
      pdfKey,
    }, { merge: true });
    if (!after.quoteViewToken) {
      await db.collection("hotelRequests").doc(requestId)
        .update({ quoteViewToken: viewToken }).catch(() => {});
    }
    html = injectMarkers(html, viewToken);
  } catch { /* tracking is not worth losing a quotation over */ }
  // The proforma PDF rides along on the SMTP channel — the same
  // document the customer's WhatsApp receives, so the two channels can
  // never show different quotations. Rendering failure (or an
  // environment without pdfkit) degrades to the HTML email alone.
  let attachments;
  try {
    // eslint-disable-next-line global-require
    const { buildQuotationPdf } = require("./quote-pdf");
    // §25 — the SAME numbered document the WhatsApp link renders. The
    // attachment was built without the quotation stamp, so the emailed
    // PDF was headed with the request number while the WhatsApp PDF of
    // the same offer read MF-QTN-… (and showed the revision): one offer,
    // two differently numbered documents.
    // eslint-disable-next-line global-require
    const { stampQuotation } = require("./quotation-number.js");
    const stamp = await stampQuotation(db, requestId, after, rate);
    const pdf = await buildQuotationPdf(after, rate, ticket,
      { quote: selectedQuote, payment, branding, registry,
        quotationLabel: stamp.revision ? stamp.label : "" });
    attachments = [{
      filename: `MavensFly-quotation-${after.number || requestId}.pdf`,
      content: pdf,
      contentType: "application/pdf",
    }];
  } catch { /* the branded HTML email is still the full quotation */ }
  /**
   * Record what just happened to a customer, after it has already
   * happened.
   *
   * ── WHY THIS IS NOT `.catch(() => {})` ────────────────────────────
   *
   * The send above is irreversible and billed. This write is the only
   * evidence it occurred, and it carries the once-stamp that stops it
   * occurring again. Swallowed, three things follow at once:
   *
   *   * the desk reads `emailStatus`/`waStatus` empty and renders "No
   *     customer delivery attempted yet" about a quotation the customer
   *     is already holding;
   *   * the operator's fix for that is "Retry customer delivery", which
   *     strips both stamps and re-runs BOTH channels — a second
   *     quotation email with the PDF attached and a second WhatsApp
   *     carrying the same document;
   *   * with nobody pressing anything, the once-stamp is the ONLY guard
   *     in notifyCustomer, and triggers.js rebuilds its "just selected"
   *     set from empty on every boot.
   *
   * So it is retried, and when it still will not write the caller says
   * so in its verdict instead of reporting a clean "sent". Returns
   * whether the record landed.
   */
  const record = async (patch) => {
    for (let attempt = 1; attempt <= 3; attempt++) {
      try {
        await db.collection("hotelRequests").doc(requestId).update(patch);
        return true;
      } catch (e) {
        if (attempt === 3) return false;
        await new Promise((r) => setTimeout(r, attempt * 250));
      }
    }
    return false;
  };
  const res = await sendEmail(db, settings,
    { to, subject, text: body, html,
      ...(attachments ? { attachments } : {}) }, { fetchImpl });
  // Delivery state on the request, visible on the desk with a retry
  // path (DELIVERY status must never be a mystery).
  await record({
    emailStatus: { ok: res.ok, via: res.via,
      error: res.error || "", at: new Date().toISOString() },
  });
  if (!res.ok) throw new Error(clip(res.error || "email send failed", 200));

  // Stamped only after the send succeeded, so a failure is retried by the
  // next selection rather than being marked done and forgotten. Written
  // WITH the status above in one patch, so the desk can never see a
  // delivery that happened and a stamp that says it did not.
  const stamped = await record({
    [NOTIFIED_FIELD]: new Date().toISOString(),
    [NOTIFIED_QUOTE_FIELD]: String(after.selectedQuoteId || ""),
  });
  if (!stamped) {
    // The customer HAS the email. Saying so is the whole point: a
    // verdict of "sent" here is what sends it to them twice.
    return "sent — but the delivery record did not save; do NOT press " +
      "Retry customer delivery, the customer already has it";
  }

  // §11 — arm the chase. Only now, after the email is away: a fallback
  // for an email that never went would arrive as a mysterious second
  // message about a quotation the customer has not been sent.
  try {
    // eslint-disable-next-line global-require
    const { scheduleFallback, fallbackMinutes, fallbackEnabled } =
      require("./quote-fallback");
    if (viewToken && fallbackEnabled(settings)) {
      await scheduleFallback(db, {
        requestId,
        reference: after.number || after.requestRef || requestId,
        token: viewToken,
        minutes: fallbackMinutes(settings),
      });
    }
  } catch { /* the email is sent; a missing timer is not a failure of it */ }
  return "sent";
}

/** Sends at most one customer WhatsApp per request. */
const WA_NOTIFIED_FIELD = "customerWaNotified";

/**
 * The WhatsApp twin of the approval email: concise quotation to the
 * customer's own number. Same guards (transition owned by the caller,
 * durable once-stamp, selling price only, ticket details from the
 * SELECTED quote), same failure visibility (waStatus on the request,
 * desk retry). A customer with no valid phone is a named verdict, not
 * an error.
 */
async function notifyCustomerWhatsApp(db, requestId, data,
  { sendWhatsApp, twilioConfig }) {
  if (data[WA_NOTIFIED_FIELD]) return "already notified";
  if (!data.selectedQuoteId) return "no selection";
  // eslint-disable-next-line global-require
  const { normalizePhone } = require("./twilio");
  const to = normalizePhone(data.phone);
  if (!to) return "no phone";
  const rate =
    Number(data.sellingPkr || 0) ||
    Number(data.confirmedRatePkr || 0) ||
    Number(data.tentativeRatePkr || 0);
  if (!rate) return "no rate to quote";
  const cfg = await twilioConfig(db);
  if (!cfg.sid || !cfg.token || !cfg.from) return "twilio not configured";

  let ticket = null;
  try {
    const q = await db.collection("hotelQuotes")
      .doc(String(data.selectedQuoteId)).get();
    ticket = (q.data() || {}).ticket || null;
  } catch { /* never blocks the message */ }

  // eslint-disable-next-line global-require
  const { quotationWhatsApp } = require("./email-template");
  const body = quotationWhatsApp(data, rate, ticket);
  // The quotation itself travels as a PDF DOCUMENT (owner's rule: the
  // short-details text is a vendor pattern, never a customer one). The
  // PDF is served by our own API behind an unguessable per-request key
  // that Twilio fetches; the key is minted once and reused on retries.
  let mediaUrl = null;
  try {
    // eslint-disable-next-line global-require
    const { ensurePdfKey } = require("./quote-view");
    const pdfKey = await ensurePdfKey(db, requestId, data);
    if (!pdfKey) throw new Error("no pdf key");
    const base = (process.env.API_PUBLIC_URL ||
      "https://api.mavensflytravel.com").replace(/\/$/, "");
    mediaUrl = `${base}/quote-pdf/${encodeURIComponent(requestId)}` +
      `?k=${pdfKey}`;
  } catch { /* the cover note still goes without the document */ }
  const r = await sendWhatsApp(cfg.sid, cfg.token, cfg.from, to, body,
    mediaUrl ? { mediaUrl } : {});
  // Same reasoning as the email side: this write is the only evidence
  // the WhatsApp went, and it carries the stamp that stops it going
  // twice. Twilio has already billed it either way.
  let recorded = false;
  for (let attempt = 1; attempt <= 3 && !recorded; attempt++) {
    try {
      await db.collection("hotelRequests").doc(requestId).update({
        waStatus: { ok: r.ok, status: r.status || 0,
          error: r.ok ? "" : `twilio ${r.status}` +
            (r.code ? ` code ${r.code}` : "") +
            (r.error ? `: ${String(r.error).slice(0, 200)}` : ""),
          at: new Date().toISOString() },
        ...(r.ok ? { [WA_NOTIFIED_FIELD]: new Date().toISOString() } : {}),
      });
      recorded = true;
    } catch (e) {
      if (attempt < 3) await new Promise((w) => setTimeout(w, attempt * 250));
    }
  }
  if (r.ok && !recorded) {
    return "sent — but the delivery record did not save; do NOT press " +
      "Retry customer delivery, the customer already has it";
  }
  return r.ok ? "sent" : `failed: twilio ${r.status}`;
}

module.exports = { notifyCustomer, notifyCustomerWhatsApp, composeEmail,
  validEmail, NOTIFIED_FIELD, WA_NOTIFIED_FIELD };
