/**
 * Database-driven Twilio WhatsApp templates for VENDOR messaging.
 *
 * Meta only delivers business-initiated WhatsApps sent as APPROVED
 * templates (Twilio Content SIDs, HX…). The admin registers those SIDs
 * in the `vendorWaTemplates` collection — one document per template:
 *
 *   { name, sid, service ('' = every service), event, enabled }
 *
 * Nothing here is hard-coded: no SID appears in source, and the send
 * paths ask `pickTemplate` at send time, so an admin edit takes effect
 * on the very next message.
 *
 * Resolution contract (§15 of the brief, "never silently fail"):
 *  - an ENABLED template matching (service, event) — exact service
 *    beats the all-services fallback — is used;
 *  - a matching template that is DISABLED blocks the send with a named
 *    error (a disabled/unapproved template must never go out);
 *  - NO matching template returns null, and the caller falls back to
 *    the free-form body (the pre-template behaviour, which still works
 *    inside a 24h WhatsApp session) while recording that fallback.
 *
 * Template variables are a fixed, documented contract so an approved
 * Meta template can rely on them:
 *   {{1}} request number   {{2}} service name   {{3}} requirements
 */

const { requirementPairs, serviceDisplayName } = require("./vendor-row");
const { templateBlocked } = require("./wa-validate");

/** Reads every registered template once per fan-out. */
async function loadVendorTemplates(db) {
  try {
    // eslint-disable-next-line global-require
    const { count } = require("./read-meter.js");
    const snap = count("wa-templates:load",
      await db.collection("vendorWaTemplates").get());
    return snap.docs.map((d) => ({ id: d.id, ...d.data() }));
  } catch {
    return [];
  }
}

/**
 * The template to use for (service, event) — or a refusal.
 * Returns:
 *   { sid, name }                     an enabled, usable template
 *   { blocked: true, name, why }      DO NOT SEND, and here is why
 *   null                              nothing registered — free-form
 *
 * ── WHY A REJECTED TEMPLATE MUST NOT FALL THROUGH ──────────────────────
 *
 * The free-form fallback exists for the case where nobody registered a
 * template at all: it is worse than a template but better than silence,
 * and inside a 24-hour session it works. Applying it to an event that
 * DOES have a registered template is a different thing entirely — it
 * quietly downgrades a message somebody deliberately made reliable, on
 * the one day of the year it matters, and the desk sees a green tick
 * either way.
 *
 * So a template that Meta has confirmed it will not deliver — rejected
 * outright, or a SID that is not on the account — blocks the send with a
 * named error instead. Loud and stopped beats silent and dropped.
 *
 * `pending` deliberately does NOT block. Meta takes minutes and
 * occasionally a day, the template may well be approved by the time the
 * message goes, and Twilio is the authority at send time anyway. Only
 * positive evidence of failure stops a send; the absence of a check
 * never does.
 */
function pickTemplate(templates, serviceKey, event) {
  const forEvent = (templates || []).filter(
    (t) => String(t.event || "") === String(event) && String(t.sid || ""));
  const exact = forEvent.filter((t) => String(t.service || "") === serviceKey);
  const any = forEvent.filter((t) => !t.service);
  const pool = exact.length ? exact : any;
  if (!pool.length) return null;
  const live = pool.find((t) => t.enabled !== false);
  if (!live) {
    return { blocked: true, name: String(pool[0].name || pool[0].id),
      why: "disabled in Admin → Vendor WA Templates" };
  }
  const bad = templateBlocked(live);
  if (bad) {
    return { blocked: true, name: String(live.name || live.id),
      why: bad.status === "missing"
        ? "its Content SID is not on this Twilio account"
        : `Meta rejected it — ${bad.reason || "no reason given"}` };
  }
  return { sid: String(live.sid), name: String(live.name || live.id) };
}

/**
 * One line per filled requirement, from the SAME builder the vendor
 * sheet row uses — so the message and the sheet can never disagree, and
 * the PII rule (no customer field ever) holds on both by construction.
 */
function requirementSummary(serviceKey, req, maxLen = 650,
  registryEntry = null) {
  const pairs = requirementPairs(serviceKey, req);
  const lines = Object.entries(pairs)
    .filter(([, v]) => String(v || "").trim() !== "")
    .map(([k, v]) => `${k}: ${v}`);
  // The submission deadline, when the admin configured one (the same
  // per-service reminderMinutes the fast-reminder engine works from) —
  // the vendor should know how long they have BEFORE the reminder
  // lands, not find out from the reminder.
  const e = registryEntry || {};
  const mins = Number(e.reminderMinutes || 0);
  if (e.reminderEnabled !== false && mins > 0) {
    lines.push(`Quote needed within: ${mins >= 60
      ? `${Math.round(mins / 60)} hour${mins >= 120 ? "s" : ""}`
      : `${mins} minutes`}`);
  }
  return clipLines(lines, maxLen);
}

