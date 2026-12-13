/**
 * Vendor fan-out: a customer request reaches the people who can quote it.
 *
 * ── WHAT WAS MISSING ────────────────────────────────────────────────────
 *
 * The site collected requests into four separate collections and then did
 * nothing with them:
 *
 *   inquiries      contact, trip planner, Umrah customizer, flight
 *                  inquiry, the assistant
 *   bookings       booking screen, visa application
 *   hotelRequests  hotel request, procurement service request
 *   reviews        share-your-journey
 *
 * `hotelVendors` documents have carried a `sheetUrl` field since the desk
 * was built, and nothing has ever read it — it is written by the admin
 * editor and never used again. `pushNotification()` is called from admin
 * actions, the Twilio setup screen and the sheet importer, and never once
 * when a customer submits anything. So: a request arrived, sat in
 * Firestore, and the only person who found out was whoever happened to
 * open the admin console.
 *
 * This closes that. On every new request, in any of those collections:
 *
 *   1. normalise it to one shape, whatever collection it came from
 *   2. resolve the vendors who supply that service
 *   3. append a row to each vendor's Google Sheet
 *   4. append the same row to the owner's master sheet
 *   5. WhatsApp each vendor, and raise an in-app notification for staff
 *   6. record exactly what happened, per vendor, so failures are visible
 *
 * ── WHY APPS SCRIPT AND NOT THE SHEETS API ─────────────────────────────
 *
 * Writing to a Sheet through the API needs a Google Cloud service account,
 * a JSON key living somewhere, and that key shared with — or the sheet
 * shared with — every vendor. For a travel agency handing sheets to a
 * dozen suppliers that is both a key-management problem and a support
 * problem.
 *
 * A Google Apps Script Web App bound to the sheet needs none of it. The
 * sheet's own owner deploys tool/sheets/mavensfly-sheet-endpoint.gs,
 * publishes it, and pastes the resulting URL into the vendor record. No
 * key, no Cloud project, no shared credential — and the vendor keeps
 * ownership of their own sheet, which is what makes it theirs to work in.
 *
 * The trade is that the URL is a bearer credential, so it is kept in
 * Firestore where only staff can read it, never sent to the client, and
 * the script checks a shared token before writing anything.
 *
 * ── DELIVERY GUARANTEES, HONESTLY ──────────────────────────────────────
 *
 * `retry: false`, matching deliverNotification. A retried fan-out would
 * re-append rows to a vendor's sheet, and a duplicated request is worse
 * for a supplier than a late one. Instead each attempt is recorded on the
 * source document under `fanout`, a second run is skipped by the guard at
 * the top, and anything that failed is visible in Admin → Requests rather
 * than being retried silently and invisibly.
 */

// No firebase-admin import, deliberately.
//
// The Firestore handle is passed in, and so are the two Twilio helpers.
// That is what lets this file be exercised without a Firebase project at
// all — tool/rules/fanout.test.mjs hands it a fake `db` and points the
// vendor endpoints at a real local HTTP server, so "does one demand
// actually reach every vendor's sheet" is answered by watching the
// requests arrive rather than by re-reading the code. An earlier draft
// required firebase-admin here out of habit, used it nowhere, and made
// the module impossible to run outside the deployed function.

/** Requests are distributed from these collections. */
const { queueStaffNotification } = require("./notify-outbox.js");
const { inQuietHours, quietHoursEndMs } = require("./notify-policy.js");
const { loadRegistry } = require("./service-registry.js");
const { loadVendorTemplates, pickTemplate, templateVariables,
  requirementSummary } = require("./wa-templates.js");
const { gatewayRow, missingRequiredFields, emptyRequirementPayload,
  routeOf: gwRouteOf } = require("./vendor-row.js");
const { count } = require("./read-meter.js");
const { phoneKeyOf } = require("./track.js");

const SOURCES = ["inquiries", "bookings", "hotelRequests"];

/**
 * Canonical service keys. Every form on the site labels its service
 * differently — "Umrah", "umrah-package", "Flights", "Air Ticket",
 * "hotel" — and vendors were keyed on a three-value field
 * (hotel|transport|flight) that predates most of those forms. Rather than
 * migrate either side, both are folded through this.
 */
const SERVICE_ALIASES = {
  // Order matters: more specific labels first. "Group Ticket" contains
  // "ticket", so if `flight` were checked before `groupTicket`, every
  // group-block request would be routed to the airfare vendors.
  groupTicket: ["group ticket", "groupticket", "group-tickets", "group"],
  hotel: ["hotel", "hotels", "accommodation", "room", "makkah", "madinah"],
  flight: ["flight", "flights", "air", "ticket", "tickets", "airline", "fare"],
  transport: ["transport", "transfer", "transfers", "bus", "car", "ziyarat"],
  umrah: ["umrah", "ziyarah", "pilgrimage", "package"],
  hajj: ["hajj"],
  visa: ["visa", "visas", "evisa"],
  tour: ["tour", "tours", "holiday", "leisure", "destination"],
};

/** Best-effort canonical key for a free-text service label. */
function serviceKey(raw) {
  const s = String(raw || "").toLowerCase().trim();
  if (!s) return "general";
  for (const [key, words] of Object.entries(SERVICE_ALIASES)) {
    if (words.some((w) => s.includes(w))) return key;
  }
  return "general";
}

/** Normalises "0300 1234567" / "3001234567" → "+923001234567". */
function normalizePhone(raw) {
  if (!raw) return null;
  let p = String(raw).replace(/[^\d+]/g, "");
  if (p.startsWith("00")) p = `+${p.slice(2)}`;
  if (p.startsWith("0")) p = `+92${p.slice(1)}`;
  if (!p.startsWith("+")) p = `+${p}`;
  return p.length >= 11 ? p : null;
}

/**
 * One shape, whatever collection it arrived in.
 *
 * `details` deliberately keeps every field the form captured rather than
 * a curated subset: the vendor quoting a 14-night Ramadan stay for six
 * people needs the numbers, and the next form to add a field should not
 * need this file edited to make that field reach them.
 */
// ── Contact details in customer free text ─────────────────────────────
//
// `notes` and `message` are the customer's own words, and the customer's
// own words routinely carry the customer's own number: "please call me
// on 0300-1234567", "reply to ahmed@gmail.com". The allowlist below lets
// those fields through because a bare inquiry is nothing BUT its
// message — and so, on the legacy /exec row, the owner's master sheet
// and the vendor WhatsApp, the message reached suppliers exactly as
// typed. The Gateway refuses such a row outright (pii_in_payload), which
// is the right answer for an operational column and the wrong one for a
// lead: refusing the whole inquiry because the customer signed off with
// their number leaves the lead reaching nobody.
//
// So free text is redacted ONCE, in normalise, before any channel reads
// it: emails, phone-length digit runs and the customer's own full name
// become bracketed placeholders. Dates, times, request references and
// attribution tokens are digit-heavy but are not contact details, and
// are protected first — the same exclusions the Gateway's pattern guard
// applies (appendRequest_ in mavensfly-gateway.gs), so a row this lets
// through is a row the Gateway accepts.
const CUSTOMER_FREE_TEXT = ["notes", "message", "specialRequests",
  "requirements", "remarks", "comments"];
const SAFE_DIGIT_TOKENS = [
  // BOUNDED on purpose. This was `[A-Z]{2,}(?:-[A-Z]+)*-`, which on a
  // long run of capitals — a base64 receipt is exactly that — matches
  // greedily, fails to find the `-`, and backtracks over every split.
  // Quadratic. Once every string on a document started passing through
  // the redactor rather than six named keys, normalising ONE booking
  // with a 200 KB receipt took 23 seconds. A reference prefix is a few
  // letters, so an upper bound costs nothing and removes the cliff.
  /\b[A-Z]{2,12}(?:-[A-Z]{1,12})*-\d{6,8}-\d{3,5}\b/g, // MF-REQ-20260812-0002
  /\d{4}-\d{2}-\d{2}(?:T[\d:.]+Z?)?/g, // an ISO date or datetime
  /\b\d{8}-\d{3,5}\b/g, // a bare reference tail
  /\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}/g, // 15/09/2026
  /\d{1,2}:\d{2}/g, // 18:30
  /\b[a-z_]{2,}=[^\s|&,;]+/gi, // utm_campaign=120210987654321
];
const EMAIL_RE = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g;

/**
 * Free text with the contact details taken out of it. Pure: the same
 * string and customer always give the same answer, which is what lets
 * the test rig assert the exact output.
 */
function redactContact(text, customer = {}) {
  let s = String(text === null || text === undefined ? "" : text);
  if (!s) return s;
  // Protected tokens are parked under placeholders that carry no digit,
  // so the phone pass below cannot see them, and restored at the end.
  const kept = [];
  const hold = (tok) => {
    kept.push(tok);
    return `\u0001${"k".repeat(kept.length)}\u0001`;
  };
  for (const re of SAFE_DIGIT_TOKENS) s = s.replace(re, hold);
  s = s.replace(EMAIL_RE, "[email removed]");
  s = s.replace(/\+?\d[\d\s().-]*\d/g, (run) =>
    run.replace(/[^0-9]/g, "").length >= 10 ? "[number removed]" : run);
  const name = String((customer || {}).name || "").trim();
  if (name.length > 3) {
    s = s.replace(
      new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "gi"),
      "[name removed]");
  }
  return s.replace(/\u0001(k+)\u0001/g, (_, ks) => kept[ks.length - 1]);
}

/**
 * The document as the vendor pipeline may read it.
 *
 * Every free-text field is redacted (one level of nesting too —
 * procurement documents carry a `details` map that requirementPairs
 * merges in), and an inquiry loses its `city`, because on an inquiry
 * that field is where the CUSTOMER lives: the contact forms call it
 * that. Procurement documents use `city` for the destination and keep
 * it. vendor-row.js makes the same deletion for the Gateway row; this
 * makes it for the legacy row, the destination column and the WhatsApp,
 * which used to publish it — tool/rules/fanout.test.mjs §8 records that
 * this exact leak already happened once.
 */
/**
 * Somebody ELSE's phone number or email, removed — the customer's own
 * left exactly where it was.
 *
 * That second half is the point, and it is not an oversight. This file
 * draws a line §18 and §18b of the rig both depend on:
 *
 *   • the customer's own words are REDACTED, never refused — a message
 *     ending "call me on 0321-1234567" is a normal inquiry, not an
 *     incident;
 *   • the customer's own number in an OPERATIONAL column is refused
 *     LOUDLY, because it means a field mapping is broken and a person
 *     has to go and fix it.
 *
 * leaksCustomer() is what makes the second half happen, and it can only
 * see what is still there. So this leaves the customer's own details
 * alone for that gate to find, and takes out everybody else's — the
 * companion, the relative, the friend whose number a customer types
 * into a field nobody classified as free text.
 */
function redactThirdParty(text, customer = {}) {
  let s = String(text === null || text === undefined ? "" : text);
  if (!s) return s;
  const ownDigits = String((customer || {}).phone || "")
    .replace(/[^0-9]/g, "").slice(-9);
  const ownEmail = String((customer || {}).email || "").toLowerCase();
  const kept = [];
  const hold = (tok) => {
    kept.push(tok);
    return `\u0001${"k".repeat(kept.length)}\u0001`;
  };
  for (const re of SAFE_DIGIT_TOKENS) s = s.replace(re, hold);
  s = s.replace(EMAIL_RE, (m) =>
    (ownEmail && m.toLowerCase() === ownEmail) ? m : "[email removed]");
  s = s.replace(/\+?\d[\d\s().-]*\d/g, (run) => {
    const digits = run.replace(/[^0-9]/g, "");
    if (digits.length < 10) return run;
    // The customer's own number stays, so the gate above can refuse a
    // bad mapping instead of quietly tidying it away.
    if (ownDigits.length >= 9 && digits.slice(-9) === ownDigits) return run;
    return "[number removed]";
  });
  return s.replace(/\u0001(k+)\u0001/g, (_, ks) => kept[ks.length - 1]);
}

/**
 * Does this text STILL carry a phone number or an email?
 *
 * Asked of the finished vendor message immediately before it is sent.
 * Defined as "redacting it would change it" rather than as a second
 * pattern of its own, because two rules meant to agree, written twice,
 * are two rules that will drift.
 */
