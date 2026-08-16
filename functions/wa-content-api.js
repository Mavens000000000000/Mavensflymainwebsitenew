/**
 * Create the vendor WhatsApp templates over Twilio's Content API,
 * instead of asking a human to do twenty steps in a console.
 *
 * ── WHY THIS EXISTS ────────────────────────────────────────────────────
 *
 * The `needBooking` and `paymentReceived` events had no approved
 * template, so both messages went out free-form — which WhatsApp
 * delivers only inside a 24-hour session and silently drops otherwise.
 * The documented fix was a console walkthrough handed to the owner. But
 * the server already holds the Twilio credentials (`secrets/twilio`, or
 * env), and Twilio exposes exactly this as an API. Making somebody
 * retype a body into a form when the machine can POST it is not a
 * setup step, it is a chore we invented.
 *
 * ── THE BODIES ARE THE PRODUCT ─────────────────────────────────────────
 *
 * They live here, in source, next to the free-form wording they mirror
 * (wa-templates.js) — so the two cannot drift, and a change is a diff
 * rather than a memory of what somebody pasted in June.
 *
 * Meta's rules, which this file exists to respect:
 *  - a body may not START or END with a variable;
 *  - two variables may not sit next to each other;
 *  - a variable's value may not contain a newline, a tab, or four-plus
 *    consecutive spaces (see `templateSafe` in wa-templates.js — that
 *    is the send-time half of the same contract).
 *
 * ── WHAT IT DOES NOT DO ────────────────────────────────────────────────
 *
 * It does not approve anything. Creation is instant; WhatsApp approval
 * is Meta's, usually minutes and occasionally a day. The caller gets
 * the Content SID immediately and the approval status is whatever Meta
 * has decided so far — `validateWaTemplate` is the existing way to ask
 * again later.
 */

const CONTENT_API = "https://content.twilio.com/v1/Content";
const APPROVAL_API = (sid) =>
  `https://content.twilio.com/v1/Content/${sid}/ApprovalRequests/whatsapp`;

/**
 * The two templates, keyed by the vendor event they serve.
 *
 * `friendlyName` is what appears in the Twilio console; `event` is the
 * key `pickTemplate` matches on at send time. Sample variables are the
 * values Meta reviews the template against — deliberately single-line,
 * because a multi-line sample is rejected.
 */
