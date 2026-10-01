/**
 * The Gateway row: REAL values in service-specific columns (§1, §4.4).
 *
 * Today's payload fails precisely here — `destination: "Flights"` (a
 * label, not a place) and a `key: value | key: value` dump where the
 * dates and pax should be. This module builds the row a supplier can
 * quote from without decoding anything: keys are the EXACT header names
 * of that service's tab (functions/sheet-model.js), values come from the
 * request's operational fields wherever the form happened to put them.
 *
 * PII rule unchanged and test-enforced: no customer name, phone, email
 * or home city ever enters a row. Every getter below reads operational
 * fields only; there is no code path from `req.customer` into a row.
 */

const { SERVICE_TABS, COMMON_REQUEST_COLUMNS, QUOTE_COLUMNS,
  BOOKING_COLUMNS, SYSTEM_COLUMNS } = require("./sheet-model");

const clip = (v, n = 300) =>
  v === null || v === undefined ? "" : String(v).slice(0, n).trim();

/** First non-empty of the given detail keys. */
function pick(d, ...keys) {
  for (const k of keys) {
    const v = d[k];
    if (v !== null && v !== undefined && String(v).trim() !== "") {
      return clip(v);
    }
  }
  return "";
}

const num = (v) => (Number.isFinite(Number(v)) && Number(v) > 0
  ? String(Number(v)) : "");

/**
 * A star rating from whatever the form stored. The desk intake stores
 * a number; the public hotel campaign stores the choice the visitor
 * picked — '3-star', '4-star', '5-star', or 'Any' — and `num()` reads
 * every one of those as nothing, so the supplier never learned the
 * customer wanted five stars while the fan-out reported delivery ok.
 */
function starsOf(v) {
  const n = num(v);
  if (n) return n;
  const m = String(v || "").match(/^\s*(\d)\s*[-\s]?star/i);
  return m ? m[1] : "";
}

/**
 * A choice the public forms pre-fill, read as an answer only when it
 * says something.
 *
 * Every choice field starts on its first option, and for the Umrah
 * hotel preference that option is "Any" — so the field was never empty,
 * and the column that fell back to the package tier behind it never
 * reached the tier. The tier has its own column now; this keeps "Any"
 * out of the preference cell, where it reads as an answer.
 */
function chosen(v) {
  const s = clip(v);
  return /^any$/i.test(s) ? "" : s;
}

/** "Lahore → Jeddah", from wherever the form put it. */
/**
 * The structured itinerary, when the form sent one.
 *
 * `[{from, to, date}]` — one entry per leg. Empty for every request
 * filed before the flight form started sending it, and for services
 * that have no legs, so every caller must fall back.
 */
function segmentsOf(d) {
  const raw = Array.isArray(d.segments) ? d.segments : [];
  return raw
    .map((s) => ({
      from: clip((s && s.from) || "", 60),
      to: clip((s && s.to) || "", 60),
      date: dateCell((s && s.date) || ""),
    }))
    .filter((s) => s.from || s.to);
}

/**
 * The route cell.
 *
 * A MULTI-CITY itinerary is numbered, one leg per line, each carrying
 * ITS OWN DATE:
 *
 *   1) Lahore → Jeddah — 2026-08-25
 *   2) Madinah → Lahore — 2026-09-02
 *
 * It used to be every leg joined with " · " on one line, with only the
 * first leg's date reaching the sheet at all — so a supplier looking at
 * MF-REQ-20260815-9145 saw two legs, one departure date and an empty
 * return, and had nothing to price the second leg with. A date belongs
 * to a leg, and the only honest place to put it is beside that leg.
 *
 * One-way and return trips keep the single `From → To` line they have
 * always had: their dates live in the Depart/Return columns, which is
 * where a ticketing desk looks first.
 */