function stillCarriesContact(text) {
  const raw = String(text === null || text === undefined ? "" : text);
  return !!raw && redactContact(raw, {}) !== raw;
}

function vendorDetails(d, customer, kind) {
  // ── WHY THIS IS NO LONGER A LIST OF SIX KEYS ─────────────────────
  //
  // It used to redact CUSTOMER_FREE_TEXT — notes, message,
  // specialRequests, requirements, remarks, comments — and hand every
  // other string through untouched. A customer types wherever the form
  // lets them: "Bosphorus cruise. Guide should call my wife Ayesha on
  // 0300 9998888" goes in `sightseeing`, which is not one of the six.
  //
  // What happened next is the part worth remembering. The Apps Script
  // has a PATTERN guard of its own, so it refused the ROW —
  // {"error":"pii_in_payload","column":"Sightseeing"} — while the
  // vendor WhatsApp, built from this same object a second later,
  // carried the number to every supplier, and as an approved template
  // variable when one is registered. The desk showed that refusal
  // directly beside `whatsapp: [{ok:true}]`. One channel refused, the
  // other delivered, and the operator was told only about the refusal.
  //
  // So every string is cleaned now, and the six keys keep their older,
  // stronger treatment: in free text the customer's OWN number goes
  // too, because that is prose and not an incident. Everywhere else a
  // third party's details are removed and the customer's own are left
  // for leaksCustomer() to refuse over — see redactThirdParty.
  const free = new Set(CUSTOMER_FREE_TEXT);
  // Only PLAIN objects and arrays are walked. A Date, a Firestore
  // Timestamp or a Buffer would be rebuilt as a bare {} by a naive
  // recursion, which silently destroys the value it was meant to guard.
  const isPlain = (v) => !!v && typeof v === "object" &&
    (Object.getPrototypeOf(v) === Object.prototype ||
      Object.getPrototypeOf(v) === null);
  // A data URI is a file, not prose. It carries no phone number a human
  // typed, it never reaches a supplier (VENDOR_FIELDS drops it — see
  // §8 of the rig, "a booking receipt must never reach a supplier"),
  // and scanning megabytes of base64 on every fan-out is work done for
  // nobody.
  const isBlob = (v) => v.length > 4096 || /^data:/i.test(v);
  const scrub = (o, key) => {
    if (typeof o === "string") {
      if (isBlob(o)) return o;
      return free.has(key)
        ? redactContact(o, customer)
        : redactThirdParty(o, customer);
    }
    if (Array.isArray(o)) return o.map((v) => scrub(v, key));
    if (isPlain(o)) {
      const out = {};
      for (const [k, v] of Object.entries(o)) out[k] = scrub(v, k);
      return out;
    }
    return o;
  };
  const out = scrub(d || {}, "");
  if (kind === "inquiry") delete out.city;
  return out;
}

/**
 * DEFECT D as ONE function: does any of these payloads carry the real
 * customer's phone, email or name?
 *
 * It used to be a block inside fanOut, and it inspected only the
 * Gateway row. Four payloads were built past it: the legacy /exec row,
 * the owner's master-sheet row (the same object), every row the SLA
 * escalation rebuilds for the backup panel, and every row the desk's
 * "repair" rewrites. A request the first wave refused with
 * pii_in_payload was therefore deliverable to a backup supplier an SLA
 * later, unchecked. One gate, called from all of them.
 *
 * The builders are tested never to reach an identity field, and the
 * Gateway pattern-refuses contact-shaped values — this is the layer in
 * between that knows the REAL name/phone/email and checks for THEM,
 * catching a future mapping edit the moment it runs. Each payload is
 * judged on its own: joining them would let digits from one row
 * complete a number begun in another.
 */
/**
 * WHICH field carries the customer's own contact details — "" when none.
 *
 * leaksCustomer answers yes or no, and a yes stops the fan-out dead.
 * The desk's only signal was a generic "delivery failed" badge, so an
 * operator could see that a request had not gone anywhere and had no
 * way to learn that the cause was a phone number the customer typed
 * into "Preferred hotel", let alone which field to edit before pressing
 * resend. The answer is on the document already; it just was not
 * written down.
 *
 * Reported from the request's own details, not from the row, because
 * the details key is the field an operator can actually go and edit.
 */
function customerFieldIn(req) {
  const c = (req && req.customer) || {};
  const phoneDigits = String(c.phone || "").replace(/[^0-9]/g, "").slice(-9);
  const email = String(c.email || "").toLowerCase();
  const name = String(c.name || "").toLowerCase().trim();
  const hit = (v) => {
    const text = String(v === null || v === undefined ? "" : v).toLowerCase();
    if (!text) return false;
    return (phoneDigits.length >= 9 &&
        text.replace(/[^0-9]/g, "").includes(phoneDigits)) ||
      (email.length > 5 && text.includes(email)) ||
      (name.length > 3 && text.includes(name));
  };
  // The fields that legitimately hold the customer's identity — they
  // are where req.customer is built FROM (see normalise), so of course
  // they match. They are not the leak, and naming one of them would
  // send an operator to edit the customer's own phone number.
  const IDENTITY = new Set(["customerName", "name", "fullName", "phone",
    "whatsapp", "mobile", "email", "altPhone", "contact"]);
  const details = (req && req.details) || {};
  for (const [k, v] of Object.entries(details)) {
    if (IDENTITY.has(k)) continue;
    if (typeof v === "string" && hit(v)) return k;
  }
  return "";
}

function leaksCustomer(req, ...payloads) {
  const c = (req && req.customer) || {};
  const phoneDigits = String(c.phone || "").replace(/[^0-9]/g, "")
    .slice(-9);
  const email = String(c.email || "").toLowerCase();
  const name = String(c.name || "").toLowerCase().trim();
  return payloads.filter(Boolean).some((p) => {
    const text = JSON.stringify(p).toLowerCase();
    return (phoneDigits.length >= 9 &&
        text.replace(/[^0-9]/g, "").includes(phoneDigits)) ||
      (email.length > 5 && text.includes(email)) ||
      (name.length > 3 && text.includes(name));
  });
}

/**
 * Operator-typed text bound for a supplier — the "extra instruction" on
 * a booking ask, the "what should they change" of a re-quote — judged
 * by the same two rules as a row: nothing that IS this customer's name,
 * number or email, and nothing that pattern-matches contact details.
 * Returns what was found, or "" when the text may go.
 *
 * Refusal, not redaction: the operator is at the keyboard and can
 * reword, and the natural move when a supplier asks "book it for whom?"
 * is to type the passenger's name and number into exactly this field.
 * A customer typing their own number into a form is not at any
 * keyboard we can answer, which is why THEIR text is redacted instead.
 */
function contactDetailsIn(text, customer = {}) {
  const s = String(text === null || text === undefined ? "" : text);
  if (!s.trim()) return "";
  if (leaksCustomer({ customer }, s)) {
    return "the customer's name, phone number or email";
  }
  if (redactContact(s, {}) !== s) return "a phone number or an email address";
  return "";
}

function normalise(collection, id, d) {
  const common = {
    id,
    collection,
    at: new Date().toISOString(),
    customer: {
      name: d.customerName || d.name || d.fullName || "",
      phone: d.phone || d.whatsapp || d.mobile || "",
      email: d.email || "",
      city: d.city || d.departureCity || "",
    },
    source: d.source || collection,
    campaign: d.campaign || "",
    // The campaign SLUG (marketingPages doc id), not the display tag.
    // Set only by requests submitted from a campaign landing page; its
    // presence is what diverts this request away from the normal
    // service panel. See loadCampaignRouting below.
    campaignId: d.campaignId || "",
  };
  // `details` keeps every field the form captured — see the docstring —
  // but it is what SUPPLIERS read, so the customer's free text is
  // redacted and an inquiry's home city is dropped before any branch
  // below can hand it on. Nothing else in this file reads the raw
  // document's free text.
  const details = vendorDetails(d, common.customer,
    collection === "hotelRequests" ? "procurement"
      : collection === "bookings" ? "booking" : "inquiry");

  if (collection === "hotelRequests") {
    return {
      ...common,
      kind: "procurement",
      number: d.requestRef || d.number || id,
      service: d.service || "hotel",
      title: [d.hotelName, d.city].filter(Boolean).join(" · "),
      details,
    };
  }
  if (collection === "bookings") {
    return {
      ...common,
      kind: "booking",
      number: d.requestRef || d.reference || d.number || id,
      service: d.service || d.packageTitle || "booking",
      title: d.packageTitle || d.service || "Booking",
      details,
    };
  }
  return {
    ...common,
    kind: "inquiry",
    // The MF-REQ- reference the customer was shown at submission. The
    // Firestore document id is the fallback for inquiries filed before
    // references existed — a vendor row with no reference is worse than
    // one with an opaque id, because nothing can be matched back to it.
    number: d.requestRef || id,
    service: d.service || "general",
    title: d.packageTitle || d.service || "Inquiry",
    details,
  };
}

/**
 * Fields a supplier needs in order to quote. An ALLOWLIST, deliberately.
 *
 * The first version was a denylist — everything on the document except
 * name/phone/email/city — which is the wrong default for data leaving the
 * company. A booking carries `receiptUrl`, and that is not a URL: it is a
 * base64 data URI of the customer's BANK TRANSFER RECEIPT
 * (booking_screen.dart builds `data:image/jpeg;base64,…` from the file
 * they attached). So every package booking and visa application posted a
 * scan of a customer's bank slip — account name, account number, amount —
 * into every enabled vendor's Google Sheet and the owner's master sheet.
 *
 * It would not even have arrived: Apps Script caps a cell at 50,000
 * characters, so a several-hundred-kilobyte data URI takes the row with
 * it. A privacy breach that also breaks the feature.
 *
 * A denylist fails open — every field added to any form in future is
 * published to third parties until someone remembers to exclude it. This
 * fails closed. `totalPkr` and `paymentMethod` are absent on purpose too:
 * what the customer paid MavensFly is not a supplier's business, and
 * showing it to the person quoting the cost is a negotiating own goal.
 */
// `budgetPkr` is deliberately absent: it sat here under the sentence
// above about money figures, unread today because no form captures a
// budget — and the day one does, the customer's stated budget must not
// start reaching the person quoting against it.
const VENDOR_FIELDS = [
  "service", "packageTitle", "country", "city", "hotelName",
  "checkIn", "checkOut", "nights", "rooms", "adults", "children",
  "travelers", "stars", "mealPlan", "maxDistance",
  "departureCity", "notes", "message", "preferredAirline", "tripType",
];

/** The row every sheet receives. Column order is the contract. */
function sheetRow(req) {
  const flat = [];
  for (const k of VENDOR_FIELDS) {
    const v = (req.details || {})[k];
    if (v === null || v === undefined || v === "") continue;
    // Capped as well as allowlisted: a free-text note is a field a
    // customer controls, and one pasted essay should not blow the cell
    // limit and drop the whole row.
    const text = typeof v === "object" ? JSON.stringify(v) : String(v);
    flat.push(`${k}: ${text.length > 300 ? `${text.slice(0, 300)}…` : text}`);
  }
  // ── NO CUSTOMER BLOCK. THIS IS THE POINT OF THIS FUNCTION. ────────────
  //
  // Owner directive, and the strongest line in the brief: "The vendor must
  // NOT receive customer name, phone, WhatsApp, email, personal
  // information, internal ID, or any unnecessary personal information."
  //
  // The first version of this row carried customerName, customerPhone,
  // customerEmail and customerCity as four dedicated columns, and the Apps
  // Script printed them under those headings. Every supplier who opened
  // their sheet had a working call list of MavensFly's customers — which
  // is the agency's whole book, handed to the people best placed to go
  // around it.
  //
  // A supplier needs to quote, and to quote they need the service, the
  // destination, the dates and the quantities. They do not need to know
  // who is travelling. Everything below is either operational or a
  // MavensFly reference; nothing identifies a person.
  //
  // `destination` comes from the REQUEST, not from the customer record —
  // where the traveller lives is not the vendor's business, where they are
  // going is.
  return {
    requestId: req.number,
    requestDate: req.at,
    serviceCategory: serviceKey(req.service),
    serviceType: req.service,
    destination: destinationOf(req),
    // §9's dedicated columns, so a supplier scans a row instead of
    // parsing a requirements blob. All derived from the request's
    // operational fields — nothing here identifies the customer.
    route: routeOf(req),
    travelDate: clipCell((req.details || {}).checkIn
      || (req.details || {}).travelDate || (req.details || {}).date || ""),
    passengers: passengersOf(req),
    tripType: clipCell((req.details || {}).tripType || ""),
    requirements: flat.join(" | "),
    // Left blank on purpose: these are the columns the VENDOR fills in.
    // A sheet that arrives with the answer columns already present is a
    // form; one without them is a notification the vendor has to reply to
    // somewhere else.
    availability: "",
    rate: "",
    currency: "",
    rateValidUntil: "",
    vendorNotes: "",
    vendorResponseDate: "",
    attachmentUrl: "",
    status: "AWAITING VENDOR RESPONSE",
  };
}

