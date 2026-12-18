/**
 * §14 — the customer-facing SERVICE VOUCHER.
 *
 * The document a traveller actually carries: the thing they show at a
 * hotel desk in Makkah, hand to a driver at Jeddah arrivals, or open on
 * a phone when an immigration officer asks what they are here for.
 *
 * Until now this system CONSUMED vouchers — a supplier files one, §7
 * reads it, the desk files it away — and ISSUED none. The customer got a
 * quotation, an invoice, and then a WhatsApp message with the details
 * retyped by hand. This is the missing document.
 *
 * ── HOW IT DIFFERS FROM THE QUOTATION ──────────────────────────────────
 *
 * The quotation describes what we PROPOSE and is priced. The voucher
 * describes what EXISTS and carries no price at all — there is no
 * parameter on this builder through which an amount could arrive, and
 * the rig asserts the rendered bytes contain none. A voucher with a
 * number on it becomes a receipt in the reader's mind, and a hotel that
 * sees our selling rate has learned our margin.
 *
 * The other difference is the supplier-identity suppression rule. The
 * quotation deliberately hides the hotel's NAME (quote-doc-model.js) so
 * a customer cannot take our shortlist and book direct before paying.
 * That rule is correct pre-payment and FATAL on a voucher: a voucher
 * that will not say which hotel is not a voucher. This module is the
 * exemption, and it is narrow by construction — it only ever runs on a
 * CONFIRMED booking, and `voucherBlockers` refuses to produce one
 * otherwise.
 *
 * ── WHERE THE CONTENT COMES FROM ───────────────────────────────────────
 *
 * Almost none of it is retyped. §7 already reads the supplier's own
 * confirmation into `issuedDocument.extracted`, per service, with its own
 * field list — hotel name, check-in, confirmation number, PNR, flight
 * times, visa validity, pick-up point. What was missing was the handful
 * of fields nobody had asked the extractor for (driver name and phone,
 * the property's address and reception line, check-in/out times, e-ticket
 * numbers, the visa number itself); those are now in the schemas.
 *
 * Anything the reading could not produce, the desk types once into
 * `request.voucherFields`, and a desk-typed value always beats an
 * AI-read one — a person looking at the document is a better source than
 * a model looking at a scan of it.
 */

const { COMMON_FIELDS, schemaFor } = require("./document-extract.js");

const clip = (v, n = 160) => {
  if (v === null || v === undefined) return "";
  const s = String(v).trim();
  return (s === "" || s.toLowerCase() === "null") ? "" : s.slice(0, n);
};

/**
 * The four rows that are LISTS by nature: every e-ticket number of a
 * group, a tour's hotels, what is included and what is not. Every other
 * row is one fact and keeps the 160 above.
 *
 * At 160 a group ticket printed eleven whole ticket numbers and then
 * "214240", half of the twelfth, with nothing to say more had been
 * typed; a tour's Included list stopped mid-word ("Airport tran"). A
 * broken number at an airline counter is worse than a missing one.
 *
 * Two ceilings, because the page prints a row as ONE block that cannot
 * break across pages: characters, and lines. Forty-five lines is what
 * fits a page with room to spare, counting a long line as the several
 * it wraps into (45 characters each, which is generous: the column
 * holds about 65 digits).
 */
const LONG_ROW = 1200;
const LONG_ROW_LINES = 45;
const LONG_ROW_WRAP = 45;
/** The engine's keys for those rows (the booking form's own names for
 *  them are mapped onto these in booking-voucher.js). */
const LONG_FIELDS = new Set(
  ["eTicketNumbers", "hotels", "inclusions", "exclusions"]);

/** How many lines a text takes on the page, wrapped ones included. */
const printedLines = (s) => String(s).split(/\r?\n/).reduce(
  (n, line) => n + Math.max(1, Math.ceil(line.length / LONG_ROW_WRAP)), 0);

/**
 * A comma that sits INSIDE a figure ("SAR 1,200"), not between two
 * items: one to three digits before it and exactly three after. A
 * ticket number is longer than that on both sides, so a list of them
 * typed "2142400000001,2142400000002" still ends between two numbers.
 */
