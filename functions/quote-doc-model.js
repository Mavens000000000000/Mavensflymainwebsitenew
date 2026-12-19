/**
 * The service-aware quotation DOCUMENT MODEL — where the data loss ends.
 *
 * The old builder read ONLY the vendor-side AI ticket; a request with no
 * reviewed screenshot rendered a skeleton ("customer, service, total"),
 * throwing away everything the CUSTOMER's own structured submission
 * carried. This module assembles the full model from every source the
 * pipeline holds, most-specific wins:
 *
 *   1. the desk-reviewed vendor ticket (flight facts a human checked);
 *   2. the request's structured fields, through the SAME per-service
 *      builders the vendor sheets are filled from (vendor-row.js) — so
 *      the quotation can never know less than the vendor's sheet row;
 *   3. the selected quote's commercial facts (validity, baggage,
 *      inclusions, exclusions, notes).
 *
 * Output is a renderer-agnostic model: header, sections (kv | itinerary
 * | list), passenger mix, price context — one shape for PDF, email and
 * WhatsApp, per-service by construction and extensible by adding a
 * composer to SERVICE_COMPOSERS.
 *
 * Confidentiality is structural, unchanged: vendor identity, vendor
 * cost and margin have NO field in this model. `sanitiseQuote` clips
 * the quote to its customer-safe facts before anything else sees it.
 */

const { requirementPairs, serviceDisplayName } = require("./vendor-row.js");

const clip = (v, n = 200) =>
  v === null || v === undefined ? "" : String(v).slice(0, n).trim();

/**
 * The quote's CUSTOMER-SAFE facts — nothing else may enter the model.
 *
 * `notes` is deliberately NOT here. It is the supplier's free-text Notes
 * cell, copied off their sheet by the pull (vendor-pull.js, with "Incl:"
 * and "Excl:" folded in), and it was printed on the customer's PDF and
 * email under the heading "Notes from our team": "net rate, add your
 * margin", "Swissotel Al Maqam, Haram view" (the property the hotel
 * composer deliberately hides before payment), "call Ahmed 0501234567".
 * On an auto-sent request nobody saw it before the customer did. The
 * supplier's note belongs on the desk card and nowhere else.
 */
function sanitiseQuote(quote) {
  const q = quote || {};
  return {
    validity: clip(q.validity, 60),
    inclusions: clip(q.inclusions, 400),
    exclusions: clip(q.exclusions, 400),
    rateBasis: clip(q.rateBasis, 60),
  };
}

/** "Lahore → Jeddah" split into endpoints, tolerant of '-' and '→'. */
function splitRoute(s) {
  const m = String(s || "").split(/→|->/);
  if (m.length < 2) return null;
  return { from: clip(m[0], 40), to: clip(m[m.length - 1], 40) };
}

function pax(request) {
  const d = { ...(request.details || {}), ...request };
  const n = (v) => (Number.isFinite(Number(v)) && Number(v) > 0
    ? Number(v) : 0);
  // `adults` OR `pax` — the same fallback the sheet builders have always
  // had (vendor-row.js: `num(d.adults) || num(d.pax)`), which this model
  // never got. The desk intake writes `pax` for hotel ("Guests"), umrah
  // ("Pilgrims"), tour ("Travellers"), visa ("Applicants") and flight
  // ("Passengers"); only the public flight form writes `adults`. Reading
  // `adults` alone printed "Guests = 2 Children" for a 6-adult, 2-child
  // hotel request, and dropped the Passengers row from every desk-raised
  // flight quotation entirely.
  return { adults: n(d.adults) || n(d.pax), children: n(d.children),
    infants: n(d.infants) };
}

function paxLine(p) {
  return [
    p.adults ? `${p.adults} Adult${p.adults > 1 ? "s" : ""}` : "",
    p.children ? `${p.children} Child${p.children > 1 ? "ren" : ""}` : "",
    p.infants ? `${p.infants} Infant${p.infants > 1 ? "s" : ""}` : "",
  ].filter(Boolean).join("  ·  ");
}

/** Drop empty values; a premium document never shows a blank field. */
const kv = (pairs) => pairs.filter(([, v]) => clip(v) !== "");

/** The ticket reshaped into drawable segments (multi-city `segments`
 *  array wins; else outbound + return from the flat fields). */