/**
 * Where the service is to be delivered — never where the customer lives.
 *
 * `normalise` puts `city` on the customer block because that is what the
 * inquiry forms call it, but for procurement the meaningful value is the
 * destination on the request itself: the hotel's city, the flight's route.
 */
/** "Lahore → Jeddah", from wherever the form put it. */
function routeOf(req) {
  const d = req.details || {};
  const c = String(d.city || "");
  // The generic forms store the route in `city` already arrow-joined.
  if (c.includes("→")) return clipCell(c);
  if (d.from && d.to) return clipCell(`${d.from} → ${d.to}`);
  return clipCell(d.route || "");
}

/** "2 adults, 1 child" — quantities only. */
function passengersOf(req) {
  const d = req.details || {};
  const parts = [];
  const n = (v) => Number(v) || 0;
  if (n(d.adults)) parts.push(`${n(d.adults)} adult${n(d.adults) === 1 ? "" : "s"}`);
  if (n(d.children)) parts.push(`${n(d.children)} child${n(d.children) === 1 ? "" : "ren"}`);
  if (n(d.infants)) parts.push(`${n(d.infants)} infant${n(d.infants) === 1 ? "" : "s"}`);
  if (!parts.length && n(d.pax)) parts.push(`${n(d.pax)} pax`);
  return parts.join(", ");
}

function clipCell(v) {
  return String(v === null || v === undefined ? "" : v).slice(0, 200);
}

function destinationOf(req) {
  const d = req.details || {};
  const key = serviceKey(req.service);
  // For anything that MOVES, the destination is the route — the flight
  // form stores "Flights" in `country` (a label, not a place), and that
  // literally shipped to suppliers as the destination column.
  if (["flight", "transport", "groupTicket"].includes(key)) {
    const r = gwRouteOf(d);
    if (r) return r;
  }
  const candidate = [d.destination, d.city, d.country, d.departureCity,
    req.title]
    .map((v) => String(v || "").trim())
    .find((v) => v && !/^flights?$/i.test(v));
  return candidate || "";
}

/**
 * POST a row to an Apps Script Web App.
 *
 * Apps Script answers a POST with a 302 to script.googleusercontent.com,
 * which fetch follows by default — so a 200 here means the script ran,
 * not merely that Google accepted the redirect. A 10s ceiling because a
 * slow vendor sheet must not hold up the other vendors' deliveries.
 */
async function appendToSheet(url, token, row) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 10000);
  try {
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ token, row }),
      redirect: "follow",
      signal: controller.signal,
    });
    const text = await res.text().catch(() => "");
    return {
      ok: res.ok && !/error/i.test(text.slice(0, 200)),
      status: res.status,
      body: text.slice(0, 200),
    };
  } catch (e) {
    return { ok: false, status: 0, body: String(e).slice(0, 200) };
  } finally {
    clearTimeout(timer);
  }
}

/** The WhatsApp a vendor receives. Short — they read it on a phone. */
function vendorMessage(req, vendorName, summary = "", replyMode = "") {
  // NO customer block. This used to send `req.customer.city` as
  // "From: …", and for an inquiry that field is the CUSTOMER'S OWN city,
  // not the destination — so the WhatsApp leaked exactly the thing the
  // sheet contract goes out of its way to withhold. The two paths carry
  // the same request and must withhold the same things; a supplier who
  // cannot see a customer in the sheet but can in the message has still
  // seen the customer.
  //
  // `summary` is the per-service requirement block (wa-templates
  // requirementSummary) — the same builder the sheet row uses, so the
  // message and the row can never disagree.
  return [
    "🧾 *New request — MavensFly*",
    `Ref: ${req.number}`,
    `Service: ${req.service}`,
    summary,
    !summary && req.title ? `Details: ${req.title}` : "",
    !summary && destinationOf(req) ? `Destination: ${destinationOf(req)}` : "",
    "",
    "Please update the quotation against this Request Number in your " +
      `assigned Google Sheet. — ${vendorName}`,
    // Reply-mode line (settings/integrations.vendorReplyMode): the
    // sheet is ALWAYS the official channel; this only tells the vendor
    // whether a chat reply is read at all.
    replyMode === "chat_allowed"
      ? "You may also reply here with questions — the Google Sheet " +
        "remains the official quotation record."
      : "Chat replies are not monitored — only the Google Sheet is.",
  ]
    .filter((l) => l !== "")
    .join("\n");
}

/**
 * Fan a request out to its vendors.
 *
 * Exported separately from the trigger registration so it can be called
 * for a replay from the admin console without a document write.
 */
/**
 * How old a request can be before suppliers stop being WhatsApped about
 * it. Six hours: comfortably longer than any real request takes to reach
 * this function, and far shorter than a backfill.
 */
const STALE_MS = 6 * 60 * 60 * 1000;

/** Was this document written just now, or is it history being loaded? */
function isBackfill(data, now) {
  if (data.fanout && data.fanout.done) return true;
  const at = Date.parse(data.createdAt || "");
  if (!Number.isFinite(at)) return false; // no date: assume it is real
  return now - at > STALE_MS;
}

/**
 * Posts a Gateway action and demands 2xx + {"ok":true} — anything else,
 * including a 200 carrying an error body, is a failed delivery with the
 * status and body recorded. Follows the 302 Apps Script answers with.
 */
async function postGatewayOnce(url, payload, timeoutMs = 15000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
      redirect: "follow",
      signal: controller.signal,
    });
    const text = await res.text().catch(() => "");
    let parsed = null;
    try { parsed = JSON.parse(text); } catch { /* not JSON */ }
    return {
      ok: res.ok && !!parsed && parsed.ok === true,
      status: res.status,
      body: text.slice(0, 200),
      parsed,
    };
  } catch (e) {
    return { ok: false, status: 0, body: String(e).slice(0, 200), parsed: null };
  } finally {
    clearTimeout(timer);
  }
}

/**
 * postGatewayOnce with transient-garbage retries. Measured live: ~1 in
 * 6 POSTs to script.google.com comes back as Google's HTML error page
 * AFTER the Apps Script has already run and written the row. That is
 * not a failed delivery — it is a lost response — and retrying is safe
 * precisely because appendRequest is idempotent on Request ID (a retry
 * updates the same row, never duplicates it).
 *
 * Only TRANSPORT garbage retries: no JSON in the body, a 5xx, or a
 * network error. A well-formed JSON error ("unauthorized",
 * "forbidden_sheet") is the Gateway's real answer and returns
 * immediately — retrying a definitive refusal just hammers it.
 */
/**
 * How long each Gateway action may take, and whether it may be retried.
 *
 * ── THE COIN FLIP, AND WHERE IT CAME FROM ─────────────────────────────
 *
 * Two consecutive `Sync tabs` presses on the SAME sheet, with the same
 * empty plan: the first died with "AbortError: This operation was
 * aborted" at about sixty seconds, the second succeeded at fifty.
 *
 * Both numbers are this function. Every action shared one 15s ceiling —
 * chosen so a slow vendor sheet could not hold up the other vendors'
 * deliveries, which is right for a delivery and hopeless for a
 * migration — and every failure was retried three times. 15 + 0.4 + 15 +
 * 0.8 + 15 is the sixty seconds, and the "failure" reported at the end
 * of it was three aborted attempts, not one refusal.
 *
 * The retry is the dangerous half. Aborting a fetch does not stop Apps
 * Script: the migration carries on writing to the sheet, and the retry
 * starts a SECOND one on top of it. Three overlapping migrations of one
 * tab is a far better explanation of a header above three emptied rows
 * than one slow migration ever was.
 *
 * So: a read may be retried, because running it twice costs nothing. A
 * write that CHANGES A SHEET'S SHAPE may not be retried after a timeout,
 * ever — we do not know whether it is still running, and starting
 * another one is the worst thing we could do with that uncertainty.
 */
const GATEWAY_ACTION_POLICY = {
  // The one that must NEVER be retried: it changes a tab's shape, and
  // after a timeout we do not know whether it is still running.
  syncVendorTabs: { timeoutMs: 300000, retries: 1 },
  // Read-only, but long. A retry is safe; two are plenty.
  planMigration: { timeoutMs: 180000, retries: 2 },
  // Safe to retry BECAUSE it adopts an existing sheet by title instead
  // of minting a second one — see createVendorSheet_ in the Gateway,
  // and sheetcreate.test.mjs, which exists because a retry-shaped bug
  // once left five orphaned spreadsheets in Drive.
  createVendorSheet: { timeoutMs: 120000, retries: 3 },
  // Reads: cheap to repeat, so the ordinary retry stands.
  verifyLayout: { timeoutMs: 90000, retries: 3 },
  listVendorSheets: { timeoutMs: 60000, retries: 3 },
  // A campaign leads sheet can be thousands of rows; the payload is
  // big but the operation is a pure read, so retrying is safe.
  readLeadsSheet: { timeoutMs: 60000, retries: 2 },
  // Central register writes: idempotent on Request Number, so retries
  // can never mint a second row. The dedupe scan grows with the sheet.
  appendCentralLead: { timeoutMs: 45000, retries: 3 },
  updateCentralLeads: { timeoutMs: 60000, retries: 2 },
  // The booking register. Retries are free here in the strongest
  // sense available: upsertBooking is keyed on Booking ID and there is
  // no append action at all, so a retry cannot produce a second row
  // even if the first attempt actually succeeded and the reply was
  // what got lost.
  upsertBooking: { timeoutMs: 60000, retries: 3 },
  createBookingSheet: { timeoutMs: 120000, retries: 2 },
  setBookingSheet: { timeoutMs: 90000, retries: 2 },
  refreshBookingSheet: { timeoutMs: 120000, retries: 2 },
  createCentralLeadsSheet: { timeoutMs: 90000, retries: 2 },
  setCentralLeadsSheet: { timeoutMs: 45000, retries: 2 },
  // A delivery. 15 s was tight even without a migration — executions
  // were observed completing in 2-15 s — and the first delivery to a
  // tab after a format change repaints it, which runs longer. Under
  // the v28 script lock a retry is harmless (idempotent on Request
  // ID, and it waits for the writer it would have overlapped), so the
  // count stays at three; only the wait grows.
  appendRequest: { timeoutMs: 30000, retries: 3 },
  readQuotes: { timeoutMs: 30000, retries: 3 },
  // Re-reads the attachment cell of named rows; filing an in-cell
  // image to Drive is the slow part, and repeats reuse the filed copy.
  readQuoteAttachments: { timeoutMs: 45000, retries: 2 },
  readBookings: { timeoutMs: 30000, retries: 3 },
  // ── Quotation web-app actions (functions/quotation-channel.js) ─────
  // The default policy ({timeoutMs: 15000, retries: 3}) must NEVER apply
  // here: a blind retry after a lost reply can mint a SECOND number.
  // `next` mints the number: NEVER retried — if the reply is lost the
  // job fails as number_state_unknown and the operator checks the
  // control tab before saving again (the 9-UNKNOWN-numbers lesson).
  next: { timeoutMs: 30000, retries: 1 },
  // `upsert` is keyed on the quotation number, so a retry re-saves the
  // same quotation instead of minting a second one.
  upsert: { timeoutMs: 60000, retries: 3 },
  // D-09: the PDF is rendered locally by the Dart client and stored
  // with `storePdf`. A re-store may duplicate the Drive file if the
  // first write landed and the reply was lost: no retry — the
  // Export-PDF button retries instead.
  storePdf: { timeoutMs: 120000, retries: 1 },
  pdf: { timeoutMs: 120000, retries: 1 },
  // Setting a status twice is the same end state.
  status: { timeoutMs: 30000, retries: 2 },
  // A lost reply + retry could mint a second MFLY-VCH- number, so
  // retries stay at 1 — but the WAIT must cover the script's PDF
  // render. bkIssueVoucher_ renders HTML -> PDF and writes it to
  // Drive before answering; that routinely outruns 30 s. Proven live
  // 2026-11-28: at 30 s the fetch aborted while the script kept
  // running and issued MFLY-VCH-2026-0016 — the backend reported
  // "reply lost" for a voucher that EXISTS. 180 s (render + Drive
  // write + sheet rows; storePdf's write-only path already gets
  // 120 s) stays well inside Apps Script's own execution ceiling.
  // A genuine loss past 180 s still surfaces as transport_lost ->
  // voucher_state_unknown, and is still never retried.
  voucher: { timeoutMs: 180000, retries: 1 },
  // Reads.
  bookings: { timeoutMs: 30000, retries: 3 },
  bookingUpdate: { timeoutMs: 30000, retries: 2 },
  activity: { timeoutMs: 30000, retries: 3 },
  ping: { timeoutMs: 15000, retries: 2 },
  // "Did that write land?" — it waits for the writer under the script
  // lock, so it is given as long as the writer itself.
  readRequest: { timeoutMs: 30000, retries: 3 },
};