const insideFigure = (s, i) => s[i] === "," &&
  /(^|\D)\d{1,3}$/.test(s.slice(Math.max(0, i - 4), i)) &&
  /^\d{3}(\D|$)/.test(s.slice(i + 1, i + 5));

/**
 * How many items a list still holds from `from` on. Counted in lines
 * when the cut is at the end of a line, so "Hotel X, Makkah" on a line
 * of its own is one item, not two; a comma inside a figure never
 * starts a new item, unless such commas are all the list has
 * (`everyComma`).
 */
function itemsFrom(s, from, byLine, everyComma) {
  let count = 0;
  let open = false;
  for (let i = from; i < s.length; i++) {
    const ch = s[i];
    const ends = ch === "\n" || (!byLine && (ch === ";" ||
      (ch === "," && (everyComma || !insideFigure(s, i)))));
    if (ends) {
      if (open) count++;
      open = false;
    } else if (!open && /\S/.test(ch)) {
      open = true;
    }
  }
  return open ? count + 1 : count;
}

/**
 * A list row, whole when it fits. When it does not, it ends at the last
 * separator that does (a new line, a comma, a semicolon) and says how
 * many items were left off, " (+N more)", so no number or word is ever
 * cut in the middle and nobody reads a short list as the full one.
 *
 * Two shapes need more care than "the last separator":
 *
 *   - "Visa fee up to SAR 1,200 per person". That comma is part of the
 *     figure. Ending there printed "SAR 1", a price the desk never
 *     typed, so it is not a place to stop.
 *   - Sentences, with one comma near the start. Ending at that comma
 *     printed "Breakfast daily (+1 more)" for fifteen hundred typed
 *     characters, less than the page showed before lists had this
 *     room. When ending on a whole word keeps more than twice as much,
 *     the row ends on the word and says " (cut short)" instead.
 *
 * The result always fits the ceilings itself, the note included, so a
 * text that has been through here once passes through again unchanged.
 */
function clipList(v, n = LONG_ROW, maxLines = LONG_ROW_LINES) {
  const s = clip(v, Infinity);
  if (s.length <= n && printedLines(s) <= maxLines) return s;
  // Room for the note itself: 16 characters, and the one line it may
  // wrap onto.
  const room = n - 16;
  const fits = (head) => printedLines(head) <= maxLines - 1;
  const tidy = (head) => head.replace(/[\s,;]+$/, "");
  const seps = [];
  const inFigures = [];
  for (let i = 1; i < s.length && i <= room; i++) {
    if (s[i] === "\n" || s[i] === ";") seps.push(i);
    else if (s[i] === ",") (insideFigure(s, i) ? inFigures : seps).push(i);
  }
  // The longest head that ends at one of these places and fits.
  const endingAt = (places) => {
    for (let j = places.length - 1; j >= 0; j--) {
      const head = tidy(s.slice(0, places[j]));
      if (head && fits(head)) return { head, at: places[j] };
    }
    return null;
  };
  const counted = (cut, everyComma) => {
    const left = itemsFrom(s, cut.at, s[cut.at] === "\n", everyComma);
    return left ? `${cut.head} (+${left} more)` : cut.head;
  };
  // The same text ended on a whole word instead.
  let word = s.slice(0, room);
  while (word && !fits(word)) word = word.slice(0, -LONG_ROW_WRAP);
  const space = word.search(/\s\S*$/);
  const wholeWord = space > 0;
  if (wholeWord) word = word.slice(0, space);
  word = tidy(word);

  // Three places the row can end, most trusted first: between two
  // items, on a whole word, between two figures that run together with
  // commas ("101,102"). A less trusted one is taken only when it keeps
  // more than twice as much of what was typed.
  const item = endingAt(seps);
  const figure = endingAt(inFigures);
  let kept = item ? item.head.length : 0;
  let out = item ? counted(item, false) : "";
  if (wholeWord && word.length > 2 * kept) {
    kept = word.length;
    out = `${word} (cut short)`;
  }
  if (figure && figure.head.length > 2 * kept) out = counted(figure, true);
  if (out) return out;
  // One unbroken run with nowhere to stop: say plainly there was more.
  return word ? `${word} (cut short)` : "";
}