function ticketSegments(ticket) {
  const t = ticket || {};
  if (Array.isArray(t.segments) && t.segments.length) {
    return t.segments.map((s) => ({ ...s }));
  }
  const segs = [];
  if (t.fromAirport || t.toAirport || t.airline) {
    segs.push({ from: t.fromAirport, to: t.toAirport,
      departDate: t.departDate, departTime: t.departTime,
      arriveDate: t.arriveDate, arriveTime: t.arriveTime,
      duration: t.duration, stops: t.stops, airline: t.airline,
      flightNumber: t.flightNumber, cabin: t.cabin, baggage: t.baggage });
  }
  if (t.returnDepartDate || t.returnAirline || t.returnFlightNumber) {
    segs.push({ from: t.toAirport, to: t.fromAirport,
      departDate: t.returnDepartDate, departTime: t.returnDepartTime,
      arriveDate: t.returnArriveDate, arriveTime: t.returnArriveTime,
      airline: t.returnAirline || t.airline,
      flightNumber: t.returnFlightNumber, cabin: t.cabin });
  }
  return segs;
}

// ── Per-service composers ────────────────────────────────────────────────
// Each returns [{title, kind, ...}]. `req` is the request document,
// `pairs` its sheet-vocabulary fields, `t` the reviewed ticket, `q` the
// sanitised quote. Add a composer here and a new service's quotation
// exists — the renderer needs nothing.

function composeFlight(req, pairs, t, q) {
  const sections = [];
  const p = pax(req);
  const routeText = pairs["Route (From → To)"] || req.city;
  const route = splitRoute(routeText);
  sections.push({ title: "Trip summary", kind: "kv", rows: kv([
    // A value with no arrow in it is a destination, not a route. The
    // fallback to `req.city` is what a single-city request leaves here,
    // and labelling "Jeddah" as a Route reads as a missing origin.
    [route ? "Route" : "Destination", routeText],
    ["Trip type", pairs["Trip type"]],
    ["Departure", t && t.departDate ? "" : pairs["Depart date"]],
    ["Return", t && t.returnDepartDate ? "" : pairs["Return date"]],
    ["Passengers", paxLine(p)],
    ["Cabin", (t && t.cabin) || pairs["Cabin"]],
    ["Preferred airline", t && t.airline ? "" : pairs["Preferred airline"]],
  ]) });
  // The itinerary: reviewed ticket wins; with none, an honest single
  // segment from the customer's own submission — route + date, no
  // invented times or flight numbers.
  const segs = ticketSegments(t);
  if (!segs.length && route) {
    segs.push({ from: route.from, to: route.to,
      departDate: pairs["Depart date"] });
    if (pairs["Return date"]) {
      segs.push({ from: route.to, to: route.from,
        departDate: pairs["Return date"] });
    }
  }
  if (segs.length) {
    sections.push({ title: "Flight itinerary", kind: "itinerary",
      segments: segs });
  }
  const conditions = kv([
    ["Baggage", (t && t.baggage) || pairs["Baggage"]],
    // The transit city the extraction saw ("via Dubai") — the stop
    // COUNT was drawn on the timeline while the airport a passenger
    // actually waits in was dropped on the floor.
    ["Transit", t && t.stopCities ? `via ${clip(t.stopCities, 80)}` : ""],
    ["Refundable", pairs["Refundable?"]],
    ["Fare seen valid until", q.validity],
    ["Fare basis", q.rateBasis],
    // Desk-reviewed, explicitly customer-visible ticket remarks.
    ["Ticket notes", t ? clip(t.notes, 200) : ""],
  ]);
  if (conditions.length) {
    sections.push({ title: "Baggage & fare conditions", kind: "kv",
      rows: conditions });
  }
  return sections;
}

/**
 * Group tickets are their own trade: a seat BLOCK with deposit and
 * name-list terms, not an individual fare. Until now this fell through
 * to the flight composer, which reads none of the group builder's
 * headers — seats, deposit terms, name-change policy and the names
 * deadline all existed in the data and never reached the document.
 */