/** The default: a delivery, which must never hold up another vendor. */
const GATEWAY_DEFAULT_POLICY = { timeoutMs: 15000, retries: 3 };

function gatewayPolicy(payload) {
  const action = payload && payload.action;
  return (action && GATEWAY_ACTION_POLICY[action]) || GATEWAY_DEFAULT_POLICY;
}

async function postGateway(url, payload, opts = {}) {
  const policy = { ...gatewayPolicy(payload), ...opts };
  const attempts = Math.max(1, policy.retries);
  let last = null;
  for (let attempt = 1; attempt <= attempts; attempt++) {
    last = await postGatewayOnce(url, payload, policy.timeoutMs);
    if (last.ok) return { ...last, attempts: attempt };
    // `transient: true` is the Gateway's own word for "try again": its
    // script lock was held by another write for longer than it waits
    // (v28). Nothing was applied, so a retry is exactly right.
    const transient = last.status === 0 || last.status >= 500 || !last.parsed ||
      (last.parsed && last.parsed.transient === true);
    if (!transient) return { ...last, attempts: attempt };
    if (attempt < attempts) {
      await new Promise((r) => setTimeout(r, 400 * attempt));
    }
  }
  return { ...last, attempts, timeoutMs: policy.timeoutMs };
}

const TIER_RANK = { preferred: 0, standard: 1, backup: 2 };

/**
 * A campaign's procurement identity, or null for a normal request.
 *
 * THE RULE THIS ENFORCES: a promotional campaign categorised as "air
 * ticket" must NOT reach the air-ticket vendor panel just because of
 * that category. A promo fare is a specific arrangement with specific
 * suppliers; broadcasting it to everyone leaks the campaign and burns
 * supplier goodwill. So the category and the routing are separate
 * decisions, and an unconfigured campaign routes to NOBODY — the
 * request is still saved and still visible on the desk, which is the
 * safe failure. Silence toward the customer is never acceptable;
 * silence toward vendors, until an admin has chosen them, is correct.
 *
 * Stored in `campaignRouting/{slug}`, NOT on the campaign page
 * document: that document is publicly readable by slug (the ad link
 * fetches it), so a supplier panel kept there would be world-readable —
 * exactly the commercial information campaign routing exists to
 * protect. Shape mirrors CampaignRouting in
 * lib/data/models/marketing_page.dart — keep the two in step.
 */
async function loadCampaignRouting(db, campaignId) {
  if (!campaignId) return null;
  try {
    const snap = count("fanout:campaign-routing",
      await db.collection("campaignRouting")
        .doc(String(campaignId)).get());
    const r = snap.data();
    // ── A MISSING ROUTING DOCUMENT IS "UNCONFIGURED", NOT "NOT A
    //    CAMPAIGN" ───────────────────────────────────────────────────
    //
    // This returned null, and null is consumed downstream as "an
    // ordinary service request": `if (campaign) {...} else
    // ({chosen: vendors} = selectVendors(all, key, cap))`. So a campaign
    // whose routing document did not exist had its request sent to the
    // ENTIRE service vendor panel — which is the one outcome
    // CampaignRoutingMode exists to prevent, in its own words: "a
    // promotional fare is a specific commercial arrangement with
    // specific suppliers, and blasting it to the whole ticketing panel
    // leaks the campaign and wastes supplier goodwill. So the category
    // and the routing are deliberately separate decisions, and routing
    // starts UNCONFIGURED."
    //
    // It also took the campaign's own-side routing with it:
    // `campaignLeadNotifications` returns [] on a null campaign, so a
    // lead from such a page announced itself to nobody and waited until
    // somebody happened to look. The seed created exactly this state —
    // it wrote the page and never the routing document.
    //
    // `mode: "none"` is the designed safe failure: stored, shown on the
    // desk, sent to no supplier, and reported with a named reason the
    // desk can act on. Silence was never the safe failure.
    //
    // null is still returned above when there is no campaignId at all,
    // which is the real "this is not a campaign request".
    if (!r || !r.mode) {
      return {
        campaignId: String(campaignId),
        name: "",
        serviceKey: "",
        leadDept: "",
        assignTo: [],
        notifyOnLead: true,
        mode: "none",
        vendorIds: [],
        sheetId: "",
        sheetTab: "",
        maxVendors: 0,
        slaHours: 0,
        sheetEnabled: true,
        waEnabled: true,
        marginPct: 0,
      };
    }
    return {
      campaignId: String(campaignId),
      // The campaign's DISPLAY name, or nothing.
      //
      // It used to fall back to the campaign id, which is a URL slug —
      // and this value is what ends up in the vendor sheet's "Service"
      // column. A supplier on MF-REQ-20260815-9543 was told the service
      // was "saudi-promo-tickets". A slug is an address, not a name; an
      // absent name is absent, and the service's own name is the right
      // answer for that column anyway.
      name: String(r.name || "").trim(),
      serviceKey: r.serviceKey || "flight",
      // Who works the LEAD, as opposed to who quotes it — see
      // campaignLeadFields below.
      leadDept: String(r.leadDept || "").trim(),
      assignTo: Array.isArray(r.assignTo) ? r.assignTo.map(String) : [],
      notifyOnLead: r.notifyOnLead !== false,
      mode: r.mode || "none",
      vendorIds: Array.isArray(r.vendorIds) ? r.vendorIds.map(String) : [],
      sheetId: r.sheetId || "",
      sheetTab: r.sheetTab || "",
      maxVendors: Number(r.maxVendors || 0),
      slaHours: Number(r.slaHours || 0),
      sheetEnabled: r.sheetEnabled !== false,
      waEnabled: r.waEnabled !== false,
      marginPct: Number(r.marginPct || 0),
    };
  } catch {
    // A campaign whose document cannot be read must not silently fall
    // back to the service panel — that is the exact accident this
    // whole mechanism exists to prevent. Treated as unconfigured.
    return { campaignId: String(campaignId), mode: "unreadable",
      vendorIds: [], serviceKey: "", sheetId: "", sheetEnabled: false,
      waEnabled: false,
      // A routing document we could not read tells us nothing about
      // who should work the lead, and guessing is worse than leaving
      // it in the department the service implies.
      leadDept: "", assignTo: [], notifyOnLead: false };
  }
}

/** Modes that consult the campaign's explicit vendor list. */
function campaignUsesExplicitVendors(mode) {
  return mode === "campaignVendors" || mode === "manualVendors";
}

/**
 * The vendors a CAMPAIGN request goes to: exactly the ones an admin
 * ticked, in the order they were ticked, capped. Tier, priority and
 * service matching are deliberately NOT consulted — the admin's
 * explicit choice is the whole selection, so an admin who picks a
 * backup-tier or differently-tagged supplier gets that supplier.
 */
function selectCampaignVendors(vendors, routing, cap) {
  const byId = new Map(vendors.map((v) => [String(v.id), v]));
  const chosen = [];
  for (const id of routing.vendorIds) {
    const v = byId.get(String(id));
    // An inactive or deleted vendor is skipped, never substituted.
    if (v && v.enabled !== false) chosen.push(v);
  }
  return { chosen: chosen.slice(0, cap), matched: chosen, reserves: [] };
}

/**
 * Which vendors this request goes to (§4.2): Active AND service matched
 * AND include-in-fan-out, ordered Preferred -> Standard by priority,
 * capped. Backup-tier vendors are held in reserve for the SLA escalation
 * — unless backups are ALL there is, in which case reserving them would
 * mean sending to nobody.
 */
function selectVendors(vendors, key, cap) {
  const matched = vendors.filter((v) => {
    if (v.includeInFanout === false) return false;
    // An ABSENT services field is a legacy record from before the chips
    // existed — general-purpose, receives everything (breaking those
    // would silently cut off every pre-migration supplier). An EMPTY
    // ARRAY is the admin having unticked every service — that vendor
    // matches nothing, and a request only they could have taken shows
    // NO VENDOR MATCHED rather than pretending to wait (§6 test 5).
    if (Array.isArray(v.services) && v.services.length === 0) return false;
    const list = Array.isArray(v.services) && v.services.length
      ? v.services
      : v.service
        ? [v.service]
        : [];
    if (!list.length) return true;
    return list.map((s) => serviceKey(s)).includes(key);
  });
  const rank = (v) => TIER_RANK[String(v.tier || "standard").toLowerCase()] ?? 1;
  const prio = (v) => (Number.isFinite(Number(v.priority)) ? Number(v.priority) : 99);
  const sorted = [...matched].sort((a, b) => rank(a) - rank(b) || prio(a) - prio(b));
  const front = sorted.filter((v) => rank(v) < 2);
  const chosen = (front.length ? front : sorted).slice(0, cap);
  return { chosen, matched, reserves: sorted.filter((v) => !chosen.includes(v)) };
}

/**
 * The Gateway's own reason for refusing, in plain words.
 *
 * Apps Script answers HTTP 200 for everything, including refusals, so
 * the status line carries no information and the reason lives in the
 * body. These are the refusals a human has to act on, translated once
 * here rather than guessed at in the admin.
 */
function gatewayReason(r) {
  const err = String((r && r.parsed && r.parsed.error) || "").trim();
  if (!err) {
    return r && r.status
      ? `the sheet endpoint answered HTTP ${r.status} and the row is not there`
      : "the sheet endpoint could not be reached";
  }
  const known = {
    pii_in_payload:
      "the Gateway refused the row because a field looked like customer " +
      "contact details" +
      (r.parsed.column ? ` (column "${r.parsed.column}")` : ""),
    forbidden_sheet:
      "this spreadsheet is not in the Vendors folder, so the Gateway " +
      "will not write to it — press \"Allow sheet\" on the vendor",
    unauthorized:
      "the Sheet Gateway token is wrong — rotate it in Settings",
    unknown_tab:
      "the vendor's sheet has no tab for this service — press " +
      "\"Sync tabs\" on the vendor",
  };
  return known[err] || `the Gateway refused the row: ${err}`;
}

/** Deliver one request row to one vendor — Gateway when the vendor has a
 *  sheetId and a Gateway is configured, legacy /exec otherwise. */