/** Human labels for the service keys, when the registry has none. */
const FALLBACK_SERVICE_LABELS = {
  flight: "Air Ticket", groupTicket: "Group Air Ticket",
  hotel: "Hotel Booking", transport: "Ground Transport",
  visa: "Visa", umrah: "Umrah Package", hajj: "Hajj Package",
  tour: "Tour Package",
};

/** The heading a traveller reads at the top of the page. */
const VOUCHER_TITLES = {
  flight: "E-TICKET VOUCHER", groupTicket: "E-TICKET VOUCHER",
  hotel: "HOTEL VOUCHER", transport: "TRANSPORT VOUCHER",
  visa: "VISA INTIMATION VOUCHER", umrah: "UMRAH VOUCHER",
  hajj: "HAJJ VOUCHER", tour: "TOUR VOUCHER",
};

function serviceKeyOf(request) {
  const r = request || {};
  return clip(r.serviceKey || r.service || "", 40);
}

function serviceLabel(key, registry) {
  const services = (registry || {}).services || {};
  const fromRegistry = clip((services[key] || {}).label, 60);
  return fromRegistry || FALLBACK_SERVICE_LABELS[key] || "Travel Service";
}

/**
 * The confirmed booking this voucher describes.
 *
 * Only the ISSUED document counts. `vendorBooking` is a HELD reservation —
 * good enough for a quotation to firm up, not good enough to put in a
 * traveller's hand, because a held room can still be released.
 */
function issuedBooking(request) {
  const issued = (request || {}).issuedDocument || null;
  if (!issued) return null;
  const extracted = issued.extracted || null;
  const hasFields = extracted && Object.values(extracted)
    .some((v) => v !== null && v !== undefined && v !== "");
  if (!hasFields && !clip(issued.reference) && !clip(issued.bookingRef)) {
    return null;
  }
  return issued;
}

/**
 * The reasons this request cannot be handed a voucher yet, in the order
 * a person would fix them. Empty array means it can.
 *
 * This is the whole safety story. A voucher is a promise printed on a
 * page; the system must not be able to print one for a booking that does
 * not exist, and the desk must be told which fact is missing rather than
 * handed a document with holes in it.
 */
function voucherBlockers(request) {
  const r = request || {};
  const out = [];
  const key = serviceKeyOf(r);
  if (!key) out.push("The request has no service.");
  if (!clip(r.name) && !clip(r.customerName)) {
    out.push("The request has no customer name.");
  }
  const booking = issuedBooking(r);
  if (!booking) {
    out.push("No issued supplier document has been read for this " +
      "request yet — a held reservation is not enough.");
    return out;
  }
  const f = booking.extracted || {};
  const overrides = (r.voucherFields || {});
  const has = (k) => clip(overrides[k]) || clip(f[k]);
  const reference = has("confirmationNumber") || clip(booking.reference) ||
    clip(booking.bookingRef) || has("pnr");
  if (!reference) {
    out.push("No confirmation or booking reference — the traveller has " +
      "nothing to quote at the counter.");
  }
  // The one date the service turns on. Different field per service, and
  // a voucher with no date is a voucher nobody can use.
  const dateField = {
    flight: "departDate", groupTicket: "departDate", hotel: "checkIn",
    transport: "serviceDate", visa: "validFrom", tour: "startDate",
    umrah: "makkahCheckIn", hajj: "makkahCheckIn",
  }[key];
  if (dateField && !has(dateField)) {
    out.push(`No service date could be read (${dateField}).`);
  }
  if (key === "hotel" && !has("hotelName")) {
    out.push("No hotel name — the customer would not know where to go.");
  }
  return out;
}

/** Extraction, then the desk's corrections on top. */
function mergedFields(request) {
  const r = request || {};
  const booking = issuedBooking(r) || {};
  const key = serviceKeyOf(r);
  const allowed = new Set([...COMMON_FIELDS, ...schemaFor(key).fields]);
  const out = { ...(booking.extracted || {}) };
  // The desk may only correct fields this service actually has. A typo
  // in an override key is a silent no-op rather than a stray row.
  for (const [k, v] of Object.entries(r.voucherFields || {})) {
    if (!allowed.has(k)) continue;
    // A list the desk corrects gets the same room as the one it
    // replaces.
    const s = LONG_FIELDS.has(k) ? clipList(v) : clip(v, 300);
    if (s) out[k] = s;
  }
  return out;
}

