/**
 * A confirmed-booking COMPONENT, projected into the shape the existing
 * voucher engine already reads.
 *
 * ── WHY A PROJECTION AND NOT A SECOND ENGINE ───────────────────────────
 *
 * `voucher-model.js` and `voucher-pdf.js` already produce the document a
 * traveller carries: per-service titles, the supplier-identity exemption,
 * the no-price rule, the traveller list, the emergency line. Writing a
 * second one for the Booking CRM would mean two definitions of "what a
 * hotel voucher says", and the first time one of them changed the desk
 * would be handing out two different documents for the same stay.
 *
 * So this file is a MAPPER, not a builder. It turns a component into the
 * `hotelRequests`-shaped object the engine consumes, and then gets out of
 * the way. Everything downstream — the blockers, the rows, the PDF, the
 * price suppression — is the code that already ships.
 *
 * ── THE ONE THING IT ADDS ──────────────────────────────────────────────
 *
 * A voucher is issued per COMPONENT, not per booking. An Umrah booking
 * is a flight, two hotels and a visa; the traveller needs four documents
 * and the Makkah hotel must not be handed the Madinah one. So each
 * voucher's number and access key are filed under the component id.
 *
 * They live in a TOP-LEVEL `vouchers` map rather than on the component
 * object, and that is not cosmetic. The console saves a booking by
 * merging `toMap()`, which replaces the whole `components` array — a
 * number written inside an array element would be erased the next time
 * anybody edited the booking, and the customer's link would 404 with
 * nothing in the log to say why. A key the client never writes cannot
 * be clobbered by the client.
 */

/** An air ticket's spec keys → the engine's. Shared by `flight` and
 *  `groupTicket`: the console files a group ticket on the flight spec
 *  (booking_spec.dart: "It IS an air ticket"), so it carries the same
 *  keys and must be renamed the same way. */
const AIR_FIELDS = {
  flightNo: "flightNumber",
  from: "fromAirport",
  to: "toAirport",
  ticketNumbers: "eTicketNumbers",
  returnFlightNo: "returnFlightNumber",
  transit: "stopCities",
  issuedAt: "issuedOn",
  // The form's "Arrives (local time)" box is filed as `arriveAt`; the
  // voucher's Arrives row reads `arriveDate`, so what the desk typed
  // ("20 Sep 18:05") never printed. It is typed text, printed as typed.
  arriveAt: "arriveDate",
};

/** Booking-spec field key → the key the voucher engine reads. */
const FIELD_MAP = {
  flight: AIR_FIELDS,
  groupTicket: AIR_FIELDS,
  // The hotel spec was written against these names already.
  hotel: {},
  visa: {
    nationality: "applicantNationality",
    duration: "stayDuration",
    // A visa voucher is an INTIMATION: it exists once the visa is
    // issued, so the issue date is the validity the traveller shows,
    // and the submission date is internal.
    issuedAt: "validFrom",
    mustEnterBy: "validUntil",
  },
  umrah: {
    roomCategory: "roomType",
  },
  transport: {
    dropPoint: "dropoffPoint",
    driverContact: "driverPhone",
    pax: "passengerCount",
  },
  // The tour voucher prints "Destinations" and "Hotels"; the booking
  // form calls them Destination and Accommodation.
  tour: {
    destination: "destinations",
    accommodation: "hotels",
  },
  other: {
    description: "serviceDescription",
    detail: "notes",
  },
};

/**
 * Which extracted date each component's start and end become.
 *
 * `null` means the component's own instant is not what that service's
 * voucher prints — a visa's "submitted on" is an internal milestone and
 * printing it as a validity date would be a lie on a document an
 * immigration officer reads.
 */
const DATE_MAP = {
  flight: ["departDate", "returnDepartDate"],
  // These two had no entry and fell through to `other`, so their date
  // went to `serviceDate` — while the engine asks a group ticket for
  // `departDate` and a tour for `startDate` (voucher-model.js,
  // voucherBlockers). Every tour and every group ticket on a booking
  // was therefore refused with "No service date could be read",
  // however completely the desk had filled it in.
  groupTicket: ["departDate", "returnDepartDate"],
  tour: ["startDate", "endDate"],
  hotel: ["checkIn", "checkOut"],
  visa: [null, null],
  umrah: ["makkahCheckIn", "makkahCheckOut"],
  hajj: ["makkahCheckIn", "makkahCheckOut"],
  transport: ["serviceDate", null],
  other: ["serviceDate", null],
};

// Not a second engine: only the engine's own rule for how much of a
// list row prints, so the mapper and the page can never disagree on it.
const { clipList } = require("./voucher-model.js");

const clip = (v, n = 300) => {
  if (v === null || v === undefined) return "";
  const s = String(v).trim();
  return (s === "" || s.toLowerCase() === "null") ? "" : s.slice(0, n);
};