async function deliverToVendor(settings, entry, key, req, legacyRow, v, at,
  skipGatewaySheet = false, campaign = null) {
  const token = settings.sheetToken || "";
  // A campaign with its own spreadsheet collects EVERY selected
  // vendor's rows in that one book, instead of scattering them across
  // the vendors' normal sheets — the campaign desk then has a single
  // place to compare promo fares. Falls back to the vendor's own sheet
  // when the campaign has no book of its own.
  const campaignSheet = campaign && campaign.sheetId ? campaign.sheetId : "";
  const sheetId = campaignSheet || v.sheetId;
  if (sheetId && settings.gatewayUrl && !skipGatewaySheet) {
    const gr = gatewayRow(key, req, entry, at);
    if (gr) {
      let r = await postGateway(settings.gatewayUrl, {
        token, action: "appendRequest", sheetId,
        tab: (campaign && campaign.sheetTab) || gr.tab, row: gr.row,
      });
      // A transport-level failure (status 0: abort, timeout, connection
      // reset) does NOT mean the write failed — Apps Script executions
      // were observed Completing in 2-15s while the caller saw
      // AbortError, and the desk then showed DELIVERY FAILED for a row
      // that was sitting in the vendor's sheet. Before declaring
      // failure, ask the sheet: if the Request ID is there, the
      // delivery HAPPENED and is recorded as such.
      //
      // Widened from transport-only to EVERY unconfirmed outcome. The
      // Gateway answers HTTP 200 with an `{error: …}` body when it
      // refuses a write — a token problem, an unknown tab, a payload its
      // PII guard rejects. That is a 200 that wrote nothing, and reading
      // "ok" off the status code alone is how a request accepted by the
      // public page reached no supplier at all with a success message on
      // the customer's screen. Ask the sheet; it is the only authority
      // on whether a row exists.
      if (!r.ok) {
        const check = await postGateway(settings.gatewayUrl, {
          token, action: "readRequest", sheetId,
          tab: (campaign && campaign.sheetTab) || gr.tab,
          requestId: String(gr.row["Request ID"] || ""),
        });
        if (check.ok && check.parsed && check.parsed.found === true) {
          r = { ok: true, status: 200,
            parsed: { ok: true, row: check.parsed.row, verified: true },
            body: "verified against the sheet after an unclear response" };
        } else {
          // Confirmed absent. Carry the Gateway's OWN words — they name
          // the cause ("pii_in_payload", "forbidden_sheet",
          // "unknown_tab") where a status code cannot.
          r = { ...r, reason: gatewayReason(r),
            confirmedAbsent: check.ok === true };
        }
      }
      // The atomic switchover: every vendor with a sheet URL has a
      // DERIVED sheetId, so "has a sheetId" does not mean "migrated".
      // An unmigrated sheet answers forbidden_sheet — that is not a
      // failed delivery, it is a vendor still on the old path, and the
      // legacy /exec below must keep carrying them until allowSheet
      // flips this exact answer to ok. Any OTHER gateway outcome
      // (success, unauthorized, transport failure) is final.
      const unmigrated = r.parsed && r.parsed.error === "forbidden_sheet" &&
        (v.sheetWebhookUrl || "") !== "";
      if (!unmigrated) return { mode: "gateway", r };
    }
  }
  // DEPRECATED (2026-08-12): the per-vendor /exec path exists only for
  // vendors not yet migrated to the Gateway (forbidden_sheet above).
  // Once every vendor's sheetId is allowed and one delivery has been
  // verified end-to-end on the Gateway, clear their sheetWebhookUrl and
  // delete this branch — two live delivery paths is how a browser sync
  // and a server sync ended up hitting different scripts for the same
  // vendor. Do not let this note quietly become permanent.
  const url = v.sheetWebhookUrl || "";
  if (!url) return { mode: "none", r: null };
  const r = await appendToSheet(url, token, legacyRow);
  return { mode: "exec", r };
}

/**
 * Rewrite the sheet rows for one request, without telling anybody.
 *
 * ── WHY THIS IS NOT "JUST RESEND" ──────────────────────────────────────
 *
 * A resend re-runs the whole fan-out, which WhatsApps every supplier
 * again. When the only thing wrong is a cell — a Service column that
 * says "saudi-promo-tickets" because a campaign's display name defaulted
 * to its own URL slug — messaging four suppliers a second time to
 * correct a label is worse than the label.
 *
 * `appendRequest` is idempotent on Request ID and only the request block
 * is addressable from a payload, so this rewrites the grey columns in
 * place and cannot touch a quote a supplier has already typed.
 *
 * Returns what it actually did, per vendor, because "repaired" with no
 * detail is indistinguishable from "found nothing and said nothing".
 */
async function repairRequestRows(db, collection, id, at = Date.now()) {
  const snap = await db.collection(collection).doc(String(id)).get();
  const data = snap.data();
  if (!data) return { ok: false, error: "request not found" };
  const req = normalise(collection, id, data);
  const key = serviceKey(req.service);

  const settings = (await db.doc("settings/integrations").get()).data() || {};
  const registry = await loadRegistry(db);
  const campaign = await loadCampaignRouting(db, req.campaignId);
  const registryEntry = registry[key] || null;
  const entry = campaign
    ? { ...(registryEntry || {}),
      name: (registryEntry || {}).name, campaignName: campaign.name }
    : registryEntry;

  const gr = gatewayRow(key, req, entry, at);
  if (!gr) return { ok: false, error: `no row builder for service ${key}` };
  // The same gate the original send passed. A repair rewrites every
  // supplier's row from the document AS IT IS NOW, and a document
  // edited to carry the customer's name in an operational field must
  // be refused here exactly as the first send would refuse it — the
  // Gateway's own guard is pattern-based and cannot recognise a name.
  if (leaksCustomer(req, gr.row)) return { ok: false, error: "pii_in_payload" };

  // Only the vendors this request actually went to. Writing the row to
  // every vendor of the service would hand a request to suppliers who
  // were never sent it.
  const ledger = await db.collection("requestFanout")
    .doc(`${collection}_${id}`).get();
  const sent = (ledger.data() || {}).vendors || [];
  const ids = [...new Set(sent.map((v) => String(v.id || v.vendorId || ""))
    .filter(Boolean))];

  const results = [];
  for (const vid of ids) {
    let vs = await db.collection("vendors").doc(vid).get();
    if (!vs.exists) vs = await db.collection("hotelVendors").doc(vid).get();
    const v = vs.data();
    if (!v) { results.push({ vendor: vid, ok: false, error: "vendor gone" });
      continue; }
    const sheetId = (campaign && campaign.sheetId) || v.sheetId;
    if (!sheetId || !settings.gatewayUrl) {
      results.push({ vendor: vid, ok: false, error: "no Gateway sheet" });
      continue;
    }
    const r = await postGateway(settings.gatewayUrl, {
      token: settings.sheetToken || "", action: "appendRequest", sheetId,
      tab: (campaign && campaign.sheetTab) || gr.tab, row: gr.row,
    });
    results.push({ vendor: vid, ok: !!r.ok,
      ...(r.ok ? { fieldsChanged: (r.parsed || {}).fieldsChanged || [] }
        : { error: (r.parsed || {}).error || `HTTP ${r.status}` }) });
  }
  return { ok: true, reference: req.number, service: gr.row["Service"],
    campaign: gr.row["Campaign"], vendors: results };
}


/**
 * WHO WORKS THIS LEAD — the campaign's own answer, or nothing.
 *
 * Everything else campaign routing decides is about SUPPLIERS. This is
 * about our own people, and it is a separate decision: a Saudia promo
 * is quoted by ticketing vendors but its leads might be worked by the
 * Umrah desk, because that is who converts them.
 *
 * Applied HERE and nowhere else. The public form derives a department
 * from the service and writes it; this corrects it when the campaign
 * says otherwise. One authority, in the one place that can already
 * read `campaignRouting` — and staff email addresses never go near a
 * page an ad links to.
 *
 * Returns only the fields that would actually CHANGE. An update that
 * rewrites a value with itself is a write nobody needed, and on a
 * document whose own trigger is running it is a re-entry nobody wants.
 *
 * @returns {{dept?: string, assignedTo?: string}}
 */
function campaignLeadFields(campaign, data) {
  if (!campaign) return {};
  const out = {};
  const dept = String(campaign.leadDept || "").trim();
  if (dept && dept !== String(data.dept || "")) out.dept = dept;
  const owner = Array.isArray(campaign.assignTo) && campaign.assignTo.length
    ? String(campaign.assignTo[0] || "").trim().toLowerCase()
    : "";
  // An existing assignment is NEVER overwritten. Somebody on the desk
  // may have taken the lead deliberately, and a re-fanout (a retry, an
  // edit) must not hand their work to the campaign default.
  if (owner && !String(data.assignedTo || "").trim()) out.assignedTo = owner;
  return out;
}

/**
 * The in-app notification a new campaign lead raises, as batch ops.
 *
 * A campaign nobody is watching is how a paid click goes unanswered
 * until the next morning. Off with one switch, per campaign.
 *
 * The document id is DERIVED, not auto-generated: a re-fanout must
 * update the same notification rather than post a second one. Everyone
 * named in `assignTo` gets their own, plus one for the department when
 * nobody is named — a notification addressed to no one is read by no
 * one.
 */
function campaignLeadNotifications(db, campaign, req, data, collection, id) {
  if (!campaign || campaign.notifyOnLead === false) return [];
  const dept = String(campaign.leadDept || data.dept || "").trim();
  const to = (Array.isArray(campaign.assignTo) ? campaign.assignTo : [])
    .map((e) => String(e || "").trim().toLowerCase())
    .filter(Boolean);
  const targets = to.length ? to : [""];
  const name = String(data.customerName || data.name || "").trim();
  const at = new Date().toISOString();
  const body = {
    title: `New lead — ${campaign.name || campaign.campaignId}`,
    // The customer's NAME and the reference, never their number: a
    // notification is mirrored to the outbox for WhatsApp delivery, and
    // a phone number in a broadcast is a phone number in a group chat.
    body: [name, req.number].filter(Boolean).join(" · ") ||
      "A campaign landing page produced a lead.",
    type: "lead",
    dept,
    byEmail: "",
    at,
    readBy: [],
  };
  const ops = [];
  targets.forEach((toEmail, i) => {
    const key = `campaignlead_${collection}_${id}${i ? `_${i}` : ""}`;
    ops.push({ ref: db.collection("notifications").doc(key),
      set: { ...body, toEmail }, merge: true });
    ops.push({ ref: db.collection("notificationOutbox").doc(key),
      set: { ...body, toEmail, channels: ["push", "whatsapp"],
        delivered: false },
      merge: true });
  });
  return ops;
}

/**
 * The public tracking mirror says what the REQUEST says, not what a
 * browser said.
 *
 * `hotelRequestStatus/{number}` is created by the public form — the
 * rules let anyone create one — and request numbers are sequential:
 * MF-REQ-<day>-0001, 0002, 0003… So a stranger could pre-create
 * tomorrow's numbers carrying THEIR phoneKey. The real customer's own
 * write was then an update (staff-only) and failed silently, and every
 * later server write — the status, the tentative rate, the approved
 * ticket — merged into the stranger's document. The customer tracking
 * by phone found nothing; the stranger, tracking by theirs, read the
 * customer's price and flight.
 *
 * The fan-out is the first server-side touch every request gets, so it
 * makes the mirror agree with the request document it was built from.
 * Only the identity fields are written, only when they disagree — a
 * healthy request costs one read here — and a mirror the form never
 * managed to write is created, so phone tracking works for that
 * customer too. A rewrite is logged with the reference: it is either
 * the squat above or a form storing the key differently, and somebody
 * should know which.
 */
async function reconcileMirror(db, req, data, log) {
  if (req.kind !== "procurement" || !req.number) return;
  const ref = db.collection("hotelRequestStatus").doc(String(req.number));
  const phoneKey = phoneKeyOf(req.customer.phone);
  const city = String(data.city || "").trim();
  const hotel = String(data.hotelName || data.hotel || "").trim() || city;
  let cur = null;
  try {
    const snap = await ref.get();
    cur = snap && snap.exists ? (snap.data() || {}) : null;
  } catch {
    return; // a read failure must never hold up a delivery
  }
  if (cur && (!phoneKey || cur.phoneKey === phoneKey)) return;
  const patch = {
    ...(phoneKey ? { phoneKey } : {}),
    hotel, city,
    updatedAt: new Date().toISOString(),
  };
  if (!cur) patch.status = String(data.status || "newRequest");
  else if (log && log.warn) {
    log.warn("tracking mirror did not match its request — rewritten",
      { reference: req.number });
  }
  await ref.set(patch, { merge: true }).catch(() => {});
}