function composeGroupTicket(req, pairs, t, q) {
  const sections = [];
  const route = splitRoute(pairs["Route"] || req.city);
  sections.push({ title: "Group fare summary", kind: "kv", rows: kv([
    ["Route", pairs["Route"] || req.city],
    ["Airline", (t && t.airline) || pairs["Airline"]],
    ["Departure", t && t.departDate ? "" : pairs["Depart date"]],
    ["Return", t && t.returnDepartDate ? "" : pairs["Return date"]],
    ["Seats", pairs["Seats"]],
    ["Cabin", (t && t.cabin) || pairs["Cabin"]],
  ]) });
  const segs = ticketSegments(t);
  if (!segs.length && route) {
    segs.push({ from: route.from, to: route.to,
      departDate: pairs["Depart date"] });
    if (pairs["Return date"]) {
      segs.push({ from: route.to, to: route.from,
        departDate: pairs["Return date"] });
    }
  }
  if (segs.length) {
    sections.push({ title: "Flight itinerary", kind: "itinerary",
      segments: segs });
  }
  const terms = kv([
    ["Baggage", (t && t.baggage) || pairs["Baggage"]],
    ["Deposit terms", pairs["Deposit terms"]],
    ["Name-change policy", pairs["Name-change policy"]],
    ["Names deadline", pairs["Names deadline"]],
    ["Fare valid until", q.validity],
    ["Fare basis", q.rateBasis],
  ]);
  if (terms.length) {
    sections.push({ title: "Group fare conditions", kind: "kv",
      rows: terms });
  }
  return sections;
}

/**
 * QA-16: the nights of a stay from its dates, by calendar date. A
 * same-day or reversed stay is 0 nights, said plainly, never an
 * invented 1 night. "" when either date is missing or unreadable.
 */
function stayNights(checkIn, checkOut) {
  const a = Date.parse(String(checkIn || ""));
  const b = Date.parse(String(checkOut || ""));
  if (!Number.isFinite(a) || !Number.isFinite(b)) return "";
  const n = Math.round((b - a) / 86400000);
  return n > 0 ? String(n)
    : "0 (the check-out date is not after the check-in date)";
}

function composeHotel(req, pairs, t, q) {
  const d = { ...(req.details || {}), ...req };
  const nights = pairs["Nights"] ||
    (d.checkIn && d.checkOut ? stayNights(d.checkIn, d.checkOut) : "");
  return [
    { title: "Stay summary", kind: "kv", rows: kv([
      ["City", pairs["City"]],
      // Deliberately NO hotel/property name: before payment it is the
      // supplier-identifying fact — a customer who learns which hotel
      // was chosen books with the hotel. Star category, city and dates
      // describe the stay without naming the property. (The rig pins
      // this: "no supplier is named".)
      ["Star category", pairs["Star rating"]],
      ["Check-in", pairs["Check-in"]],
      ["Check-out", pairs["Check-out"]],
      ["Nights", nights],
      ["Rooms", pairs["Rooms"]],
      ["Room type", pairs["Room type"]],
      ["Guests", paxLine(pax(req))],
      ["Meal plan", pairs["Meal plan"]],
      ["Distance", pairs["Distance from Haram"]],
      ["Rate basis", q.rateBasis],
      ["Valid until", q.validity],
    ]) },
  ];
}

/** Every other service: its full sheet vocabulary + quote facts. */
function composeGeneric(req, pairs, t, q) {
  return [
    { title: "Service details", kind: "kv", rows: kv([
      ...Object.entries(pairs),
      ["Travellers", paxLine(pax(req))],
      ["Rate basis", q.rateBasis],
      ["Valid until", q.validity],
    ]) },
  ];
}

function composeTransport(req, pairs, t, q) {
  return [
    { title: "Transfer details", kind: "kv", rows: kv([
      ["Route", pairs["Route"]],
      ["City / sector", pairs["City / Sector"]],
      ["Vehicle", pairs["Vehicle type"]],
      ["Pickup date", pairs["Pickup date"]],
      ["Pickup time", pairs["Pickup time"]],
      ["Days / transfers", pairs["Days"]],
      ["Ziyarat included", pairs["Ziyarat included?"]],
    ]) },
    { title: "Passengers", kind: "kv", rows: kv([
      ["Travellers", paxLine(pax(req)) || pairs["Pax"]],
      ["Rate basis", q.rateBasis],
      ["Valid until", q.validity],
    ]) },
  ];
}

function composeVisa(req, pairs, t, q) {
  return [
    { title: "Visa summary", kind: "kv", rows: kv([
      ["Country", pairs["Country"]],
      ["Visa type", pairs["Visa type"]],
      ["Entry type", pairs["Entry type"]],
      ["Stay duration", pairs["Stay duration"]],
      ["Processing", pairs["Processing speed"]],
    ]) },
    { title: "Applicants", kind: "kv", rows: kv([
      ["Applicants", pairs["Pax"] || paxLine(pax(req))],
      ["Nationality", pairs["Applicant nationality"]],
      ["Documents ready", pairs["Documents ready?"]],
      ["Rate basis", q.rateBasis],
      ["Valid until", q.validity],
    ]) },
  ];
}