function routeOf(d) {
  const segs = segmentsOf(d);
  if (segs.length > 1) {
    return clip(segs
      .map((s, i) => `${i + 1}) ${s.from} → ${s.to}` +
        (s.date ? ` — ${s.date}` : ""))
      .join("\n"), 500);
  }
  if (segs.length === 1 && segs[0].from && segs[0].to) {
    return clip(`${segs[0].from} → ${segs[0].to}`);
  }
  const joined = [d.city, d.route, d.destination]
    .map((v) => String(v || "")).find((v) => v.includes("→"));
  if (joined) return clip(joined);
  const from = pick(d, "from", "origin", "departureCity");
  const to = pick(d, "to", "destination");
  if (from && to) return clip(`${from} → ${to}`);
  return pick(d, "route");
}

/**
 * A date cell: the CALENDAR DATE IN PAKISTAN, never a UTC instant. The
 * forms store "12 Aug, midnight PKT" as 2026-08-11T19:00:00.000Z —
 * truncating that string names the previous day, which for a flight
 * request is a booking error a vendor would act on. Live example:
 * MF-REQ-20260812-0002's depart date rendered as the 11th.
 */
function dateCell(v) {
  const s = clip(v, 40);
  if (!s) return "";
  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(s)) {
    const t = Date.parse(s);
    if (Number.isFinite(t)) {
      // en-CA = YYYY-MM-DD, which the Gateway types as a real date cell.
      return new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Karachi" })
        .format(new Date(t));
    }
  }
  return s.includes("T00:00:00") ? s.slice(0, 10) : s;
}

/**
 * Fallback extraction from the free-text notes the public forms write
 * ("FLIGHT INQUIRY — One Way\n…\nPreferred airline: Fly Jinnah"). The
 * structured field wins whenever it exists; this only rescues values
 * the form never stored as fields — verified against the live document
 * shape, not guessed.
 */
function noteLine(d, label) {
  const m = String(d.notes || "")
    .match(new RegExp(label + "\\s*[:\\u2014-]?\\s*([^\\n]+)", "i"));
  return m ? clip(m[1]) : "";
}

function tripTypeOf(d) {
  const field = pick(d, "tripType");
  if (field) return field;
  const m = String(d.notes || "")
    .match(/\b(one[ -]?way|round[ -]?trip|return|multi[ -]?city)\b/i);
  return m ? clip(m[1]) : "";
}

function nightsBetween(a, b) {
  const t0 = Date.parse(a), t1 = Date.parse(b);
  if (!Number.isFinite(t0) || !Number.isFinite(t1) || t1 <= t0) return "";
  return String(Math.round((t1 - t0) / 86400000));
}

/**
 * Block-A values for one service. `d` is the request document's data
 * merged with its `details` map (desk intake puts structured fields in
 * `details`; the public forms put them at top level — both are honoured).
 */