async function fanOut(db, collection, id, data, sendWhatsApp, twilioConfig, now, opts) {
  const manual = !!(opts && opts.manual);
  const at = Number.isFinite(now) ? now : Date.now();
  const req = normalise(collection, id, data);
  await reconcileMirror(db, req, data, opts && opts.log);
  const key = serviceKey(req.service);
  const row = sheetRow(req);

  const settings = count("fanout:settings",
    await db.doc("settings/integrations").get()).data() || {};
  const token = settings.sheetToken || "";
  const registry = await loadRegistry(db);
  // A campaign's routing REPLACES the service registry entry for every
  // downstream switch (sheet on/off, WhatsApp on/off, SLA, margin), so
  // one variable keeps feeding the rest of this function untouched.
  const campaign = await loadCampaignRouting(db, req.campaignId);
  const registryEntry = registry[key] || null;
  const entry = campaign
    ? {
      ...(registryEntry || {}),
      // Only override what the campaign actually specifies; a zero
      // means "inherit the service's value", never "no SLA".
      ...(campaign.slaHours > 0 ? { slaHours: campaign.slaHours } : {}),
      ...(campaign.marginPct ? { marginPct: campaign.marginPct } : {}),
      sheetEnabled: campaign.sheetEnabled,
      waEnabled: campaign.waEnabled,
      // NOT the campaign name: `entry.name` is what fills the sheet's
      // "Service" column, and a supplier quoting an air ticket needs to
      // read "Air tickets" there whether the request came from a
      // campaign landing page or the main site. The campaign is carried
      // alongside, in its own column, where it belongs.
      name: (registryEntry || {}).name,
      campaignName: campaign.name,
      // The slug, so an unnamed campaign still identifies itself on the
      // supplier's row rather than leaving the column blank.
      campaignId: campaign.campaignId,
    }
    : registryEntry;

  // ── Gates (§3a, §3c). A held request is recorded as held — visibly —
  // and released by the desk's manual send (fanoutRetry), which arrives
  // here with manual=true. Held is never silent: silence is the failure
  // mode this pipeline exists to remove.
  /**
   * Every outcome lands in the ledger, not just the ones that sent.
   *
   * `requestFanout/{collection}_{id}` is what the desk's Recent
   * distributions list reads, and what the Send-to-vendors dialog
   * watches to know the attempt finished. Until this helper existed the
   * held outcomes wrote only `fanout` on the request — so pressing Send
   * on a request with a disabled service, or one missing a required
   * field, produced a decision the desk could not see and a dialog that
   * span on "Delivering…" forever for something the server had already
   * declined to send.
   *
   * One writer, so a future outcome cannot forget.
   */
  const ledgerBody = (record) => ({
    ...record, collection, requestId: id, reference: req.number,
    service: req.service, customer: req.customer,
    ...(req.campaignId ? { campaignId: req.campaignId } : {}),
  });

  /**
   * An outcome is ONE round trip, and lands all-or-nothing.
   *
   * Every terminal path here used to `await` two to four independent
   * writes in sequence — the request's `fanout` field, sometimes its
   * `status`, sometimes the public status mirror, and the ledger — at
   * the very end of a submission the rest of this codebase works hard
   * to keep under a second. Sequential round trips to Firestore are the
   * slowest thing in that tail.
   *
   * Atomicity is the better half of the change. Independently-written
   * outcomes can disagree: the request saying SENT_TO_VENDORS while the
   * ledger has no entry (so the desk's dialog waits forever for an
   * attempt that finished), or a `fanout` field describing a delivery
   * the tracker never learned about. A batch cannot half-happen.
   *
   * The fallback keeps the OLD behaviour for the one case where the
   * difference matters: `update()` on a request document that has been
   * deleted mid-flight throws NOT_FOUND, and in a batch that would take
   * the ledger write down with it. Independently, the ledger still
   * lands — which is the record of what happened, and the more valuable
   * of the two. So a failed commit retries as separate writes rather
   * than being swallowed. (It also means a `db` without `batch()` — the
   * older rigs' fakes — degrades to exactly what it did before.)
   */
  /**
   * `ledger: false` records the outcome on the REQUEST without writing a
   * distribution row.
   *
   * Exactly one caller wants that: a register-only request never
   * attempted a distribution, so logging one — `0 delivered` — is a
   * record of something that did not happen. On production it made the
   * delivery log useless for its only real question, "which requests
   * failed to reach a vendor?", because a deliberate register-only
   * request and a genuine total failure were both `0 delivered`.
   *
   * The `fanout` field on the request is still written, and must be:
   * this trigger listens to the document it is writing and skips one
   * only once `fanout.done` is set. Dropping that would re-fire the
   * whole fan-out on itself.
   */
  const writeOutcome = async (record, extra = [],
    { ledger = true, notify = true } = {}) => {
    // The campaign's lead routing rides the SAME commit as `fanout`.
    //
    // Not a separate update: this trigger listens to the very document
    // it is writing, and the listener skips a document only once
    // `fanout.done` is set. A routing write that landed BEFORE that
    // flag would re-fire the whole fan-out on itself.
    const lead = campaignLeadFields(campaign, data);
    const ops = [
      { ref: db.collection(collection).doc(id),
        update: { fanout: record, ...lead } },
      ...extra,
      // `notify` is false for the CRM twin of a procurement request —
      // one paid click used to raise two "New lead" pings.
      ...(record.done && notify
        ? campaignLeadNotifications(db, campaign, req, data, collection, id)
        : []),
      ...(ledger
        ? [{ ref: db.collection("requestFanout").doc(`${collection}_${id}`),
            set: ledgerBody(record) }]
        : []),
    ];
    try {
      const batch = db.batch();
      for (const op of ops) {
        if (op.set) batch.set(op.ref, op.set, op.merge ? { merge: true } : {});
        else batch.update(op.ref, op.update);
      }
      await batch.commit();
    } catch {
      for (const op of ops) {
        await (op.set
          ? op.ref.set(op.set, op.merge ? { merge: true } : {})
          : op.ref.update(op.update)).catch(() => {});
      }
    }
    return record;
  };

  const hold = (why, extra) => writeOutcome({
    done: false, held: why, at: new Date(at).toISOString(),
    serviceKey: key, ...(extra || {}),
  });

  // ── The master register FIRST, whatever the vendor gates decide ──────
  // Every lead lands one row on "Mavens Fly — Central Leads" — held,
  // central-only, pipeline-off, campaign, any service. Idempotent on the
  // master Request Number, so retries and multi-destination sends never
  // mint a second row (§11). A CRM inquiry that mirrors a procurement
  // twin is skipped here for the same reason it is skipped from fan-out:
  // the twin carries the same number with the RICH payload, and whichever
  // row lands first owns it. Never blocking: a register failure is
  // recorded on the request, not allowed to break the submission.
  // "Has a requestRef" is not the same as "has a twin". Manual desk
  // leads and Excel imports stamp a reference onto the inquiry with no
  // hotelRequests document behind it — skipping those on the ref alone
  // is how manually-recorded leads (WhatsApp walk-ins, §7 of the
  // charter) never reached the register. Skip ONLY when the twin
  // actually exists; if the existence check itself fails, append —
  // the register is idempotent on the Request Number, so the worst
  // case of appending twice is no row at all, while the worst case of
  // skipping wrongly is a lead the company never sees.
  let mirrorsTwin = false;
  if (req.kind === "inquiry" && (data.requestRef || "")) {
    try {
      const twin = await db.collection("hotelRequests")
        .where("number", "==", String(data.requestRef))
        .limit(1).get();
      mirrorsTwin = !twin.empty;
    } catch { mirrorsTwin = false; }
  }
  if (!mirrorsTwin) {
    // eslint-disable-next-line global-require
    const { appendCentralLead } = require("./central-leads");
    // The campaign's routing override, applied to the ROW rather than
    // waited for.
    //
    // `centralRow` reads "Assigned Department" from `d.dept` and
    // "Assigned To" from `d.assignedTo` — both off the request document.
    // Those are rewritten by `campaignLeadFields`, but that write rides
    // the `fanout` commit in `writeOutcome`, which happens after this
    // append. So the register recorded the department the FORM implied
    // and never the one the campaign was configured with: an admin sets
    // "send Saudia promo leads to Ticketing", the request document duly
    // says ticketing, and the master sheet the desk actually works from
    // says something else.
    //
    // Reordering was the wrong fix. The comment above is load-bearing —
    // the register goes first precisely so a held, pipeline-off or
    // no-vendor campaign still lands a row, and moving the append below
    // the vendor gates would trade this defect for a worse one. The
    // override is already resolved here (`campaign` was loaded at the
    // top of fanOut), so the row can simply be built from it.
    const overrideNow = campaignLeadFields(campaign, data);
    const central = await appendCentralLead(settings, {
      ...req,
      details: { ...(req.details || {}), ...overrideNow },
    }, {
      documents: Number((data.passports || {}).count || 0),
    }, { postGateway });
    if (!central.skipped) {
      await db.collection(collection).doc(id).set({
        centralLead: central.ok
          ? { ok: true, at: new Date(at).toISOString() }
          : { error: central.error, at: new Date(at).toISOString() },
      }, { merge: true }).catch(() => {});
    }
  }

  // ── Lead destination (§3): the desk chose "Central Leads only" ───────
  // The register row above already landed; the request simply does not
  // go to any vendor. Recorded as a completed outcome, not a hold — the
  // operator asked for exactly this.
  if (((data.routing || {}).vendors || "auto") === "none") {
    return writeOutcome({
      done: true, at: new Date(at).toISOString(), serviceKey: key,
      vendors: [], delivered: 0, deliveryFailed: false,
      skipped: "central register only (lead destination)",
    }, [], { ledger: false });
  }

  if (settings.pipelineEnabled === false) {
    return hold("pipeline off");
  }
  if (entry && entry.enabled === false) {
    return hold(`service ${key} disabled`);
  }
  if (settings.autoFanout === false && !manual) {
    return hold("awaiting manual send");
  }
  if (entry) {
    const missing = missingRequiredFields(entry, req);
    if (missing.length) {
      return hold("missing required fields", { missing });
    }
  }

  // ── An inquiry that MIRRORS a procurement request must not fan out ────
  // The flight form writes two documents: the hotelRequests procurement
  // doc (full operational payload) and an inquiries CRM lead — both
  // carrying the same Request ID. Fanning out both raced: the bare lead
  // (whose PII rules strip even the city) landed an all-empty row that
  // update-in-place then used to CLOBBER the rich one. Seen live on
  // MF-REQ-20260812-0002 — a vendor opened a request with no route, no
  // dates, no pax. The procurement doc is the carrier; the lead is CRM.
  if (req.kind === "inquiry" && (data.requestRef || "")) {
    const twin = count("fanout:mirror-twin",
      await db.collection("hotelRequests")
        .where("number", "==", data.requestRef).limit(1).get());
    if (!twin.empty) {
      return writeOutcome({
        done: true, at: new Date(at).toISOString(), serviceKey: key,
        vendors: [], delivered: 0, deliveryFailed: false,
        skipped: "mirrored by procurement request",
      }, [], { notify: false });
    }
  }

  // ── An all-empty requirement payload FAILS, loudly (DEFECT 1) ─────────
  // If every service-specific column resolves to nothing, a supplier
  // would receive a request id, two timestamps and a service name — a
  // row with nothing to quote. Writing that and reporting success is how
  // the hollow-row defect survived to production.
  //
  // Two kinds of caller, two consequences:
  //  - procurement/booking documents carry structured fields BY DESIGN;
  //    all-empty means a mapping bug, so the delivery FAILS with a named
  //    error and the request is never marked SENT TO VENDORS.
  //  - a bare CRM inquiry (free-text message, no structured fields) is a
  //    legitimate lead: it still reaches suppliers by WhatsApp and the
  //    legacy row (both carry the message text) — but the GATEWAY append
  //    is skipped, because a hollow sheet row teaches vendors to ignore
  //    the sheet.
  let skipGatewaySheet = false;
  {
    const probe = gatewayRow(key, req, entry, at);
    // PII gate with the ACTUAL customer values (DEFECT D) — see
    // leaksCustomer. Over the Gateway row AND the legacy row: the
    // legacy row is what a not-yet-migrated supplier's /exec and the
    // owner's master sheet receive, and it carries the request's free
    // text, which the Gateway row does not. A service with no Gateway
    // tab (the "general" bucket) has only the legacy row, and used to
    // have no gate at all.
    if (leaksCustomer(req, probe && probe.row, row)) {
      // Name the field. "pii_in_payload" alone told the operator that
      // the request had gone nowhere and nothing about why, so the one
      // action that would fix it — edit that field, press resend — was
      // not discoverable from the desk.
      const piiField = customerFieldIn(req);
      return writeOutcome({ done: true, at: new Date(at).toISOString(),
        serviceKey: key, vendors: [], delivered: 0, deliveryFailed: true,
        error: "pii_in_payload",
        ...(piiField ? { piiField } : {}) });
    }
    if (probe && emptyRequirementPayload(key, probe.row)) {
      if (req.kind !== "inquiry") {
        return writeOutcome({ done: true, at: new Date(at).toISOString(),
          serviceKey: key, vendors: [], delivered: 0, deliveryFailed: true,
          error: "empty_requirement_payload" });
      }
      skipGatewaySheet = true;
    }
  }

  // ── Vendors for this service ──────────────────────────────────────────
  // `vendors` is the collection; `hotelVendors` is what it used to be
  // called. The fallback is not tidiness — it falls back only when
  // `vendors` is genuinely empty, so it can never distribute from both.
  let vendorCollection = "vendors";
  let vendorSnap = await db
    .collection(vendorCollection)
    .where("enabled", "==", true)
    .get();
  if (vendorSnap.empty) {
    vendorCollection = "hotelVendors";
    vendorSnap = await db
      .collection(vendorCollection)
      .where("enabled", "==", true)
      .get();
  }
  const all = vendorSnap.docs.map((d) => ({ id: d.id, ...d.data() }));
  const cap = (campaign && campaign.maxVendors > 0)
    ? campaign.maxVendors
    : (Number(settings.maxVendorsPerRequest) > 0
      ? Number(settings.maxVendorsPerRequest) : 5);

  // ── THE CAMPAIGN FORK ────────────────────────────────────────────────
  // A request that names a campaign is routed by that campaign's own
  // configuration, never by the service panel — unless the admin has
  // explicitly chosen "existing service vendors". An unconfigured
  // campaign selects nobody and falls into the NO VENDOR MATCHED state
  // below, which is exactly the visible, fixable outcome we want.
  let vendors;
  let reserves = [];
  if (campaign) {
    if (campaignUsesExplicitVendors(campaign.mode)) {
      ({ chosen: vendors } = selectCampaignVendors(all, campaign, cap));
    } else if (campaign.mode === "serviceVendors") {
      ({ chosen: vendors, reserves } = selectVendors(all, key, cap));
    } else {
      // "none" or an unreadable campaign document.
      vendors = [];
    }
  } else {
    ({ chosen: vendors, reserves } = selectVendors(all, key, cap));
  }

  // ── Zero vendors is a STATE, not a silence (§4.3) ─────────────────────
  // A request no vendor matches must never sit looking like "waiting" —
  // that identical-to-NEW hole is what hid request 0005. The desk shows
  // NO VENDOR MATCHED and the fix (configure a vendor, resend) is obvious.
  if (!vendors.length) {
    // Name the REASON. "No vendor matched" sends an admin hunting
    // through the vendor panel; "campaign routing is not configured"
    // points at the one screen that actually fixes it.
    const campaignReason = campaign
      ? (campaign.mode === "unreadable"
        ? `campaign ${campaign.campaignId}: routing could not be read`
        : campaign.mode === "none"
          ? `campaign ${campaign.campaignId}: vendor routing not configured`
          : campaignUsesExplicitVendors(campaign.mode)
            ? `campaign ${campaign.campaignId}: no active vendor selected`
            : null)
      : null;
    const record = { done: true, at: new Date(at).toISOString(),
      serviceKey: key, vendors: [], delivered: 0, deliveryFailed: false,
      noVendorMatched: true,
      ...(campaign ? { campaignId: campaign.campaignId } : {}),
      ...(campaignReason ? { campaignRouting: campaignReason } : {}) };
    // The status change and the public mirror ride the SAME commit as
    // the ledger. Previously the mirror could land while the ledger did
    // not, leaving a customer's tracker ahead of the desk's record of
    // why — the two disagreeing about the same request.
    const extra = [];
    if (req.kind === "procurement") {
      const current = String(data.status || "");
      if (["", "NEW", "received", "newRequest"].includes(current)) {
        extra.push({ ref: db.collection(collection).doc(id),
          update: { status: "NO_VENDOR_MATCHED" } });
        extra.push({ ref: db.collection("hotelRequestStatus").doc(req.number),
          set: { status: "NO_VENDOR_MATCHED",
            updatedAt: new Date().toISOString() },
          merge: true });
      }
    }
    return writeOutcome(record, extra);
  }

  // ── A SHARED BOOK HOLDS ONE ROW PER REQUEST ────────────────────────
  //
  // A campaign routed to its own spreadsheet delivers every chosen
  // supplier's row into that one book, on the same tab, under the same
  // Request ID — and appendRequest_ is idempotent on Request ID, so
  // the book keeps ONE row. Two suppliers ticked meant one yellow
  // quote block shared between them: whoever typed last won, the first
  // to tick Submitted had the row pulled and stamped, and the other's
  // price never reached the desk. The service tabs have no supplier
  // column, so nothing downstream could even say whose price it was.
  //
  // A book carries one supplier. With more than one chosen, each row
  // goes to its own supplier's sheet — every supplier is served — and
  // the ledger says why, so the desk is not left wondering why the
  // campaign book is empty. The routing panel refuses the shape going
  // forward; this is for routings saved before it did.
  let campaignForSheets = campaign;
  let campaignBookNote = "";
  if (campaign && campaign.sheetId && vendors.length > 1) {
    campaignBookNote = `campaign ${campaign.campaignId}: ${vendors.length} ` +
      "suppliers cannot share one book (it holds one row per request, so " +
      "only the last to type would be read) — each row went to its own " +
      "supplier's sheet";
    campaignForSheets = { ...campaign, sheetId: "", sheetTab: "" };
  }

  const deliveries = [];

  // ── Per-service pipeline switches (admin-configured, never code) ──────
  // The two integrations are INDEPENDENT by requirement: sheet off +
  // WhatsApp on must still notify every vendor, and vice versa. "Off" is
  // recorded per vendor as 'pipeline off' — a named admin decision,
  // visibly distinct from a failed delivery.
  const sheetOff = !!(entry && entry.sheetEnabled === false);
  const waOff = !!(entry && (entry.waEnabled === false ||
    entry.notifyNewRequest === false));

  // ── Vendor sheets ─────────────────────────────────────────────────────
  await Promise.all(
    vendors.map(async (v) => {
      if (sheetOff) {
        deliveries.push({ vendor: v.id, name: v.name || "", mode: "off",
          sheet: "pipeline off" });
        return;
      }
      const { mode, r } = await deliverToVendor(
        settings, entry, key, req, row, v, at, skipGatewaySheet,
        campaignForSheets);
      if (mode === "none") {
        deliveries.push({
          vendor: v.id, name: v.name || "", mode,
          sheet: "not configured",
        });
        return;
      }
      deliveries.push({
        vendor: v.id,
        name: v.name || "",
        mode,
        sheet: r.ok ? "ok" : `failed ${r.status}: ${r.body}`,
        httpStatus: r.status,
        // The Gateway's verbatim response, and a sentence a human can
        // act on. Both, because the verbatim body is the evidence and
        // the sentence is the instruction.
        body: r.body,
        ...(r.ok ? {} : { reason: r.reason || gatewayReason(r) }),
        ...(r.confirmedAbsent ? { confirmedAbsent: true } : {}),
      });
      // Written back to whichever collection they were READ from, so a
      // half-migrated system stamps the record the desk is showing.
      await db
        .collection(vendorCollection)
        .doc(v.id)
        .update({
          lastSyncAt: new Date().toISOString(),
          lastError: r.ok ? "" : `${r.status} ${r.body}`,
        })
        .catch(() => {});
    })
  );

  // ── The owner's master sheet: every request, every service ────────────
  // `null` when not configured — an optional integration being absent is
  // not an error, and printing "not configured" on every distribution
  // line taught people to ignore the lines that matter.
  let master = null;
  if (settings.masterSheetWebhook) {
    const r = await appendToSheet(settings.masterSheetWebhook, token, row);
    master = r.ok ? "ok" : `failed ${r.status}: ${r.body}`;
  }
  // ── WhatsApp to each vendor ───────────────────────────────────────────
  //
  // Not for a backfill. Importing an Excel file of 300 historical leads
  // creates 300 `inquiries` documents, each of which lands here — and
  // without this, every supplier's phone rings 300 times for enquiries
  // that were answered weeks ago. Both importers stamp `fanout.done` to
  // prevent exactly that, but a guard that lives only at the call sites
  // fails the day somebody adds a third import path and does not know to
  // stamp it. So the fan-out decides for itself.
  //
  // A backfilled request still gets its SHEET ROW: a supplier's sheet
  // gaining a row nobody expected is untidy, a supplier's phone ringing
  // three hundred times is a relationship.
  const backfill = isBackfill(data, at);
  const waResults = [];
  // Template resolution (database-driven, §1 of the vendor brief): an
  // ENABLED registered template sends as an approved Meta template
  // (ContentSid); a DISABLED match blocks the send with a named error
  // rather than sending an unapproved template; NO match keeps the
  // free-form body — the pre-template behaviour, unchanged.
  const waTemplates = await loadVendorTemplates(db);
  const tpl = pickTemplate(waTemplates, key, "newRequest");
  const tplVars = tpl && !tpl.blocked
    ? templateVariables(key, req, entry) : null;
  // A MISSING template is not the same as no problem. Free-form text is
  // delivered by WhatsApp only inside a 24-hour customer-service window
  // and dropped outside it, with no error returned — so every send made
  // without a template carries the fact, and the ledger records it
  // instead of reporting a clean delivery. See quote-outcome.js for the
  // same guard on the other four events.
  const uncovered = !tpl || !tpl.sid
    ? `No approved WhatsApp template for "newRequest" on ${key}. Sent ` +
      "as free-form text, which WhatsApp delivers ONLY if this vendor " +
      "messaged us in the last 24 hours. Register one in Admin → " +
      "Vendor WA Templates."
    : "";
  const reqSummary = requirementSummary(key, req, 650, entry);
  const replyMode = String(settings.vendorReplyMode || "sheet_only");
  if (backfill) {
    waResults.push({ ok: false, skipped: "backfill — not a new request" });
  } else if (waOff) {
    // Admin turned this service's WhatsApp pipeline (or its initial
    // notification) off. The sheet path above is untouched.
    waResults.push({ ok: false, skipped: "pipeline off (admin setting)" });
  } else if (tpl && tpl.blocked) {
    // The named guard state the audit brief demands: a registered
    // template that is pending Meta approval (kept disabled) blocks the
    // send VISIBLY — never a silent skip, never a freeform fallback for
    // a business-initiated message.
    waResults.push({ ok: false,
      error: `template_not_usable: WhatsApp template "${tpl.name}" ` +
        `cannot be sent — ${tpl.why || "it is disabled"}. Fix it, or ` +
        "register an active one, in Admin → Vendor WA Templates" });
  } else if (inQuietHours(settings, at)) {
    // Quiet hours (owner-configured, Pakistan time): the sheet row went
    // through above — the sheet does not beep — but the phone waits.
    // Each message is QUEUED with a release time instead of dropped, so
    // a 2 a.m. request still reaches every supplier at breakfast. The
    // deterministic id makes a retried fan-out re-queue nothing.
    const releaseAt = quietHoursEndMs(settings, at);
    for (const v of vendors) {
      if (v.notifyWhatsApp === false) continue;
      if (!normalizePhone(v.phone)) continue;
      await db
        .collection("vendorMessages")
        .doc(`newreq_${req.number}_${v.id}`)
        .set({
          vendorId: v.id,
          requestRef: req.number,
          kind: "newRequest",
          body: vendorMessage(req, v.name || "MavensFly", reqSummary,
            replyMode),
          ...(tplVars
            ? { contentSid: tpl.sid, contentVariables: tplVars }
            : {}),
          sent: false,
          sendAfter: new Date(releaseAt).toISOString(),
          at: new Date(at).toISOString(),
        })
        .catch(() => {});
      waResults.push({
        ok: false,
        queued: true,
        until: new Date(releaseAt).toISOString(),
      });
    }
  } else if (settings.notifyVendors !== false && vendors.length) {
    const { sid, token: tok, from } = await twilioConfig(db);
    if (sid && tok && from) {
      for (const v of vendors) {
        if (v.notifyWhatsApp === false) continue;
        const to = normalizePhone(v.phone);
        if (!to) continue;
        try {
          const body = vendorMessage(req, v.name || "MavensFly",
            reqSummary, replyMode);
          // Defence in depth, and the honest half of the story. The
          // details are cleaned upstream now, so this should never
          // fire — which is why it is here: if a future field reaches
          // the message without passing vendorDetails, the supplier
          // must not be the one who finds out. Recorded as a refusal
          // rather than an ok, because a ledger that says "sent" about
          // a message we held is the failure this pipeline exists to
          // stop.
          if (stillCarriesContact(body) ||
              (tplVars && stillCarriesContact(
                Object.values(tplVars).join(" ")))) {
            waResults.push({
              ok: false, vendor: v.id,
              refused: "contact details in the vendor message — held",
            });
            continue;
          }
          const sent = await sendWhatsApp(sid, tok, from, to, body,
            tplVars
              ? { contentSid: tpl.sid, contentVariables: tplVars }
              : {});
          waResults.push(uncovered
            ? { ...sent, uncoveredEvent: "newRequest", warning: uncovered }
            : sent);
        } catch (e) {
          waResults.push({ to, ok: false, error: String(e) });
        }
      }
    } else {
      waResults.push({ ok: false, error: "Twilio not configured" });
    }
  }

  // ── Staff notification, through the existing outbox ────────────────────
  // Reusing notificationOutbox rather than messaging staff from here: the
  // department routing, mute list, templates and verified-number rules all
  // already live in deliverNotification, and a second copy of that logic
  // would drift from the first.
  const deptFor = {
    hotel: "hotels", flight: "ticketing", transport: "transport",
    umrah: "umrah", hajj: "umrah", visa: "visas", tour: "tours",
    groupTicket: "groupTickets",
  };
  // Not when the campaign's own routing already told somebody: a
  // campaign request raised this AND campaignLeadNotifications, so the
  // department and the owner's number were WhatsApped twice per lead.
  if (!(campaign && campaign.notifyOnLead)) {
    await queueStaffNotification(db, {
      // Derived, so a re-fanout updates one notification instead of
      // posting a second copy of the same news.
      key: `request_${collection}_${id}`,
      title: `New ${req.service} request — ${req.number}`,
      // No name, phone or email: this goes to a whole department, and
      // a lead's contact details belong to whoever claims it.
      body: [
        req.title,
        "open Leads to claim it",
      ].filter(Boolean).join(" · "),
      // The catalogue row: a procurement document is a REQUEST
      // (request.new), a CRM inquiry a lead (lead.new). Both carried
      // type "lead" and no event, so "New customer request" was a
      // matrix row nothing ever raised. `type` stays "lead" for the
      // owner's existing mute list — the word it is written in.
      event: collection === "inquiries" ? "lead.new" : "request.new",
      type: "lead",
      dept: deptFor[key] || "sales",
      byEmail: "website",
    }).catch(() => {});
  }

  const delivered = deliveries.filter((d) => d.sheet === "ok").length;

  const result = {
    done: true,
    // The injected clock, not the wall clock. `queueReminders` measures
    // how long a supplier has been silent from exactly this field, so a
    // stamp that ignores `now` makes the two disagree — and a run where
    // the fan-out appears to happen after the reminder sweep reads as a
    // negative wait, which the scheduler discards as clock skew.
    at: new Date(Number.isFinite(now) ? now : Date.now()).toISOString(),
    serviceKey: key,
    vendors: deliveries,
    ...(campaignBookNote ? { campaignBook: campaignBookNote } : {}),
    delivered,
    // True when suppliers were matched and NONE of their sheets took the
    // row. "0 quotes" and "nothing was ever delivered" must be
    // distinguishable, on the record and in the UI. A sheet pipeline the
    // admin turned OFF is neither: nothing failed, nothing pretends.
    deliveryFailed: !sheetOff && vendors.length > 0 && delivered === 0,
    master,
    whatsapp: waResults,
  };

  // ── Status follows DELIVERY, not intention ────────────────────────────
  //
  // "Sent to vendors" is a claim about the world: a row landed in at
  // least one supplier's sheet and the endpoint said ok. Only this code
  // path knows whether that happened, so only this code path may write
  // that status. A request whose every delivery failed keeps its NEW
  // status and carries `fanout.deliveryFailed` instead — the desk shows
  // "delivery failed", never a badge for something that did not happen.
  // With the sheet pipeline OFF, the WhatsApp delivery IS the send —
  // status may advance on it, or the desk would show NEW forever for a
  // mode the admin chose on purpose.
  const waDelivered = waResults
    .filter((w) => w.ok === true || w.queued === true).length;
  const extra = [];
  if (req.kind === "procurement" &&
      (delivered > 0 || (sheetOff && waDelivered > 0))) {
    const current = String(data.status || "");
    if (["", "NEW", "received", "newRequest", "NO_VENDOR_MATCHED"]
      .includes(current)) {
      extra.push({ ref: db.collection(collection).doc(id),
        update: { status: "SENT_TO_VENDORS" } });
      extra.push({ ref: db.collection("hotelRequestStatus").doc(req.number),
        set: { status: "SENT_TO_VENDORS",
          updatedAt: new Date().toISOString() },
        merge: true });
    }
  }

  // Same single writer as every other outcome — see writeOutcome above.
  // The campaign id rides along so the desk can separate campaign
  // traffic from service traffic without re-reading the request.
  //
  // Four sequential round trips became one commit here: this is the end
  // of the submission path, where the customer is watching a spinner.
  return writeOutcome(result, extra);
}