/** The package tier as the operator typed it, never the hotel category
 *  echoed back. Empty when the only value available is already rendered
 *  as "Hotel category" two rows below. */
function umrahTier(req, pairs) {
  const d = { ...(req.details || {}), ...req };
  const typed = clip(d.packageTier || "", 60);
  if (typed) return typed;
  const sheet = pairs["Package tier"] || "";
  return sheet && sheet !== pairs["Hotel category"] ? sheet : "";
}

function composeUmrah(req, pairs, t, q) {
  const mk = Number(pairs["Nights Makkah"]) || 0;
  const md = Number(pairs["Nights Madinah"]) || 0;
  return [
    { title: "Package overview", kind: "kv", rows: kv([
      ["Departure city", pairs["Departure city"]],
      ["Travel dates", pairs["Travel dates"] || pairs["Season / Year"]],
      // The Umrah sheet tab has no "Package tier" column — its builder
      // folds packageTier into "Hotel category" (vendor-row.js). Falling
      // back to that column printed the SAME value twice on one page and
      // lost the tier the operator actually typed. Read the intake field
      // directly; fall back only when it differs from the category.
      ["Package tier", umrahTier(req, pairs)],
      ["Travellers", paxLine(pax(req)) || pairs["Pax"]],
    ]) },
    { title: "Makkah & Madinah stay", kind: "kv", rows: kv([
      ["Nights in Makkah", pairs["Nights Makkah"]],
      ["Nights in Madinah", pairs["Nights Madinah"]],
      ["Total nights", mk + md > 0 ? String(mk + md) : ""],
      ["Hotel category", pairs["Hotel category"]],
      ["Meal plan", pairs["Meal plan"]],
      ["Mina/Arafat category", pairs["Mina/Arafat category"]],
      ["Maktab", pairs["Maktab preference"]],
    ]) },
    { title: "Package includes", kind: "kv", rows: kv([
      ["Visa", pairs["Visa needed?"]],
      ["Transport", pairs["Transport needed?"]],
      ["Rate basis", q.rateBasis],
      ["Valid until", q.validity],
    ]) },
  ];
}

function composeTour(req, pairs, t, q) {
  return [
    { title: "Tour overview", kind: "kv", rows: kv([
      ["Destination", pairs["Destination(s)"]],
      ["Travel dates", pairs["Travel dates"]],
      ["Nights", pairs["Nights"]],
      ["Travellers", paxLine(pax(req))],
      ["Hotel category", pairs["Hotel category"]],
    ]) },
    { title: "Experience", kind: "kv", rows: kv([
      ["Meals", pairs["Meals"]],
      ["Transfers", pairs["Transfers"]],
      ["Sightseeing", pairs["Sightseeing"]],
      ["Visa included", pairs["Visa included?"]],
      ["Rate basis", q.rateBasis],
      ["Valid until", q.validity],
    ]) },
  ];
}

const SERVICE_COMPOSERS = {
  flight: composeFlight,
  groupTicket: composeGroupTicket,
  hotel: composeHotel,
  transport: composeTransport,
  visa: composeVisa,
  umrah: composeUmrah,
  hajj: composeUmrah,
  tour: composeTour,
};

/**
 * §8 — the confirmed booking, on the customer's document.
 *
 * Once a supplier has filed a reservation or an issued ticket and §7 has
 * read it, the document should stop describing what we PROPOSE and start
 * describing what EXISTS: the PNR, the flight the customer is actually
 * on, the hotel's confirmation number, the check-in that was booked.
 * Until this, the extraction sat on the request and the customer's
 * document still read like a quotation, so the desk retyped the details
 * into an email — which is where wrong PNRs come from.
 *
 * Service-shaped, like everything else that renders per service. Reads
 * only from the extracted map, so a field the AI could not read is
 * simply absent rather than blank or guessed.
 *
 * NOTHING PRICED. The *Seen amounts an extractor copies off a supplier's
 * document are a supplier's numbers; the customer's total comes from the
 * selling chain and nowhere else. There is no branch here that can put
 * one on a customer document.
 */
/**
 * The booking a customer document should describe, from the request.
 *
 * The ISSUED document wins over the reservation when both exist — one
 * is what was held, the other is what was bought — and only a reading
 * that actually produced fields is used. A `needs_review` extraction is
 * still shown: a half-read voucher with a confirmation number on it is
 * better than a document that pretends there is no booking, and the
 * desk sees the review flag on its own screen.
 */