/**
 * ISO instant → the `YYYY-MM-DD` the engine's rows print, on the
 * PAKISTAN calendar.
 *
 * The console stores a component's start as the local date and time
 * the operator picked, converted to UTC: a 02:30 PKT departure on 12
 * August is 2026-08-11T21:30Z, and a date saved with the time picker
 * dismissed is local midnight, 19:00Z the evening before. This sliced
 * the ISO string, so the E-TICKET VOUCHER in the traveller's hand read
 * "Departs 2026-08-11" — the day before the flight — while the desk's
 * own screen, which renders in local time, showed the 12th; nobody
 * noticed before the airport. Same conversion the vendor row already
 * makes (vendor-row.js dateCell).
 */
const PKT_DAY = new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Karachi" });
const PKT_CLOCK = new Intl.DateTimeFormat("en-GB", {
  timeZone: "Asia/Karachi", hour: "2-digit", minute: "2-digit",
  hourCycle: "h23",
});
function isoDate(v) {
  const s = clip(v, 40);
  if (!s) return "";
  const d = new Date(s);
  if (Number.isNaN(d.getTime())) return s;
  return PKT_DAY.format(d);
}

/** The local clock of an instant, or "" for a bare date (local midnight). */
function localTime(v) {
  const s = clip(v, 40);
  if (!s || !/T\d{2}:\d{2}/.test(s)) return "";
  const d = new Date(s);
  if (Number.isNaN(d.getTime())) return "";
  const t = PKT_CLOCK.format(d);
  return t === "00:00" ? "" : t;
}

/** Where a component's start/end CLOCK goes, for the services that
 *  print one. A flight at 02:30 is not the same flight at midnight. */
const TIME_MAP = {
  hotel: ["checkInTime", "checkOutTime"],
  flight: ["departTime", "returnDepartTime"],
  groupTicket: ["departTime", "returnDepartTime"],
  // A transfer is nothing without its hour. The pick-up and drop-off
  // instants were stored on the component all along (startAt, endAt)
  // and the voucher printed "Pick-up: <place>" with no time at all, so
  // a driver and a family were handed a date and left to guess.
  transport: ["pickupTime", "dropoffTime"],
};

/**
 * The booking fields that are lists, by the form's own names: every
 * ticket number of a group, a tour's hotels, what is included and what
 * is not. The 300 above cut the 21st ticket number in half before the
 * engine ever saw it; these go through the engine's list rule instead,
 * which ends on a whole item and says how many were left off.
 */
const LIST_FIELDS = new Set(
  ["ticketNumbers", "accommodation", "inclusions", "exclusions"]);

/**
 * One line of the Travellers box, as the NAME on it.
 *
 * The box says one traveller per line, and the line used to print
 * whole. A desk that keeps "ALI KHAN - AB1234567 - 0300 1234567" there
 * for its own use would have handed a hotel clerk the passport number
 * and the mobile as part of the name. So:
 *
 *   - a list number in front ("1.", "2)", "3 -") is not part of a name;
 *   - a line that is only a name prints exactly as typed;
 *   - from the first word that holds a digit or an @ the rest of the
 *     line is dropped, together with what was left dangling in front
 *     of it: punctuation, a bracket that never closes, and the label
 *     of the number (passport, date of birth, CNIC, phone, email, age,
 *     "No" or "Number", in the short forms a desk types);
 *   - a line that STARTS with its number ("AB1234567 ALI KHAN") has no
 *     name in front of it, and the traveller went missing from the
 *     voucher without a word. The name is then what follows the last
 *     number on the line, when anything does.
 *
 * Never cut at a comma: "KHAN, ALI" is a name.
 */
const LIST_NUMBER = /^\s*\(?\p{Nd}{1,3}\s*(?:[.):\-]+\s*|\s+)/u;
const HOLDS_NUMBER = /[\p{Nd}@]/u;
const DANGLING = /[\s\-\u2013\u2014\u00b7,.:;|/\\#*+&([{]+$/;
const LEADING = /^[\s\-\u2013\u2014\u00b7,.:;|/\\#*+&)\]}]+/;
const NUMBER_LABEL = new RegExp("(^|[^\\p{L}])(?:PP|PPT|P\\/P|PASSPORT|" +
  "D\\.?O\\.?B|DATE\\s+OF\\s+BIRTH|CNIC|NIC|ID|PH|PHONE|MOB|MOBILE|" +
  "CELL|TEL|CONTACT|WHATSAPP|EMAIL|AGE|NO|NUMBER)$", "iu");
// Longer than any name, and short enough that the patterns above, each
// anchored at the END of what it reads, cost nothing. Unbounded, one
// saved line of a hundred thousand dashes held the whole API for most
// of a minute every time its voucher was opened.
const LINE_CEILING = 240;

/** What stands in front of a number once the number is gone, without
 *  the punctuation, open bracket and label that only led up to it. */
function beforeNumber(text) {
  let name = text;
  for (let before = null; before !== name;) {
    before = name;
    name = name.replace(DANGLING, "").replace(NUMBER_LABEL, "$1");
    // "ALI KHAN (child," : the bracket opened for the part just dropped.
    const open = Math.max(name.lastIndexOf("("), name.lastIndexOf("["));
    if (open >= 0 && !/[)\]]/.test(name.slice(open))) {
      name = name.slice(0, open);
    }
  }
  return name;
}