/**
 * SLA escalation to Backup-tier vendors (§3b Tier).
 *
 * The initial fan-out holds backups in reserve. When a request's SLA has
 * passed with NO quote in hand, this sends the SAME row to the backup
 * vendors that were reserved — once (`fanout.escalated` marks it), and
 * idempotently (the Gateway updates in place on Request ID, so even a
 * re-run cannot duplicate). Called from the hourly cron.
 */
async function escalateToBackups(db, nowMs) {
  const at = Number.isFinite(nowMs) ? nowMs : Date.now();
  const settings = count("fanout:settings",
    await db.doc("settings/integrations").get()).data() || {};
  if (settings.pipelineEnabled === false) return { escalated: 0 };
  const registry = await loadRegistry(db);

  // By STATUS, same shape as queueReminders: the sweep only ever acts
  // on requests still waiting on suppliers, and reading the newest 100
  // regardless of state was 2,400 reads a day spent rediscovering that
  // most were closed. `in` is equality-like — automatic index, no
  // composite to deploy — and the in-loop status check below stays as
  // the second guard.
  const snap = await db.collection("hotelRequests")
    .where("status", "in", ["SENT_TO_VENDORS", "WAITING_FOR_RESPONSE"])
    .limit(100).get();
  let escalated = 0;
  // The enabled-vendor list does not change mid-run, but it was being
  // re-read INSIDE the loop below — up to a hundred identical reads
  // per hourly sweep. Read once, reuse for every request.
  let vendorsOnce = null;
  const enabledVendors = async () => {
    vendorsOnce ??= await db.collection("vendors")
      .where("enabled", "==", true).get();
    return vendorsOnce;
  };
  for (const doc of snap.docs) {
    const data = doc.data() || {};
    const f = data.fanout || {};
    if (!f.done || f.escalated || f.noVendorMatched) continue;
    // A CAMPAIGN request never escalates to the service's backup panel.
    // Escalation exists to widen the net when a service's chosen
    // suppliers go quiet — but a campaign's suppliers were picked by
    // hand precisely so the promo does NOT reach the wider panel.
    // Widening it automatically at the SLA would defeat the entire
    // point of campaign routing, silently, an hour later.
    if (data.campaignId) continue;
    if (!["SENT_TO_VENDORS", "WAITING_FOR_RESPONSE"]
      .includes(String(data.status || ""))) continue;
    const key = serviceKey(data.service || "hotel");
    const entry = registry[key];
    const slaMs = ((entry && entry.slaHours) || 24) * 3600000;
    const sentAt = Date.parse(f.at || data.createdAt || "");
    if (!Number.isFinite(sentAt) || at - sentAt < slaMs) continue;

    const ref = data.requestRef || data.number || doc.id;
    const quotes = await db.collection("hotelQuotes")
      .where("requestNumber", "==", ref).limit(1).get();
    if (!quotes.empty) continue; // quotes arrived — no escalation needed

    // The backups this service has that the first wave did not reach.
    let vendorSnap = await enabledVendors();
    if (vendorSnap.empty) {
      vendorSnap = await db.collection("hotelVendors")
        .where("enabled", "==", true).get();
    }
    const already = new Set((f.vendors || []).map((d) => d.vendor));
    const backups = vendorSnap.docs
      .map((d) => ({ id: d.id, ...d.data() }))
      .filter((v) =>
        String(v.tier || "").toLowerCase() === "backup" &&
        v.includeInFanout !== false && !already.has(v.id));
    const { chosen } = selectVendors(backups, key, 5);
    if (!chosen.length) {
      await doc.ref.update({ "fanout.escalated": true }).catch(() => {});
      continue;
    }

    const req = normalise("hotelRequests", doc.id, data);
    const legacyRow = sheetRow(req);
    // The gates the first wave passed, passed again: the document may
    // have been edited since, and a backup on the legacy /exec path
    // gets the free-text row the Gateway never sees. A refusal is
    // final for this request — the desk resends by hand once the
    // offending field is fixed, exactly as it would after the first
    // wave refused — and it is written into the delivery ledger the
    // desk already reads, as a refused line, not swallowed.
    const probe = gatewayRow(key, req, entry, at);
    const refused = leaksCustomer(req, probe && probe.row, legacyRow)
      ? "pii_in_payload"
      : probe && emptyRequirementPayload(key, probe.row)
        ? "empty_requirement_payload" : "";
    if (refused) {
      await doc.ref.update({
        "fanout.escalated": true,
        "fanout.vendors": [...(f.vendors || []), {
          vendor: "", name: "backup panel", mode: "refused",
          escalation: true, sheet: `failed: ${refused}`, body: refused,
        }],
      }).catch(() => {});
      continue;
    }
    const deliveries = [];
    for (const v of chosen) {
      const { mode, r } = await deliverToVendor(
        settings, entry, key, req, legacyRow, v, at);
      if (mode === "none") continue;
      deliveries.push({
        vendor: v.id, name: v.name || "", mode, escalation: true,
        sheet: r.ok ? "ok" : `failed ${r.status}: ${r.body}`,
        httpStatus: r.status, body: r.body,
      });
    }
    await doc.ref.update({
      "fanout.escalated": true,
      "fanout.vendors": [...(f.vendors || []), ...deliveries],
    }).catch(() => {});
    escalated += deliveries.filter((d) => d.sheet === "ok").length;
  }
  return { escalated };
}

module.exports = {
  GATEWAY_ACTION_POLICY,
  GATEWAY_DEFAULT_POLICY,
  repairRequestRows,
  SOURCES, fanOut, serviceKey, normalise, sheetRow, normalizePhone,
  campaignLeadFields, campaignLeadNotifications,
  isBackfill, STALE_MS, vendorMessage, selectVendors, postGateway,
  escalateToBackups, deliverToVendor,
  redactContact, redactThirdParty, leaksCustomer, customerFieldIn,
  contactDetailsIn,
  stillCarriesContact,
};