/**
 * Join requirement lines to a length budget, cutting at FIELD
 * boundaries.
 *
 * Slicing the joined string at a character count is how a supplier ends
 * up reading "Check-out: 2026-09-0" — a truncated date is worse than an
 * absent one, because it looks like a fact. `requirementPairs` already
 * emits the fields in decision order (route and dates before baggage and
 * refundability), so dropping from the tail keeps what a supplier needs
 * to quote and loses what they can ask about.
 */
function clipLines(lines, maxLen) {
  const joined = lines.join("\n");
  if (joined.length <= maxLen) return joined;
  const kept = [];
  let used = 0;
  for (const line of lines) {
    // +1 for the separator, +1 for the ellipsis we are going to add.
    if (used + line.length + 2 > maxLen) break;
    kept.push(line);
    used += line.length + 1;
  }
  // Never return only an ellipsis: one truncated field still beats
  // nothing at all.
  if (!kept.length) return `${lines[0].slice(0, Math.max(1, maxLen - 1))}…`;
  return `${kept.join("\n")}\n…`;
}

/**
 * Meta will not accept a template parameter containing a newline, a tab,
 * or four or more consecutive spaces. Twilio surfaces the refusal as a
 * 400 from the Content API, which means the message is never created at
 * all — no SID, no delivery, and a vendor who is simply never told.
 *
 * `requirementSummary` is built for the FREE-FORM body, where newlines
 * are exactly right and every line is a requirement on its own row. Only
 * the template path has to be flattened, so only the template path is:
 * the same facts, joined with a separator that reads as a list on a
 * phone, and the free-form body keeps its real lines.
 */
function templateSafe(text) {
  return String(text || "")
    // Every newline flavour, including a lone \r — a CR with no LF slips
    // straight past a pattern that only looks for \n, and Meta rejects
    // it just the same.
    .replace(/\s*[\r\n]+\s*/g, " · ")
    .replace(/\t+/g, " ")
    .replace(/ {4,}/g, "   ")
    .trim();
}

/**
 * Meta's limit on a single template variable.
 *
 * Conservative on purpose: the documented cap is larger, and a message
 * that is refused for length is a message a supplier never receives.
 */
const MAX_VARIABLE_LEN = 900;

/**
 * Everything Meta will refuse, named.
 *
 * Checked BEFORE the Twilio call, because the alternative is a 400 whose
 * body says only "The Content Variables parameter is invalid" — true,
 * unactionable, and identical for six different causes. Returns [] when
 * the variables are sendable.
 */
function variableProblems(vars) {
  const out = [];
  for (const [n, raw] of Object.entries(vars || {})) {
    const v = String(raw ?? "");
    if (!v.trim()) {
      // An empty variable is not rejected by Meta, but it renders as a
      // gap in the middle of a sentence on the supplier's phone.
      out.push(`{{${n}}} is empty`);
      continue;
    }
    if (/[\r\n]/.test(v)) out.push(`{{${n}}} contains a newline`);
    if (/\t/.test(v)) out.push(`{{${n}}} contains a tab`);
    if (/ {4,}/.test(v)) out.push(`{{${n}}} contains 4+ consecutive spaces`);
    if (v.length > MAX_VARIABLE_LEN) {
      out.push(`{{${n}}} is ${v.length} characters, over the ` +
        `${MAX_VARIABLE_LEN} limit`);
    }
  }
  return out;
}

/**
 * The fixed {{n}} contract every approved vendor template is built on.
 *
 * ── ONE BUILDER, NO EXCEPTIONS ─────────────────────────────────────────
 *
 * The admin's Test button used to assemble these three values inline,
 * with a literal newline in {{3}}. So every Test returned Twilio 21656
 * while the real send path — which has always come through here, and has
 * always been flattened — worked. A test that does not exercise the code
 * it is testing is worse than no test: it reported a catastrophic
 * failure that was not happening, and could never have caught one that
 * was.
 *
 * Every caller uses this. `testWaTemplateVariables` below builds a
 * SAMPLE request and then comes straight back through here, so the Test
 * button and a live vendor message differ only in the data.
 *
 * Keys are strings "1"/"2"/"3" once JSON.stringify runs in twilio.js —
 * numeric object keys serialise as strings, which is exactly what the
 * Content API expects.
 */