function travellerName(line) {
  const typed = String(line || "").trim().slice(0, LINE_CEILING)
    .replace(LIST_NUMBER, "").trim();
  // A line from the Traveller Register ("Name · Passport … · Male"):
  // the name is what stands before the first middle dot.
  const first = typed.split(/\s+\u00b7\s+/)[0].trim();
  if (first && first !== typed && !HOLDS_NUMBER.test(first)) {
    return clip(first, 80);
  }
  const hit = typed.search(HOLDS_NUMBER);
  if (hit < 0) return clip(typed, 80);
  // Back to the start of the word the digit or the @ sits in.
  const name = beforeNumber(typed.slice(0, hit).replace(/\S+$/, ""));
  if (name) return clip(name, 80);
  // The number came first. What follows the LAST word holding a digit
  // or an @ carries neither, so it can only be words; words that are
  // nothing but a label ("0300 1234567 mobile") are not a traveller.
  const after = typed.replace(/^.*[\p{Nd}@]\S*/su, "").replace(LEADING, "")
    .trim();
  return beforeNumber(after) ? clip(after, 80) : "";
}

/** "2 adults, 1 child" from a package booking's three counts, or "". */
function headCount(fields) {
  // A count is one to three digits and nothing else. The box is free
  // text, and reading its leading digits printed "2 adults" for "2+1"
  // and "1 infant" for "1.5": a figure the desk did not type. Anything
  // that is not a plain count is left off rather than guessed.
  const n = (k) => {
    const s = clip((fields || {})[k], 40);
    return /^\d{1,3}$/.test(s) ? parseInt(s, 10) : 0;
  };
  const out = [];
  const a = n("adults"), ch = n("children"), inf = n("infants");
  if (a) out.push(`${a} ${a === 1 ? "adult" : "adults"}`);
  if (ch) out.push(`${ch} ${ch === 1 ? "child" : "children"}`);
  if (inf) out.push(`${inf} ${inf === 1 ? "infant" : "infants"}`);
  return out.join(", ");
}

/** The voucher record filed against one component, or an empty object. */
function voucherOf(booking, componentId) {
  const all = (booking || {}).vouchers || {};
  return all[String(componentId || "")] || {};
}

/** The component with this id, or null. */
function componentOf(booking, componentId) {
  const list = ((booking || {}).components || []);
  for (const c of list) {
    if (String((c || {}).id || "") === String(componentId || "")) return c;
  }
  return null;
}

/**
 * The reasons this component cannot be handed a voucher yet.
 *
 * Deliberately checked HERE as well as by the engine: the engine's
 * question is "does the document have holes in it", and this one's is
 * "does this booking actually exist yet". A component the supplier has
 * not confirmed has no voucher to give, whatever fields happen to be
 * filled in.
 */
function bookingVoucherBlockers(booking, componentId) {
  const b = booking || {};
  const out = [];
  const c = componentOf(b, componentId);
  if (!c) return ["That service is not on this booking any more."];
  if (String(b.stage || "") === "cancelled") {
    out.push("This booking is cancelled. Cancel the voucher instead of " +
      "issuing one.");
  }
  if (!clip(b.customerName)) {
    out.push("The booking has no customer name.");
  }
  if (String(c.status || "") !== "confirmed") {
    out.push("The supplier has not confirmed this service yet — a held " +
      "reservation is not a voucher.");
  }
  if (!clip(c.supplierRef)) {
    out.push("No supplier reference on this service. The traveller " +
      "would have nothing to quote at the counter.");
  }
  return out;
}

/**
 * The `hotelRequests`-shaped object the voucher engine reads.
 *
 * `issuedDocument.extracted` is the channel the engine expects a
 * supplier's own confirmation to arrive through. A Booking CRM component
 * IS that confirmation, typed by the desk instead of read off a scan —
 * so it goes in the same place rather than through a second path.
 */