/**
 * Traveller names, one per line, with the passport number the desk typed
 * beside it when it typed one.
 *
 * `passengerNames` arrives from the extractor as a single "; "-joined
 * string, which is right for a quotation row and wrong for a voucher a
 * hotel reads down. Passport numbers are never extracted — a passport
 * number read off a scan and stored automatically is exactly the PII
 * this project refuses to accumulate — so they only ever appear here
 * because a person typed them for this one document.
 */
function travellers(request, fields) {
  const names = String((fields || {}).passengerNames || "")
    .split(/\s*;\s*/).map((s) => clip(s, 80)).filter(Boolean);
  const typed = Array.isArray((request || {}).voucherTravellers)
    ? request.voucherTravellers : [];
  if (typed.length) {
    return typed.map((t) => ({
      name: clip((t || {}).name, 80),
      passport: clip((t || {}).passport, 40),
    })).filter((t) => t.name);
  }
  return names.map((name) => ({ name, passport: "" }));
}

/** [label, value] rows for the service, blanks dropped by the caller. */
function voucherRows(key, f) {
  const row = (label, v) => {
    const s = clip(v, 160);
    return s ? [label, s] : null;
  };
  const list = (label, v) => {
    const s = clipList(v);
    return s ? [label, s] : null;
  };
  const span = (a, b) => (clip(a) && clip(b))
    ? `${clip(a)} to ${clip(b)}` : (clip(a) || clip(b));
  let rows;
  switch (String(key)) {
    case "flight":
    case "groupTicket":
      rows = [
        row("Booking reference (PNR)", f.pnr),
        list("E-ticket number(s)", f.eTicketNumbers),
        row("Airline", f.airline),
        row("Flight", f.flightNumber),
        row("Route", clip(f.fromAirport) && clip(f.toAirport)
          ? `${clip(f.fromAirport)} - ${clip(f.toAirport)}` : ""),
        row("Departs", [f.departDate, f.departTime].filter(Boolean).join("  ")),
        row("Arrives", [f.arriveDate, f.arriveTime].filter(Boolean).join("  ")),
        row("Return flight", f.returnFlightNumber),
        row("Return departs",
          [f.returnDepartDate, f.returnDepartTime].filter(Boolean).join("  ")),
        row("Cabin", f.cabin),
        row("Baggage allowance", f.baggage),
        row("Passengers", f.pax),
        row("Ticket status", f.ticketStatus),
      ];
      break;
    case "hotel":
      rows = [
        row("Confirmation number", f.confirmationNumber),
        row("Hotel", f.hotelName),
        row("Address", f.hotelAddress),
        row("Hotel reception", f.hotelPhone),
        row("City", f.city),
        row("Check-in", [f.checkIn, f.checkInTime].filter(Boolean).join("  ")),
        row("Check-out",
          [f.checkOut, f.checkOutTime].filter(Boolean).join("  ")),
        row("Nights", f.nights),
        row("Rooms", f.rooms),
        row("Room type", f.roomType),
        row("Meal plan", f.mealPlan),
        row("Occupancy", f.occupancy),
        row("Guests", f.pax),
        row("Cancellation", f.cancellationDeadline || f.cancellationPolicy),
        row("Nusuk Masar reference", f.nusukRef),
        row("Special requests", f.specialRequests),
      ];
      break;
    case "transport":
      rows = [
        row("Confirmation number", f.confirmationNumber),
        row("Vehicle", f.vehicle),
        row("Capacity", f.vehicleCapacity),
        row("Service", f.serviceType || f.route),
        row("Date", f.serviceDate),
        row("Pick-up", [f.pickupPoint, f.pickupTime].filter(Boolean)
          .join("  at  ")),
        row("Drop-off", [f.dropoffPoint, f.dropoffTime].filter(Boolean)
          .join("  at  ")),
        row("Driver", f.driverName),
        row("Driver mobile", f.driverPhone),
        row("Passengers", f.pax || f.passengerCount),
      ];
      break;
    case "visa":
      rows = [
        row("Visa number", f.visaNumber),
        row("Application reference", f.confirmationNumber),
        row("Country", f.country),
        row("Visa type", f.visaType),
        row("Entry type", f.entryType),
        row("Valid", span(f.validFrom, f.validUntil)),
        row("Permitted stay", f.stayDuration),
        row("Appointment",
          [f.appointmentDate, f.appointmentTime].filter(Boolean).join("  ")),
        row("Travellers", f.pax),
        row("Biometric centre", f.biometricCentre),
        row("Status", f.applicationStatus),
      ];
      break;
    case "umrah":
    case "hajj":
      rows = [
        row("Confirmation number", f.confirmationNumber),
        row("Package", f.packageName),
        row("Makkah hotel", f.makkahHotel),
        row("Makkah stay", span(f.makkahCheckIn, f.makkahCheckOut)),
        row("Madinah hotel", f.madinahHotel),
        row("Madinah stay", span(f.madinahCheckIn, f.madinahCheckOut)),
        row("Total nights", f.nightsTotal),
        row("Room type", f.roomType),
        row("Meal plan", f.mealPlan),
        row("Pilgrims", f.pax),
        row("Transport included", f.transportIncluded),
        row("Ziyarat included", f.ziyaratIncluded),
      ];
      break;
    case "tour":
      rows = [
        row("Confirmation number", f.confirmationNumber),
        row("Package", f.packageName),
        row("Destinations", f.destinations),
        row("Dates", span(f.startDate, f.endDate)),
        row("Nights", f.nights),
        list("Hotels", f.hotels),
        list("Included", f.inclusions),
        list("Not included", f.exclusions),
        row("Travellers", f.pax),
      ];
      break;
    default:
      rows = [
        row("Confirmation number", f.confirmationNumber),
        row("Service", f.serviceDescription),
        row("Date", f.serviceDate),
        row("Travellers", f.pax),
      ];
  }
  return rows.filter(Boolean);
}