const BUILDERS = {
  hotel: (d) => ({
    "City": pick(d, "city"),
    "Area / Hotel name": pick(d, "hotelName", "area"),
    "Check-in": dateCell(pick(d, "checkIn")),
    "Check-out": dateCell(pick(d, "checkOut")),
    "Nights": num(d.nights) || nightsBetween(d.checkIn, d.checkOut),
    "Rooms": num(d.rooms),
    "Room type": pick(d, "roomType"),
    "Adults": num(d.adults) || num(d.pax),
    "Children": num(d.children),
    "Meal plan": pick(d, "mealPlan"),
    "Star rating": starsOf(d.stars) || starsOf(pick(d, "hotelCategory")),
    "Distance from Haram": pick(d, "maxDistance"),
    "Special requests": pick(d, "specialRequests", "notes"),
  }),
  flight: (d) => ({
    "Route (From → To)": routeOf(d),
    "Trip type": tripTypeOf(d),
    "Depart date": (() => {
      const segs = segmentsOf(d);
      // The first leg's own date beats the flat field, which for a
      // multi-city request is the same thing and for a mis-mapped one
      // is wrong.
      if (segs.length && segs[0].date) return segs[0].date;
      return dateCell(pick(d, "departDate", "checkIn", "travelDate"));
    })(),
    "Return date": (() => {
      const segs = segmentsOf(d);
      // MULTI-CITY: the last leg's date. It is the final travel date
      // the supplier has to price, and this column was EMPTY for every
      // multi-city request — the flat checkOut mirrors checkIn when
      // there is no return leg, and the guard below correctly refused
      // to print a "return" equal to the departure. Correct guard,
      // missing data.
      if (segs.length > 1) {
        const last = segs[segs.length - 1].date;
        if (last) return last;
      }
      const r = dateCell(pick(d, "returnDate", "checkOut"));
      // The flight form mirrors depart into checkOut for one-way trips —
      // a "return" equal to departure is no return at all.
      return r === dateCell(pick(d, "departDate", "checkIn")) ? "" : r;
    })(),
    "Adults": num(d.adults) || num(d.pax),
    "Children": num(d.children),
    "Infants": num(d.infants),
    "Cabin": pick(d, "cabin", "travelClass", "hotelName"),
    "Preferred airline": pick(d, "preferredAirline", "airlinePref", "airline")
      || noteLine(d, "Preferred airline"),
    "Baggage": pick(d, "baggageNeeds", "baggage"),
    "Refundable?": pick(d, "refundable"),
    "Special requests": pick(d, "specialRequests", "notes"),
  }),
  transport: (d) => ({
    "City / Sector": pick(d, "city", "sector"),
    "Route": routeOf(d),
    "Vehicle type": pick(d, "vehicleType"),
    "Pax": num(d.pax) || num(d.adults),
    "Pickup date": dateCell(pick(d, "dates", "travelDate", "checkIn")),
    "Pickup time": pick(d, "pickupTime"),
    "Days": num(d.days) || pick(d, "hoursOrTransfers"),
    "Ziyarat included?": pick(d, "ziyaratStops", "ziyarat"),
    "Special requests": pick(d, "specialRequests", "notes"),
  }),
  umrah: (d) => ({
    "Departure city": pick(d, "departureCity", "from"),
    "Travel dates": pick(d, "travelMonth", "travelDate", "dates")
      || dateCell(pick(d, "checkIn")),
    "Nights Makkah": num(d.makkahNights),
    "Nights Madinah": num(d.madinahNights),
    // Its OWN column, as Hajj has always had. It used to share one
    // cell with the hotel preference on first-non-empty precedence,
    // and the preference is pre-filled with "Any" — so the REQUIRED
    // package level was never the value that reached the supplier, and
    // a customer who chose VIP was quoted Economy-to-anything.
    "Package tier": pick(d, "packageTier"),
    "Hotel category": chosen(pick(d, "hotelCategory")),
    "Adults": num(d.adults) || num(d.pax),
    "Children": num(d.children),
    // An infant is not a rounding error on an Umrah package: they need
    // a visa and a transport seat even without a bed. The form has asked
    // for the number since it was written and the tab had nowhere to put
    // it, so every supplier quoted as though there were none.
    "Infants": num(d.infants),
    "Visa needed?": pick(d, "visaIncluded"),
    "Transport needed?": pick(d, "transportIncluded"),
    "Meal plan": pick(d, "mealPlan"),
    "Special requests": pick(d, "specialRequests", "notes"),
  }),
  hajj: (d) => ({
    "Season / Year": pick(d, "year"),
    "Travel dates": pick(d, "travelDate", "dates")
      || dateCell(pick(d, "checkIn")),
    "Package tier": pick(d, "packageTier"),
    "Pax": num(d.pax) || num(d.adults),
    "Nights Makkah": num(d.makkahNights),
    "Nights Madinah": num(d.madinahNights),
    "Mina/Arafat category": pick(d, "minaCategory"),
    "Hotel category": pick(d, "hotelCategory"),
    "Maktab preference": pick(d, "maktabPref"),
    "Special requests": pick(d, "specialRequests", "notes"),
  }),
  visa: (d) => ({
    "Country": pick(d, "country"),
    "Travel date": pick(d, "travelDate", "dates")
      || dateCell(pick(d, "departDate", "checkIn")),
    "Visa type": pick(d, "visaType"),
    "Applicant nationality": pick(d, "nationality"),
    "Pax": num(d.pax) || num(d.adults),
    "Entry type": pick(d, "entryType"),
    "Stay duration": pick(d, "durationRequested", "duration"),
    "Processing speed": pick(d, "urgency"),
    "Documents ready?": pick(d, "documentsReady"),
    "Special requests": pick(d, "specialRequests", "notes"),
  }),
  tour: (d) => ({
    "Destination(s)": pick(d, "destination", "city"),
    "Package or custom": pick(d, "packageOrCustom"),
    "Nights": num(d.nights),
    "Travel dates": pick(d, "startDate", "travelDate")
      || dateCell(pick(d, "checkIn")),
    "Adults": num(d.adults) || num(d.pax),
    "Children": num(d.children),
    "Hotel category": pick(d, "hotelCategory"),
    "Meals": pick(d, "mealPlan", "meals"),
    "Transfers": pick(d, "transfers"),
    "Sightseeing": pick(d, "sightseeing", "inclusions"),
    "Visa included?": pick(d, "visaIncluded"),
    "Special requests": pick(d, "specialRequests", "notes"),
  }),
  groupTicket: (d) => ({
    "Route": routeOf(d),
    "Airline": pick(d, "airline", "preferredAirline"),
    "Depart date": dateCell(pick(d, "travelDate", "departDate", "checkIn")),
    // The trip type has no column of its own on the Group Tickets tab;
    // a one-way block says so where the supplier would look for the
    // return, rather than leaving a blank that reads as "not given".
    "Return date": dateCell(pick(d, "returnDate")) ||
      (/one[ -]?way/i.test(String(d.tripType || "")) ? "One way" : ""),
    "Seats": num(d.seatsNeeded) || num(d.pax),
    "Cabin": pick(d, "cabin"),
    "Fare type": pick(d, "fareType"),
    "Baggage": pick(d, "baggage", "baggageNeeds"),
    "Deposit terms": pick(d, "depositTerms"),
    "Name-change policy": pick(d, "nameChangePolicy"),
    "Names deadline": pick(d, "namesDeadline"),
    "Special requests": pick(d, "specialRequests", "notes"),
  }),
};