function templateVariables(serviceKey, req, registryEntry) {
  return {
    1: templateSafe(req.number),
    2: templateSafe(serviceDisplayName(serviceKey, registryEntry)),
    3: templateSafe(
      requirementSummary(serviceKey, req, 650, registryEntry) ||
      String(req.title || "").slice(0, 300)),
  };
}

/**
 * A realistic sample request for any service, so the Test button can
 * exercise the SAME builder the real send uses.
 *
 * ── WHY THIS IS NOT A HARDCODED STRING ─────────────────────────────────
 *
 * The Test button used to send one fixed air-ticket sample, whatever
 * template it was testing. So a hotel supplier's template was only ever
 * proven against flight vocabulary, and six of the eight services were
 * never exercised at all. The sample values below are per service and
 * are fed through `requirementPairs` exactly like a live request, which
 * means a field added to a service's row builder shows up in its test
 * message with no change here.
 *
 * Deliberately contains NO name, phone or email — see the PII assertion
 * in the test suite. There is nowhere for one to enter: the builder only
 * reads a service's own requirement fields.
 */
const SAMPLE_DETAILS = {
  flight: { from: "Lahore", to: "Jeddah", tripType: "Round Trip",
    departDate: "2026-09-15", returnDate: "2026-09-25", adults: 2,
    children: 1, infants: 1, cabin: "Economy",
    preferredAirline: "Saudia", baggage: "30kg", refundable: "Yes" },
  hotel: { city: "Makkah", hotelName: "Swissotel Al Maqam",
    checkIn: "2026-09-15", checkOut: "2026-09-22", rooms: 2,
    roomType: "Quad", adults: 4, children: 1, mealPlan: "BB", stars: 5,
    maxDistance: "300m", specialRequests: "High floor, adjoining" },
  transport: { city: "Jeddah", route: "Jeddah Airport → Makkah",
    vehicleType: "GMC Yukon", pax: 6, travelDate: "2026-09-15",
    pickupTime: "14:00", days: 3, ziyarat: "Yes" },
  umrah: { departureCity: "Lahore", travelMonth: "Ramadan 2027",
    makkahNights: 7, madinahNights: 5, hotelCategory: "4-star",
    adults: 2, children: 2, visaIncluded: "Yes",
    transportIncluded: "Yes", mealPlan: "HB" },
  hajj: { year: "2027", packageTier: "Executive", pax: 2,
    makkahNights: 10, madinahNights: 8, minaCategory: "A",
    hotelCategory: "5-star", maktabPref: "Near Jamarat" },
  visa: { country: "Saudi Arabia", visaType: "Umrah",
    nationality: "Pakistani", pax: 4, entryType: "Single",
    duration: "30 days", urgency: "Normal", documentsReady: "Yes" },
  tour: { destination: "Istanbul", packageOrCustom: "Custom", nights: 6,
    startDate: "2026-10-10", adults: 2, children: 1,
    hotelCategory: "4-star", mealPlan: "BB", transfers: "Yes",
    sightseeing: "Bosphorus cruise", visaIncluded: "Yes" },
  groupTicket: { route: "Lahore → Jeddah", airline: "Saudia",
    travelDate: "2026-09-15", returnDate: "2026-09-30", seatsNeeded: 40,
    cabin: "Economy", fareType: "Group net fare", baggage: "30kg",
    depositTerms: "50% on booking", nameChangePolicy: "Free to 7 days",
    namesDeadline: "2026-09-08" },
};

/**
 * The {{n}} values a Test send should carry for a given service.
 *
 * Goes straight back through `templateVariables`, so a passing Test is
 * evidence about the real send path rather than about a second
 * implementation that happens to live next to it.
 */
function testTemplateVariables(serviceKey, registryEntry = null) {
  const key = SAMPLE_DETAILS[serviceKey] ? serviceKey : "flight";
  return templateVariables(key, {
    number: "MF-REQ-TEST-0000",
    details: SAMPLE_DETAILS[key],
  }, registryEntry);
}

/** Vendor WhatsApp events the admin can register templates for. */
const VENDOR_WA_EVENTS = [
  "newRequest", "reminder", "quoteReceived", "quoteApproved",
  "requestUpdated", "requestCancelled", "needBooking", "paymentReceived",
];