function bookingFromRequest(request) {
  const r = request || {};
  const issued = r.issuedDocument || null;
  const held = r.vendorBooking || null;
  const pick = (issued && (issued.extracted || issued.reference))
    ? { ...issued, issued: true } : held;
  if (!pick) return null;
  const hasFields = pick.extracted &&
    Object.values(pick.extracted).some((v) => v !== null && v !== "");
  if (!hasFields && !pick.bookingRef && !pick.reference) return null;
  return pick;
}

/**
 * `paid` — the request has reached CONFIRMED (the customer paid). A hold
 * happens BEFORE payment by design (the pull's own staff note: "Confirm
 * payment before asking them to issue"), and the moment the AI read the
 * hold this section announced "Your confirmed booking" with the hotel's
 * name and confirmation number on a quotation the customer already
 * held, while the tracker for the same request said "Awaiting Your
 * Payment" and the stay summary two sections lower still hid the hotel
 * "before payment". A hold before payment is a reservation held, says
 * so, and names no property; the issued document, or payment, confirms.
 */
function bookingSection(key, booking, paid = false) {
  const b = booking || {};
  const f = b.extracted || {};
  const settled = b.issued === true || paid === true;
  const reference = clip(b.bookingRef || b.reference ||
    f.confirmationNumber || f.pnr || "", 60);
  const row = (label, v) => {
    const s = clip(v, 120);
    return s ? [label, s] : null;
  };
  let rows;
  switch (String(key)) {
    case "flight":
    case "groupTicket":
      rows = [
        row("Booking reference", f.pnr || reference),
        row("Airline", f.airline),
        row("Flight", f.flightNumber),
        row("Route", f.fromAirport && f.toAirport
          ? `${f.fromAirport} → ${f.toAirport}` : null),
        row("Departs", [f.departDate, f.departTime].filter(Boolean).join(" ")),
        row("Arrives", [f.arriveDate, f.arriveTime].filter(Boolean).join(" ")),
        row("Cabin", f.cabin),
        row("Baggage", f.baggage),
        row("Passengers", f.passengerNames),
        row("Ticket status", f.ticketStatus),
      ];
      break;
    case "hotel":
      rows = [
        row("Confirmation number", f.confirmationNumber || reference),
        row("Hotel", settled ? f.hotelName : null),
        row("City", f.city),
        row("Check-in", f.checkIn),
        row("Check-out", f.checkOut),
        row("Nights", f.nights),
        row("Rooms", f.rooms),
        row("Room type", f.roomType),
        row("Meal plan", f.mealPlan),
        row("Cancellation", f.cancellationDeadline || f.cancellationPolicy),
      ];
      break;
    case "transport":
      rows = [
        row("Confirmation number", f.confirmationNumber || reference),
        row("Vehicle", f.vehicle),
        row("Route", f.route),
        row("Pick-up", [f.serviceDate, f.pickupTime].filter(Boolean).join(" ")),
        row("From", f.pickupPoint),
        row("To", f.dropoffPoint),
        row("Passengers", f.passengerCount),
      ];
      break;
    case "visa":
      rows = [
        row("Reference", f.confirmationNumber || reference),
        row("Country", f.country),
        row("Visa type", f.visaType),
        row("Entry type", f.entryType),
        row("Valid from", f.validFrom),
        row("Valid until", f.validUntil),
        row("Stay", f.stayDuration),
        row("Status", f.applicationStatus),
      ];
      break;
    case "umrah":
    case "hajj":
      rows = [
        row("Confirmation number", f.confirmationNumber || reference),
        row("Package", f.packageName),
        row("Makkah hotel", f.makkahHotel),
        row("Makkah stay", f.makkahCheckIn && f.makkahCheckOut
          ? `${f.makkahCheckIn} → ${f.makkahCheckOut}` : null),
        row("Madinah hotel", f.madinahHotel),
        row("Madinah stay", f.madinahCheckIn && f.madinahCheckOut
          ? `${f.madinahCheckIn} → ${f.madinahCheckOut}` : null),
        row("Room type", f.roomType),
        row("Meal plan", f.mealPlan),
      ];
      break;
    case "tour":
      rows = [
        row("Confirmation number", f.confirmationNumber || reference),
        row("Package", f.packageName),
        row("Destinations", f.destinations),
        row("Dates", f.startDate && f.endDate
          ? `${f.startDate} → ${f.endDate}` : f.startDate),
        row("Hotels", f.hotels),
      ];
      break;
    default:
      rows = [
        row("Confirmation number", f.confirmationNumber || reference),
        row("Service", f.serviceDescription),
        row("Date", f.serviceDate),
      ];
  }
  rows = rows.filter(Boolean);
  if (!rows.length) return null;
  return {
    title: b.issued ? "Your issued booking"
      : paid ? "Your confirmed booking"
      : "Reservation held — pending payment",
    kind: "kv",
    rows,
  };
}