/**
 * The whole voucher, as data. Renderer-free on purpose: the rig asserts
 * this without pdfkit, and a future mobile client can render the same
 * object natively (§27).
 *
 * NOTHING PRICED. There is no argument here that carries an amount, and
 * every `*Seen` figure the extractor copied off the supplier's document
 * is filtered out below rather than merely unused — a field that cannot
 * reach the model cannot reach the page.
 */
function buildVoucherModel(request, { registry = null, now = new Date(),
  branding = null } = {}) {
  const r = request || {};
  const key = serviceKeyOf(r);
  const blockers = voucherBlockers(r);
  const all = mergedFields(r);
  // Supplier money, dropped at the boundary.
  const f = {};
  for (const [k, v] of Object.entries(all)) {
    if (/Seen$/.test(k)) continue;
    f[k] = v;
  }
  const booking = issuedBooking(r) || {};
  const reference = clip(f.confirmationNumber) || clip(booking.reference) ||
    clip(booking.bookingRef) || clip(f.pnr);
  const notes = clip(f.notes, 300);
  return {
    title: VOUCHER_TITLES[key] || "SERVICE VOUCHER",
    number: clip(r.voucherNumber, 40),
    requestNumber: clip(r.number, 40),
    serviceKey: key,
    serviceLabel: serviceLabel(key, registry),
    issuedOn: (now instanceof Date ? now : new Date()).toISOString(),
    customer: {
      name: clip(r.name || r.customerName, 90),
      phone: clip(r.phone || r.whatsapp, 40),
      email: clip(r.email, 90),
    },
    travellers: travellers(r, f),
    rows: voucherRows(key, f),
    supplierReference: reference,
    notes,
    emergencyContact: clip((branding || {}).emergencyContactLine, 160) ||
      "MavensFly 24h support - wa.me/923257359610",
    blockers,
    issuable: blockers.length === 0,
  };
}

module.exports = {
  buildVoucherModel, voucherBlockers, issuedBooking, mergedFields,
  travellers, voucherRows, serviceLabel, serviceKeyOf, clipList,
  VOUCHER_TITLES, FALLBACK_SERVICE_LABELS,
};