const VENDOR_TEMPLATES = [
  {
    event: "needBooking",
    friendlyName: "mavensfly_vendor_need_booking",
    name: "Need booking",
    body:
      "Booking required — MavensFly\n\n" +
      "Ref: {{1}}\n" +
      "Service: {{2}}\n\n" +
      "Your quotation has been selected and the client wants the " +
      "reservation held before payment.\n\n" +
      "Details: {{3}}\n\n" +
      "Please create the reservation and put the booking reference " +
      "(PNR / voucher no.) in your Google Sheet row against this " +
      "Request Number. Do not issue or charge anything yet — we will " +
      "confirm payment separately.",
  },
  {
    event: "paymentReceived",
    friendlyName: "mavensfly_vendor_payment_received",
    name: "Payment received",
    body:
      "Payment received — please issue\n\n" +
      "Ref: {{1}}\n" +
      "Service: {{2}}\n\n" +
      "Payment has been received for this request. Please proceed " +
      "with issuing the confirmed booking now.\n\n" +
      "Details: {{3}}\n\n" +
      "When issued, put the issued ticket or voucher in the same " +
      "booking columns on your sheet and tick \"Booking submitted\" " +
      "again. That is what closes this request.",
  },
  // ── THE FOUR THAT WERE NEVER BUILT ─────────────────────────────────
  //
  // Coverage was read live off the admin: four of the eight vendor
  // events had no template for any service. An uncovered event falls
  // back to free-form text, and Meta delivers free-form text ONLY
  // inside a 24-hour customer-service window — outside it the message
  // is dropped, silently, with no error anywhere.
  //
  // "Quotation approved" and "Request cancelled" are precisely the
  // moments a supplier must hear from us. A supplier who is never told
  // their quote won holds no seat; one never told a request died keeps
  // chasing an airline for nothing. Both were evaporating outside a
  // 24-hour window.
  //
  // Same {{1}}/{{2}}/{{3}} contract as the two above, because the
  // sender builds those three the same way for every event. Category
  // Utility, single-line samples, no variable at the start or end, and
  // never two variables adjacent — those are Meta's rules and a
  // rejection costs a day.
  {
    event: "quoteReceived",
    friendlyName: "mavensfly_vendor_quote_received",
    name: "Quotation received",
    body:
      "Quotation received — thank you\n\n" +
      "Ref: {{1}}\n" +
      "Service: {{2}}\n\n" +
      "We have your rates for this request and they are with our desk " +
      "now. Nothing further is needed from you at this moment.\n\n" +
      "Details: {{3}}\n\n" +
      "If anything changes on your side — availability, or the fare — " +
      "update your Google Sheet row against this Request Number and we " +
      "will see it.",
  },
  {
    event: "quoteApproved",
    friendlyName: "mavensfly_vendor_quote_approved",
    name: "Quotation approved",
    body:
      "Quotation approved — MavensFly\n\n" +
      "Ref: {{1}}\n" +
      "Service: {{2}}\n\n" +
      "Your quotation has been approved by the client. Please hold " +
      "this rate and keep the availability until we confirm the " +
      "booking.\n\n" +
      "Details: {{3}}\n\n" +
      "We will send a separate booking instruction with what to reserve " +
      "and when. Do not issue or charge anything against this message.",
  },
  {
    event: "requestUpdated",
    friendlyName: "mavensfly_vendor_request_updated",
    name: "Request updated",
    body:
      "Request updated — please re-check\n\n" +
      "Ref: {{1}}\n" +
      "Service: {{2}}\n\n" +
      "The client has changed this requirement. Your sheet row has " +
      "already been updated with the new details.\n\n" +
      "Now reads: {{3}}\n\n" +
      "Please confirm your rate still applies, or put the revised rate " +
      "in the same row against this Request Number.",
  },
  {
    event: "requestCancelled",
    friendlyName: "mavensfly_vendor_request_cancelled",
    name: "Request cancelled",
    body:
      "Request cancelled — no action needed\n\n" +
      "Ref: {{1}}\n" +
      "Service: {{2}}\n\n" +
      "This request has been cancelled by the client. Please release " +
      "any held seat, room or vehicle.\n\n" +
      "Was: {{3}}\n\n" +
      "Nothing is owed either way and no quotation is required. Thank " +
      "you for the time you already put in.",
  },
];

/** The {{n}} contract every vendor template is built on. Single-line. */
const SAMPLE_VARIABLES = {
  1: "MF-REQ-20260814-0042",
  2: "Air ticket",
  3: "Route: LHE → JED · Depart: 2026-09-15 · Adults: 2",
};

/**
 * Meta's body rules, checked BEFORE we spend a network call.
 *
 * A rejection from the Content API is a 400 with a terse message; a
 * local check names the actual rule, which is the difference between
 * "fix the body" and "read Meta's documentation again".
 */
function bodyProblems(body) {
  const out = [];
  const text = String(body || "").trim();
  if (!text) return ["body is empty"];
  if (/^\s*\{\{\d+\}\}/.test(text)) {
    out.push("body starts with a variable — Meta rejects that");
  }
  if (/\{\{\d+\}\}\s*$/.test(text)) {
    out.push("body ends with a variable — Meta rejects that");
  }
  if (/\{\{\d+\}\}\s*\{\{\d+\}\}/.test(text)) {
    out.push("two variables are adjacent — Meta rejects that");
  }
  return out;
}

/** Every {{n}} used by a body, ascending. */
function variablesIn(body) {
  const seen = new Set();
  for (const m of String(body || "").matchAll(/\{\{(\d+)\}\}/g)) {
    seen.add(Number(m[1]));
  }
  return [...seen].sort((a, b) => a - b);
}

function authHeader(sid, token) {
  return `Basic ${Buffer.from(`${sid}:${token}`).toString("base64")}`;
}

/**
 * Create ONE template and submit it for WhatsApp approval.
 *
 * Returns `{ ok, sid, status, error }`. Never throws: a failure on one
 * template must not prevent the other from being created, and the
 * caller reports per-template outcomes.
 */