/**
 * The full model. `serviceKey` is the registry key; `registryEntry`
 * names the service for display. All params but request+rate optional.
 */
function buildDocModel(request, ratePkr,
  { serviceKey = "", ticket = null, quote = null,
    registryEntry = null, registry = null, booking = null,
    quotationLabel = "" } = {}) {
  const svc = String(request.service || "").toLowerCase();
  // "group" is checked BEFORE "ticket": "Group Ticket" contains both,
  // and the audit found every group request rendering as an individual
  // air fare because of exactly this ordering.
  const key = serviceKey ||
    (svc.includes("group") ? "groupTicket"
      : svc.includes("flight") || svc.includes("ticket") ? "flight"
      : svc.includes("transport") ? "transport"
      : svc.includes("umrah") ? "umrah"
      : svc.includes("hajj") ? "hajj"
      : svc.includes("visa") ? "visa"
      : svc.includes("tour") ? "tour"
      : "hotel");
  // The sheet builders read a NORMALISED request (fan-out flattens the
  // doc before calling them); this model receives the raw document,
  // where public forms write fields at top level and the desk intake
  // nests them under `details`. Merge both into the view the builders
  // expect — the builders pick operational keys only, so customer
  // name/phone/email can never ride along.
  const pairs = requirementPairs(key, {
    details: { ...request, ...(request.details || {}) },
    kind: request.kind,
  }) || {};
  const q = sanitiseQuote(quote);
  const compose = SERVICE_COMPOSERS[key] || composeGeneric;
  const sections = compose(request, pairs, ticket, q)
    .filter((s) => (s.rows && s.rows.length) ||
      (s.segments && s.segments.length));

  // §8 — the confirmed booking goes FIRST. A customer holding a
  // confirmation looks for their PNR, not for the request they made a
  // fortnight ago; putting it under the requirements makes them scroll
  // past what they already know to reach the only thing that matters.
  const paid = /CONFIRMED|COMPLETED/.test(String(request.status || ""));
  const bookingBlock = bookingSection(key, booking, paid);
  if (bookingBlock) sections.unshift(bookingBlock);

  for (const listKind of [["Included services", q.inclusions],
    ["Not included", q.exclusions]]) {
    if (listKind[1]) {
      sections.push({ title: listKind[0], kind: "list",
        items: listKind[1].split(/[\n;]+/).map((x) => clip(x, 120))
          .filter(Boolean) });
    }
  }

  // The admin's own service name (settings/serviceRegistry) — callers
  // that hold the registry pass the whole map and the entry for the
  // DERIVED key is used, so a renamed service reaches the customer
  // document without every caller re-deriving the key.
  const entry = registryEntry ||
    (registry && registry[key]) || null;

  const p = pax(request);
  return {
    serviceKey: key,
    serviceName: serviceDisplayName(key, entry),
    number: clip(request.number, 60),
    // §25 — the document's OWN reference, when one has been stamped.
    // The header used to carry the request number and the body repeated
    // it verbatim two rows later; and two quotations for one request, a
    // fortnight and a price apart, were indistinguishable. Absent when
    // the caller has not stamped one, in which case the request number
    // is used for both and nothing changes.
    quotationLabel: clip(quotationLabel, 60),
    preparedFor: clip(request.agencyName || request.customerName ||
      request.name || "Valued customer", 80),
    preparedForLabel: request.agencyName ? "Travel agent" : "Customer",
    destination: clip(request.city, 80),
    // A document with a real booking on it is not a quotation, whatever
    // the request's status field has caught up to.
    // A held, unpaid reservation is still a QUOTATION; the issued
    // document, or the customer's payment, is what makes it CONFIRMED.
    status: clip(request.docStatus ||
      (booking && booking.issued ? "ISSUED"
        : paid ? "CONFIRMED" : "QUOTED"), 20),
    validity: q.validity,
    passengers: p,
    paxSummary: paxLine(p),
    sections,
    totalPkr: Number(ratePkr) || 0,
  };
}

module.exports = { buildDocModel, sanitiseQuote, ticketSegments,
  splitRoute, bookingSection, bookingFromRequest, SERVICE_COMPOSERS,
  stayNights };