/**
 * The vendor-facing service name — what D2's acceptance check reads in
 * the Service cell. The registry's editable name is honoured UNLESS it
 * is empty or collides with a column header of the vendor sheet: cell
 * D2 was seen live containing the literal word "Service" because the
 * registry name had been edited to exactly that, and a cell that quotes
 * its own header carries no information. Never emit a header as a value.
 */
const SERVICE_LABELS = {
  hotel: "Hotel", flight: "Air ticket", transport: "Transport",
  umrah: "Umrah package", hajj: "Hajj package", visa: "Visa",
  tour: "Tour", groupTicket: "Group ticket",
};

// Derived, never hand-copied. This list used to be typed out here and
// had drifted from the real column model — it still named "Rate", a
// column that no longer exists, and had never heard of the booking
// block. A guard built from a stale copy of the thing it guards is a
// guard with holes in exactly the places nobody is looking.
const HEADER_NAMES = new Set(
  Object.values(SERVICE_TABS)
    .flatMap((v) => v.columns)
    .concat(COMMON_REQUEST_COLUMNS, QUOTE_COLUMNS, BOOKING_COLUMNS,
      SYSTEM_COLUMNS)
    .map((h) => h.toLowerCase()));

function serviceDisplayName(serviceKey, registryEntry) {
  const fromRegistry = clip(registryEntry && registryEntry.name, 60);
  // A URL slug is an address, not a service name. One reached this
  // column live (MF-REQ-20260815-9543 told its supplier the service was
  // "saudi-promo-tickets") because a campaign's name defaulted to its
  // own id. That default is gone; this refuses the shape as well, so
  // the next path that hands us an id does not repeat it.
  const slugLike = /^[a-z0-9]+(?:-[a-z0-9]+){1,}$/.test(fromRegistry);
  if (fromRegistry && !slugLike &&
      !HEADER_NAMES.has(fromRegistry.toLowerCase())) {
    return fromRegistry;
  }
  return SERVICE_LABELS[serviceKey] || serviceKey;
}