/**
 * The NEED BOOKING message (§5): make the reservation, send the
 * reference.
 *
 * Same PII contract as `vendorMessage` in the fan-out — no customer
 * name, phone, email or city, ever. It restates the requirement lines
 * from the SAME builder the sheet row uses, because a supplier asked to
 * book four days after they quoted should not have to scroll back
 * through a chat to find out what they are booking.
 *
 * The instruction is deliberately explicit about what comes back: a
 * booking reference written into their sheet row. "Please book" without
 * that produced a voice note saying "done", which is not a PNR.
 */
function needBookingMessage(ref, serviceName, summary, vendorName,
  extra = "") {
  return [
    "\u{1F4CB} *Booking required — MavensFly*",
    `Ref: ${ref}`,
    `Service: ${serviceName}`,
    "",
    "Your quotation has been selected and the client wants the " +
      "reservation held before payment.",
    summary,
    String(extra || "").trim(),
    "",
    "Please create the reservation and reply with the booking " +
      "reference (PNR / voucher no.) in your Google Sheet row against " +
      "this Request Number. Do NOT issue or charge anything yet — we " +
      "will confirm payment separately.",
    `— ${vendorName}`,
  ].filter((l) => l !== "").join("\n").slice(0, 1500);
}

/**
 * The INTERNAL quotation-received notification (§4/§5 of the pipeline
 * brief): everything the sheet row said, mobile-readable. This goes to
 * STAFF (outbox + internal WhatsApp) — the vendor's raw rate is
 * internal information and belongs here; it still never reaches a
 * customer, whose only document is the approval-time proforma.
 */
function quotationNotifyMessage(serviceName, ref, quote) {
  const q = quote || {};
  const line = (label, v) => {
    const s = String(v ?? "").trim();
    return s ? `${label}: ${s}` : "";
  };
  // The currency the pull converted with: the sheet's cell, else the
  // desk's pick or the supplier's usual currency (`currencyUsed`). A
  // blank one is not rupees (decision 8) — the desk has to pick it.
  const cur = String(q.currencyUsed || q.currency || "").trim();
  return [
    "\u{1F4E5} *Quote received — MavensFly*",
    line("Ref", ref),
    line("Service", serviceName),
    line("Vendor", q.vendorName || q.vendorId),
    line("Available", q.available === false ? "NO" : "yes"),
    q.rate ? line("Rate", cur ? `${cur} ${q.rate}`
      : `${q.rate} (currency not given, pick it on the desk)`) : "",
    q.ratePkr ? line("PKR (converted)", q.ratePkr) : "",
    line("Rate basis", q.rateBasis),
    line("Valid until", q.validity),
    line("Inclusions", q.inclusions),
    line("Exclusions", q.exclusions),
    line("Notes", q.notes),
    q.attachmentUrl ? "Attachment: yes (filed on the desk)" : "",
    "",
    "Review on the Procurement Desk to approve and quote the customer.",
  ].filter((l) => l !== "").join("\n").slice(0, 1500);
}

/**
 * §9 — the money has arrived, so the ticket can be.
 *
 * Deliberately blunt about two things a supplier gets wrong when this
 * message is vague: issue NOW (they have been holding, waiting for
 * exactly this), and put the issued document back on the SAME row —
 * because that is what our system reads, and a ticket that arrives on
 * WhatsApp is a ticket nobody can find in six weeks.
 *
 * Same PII contract as every vendor message: no customer name, phone,
 * email or city. The supplier already knows what they booked; they do
 * not need to know who for.
 */
function paymentReceivedMessage(ref, serviceName, bookingRef, vendorName,
  extra = "") {
  return [
    "\u{1F4B3} *Payment received — please issue*",
    `Ref: ${ref}`,
    `Service: ${serviceName}`,
    bookingRef ? `Your booking: ${bookingRef}` : "",
    "",
    "Payment has been received for this request. Please proceed with " +
      "issuing the confirmed booking now.",
    String(extra || "").trim(),
    "",
    "When issued, put the issued ticket/voucher in the SAME booking " +
      "columns on your sheet and tick 'Booking submitted' again. That " +
      "is what closes this request.",
    `— ${vendorName}`,
  ].filter((l) => l !== "").join("\n").slice(0, 1500);
}

module.exports = { loadVendorTemplates, pickTemplate, requirementSummary,
  templateVariables, templateSafe, variableProblems, clipLines,
  MAX_VARIABLE_LEN, testTemplateVariables, SAMPLE_DETAILS,
  quotationNotifyMessage,
  needBookingMessage, paymentReceivedMessage, VENDOR_WA_EVENTS };