async function createTemplate(cfg, tpl, { fetchImpl = fetch } = {}) {
  const problems = bodyProblems(tpl.body);
  if (problems.length) {
    return { ok: false, error: problems.join("; ") };
  }
  const used = variablesIn(tpl.body);
  const variables = {};
  for (const n of used) {
    variables[String(n)] = SAMPLE_VARIABLES[n] ?? `sample ${n}`;
  }

  let created;
  try {
    const res = await fetchImpl(CONTENT_API, {
      method: "POST",
      headers: {
        Authorization: authHeader(cfg.sid, cfg.token),
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        friendly_name: tpl.friendlyName,
        language: "en",
        variables,
        types: { "twilio/text": { body: tpl.body } },
      }),
    });
    const text = await res.text();
    let parsed = {};
    try { parsed = JSON.parse(text); } catch { /* keep the raw text */ }
    if (!res.ok) {
      return { ok: false,
        error: `create failed (${res.status}): ` +
          `${parsed.message || text.slice(0, 200)}` };
    }
    created = parsed;
  } catch (e) {
    return { ok: false, error: `create failed: ${e && e.message}` };
  }

  const sid = String(created.sid || "");
  if (!sid) return { ok: false, error: "Twilio returned no Content SID" };

  // Submit for WhatsApp approval. A failure here is NOT fatal — the
  // template exists and carries a usable SID; approval can be requested
  // again from the console. Reporting it as a create failure would send
  // somebody hunting for a template that is already there.
  let approval = "not requested";
  try {
    const res = await fetchImpl(APPROVAL_API(sid), {
      method: "POST",
      headers: {
        Authorization: authHeader(cfg.sid, cfg.token),
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        name: tpl.friendlyName,
        // Utility, NOT marketing: these are transactional messages to a
        // supplier about work in progress. Marketing costs more and can
        // be suppressed by a recipient's preferences.
        category: "UTILITY",
      }),
    });
    const text = await res.text();
    let parsed = {};
    try { parsed = JSON.parse(text); } catch { /* keep the raw text */ }
    approval = res.ok
      ? String(parsed.status || "pending")
      : `approval request failed (${res.status}): ` +
        `${parsed.message || text.slice(0, 160)}`;
  } catch (e) {
    approval = `approval request failed: ${e && e.message}`;
  }

  return { ok: true, sid, status: approval };
}

/**
 * Create every vendor template that is not already registered, and
 * register the ones that succeed.
 *
 * Idempotent by EVENT, not by name: the point is that an event can
 * send, so an event already covered by an enabled template is skipped
 * whatever that template is called. Running this twice does not create
 * duplicates and does not disturb templates the admin registered by
 * hand.
 */
async function ensureVendorTemplates(db, cfg, {
  fetchImpl = fetch, only = null,
} = {}) {
  const existing = await db.collection("vendorWaTemplates").get();
  const covered = new Set();
  for (const doc of existing.docs) {
    const d = doc.data() || {};
    if (String(d.sid || "") && d.enabled !== false) {
      covered.add(String(d.event || ""));
    }
  }

  const results = [];
  for (const tpl of VENDOR_TEMPLATES) {
    if (only && !only.includes(tpl.event)) continue;
    if (covered.has(tpl.event)) {
      results.push({ event: tpl.event, skipped: "already covered" });
      continue;
    }
    const r = await createTemplate(cfg, tpl, { fetchImpl });
    if (!r.ok) {
      results.push({ event: tpl.event, ok: false, error: r.error });
      continue;
    }
    // Register it so the send paths can find it. `service: ''` means
    // every service, which is what these two events want.
    await db.collection("vendorWaTemplates").add({
      name: tpl.name,
      sid: r.sid,
      service: "",
      event: tpl.event,
      enabled: true,
      createdBy: "server:ensureVendorTemplates",
      createdAt: new Date().toISOString(),
      approvalStatus: r.status,
    });
    results.push({ event: tpl.event, ok: true, sid: r.sid,
      approval: r.status, name: tpl.friendlyName });
  }
  return results;
}

module.exports = { ensureVendorTemplates, createTemplate, bodyProblems,
  variablesIn, VENDOR_TEMPLATES, SAMPLE_VARIABLES };