function bookingVoucherRequest(booking, componentId) {
  const b = booking || {};
  const c = componentOf(b, componentId) || {};
  const kind = clip(c.kind, 40) || "other";
  const map = FIELD_MAP[kind] || FIELD_MAP.other || {};
  const extracted = {};

  for (const [k, v] of Object.entries(c.fields || {})) {
    const key = map[k] || k;
    const s = LIST_FIELDS.has(k) ? clipList(v) : clip(v);
    if (s) extracted[key] = s;
  }

  const [startKey, endKey] = DATE_MAP[kind] || DATE_MAP.other;
  const [startClock, endClock] = TIME_MAP[kind] || [null, null];
  if (startKey && c.startAt && !extracted[startKey]) {
    extracted[startKey] = isoDate(c.startAt);
    if (startClock && !extracted[startClock] && localTime(c.startAt)) {
      extracted[startClock] = localTime(c.startAt);
    }
  }
  if (endKey && c.endAt && !extracted[endKey]) {
    extracted[endKey] = isoDate(c.endAt);
    if (endClock && !extracted[endClock] && localTime(c.endAt)) {
      extracted[endClock] = localTime(c.endAt);
    }
  }
  // A service whose end has a clock but no date row of its own (a
  // transfer: DATE_MAP's end is null). The clock prints beside the
  // drop-off point; when the drop-off falls on another day than the
  // pick-up, the day is printed with it, because "02:15" alone would
  // read as the same night.
  // Where the console kept the picked clock as text (it writes
  // `serviceDate` with it), a drop-off with no hour in that text had
  // no hour picked: reading one off the instant would print the
  // saving device's midnight as "02:00" in Lahore.
  if (!endKey && endClock && c.endAt && !extracted[endClock] &&
      !clip((c.fields || {}).serviceDate) && localTime(c.endAt)) {
    const sameDay = !c.startAt || isoDate(c.startAt) === isoDate(c.endAt);
    extracted[endClock] = sameDay
      ? localTime(c.endAt)
      : `${isoDate(c.endAt)} ${localTime(c.endAt)}`;
  }

  // The travellers typed on a package booking ("one per line, as
  // printed in the passport") are the names its voucher must carry.
  // The engine reads them as `passengerNames`, "; "-joined; the booking
  // field is `travellers`, so they never reached the document. Names
  // only: no passport number is read from anywhere here, and one typed
  // beside a name is left off (travellerName).
  if (kind === "hotel") {
    // What the reception desk reads: how many nights, and where.
    const a = Date.parse(extracted.checkIn), z = Date.parse(extracted.checkOut);
    if (!extracted.nights && Number.isFinite(a) && Number.isFinite(z) && z > a) {
      extracted.nights = String(Math.round((z - a) / 86400000));
    }
    const country = clip((c.fields || {}).country, 60);
    if (country && extracted.city && !extracted.city.includes(country)) {
      extracted.city = `${extracted.city}, ${country}`;
    }
    delete extracted.country;
    // The clock is the booking's (Pakistan); say so, the hotel may be
    // two hours behind.
    for (const k of ["checkInTime", "checkOutTime"]) {
      if (/^\d{2}:\d{2}$/.test(extracted[k] || "")) extracted[k] += " PKT";
    }
  }

  if (!extracted.passengerNames) {
    const typed = String((c.fields || {}).travellers || "")
      .split(/\r?\n|;/).map(travellerName).filter(Boolean);
    if (typed.length) {
      extracted.passengerNames = typed.slice(0, 60).join("; ");
    }
  }
  delete extracted.travellers;

  // A tour's head-count is typed as adults / children / infants; its
  // voucher prints one "Travellers" line. A figure the desk typed
  // itself is kept.
  if (!extracted.pax) {
    const heads = headCount(c.fields);
    if (heads) extracted.pax = heads;
  }

  const ref = clip(c.supplierRef, 60);
  if (ref) {
    extracted.confirmationNumber = extracted.confirmationNumber || ref;
    // An airline reference is a PNR wherever it is printed.
    if (kind === "flight" || kind === "groupTicket") {
      extracted.pnr = extracted.pnr || ref;
    }
  }
  if (clip(c.supplierName) && kind === "hotel" && !extracted.hotelName) {
    extracted.hotelName = clip(c.supplierName, 120);
  }

  const filed = voucherOf(b, componentId);
  return {
    number: clip(b.number, 40),
    serviceKey: kind,
    customerName: clip(b.customerName, 90),
    phone: clip(b.phone, 40),
    email: clip(b.email, 90),
    voucherNumber: clip(filed.number, 40),
    voucherKey: clip(filed.key, 64),
    issuedDocument: { reference: ref, extracted },
    // The desk's per-voucher corrections, if it has typed any. Same
    // precedence as everywhere else: a person beats a projection.
    voucherFields: (c.voucherFields || {}),
  };
}

module.exports = {
  bookingVoucherRequest, bookingVoucherBlockers, componentOf, voucherOf,
  FIELD_MAP, DATE_MAP,
};