/**
 * True when the row carries NOT ONE service-specific value — a supplier
 * would see a request id, timestamps and a service name, and nothing to
 * quote. Such a payload must FAIL the delivery loudly
 * (`empty_requirement_payload`), never land as a hollow row: a hollow
 * row teaches vendors to ignore the sheet. Seen live on
 * MF-REQ-20260812-0002.
 */
function emptyRequirementPayload(serviceKey, row) {
  const svc = SERVICE_TABS[serviceKey];
  if (!svc) return false;
  return svc.columns.every(
    (c) => String((row || {})[c] ?? "").trim() === "");
}

/**
 * The full Gateway row for a normalised request: common columns + the
 * service's Block-A columns, keyed by exact header name. Returns null
 * for services with no tab (the "general" bucket) — those go legacy.
 */
/**
 * The service-specific requirement values for a request, keyed by the
 * vendor-sheet header names — the SAME builder the sheet row uses, so
 * the WhatsApp a supplier reads and the row they quote into can never
 * disagree, and the PII guarantees (no customer field, inquiry `city`
 * dropped) hold on both channels by construction.
 */
function requirementPairs(serviceKey, req) {
  const builder = BUILDERS[serviceKey];
  if (!builder) return {};
  const d = { ...(req.details || {}), ...((req.details || {}).details || {}) };
  // On an INQUIRY document, `city` is where the CUSTOMER lives (the
  // contact forms call it that) — not a destination, and not a vendor's
  // business. Procurement documents use `city` for the destination and
  // keep it. This deletion is what the PII test leans on for inquiries.
  if (req.kind === "inquiry") delete d.city;
  return builder(d);
}

function gatewayRow(serviceKey, req, registryEntry, nowMs = Date.now()) {
  const svc = SERVICE_TABS[serviceKey];
  if (!svc || !BUILDERS[serviceKey]) return null;
  const slaHours = (registryEntry && registryEntry.slaHours) || 24;
  const row = {
    "Request ID": clip(req.number, 60),
    "Sent On": new Date(nowMs).toISOString(),
    "Reply By": new Date(nowMs + slaHours * 3600000).toISOString(),
    "Service": serviceDisplayName(serviceKey, registryEntry),
    // The campaign, in its own column. Empty for the great majority of
    // requests, which is the correct amount of noise for a fact that
    // only applies to some of them.
    //
    // The campaign's NAME or slug — never `req.campaign`, which is the
    // attribution tag and carries the raw UTM string from the ad click
    // ("SAUDIA Promo 2026 | utm_source=facebook&utm_campaign=1202109…").
    // Two things are wrong with putting that on a supplier's row: it is
    // internal marketing data they have no use for, and an ad platform's
    // campaign id is a 15-digit number, which the Gateway's PII guard
    // correctly reads as a phone number and refuses the ENTIRE row for.
    // A request accepted from the public page then reached nobody.
    // Attribution belongs on the CRM lead, where it already is.
    "Campaign": clip((registryEntry && registryEntry.campaignName) ||
      (registryEntry && registryEntry.campaignId) || "", 80),
    ...requirementPairs(serviceKey, req),
  };
  return { tab: svc.tab, row };
}

/**
 * Which of a registry entry's required fields the request is missing.
 * Field keys are checked in details AND at top level, because the desk
 * intake nests them and the public forms do not.
 */
function missingRequiredFields(registryEntry, req) {
  const d = { ...(req.details || {}), ...((req.details || {}).details || {}) };
  return (registryEntry.requiredFields || [])
    .filter((k) => String(d[k] ?? "").trim() === "");
}

module.exports = { gatewayRow, missingRequiredFields, routeOf, BUILDERS,
  requirementPairs, emptyRequirementPayload, serviceDisplayName,
  SERVICE_LABELS, dateCell };
