/**
 * Service imports and bulk posting to an agent's account.
 *
 * A sheet of travellers (visa), tickets, hotel stays or transfers is
 * imported, each row is allocated to a travel agent, and Accounts posts
 * the allocated rows: one invoice per agent with a line per row, and its
 * sale voucher in the ledger. Import, allocation, posting and payment are
 * four separate facts on a row and are never inferred from one another.
 *
 * `postingRows` and `postingBatches` are opened by no Firestore rule:
 * only the API server reads and writes them.
 */
const crypto = require("crypto");
const { isClosed, monthOf, monthLabel } = require("./safeguards.js");
const { datesOf, showDate } = require("./visa-travel.js");
const hp = require("./hotel-pricing.js");

const MAX_ROWS = 2000;
const MAX_POST = 200;

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
const norm = (h) => String(h || "").toLowerCase().replace(/[^a-z0-9]/g, "");

/** Excel's own day count of 1 January 2000, and of 1 January 1920. */
const DAY_2000 = 36526;
const DAY_1920 = 7306;

/**
 * `yyyy-MM-dd` from the ways a sheet writes a date; null when not one. [since]
 * is the first day that is read from Excel's day count. From 1920 on it is a
 * birthday, and that lies behind us: "15/03/85" is 1985, not 2085.
 */
function sheetDate(raw, since = DAY_2000) {
  const birth = since === DAY_1920;
  const s = clip(raw, 40);
  if (!s) return "";
  const ymd = (y, m, d) => {
    const near = y < 100 ? 2000 + y : y;
    const yy = birth && y < 100 && near > new Date().getUTCFullYear()
      ? near - 100 : near;
    const t = new Date(Date.UTC(yy, m - 1, d));
    return t.getUTCFullYear() === yy && t.getUTCMonth() === m - 1 &&
      t.getUTCDate() === d
      ? `${yy}-${String(m).padStart(2, "0")}-${String(d).padStart(2, "0")}`
      : null;
  };
  let m = /^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:[T ].*)?$/.exec(s);
  if (m) return ymd(+m[1], +m[2], +m[3]);
  m = /^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2}|\d{4})$/.exec(s);
  if (m) return ymd(+m[3], +m[2], +m[1]);
  m = /^(\d{1,2})[-/ ]([A-Za-z]{3})[A-Za-z]*[-/ ,]+(\d{2}|\d{4})$/.exec(s);
  if (m) {
    const mo = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep",
      "oct", "nov", "dec"].indexOf(m[2].toLowerCase());
    return mo < 0 ? null : ymd(+m[3], mo + 1, +m[1]);
  }
  // Excel's own day count, from 2000 on (a birthday from 1920): a bare "10" is
  // a day of the month, and "010185" is no count.
  const serial = since > 1 && !/^[1-9]\d*(\.\d+)?$/.test(s) ? NaN : Number(s);
  if (Number.isFinite(serial) && serial >= since && serial < 110000) {
    const d = new Date(Date.UTC(1899, 11, 30) + Math.floor(serial) * 86400000);
    return ymd(d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate());
  }
  return null;
}

/**
 * A date typed in a window, read the way a sheet's is; left as typed
 * when it is not one, so the row's check can say so. A date that was
 * not sent stays undefined.
 */
const typedDate = (v) => (v === undefined ? undefined
  : sheetDate(v) ?? clip(v, 200));

/** Whole rupees from "45,000", "Rs 45000.00"; null when not a number. */
function money(raw) {
  const s = clip(raw, 30).replace(/(rs\.?|pkr|,|\s)/gi, "");
  if (!s) return 0;
  const n = Number(s);
  return Number.isFinite(n) && n >= 0 && n < 1e10 ? Math.round(n * 100) / 100 : null;
}

/** Rupees as a sheet writes them; then other money, by its code. */
const RUPEES = /(^|[^a-z])(pkr|rs|rupees?)([^a-z]|$)|₨|روپ/i;
const OTHER_MONEY = [
  ["INR", /(^|[^a-z])(inr|indian)([^a-z]|$)|₹/i],
  ["SAR", /(^|[^a-z])(sar|sr|riyals?)([^a-z]|$)|﷼|ر\.\s?س|ریال|ريال/i],
  ["AED", /(^|[^a-z])(aed|dhs?|dirhams?)([^a-z]|$)|د\.\s?إ/i],
  ["USD", /(^|[^a-z])(usd|dollars?)([^a-z]|$)|\$/i],
  ["EUR", /(^|[^a-z])(eur|euros?)([^a-z]|$)|€/i],
  ["GBP", /(^|[^a-z])(gbp|pounds?)([^a-z]|$)|£/i],
  ...["QAR", "OMR", "KWD", "BHD", "TRY", "MYR", "THB", "CNY", "CAD", "AUD",
    "SGD", "IDR", "EGP", "JOD", "AZN", "GEL", "LKR", "BDT", "JPY", "CHF"]
    .map((c) => [c, new RegExp(`(^|[^a-z])${c}([^a-z]|$)`, "i")])];

/** The currency a cell names: "SAR", "PKR", or "" when it names none. */
function currencyIn(raw) {
  const s = clip(raw, 200);
  const [code] = OTHER_MONEY.find(([, says]) => says.test(s)) || [];
  return code || (RUPEES.test(s) ? "PKR" : "");
}

/** Why the cell [v] of [label] is no rupee amount, in words. */
function notRupees(label, v) {
  const c = currencyIn(v);
  return !c || c === "PKR" ? `${label} "${v}" is not an amount.`
    : `${label.replace(" (PKR)", "")} "${v}" is not a rupee amount. Write ` +
      `rupees only here; a price in ${c} is typed when posting.`;
}

const F = (key, label, type, aliases, required = false) =>
  ({ key, label, type, required, aliases: [norm(label), ...aliases] });

const AGENT = F("agent", "Agent", "text", ["agentname", "agency", "account",
  "b2bagent", "party"]);
const SALE = F("salePkr", "Sale amount (PKR)", "money", ["sale", "saleamount",
  "amount", "price", "sellingprice", "salepkr", "fare", "total", "rate"]);
const NOTE = F("note", "Note", "text", ["notes", "remarks", "remark"]);

/** The parts that are there, with one space between them. */
const spaced = (...parts) => parts.map((x) => clip(x, 200)).filter(Boolean)
  .join(" ");

/**
 * Each service: its ledger department, its columns, what makes a row unique.
 *
 * `fields`: every column that is read, whatever the sheet calls it. Their
 * order is part of the identity of a Failed row (posting-import.js), so a
 * new one is marked `added` and never changes who an old row is.
 * `compared`: read as well, but only to check the others.
 * `template`: the sheet staff download, in this order; Agent stands last,
 * so that nobody writes the agency into the traveller's name.
 * `need`: "To fill in later"; of a pair one is enough.
 * `key`: what a row is known by, and stored under. `apart`: when two rows of
 * one key are two bookings all the same.
 * `table`, `line`: what the lists show of a row (see [columnsOf]).
 */
const SERVICES = {
  visa: {
    label: "Visa", dept: "visas", category: "Visa", noun: "traveller",
    fields: [
      F("name", "Passenger name", "text", ["name", "fullname", "travelername",
        "travellername", "pilgrimname", "paxname", "nameasperpassport"], true),
      F("passportNumber", "Passport number", "passport", ["passport",
        "passportno", "ppno", "ppnumber"], true),
      F("nationality", "Nationality", "text", ["nationalityaspassport"]),
      F("country", "Visa country", "text", ["country", "destination",
        "visacountry", "countryofvisa"]),
      F("dateOfBirth", "Date of birth", "date", ["dob", "birthdate"]),
      F("passportExpiry", "Passport expiry", "date", ["expiry", "expirydate",
        "dateofexpiry", "doe"]),
      F("visaType", "Visa type", "text", ["visa", "type", "visacategory"],
        true),
      F("gender", "Gender", "gender", ["sex", "malefemale", "gendermf",
        "sexmf", "mf", "genderofpassenger", "passengergender"]),
      F("visaNumber", "Visa number", "text", ["visano"]),
      F("applicationDate", "Application date", "date", ["applied",
        "applieddate", "submissiondate", "submitted"]),
      F("issueDate", "Visa issue date", "date", ["issued", "issuedate",
        "dateofissue"]),
      F("visaExpiry", "Visa expiry", "date", ["visaexpirydate",
        "visavalidtill", "validtill", "validuntil"]),
      F("travelDate", "Travel date", "date", ["departure", "departuredate",
        "traveldate"]),
      F("returnDate", "Return date", "date", ["return", "returndate"]),
      F("group", "Group", "text", ["groupname", "groupno", "groupnumber"]),
      AGENT, SALE, NOTE,
    ],
    // The owner's import format (19 Dec): who, which passport, which
    // visa, male or female. Nationality, expiry and country are still
    // read when a sheet carries them, and otherwise filled in later.
    template: ["name", "passportNumber", "visaType", "gender",
      "travelDate", "returnDate", "agent"],
    need: ["nationality", "passportExpiry", "country", "gender",
      "travelDate"],
    table: ["name", "passportNumber", "visaType", "gender", "travelDate"],
    line: ["passportNumber", "visaType"],
    key: (f) => `${f.passportNumber}|${f.visaType.toLowerCase()}`,
    // A visa is one trip: the same passport on another travel date is a second
    // visa. Without a date it is taken for the same one. Until 22 December a
    // second one read "Already imported".
    apart: (a, b) => !!a.travelDate && !!b.travelDate &&
      a.travelDate !== b.travelDate,
    // "Umrah Visa" is not "Umrah Visa visa".
    title: (f) => `${/visa\s*$/i.test(String(f.visaType)) ? f.visaType : `${f.visaType} visa`} — ${f.name}`,
  },
  ticket: {
    label: "Ticket", dept: "ticketing", category: "Air Ticket",
    noun: "ticket",
    fields: [
      F("name", "Passenger name", "text", ["name", "passenger", "paxname",
        "travelername"], true),
      F("passportNumber", "Passport number", "passport", ["passport",
        "passportno", "ppno"]),
      F("pnr", "PNR", "text", ["bookingreference", "bookingref"]),
      F("ticketNumber", "Ticket number", "text", ["ticketno", "eticket",
        "eticketnumber"]),
      F("airline", "Airline", "text", ["carrier"]),
      F("sector", "Route", "text", ["sector", "segments", "routing",
        "fromto"]),
      F("travelDate", "Travel date", "date", ["departure", "departuredate",
        "date", "flightdate"]),
      F("returnDate", "Return date", "date", ["return", "arrivaldate"]),
      F("flightNumber", "Flight number", "text", ["flight", "flightno"]),
      F("baggage", "Baggage", "text", ["luggage"]),
      AGENT, SALE, NOTE,
    ],
    template: ["name", "passportNumber", "pnr", "ticketNumber", "airline",
      "sector", "travelDate", "agent"],
    need: [["pnr", "ticketNumber"], "airline", "sector", "travelDate"],
    table: ["name", "passportNumber", "pnr", "ticketNumber", "sector"],
    line: ["pnr", "ticketNumber", "sector", "travelDate"],
    key: (f) => f.ticketNumber
      ? `t:${f.ticketNumber.replace(/\s/g, "")}`
      : `${f.pnr.toUpperCase()}|${f.name.toLowerCase()}|${f.travelDate}`,
    title: (f) => `${spaced("Air ticket", f.sector)} — ${f.name}`,
  },
  hotel: {
    label: "Hotel", dept: "hotels", category: "Hotel", noun: "booking",
    fields: [
      F("name", "Guest name", "text", ["name", "guest", "leadguest",
        "travelername"], true),
      F("hotel", "Hotel", "text", ["hotelname", "property"], true),
      F("city", "City", "text", ["location"]),
      F("checkIn", "Check-in", "date", ["checkindate", "arrival", "from"]),
      F("checkOut", "Check-out", "date", ["checkoutdate", "departure", "to"]),
      // Rooms are what a stay is priced and paid by: see [unreadOf].
      { ...F("rooms", "Rooms", "int", ["room", "noofrooms"]), holds: true },
      F("guests", "Guests", "int", ["pax", "persons", "noofguests"]),
      F("roomType", "Room type", "text", ["roomcategory", "sharing"]),
      F("confirmationNumber", "Confirmation number", "text", ["confirmation",
        "confirmationno", "hcn", "bookingreference"]),
      AGENT, SALE, NOTE,
    ],
    // Nights follow from the two dates. A sheet's own figure is only held
    // against them, so it is no field of its own.
    compared: [F("nights", "Nights", "int", ["night", "noofnights",
      "numberofnights", "totalnights"])],
    template: ["name", "hotel", "city", "checkIn", "checkOut", "rooms",
      "guests", "roomType", "confirmationNumber", "agent"],
    need: ["city", "checkIn", "checkOut"],
    table: ["name", "hotel", "checkIn", "checkOut", "confirmationNumber"],
    line: ["hotel", "checkIn", "checkOut", "nights", "rooms", "guests"],
    key: (f) => f.confirmationNumber
      ? `c:${f.confirmationNumber.toUpperCase()}`
      : `${f.name.toLowerCase()}|${f.hotel.toLowerCase()}|${f.checkIn}`,
    // A group stays under one confirmation number: each guest is a row, and so
    // is each of his stays. Until 22 December nine of ten guests were "in the
    // file twice".
    apart: (a, b) => flat(a.name) !== flat(b.name) ||
      (!!a.checkIn && !!b.checkIn && a.checkIn !== b.checkIn),
    title: (f) => `${[f.hotel, f.city].filter(Boolean).join(", ")} — ${f.name}`,
    // How a line without a city was written until 22 December.
    titleWas: (f) => `${f.hotel}, ${f.city} — ${f.name}`,
  },
  transport: {
    label: "Transport", dept: "transport", category: "Transport",
    noun: "transfer",
    fields: [
      F("name", "Passenger name", "text", ["name", "leadpassenger", "guest",
        "travelername"], true),
      F("pickup", "Pickup", "text", ["from", "pickuppoint", "pickuplocation"]),
      F("dropoff", "Drop-off", "text", ["drop", "to", "dropoffpoint",
        "droplocation"]),
      F("vehicle", "Vehicle or service", "text", ["vehicle", "vehicletype",
        "service", "servicetype"]),
      F("date", "Date", "date", ["traveldate", "servicedate", "pickupdate"]),
      F("time", "Time", "text", ["pickuptime"]),
      F("passengers", "Passengers", "int", ["pax", "persons"]),
      F("supplier", "Supplier", "text", ["vendor", "transporter"]),
      AGENT, SALE, NOTE,
    ],
    template: ["name", "date", "time", "pickup", "dropoff", "vehicle",
      "passengers", "agent"],
    need: ["pickup", "dropoff", "vehicle", "date"],
    table: ["name", "date", "time", "pickup", "dropoff"],
    line: ["date", "time", "pickup", "dropoff"],
    key: (f) => [f.name, f.date, f.time, f.pickup, f.dropoff]
      .map((s) => String(s).toLowerCase()).join("|"),
    title: (f) => `${spaced(f.vehicle, f.pickup, f.dropoff && "to",
      f.dropoff) || "Transport"} — ${f.name}`,
    // How a line with a gap in its route was written until 22 December.
    titleWas: (f) => `${f.vehicle} ${f.pickup} to ${f.dropoff} — ${f.name}`,
  },
  umrah: {
    label: "Umrah & Hajj", dept: "umrah", category: "Umrah & Hajj",
    noun: "pilgrim",
    fields: [
      F("name", "Pilgrim name", "text", ["name", "fullname", "travelername",
        "passengername", "paxname", "nameasperpassport"], true),
      F("passportNumber", "Passport number", "passport", ["passport",
        "passportno", "ppno", "ppnumber"], true),
      F("package", "Package", "text", ["packagename", "umrahpackage",
        "hajjpackage", "group"], true),
      F("travelDate", "Travel date", "date", ["departure", "departuredate",
        "date"]),
      { ...F("returnDate", "Return date", "date", ["return"]), added: true },
      F("nights", "Nights", "int", ["days", "duration"]),
      F("makkahHotel", "Makkah hotel", "text", ["makkah", "hotelmakkah"]),
      F("madinahHotel", "Madinah hotel", "text", ["madinah", "madina",
        "hotelmadinah"]),
      F("roomType", "Room type", "text", ["room", "sharing"]),
      F("supplier", "Supplier", "text", ["vendor"]),
      AGENT, SALE, NOTE,
    ],
    template: ["name", "passportNumber", "package", "travelDate",
      "returnDate", "nights", "makkahHotel", "madinahHotel", "roomType",
      "agent"],
    example: { returnDate: "2027-01-29" },
    need: ["travelDate"],
    table: ["name", "passportNumber", "package", "travelDate", "nights"],
    line: ["package", "travelDate"],
    // Without a travel date the package tells one trip of a pilgrim from
    // the next. Until 22 December nothing did, and his second trip read
    // "Already imported": [keyWas] is how those rows are found again.
    key: (f) => `${String(f.passportNumber).toUpperCase()}|${f.travelDate ||
      `p:${flat(f.package)}`}`,
    keyWas: (f) => `${String(f.passportNumber).toUpperCase()}|${f.travelDate}`,
    sameWas: (stored, f) => flat(stored.package) === flat(f.package),
    title: (f) => `${f.package} — ${f.name}`,
  },
  tour: {
    label: "Tour", dept: "tours", category: "Tour", noun: "traveller",
    fields: [
      F("name", "Traveller name", "text", ["name", "fullname",
        "passengername", "paxname", "leadpassenger"], true),
      F("destination", "Destination", "text", ["country", "tour",
        "tourname", "package"], true),
      F("travelDate", "Travel date", "date", ["departure", "departuredate",
        "date", "startdate"]),
      F("returnDate", "Return date", "date", ["return", "enddate"]),
      F("passengers", "Passengers", "int", ["pax", "persons"]),
      F("passportNumber", "Passport number", "passport", ["passport",
        "passportno", "ppno"]),
      F("supplier", "Supplier", "text", ["vendor"]),
      AGENT, SALE, NOTE,
    ],
    template: ["name", "passportNumber", "destination", "travelDate",
      "returnDate", "passengers", "agent"],
    example: { returnDate: "2027-01-22" },
    need: ["travelDate"],
    table: ["name", "passportNumber", "destination", "travelDate",
      "passengers"],
    line: ["destination", "travelDate"],
    key: (f) => [f.name, f.destination, f.travelDate]
      .map((x) => String(x).toLowerCase()).join("|"),
    title: (f) => `${f.destination} tour — ${f.name}`,
  },
};

const serviceOf = (id) => (Object.prototype.hasOwnProperty.call(SERVICES, id)
  ? SERVICES[id] : null);

/** What the template's example row shows, by field then by type. */
// The example name says what it is, so a real traveller (Muhammad Ali
// is a common name) is never mistaken for it.
const EXAMPLE_NAME = "Muhammad Ali (example)";
const EXAMPLE = {
  name: EXAMPLE_NAME, visaType: "Umrah", gender: "Male",
  pnr: "ABC123", ticketNumber: "1572345678901", sector: "LHE-JED",
  hotel: "Hilton Makkah", confirmationNumber: "HCN123456",
  checkIn: "2027-01-15", checkOut: "2027-01-20",
  pickup: "Jeddah Airport", dropoff: "Makkah hotel",
  package: "15 days Umrah", destination: "Turkey",
  airline: "Sample Air", city: "Makkah", rooms: "2", guests: "4",
  roomType: "Double", time: "14:30", vehicle: "Bus", passengers: "4",
  nights: "14", makkahHotel: "Sample Tower Makkah",
  madinahHotel: "Sample Plaza Madinah",
  agent: "AG-0007 or the exact account name",
};
const EXAMPLE_BY_TYPE = { text: "", passport: "AB1234567",
  date: "2027-01-15", money: "45000", int: "1", gender: "Male" };
const exampleOf = (s, f) => [(s.example || {})[f.key], EXAMPLE[f.key],
  EXAMPLE_BY_TYPE[f.type]].find((x) => x != null);

/**
 * The header row and one example row of a service's template: what
 * identifies the record and, last, whose account it goes to. Rates,
 * vendors and costs are completed in the console before posting; a sheet
 * that carries more columns is still read. The example row is never
 * imported (see [isExampleRow]), so a sheet that keeps it imports only its
 * own rows.
 */
function template(service) {
  const s = serviceOf(service);
  if (!s) return [];
  const cols = s.template.map((k) => s.fields.find((f) => f.key === k));
  return [cols.map((f) => f.label), cols.map((f) => exampleOf(s, f))];
}

/**
 * What the lists show of a row of [service], each { key, label, type }:
 * `table` in the main table and the check window, `wide` on View More,
 * `line` in the second line of a row in the posting window. Not the
 * template: a longer sheet does not make a longer table. The nights of a
 * stay are shown, but never typed.
 */
function columnsOf(service) {
  const s = serviceOf(service);
  if (!s) return { table: [], wide: [], line: [] };
  const known = [...s.fields, ...(s.compared || [])];
  const show = (keys) => keys.map((k) => known.find((f) => f.key === k))
    .map((f) => ({ key: f.key, label: f.label, type: f.type }));
  // Agent has a column of its own on every list.
  const wide = s.template.filter((k) => k !== "agent");
  const out = wide.indexOf("checkOut") + 1;
  if (out) wide.splice(out, 0, "nights");
  return { table: show(s.table), wide: show(wide), line: show(s.line) };
}

/**
 * True for a template's example row: the one named [EXAMPLE_NAME]
 * (however Excel rewrote its numbers and dates), or the example of the
 * templates before 19 Dec, which had no name and only the sample
 * passport and date in it.
 */
function isExampleRow(service, fields) {
  const s = serviceOf(service);
  const f = fields || {};
  if (!s) return false;
  const name = String(f.name == null ? "" : f.name).trim().toLowerCase();
  if (name) return name === EXAMPLE_NAME.toLowerCase();
  // Those templates had no column that was added since.
  const filled = s.fields.filter((x) => !x.added)
    .map((x) => String(f[x.key] == null ? "" : f[x.key]).trim())
    .filter((v) => v && v !== "0");
  return filled.length > 0 &&
    filled.every((v) => v === "AB1234567" || v === "2027-01-15");
}

/**
 * Labels of what is still to be filled in on a row; it never holds a
 * posting back. Of a pair one is enough: "PNR or Ticket number".
 */
function missingOf(service, fields) {
  const s = serviceOf(service);
  const f = fields || {};
  return s ? s.need.map((k) => [k].flat())
    .filter((keys) => keys.every((k) => !clip(f[k], 200)))
    .map((keys) => keys.map((k) => s.fields.find((x) => x.key === k).label)
      .join(" or ")) : [];
}

const GENDER = {
  m: "Male", male: "Male", man: "Male", boy: "Male", mr: "Male",
  "مرد": "Male", "لڑکا": "Male", "ذكر": "Male",
  f: "Female", female: "Female", woman: "Female", girl: "Female",
  mrs: "Female", ms: "Female", miss: "Female",
  "عورت": "Female", "خاتون": "Female", "لڑکی": "Female",
  "أنثى": "Female", "انثى": "Female",
};

/** "Male", "Female" or "" from the ways a sheet writes it. */
function genderOf(raw) {
  const t = String(raw == null ? "" : raw).trim().toLowerCase();
  return GENDER[t] || GENDER[t.replace(/[^a-z]/g, "")] || "";
}

/** Why a count that is none is not taken: `Rooms "2 rooms" is not a …`. */
const notCounted = (field, words) =>
  `${field.label} "${words}" is not a whole number`;
/** A cell that says nothing. */
const NOTHING = /^[-–—./\s]*$|^(n\/?a|nil|none)$/i;
/** The number of rooms or guests [v] says; null when it says none. */
const countOf = (v) => {
  const n = Number(v);
  return Number.isInteger(n) && n >= 0 && n < 1000 ? n : null;
};
/** What stands in the place of a count and is none; "" for a number. */
const wordsIn = (v) => (countOf(v) != null || NOTHING.test(clip(v, 200))
  ? "" : clip(v, 200));

/**
 * What the sheet says where a whole number belongs, by field: { rooms:
 * "2 rooms" }. The words of a count that holds its row stand in its `fields`
 * (it counts as none there, see [counted]); those of any other one are in the
 * note about it, and so are all of them on a row from before 22 December,
 * which failed for it: "2 rooms" was forgotten at the next save, and the stay
 * was posted and paid without its rooms.
 */
function unreadOf(row) {
  const { service, fields, errors, notes } = row || {};
  const s = serviceOf(service);
  const out = {};
  for (const f of s ? s.fields.filter((x) => x.type === "int") : []) {
    const v = (fields || {})[f.key];
    if (countOf(v) > 0) continue;
    const said = [...(Array.isArray(errors) ? errors : []),
      ...(Array.isArray(notes) ? notes : [])].map(String)
      .find((n) => n.startsWith(`${f.label} "`) &&
        /" (is not a whole number|not read; fill in later)/.test(n)) || "";
    const words = wordsIn(v) ||
      wordsIn(said.slice(f.label.length + 2, said.lastIndexOf('" ')));
    if (words) out[f.key] = words;
  }
  return out;
}

/** The [fields] of a row with every count a number: "2 rooms" is none. */
const counted = (service, fields) => ({ ...(fields || {}),
  ...Object.fromEntries(((serviceOf(service) || {}).fields || [])
    .filter((f) => f.type === "int" && wordsIn((fields || {})[f.key]))
    .map((f) => [f.key, 0])) });

/**
 * One field cleaned; `error` in plain words when it cannot be, `note` when
 * it was left out and the row is good without it.
 */
function cleanField(field, raw) {
  const v = clip(raw, 200);
  if (!v) {
    return field.required
      ? { value: field.type === "money" ? 0 : "", error: `${field.label} is missing.` }
      : { value: field.type === "money" || field.type === "int" ? 0 : "" };
  }
  if (field.type === "date") {
    // Most travellers were born before 2000: 31121 is 15 March 1985.
    const d = sheetDate(v, field.key === "dateOfBirth" ? DAY_1920 : DAY_2000);
    return d ? { value: d }
      : { value: v, error: `${field.label} "${v}" is not a date.` };
  }
  if (field.type === "money") {
    const n = money(v);
    return n == null
      ? { value: 0, error: notRupees(field.label, v) }
      : { value: n };
  }
  if (field.type === "int") {
    // Never an error: the count is filled in later, and a price that
    // needs it holds the row back until then. One that holds the row by
    // itself keeps the words of the sheet.
    const n = countOf(v);
    if (n != null) return { value: n };
    if (field.holds && NOTHING.test(v)) return { value: 0 };
    return field.holds ? { value: v, note: `${notCounted(field, v)}.` }
      : { value: 0, note: `${field.label} "${v}" not read; fill in later.` };
  }
  if (field.type === "gender") {
    // Never an error: a detail does not hold a row back (owner, 17 Dec).
    // What is not plainly male or female is left blank, and the row is
    // reminded to fill it in.
    return { value: genderOf(v) };
  }
  if (field.type === "passport") {
    const p = v.toUpperCase().replace(/[^A-Z0-9]/g, "");
    return /^[A-Z0-9]{6,12}$/.test(p) ? { value: p }
      : { value: p, error: `${field.label} "${v}" does not look like a passport number.` };
  }
  return { value: v };
}

/**
 * The nights a sheet says for a stay ([raw]), held against its two dates:
 * { error } when they contradict each other, { note } when there is nothing
 * to compare. The dates decide; the figure itself is never kept.
 */
function nightsCheck({ checkIn, checkOut }, raw) {
  const said = clip(raw, 40);
  if (!said || Number(said) === 0) return {};
  const n = hp.nightsSaid(said);
  if (n == null) {
    return { note: `Nights "${said}" not read; they follow from the dates.` };
  }
  if (!checkIn || !checkOut) {
    return { note: `Nights ${n} in the sheet, but check-in or check-out is ` +
      "missing; fill in the dates." };
  }
  const { nights, dated } = hp.stayOf({ checkIn, checkOut });
  if (!dated || checkOut < checkIn || n === nights) return {};
  return { error: `Nights ${n} in the sheet, but ${showDate(checkIn)} to ` +
    `${showDate(checkOut)} is ${nights} night${nights === 1 ? "" : "s"}. ` +
    "Correct the dates or the nights." };
}

/**
 * Cleans one row of named values. Returns { fields, errors, notes }: an
 * error fails the row, a note is worth a look and holds nothing back.
 *
 * A hotel row always gets `fields.nights`, worked out from its dates. What
 * a sheet says for them (`values.nights`) is only compared; a window sends
 * its values through [typedOver], which takes them out.
 */
function cleanRow(service, values) {
  const s = serviceOf(service);
  const fields = {};
  const errors = [];
  const notes = [];
  for (const f of s.fields) {
    const c = cleanField(f, (values || {})[f.key]);
    fields[f.key] = c.value;
    if (c.error) errors.push(c.error);
    if (c.note) notes.push(c.note);
  }
  for (const [a, b, what] of [["checkIn", "checkOut", "Check-out"],
    ["travelDate", "returnDate", "Return date"]]) {
    if (fields[a] && fields[b] && /^\d{4}-/.test(fields[a]) &&
        /^\d{4}-/.test(fields[b]) && fields[b] < fields[a]) {
      errors.push(`${what} is before ${a === "checkIn" ? "check-in" : "the travel date"}.`);
    }
  }
  if (service === "hotel") {
    const { error, note } = nightsCheck(fields, (values || {}).nights);
    if (error) errors.push(error);
    if (note) notes.push(note);
  }
  return { fields: withNights(service, fields), errors, notes };
}

/** The [fields] of a row as they are read: a stay with its nights. */
const withNights = (service, fields) => (service === "hotel"
  ? { ...(fields || {}), nights: hp.stayOf(fields).nights } : fields || {});

/**
 * The values of a stored [row] with what a window typed over them, for
 * [cleanRow]. The nights of a stay are never among them. A count that could
 * not be read stands as an empty box, and an empty box is no answer: the
 * words stay until a number is typed.
 */
function typedOver(row, ...typed) {
  const values = Object.assign({}, row.fields, ...typed);
  if (row.service === "hotel") delete values.nights;
  const unread = unreadOf(row);
  for (const f of serviceOf(row.service).fields) {
    if (f.holds && unread[f.key] && !clip(values[f.key], 200)
      .replace(/^0+$/, "")) values[f.key] = unread[f.key];
  }
  return values;
}

/** What tells one booking of a person from his next, for each service. */
const TRIP = { visa: ["passportNumber", "travelDate"],
  ticket: ["name", "travelDate"], hotel: ["name", "checkIn"],
  transport: ["name", "date", "time"],
  umrah: ["passportNumber", "package", "travelDate"],
  tour: ["name", "travelDate"] };

/**
 * The fields the note [n] of a row of [service] speaks of: the one whose
 * label it begins with, the two dates for the nights of a stay, and what
 * tells two bookings apart for a word about another row ("Same passport as
 * …", "This passport is on another row already … Is this a second trip?").
 */
function spokenOf(service, n) {
  const labels = serviceOf(service).fields.map((f) =>
    [f.key, `${f.key === "salePkr" ? "Sale" : f.label} `]);
  const [own] = labels.filter(([, label]) => String(n).startsWith(label))
    .sort((a, b) => b[1].length - a[1].length);
  if (own) return [own[0]];
  return service === "hotel" && String(n).startsWith("Nights ")
    ? ["checkIn", "checkOut"] : TRIP[service];
}

/**
 * The notes of a [row] after a correction: the [fresh] ones, and every older
 * one until the field it speaks of changes. A corrected city answers no
 * question about the traveller.
 */
function notesLeft(row, fields, fresh) {
  const { service } = row;
  const [was, now] = [row.fields, fields].map((f) => counted(service, f));
  const changed = (k) => flat(was[k]) !== flat(now[k]);
  const settled = (n) => (/is missing; fill in the dates\.$/.test(n)
    ? !!(now.checkIn && now.checkOut) : spokenOf(service, n).some(changed));
  const about = (n) => spokenOf(service, n).join();
  const older = (Array.isArray(row.notes) ? row.notes : []).map(String);
  return [...fresh, ...older.filter((n) => !settled(n) &&
    !fresh.some((m) => m === n || (about(m) === about(n) &&
      m.split(" ")[0] === n.split(" ")[0])))];
}

/** Every column a sheet of service [s] may have, by any of its names. */
const columnsRead = (s) => [...s.fields, ...(s.compared || [])];

/** Which column of the heading row [head] is which: { key: index }. */
function headingsAt(service, head) {
  const at = {};
  (Array.isArray(head) ? head : []).forEach((h, i) => {
    const n = norm(h);
    for (const f of columnsRead(serviceOf(service))) {
      if (at[f.key] == null && f.aliases.includes(n)) at[f.key] = i;
    }
  });
  return at;
}

/**
 * Reads a sheet (first row = column names) for [service]. Every row
 * comes back, valid or not, with its sheet row number, its errors and its
 * notes (what is worth a look and holds nothing back); a row repeated
 * inside the file is marked `duplicate`. `at` is where each column stood.
 *
 * [prepare] is an import's own reading of a row, before it is checked:
 * it is given the cells by name and the whole line, may change the cells,
 * and returns its notes.
 */
function parseTable(service, table, prepare) {
  const s = serviceOf(service);
  if (!s) return { ok: false, error: "Unknown service." };
  const t = Array.isArray(table) ? table : [];
  if (t.length < 2) {
    return { ok: false, error: "The file has no rows under its heading row." };
  }
  if (t.length - 1 > MAX_ROWS) {
    return { ok: false, error:
      `At most ${MAX_ROWS} rows in one file. Split the file.` };
  }
  const at = headingsAt(service, t[0]);
  const missing = s.fields.filter((f) => f.required && at[f.key] == null);
  if (missing.length) {
    return { ok: false, error:
      `The heading row has no column for: ${missing.map((f) => f.label).join(", ")}. Start from the template.` };
  }
  const seen = new Map();
  const rows = [];
  let examples = 0;
  for (let r = 1; r < t.length; r++) {
    const line = Array.isArray(t[r]) ? t[r] : [];
    if (!line.some((c) => clip(c, 5))) continue;
    const values = {};
    for (const f of columnsRead(s)) {
      values[f.key] = at[f.key] == null ? "" : line[at[f.key]];
    }
    // The example is known by what stands in it, whatever is made of that.
    if (isExampleRow(service, cleanRow(service, values).fields)) {
      examples++;
      continue;
    }
    const said = prepare ? prepare(values, line) : [];
    const { fields, errors, notes = [] } = cleanRow(service, values);
    const key = errors.length ? "" : s.key(fields);
    const before = seen.get(key) || [];
    const duplicate = !!key &&
      before.some((f) => !isApart(service, { fields: f }, fields));
    if (key && !duplicate) seen.set(key, [...before, fields]);
    rows.push({ line: r + 1, fields, errors, notes: [...said, ...notes],
      key, duplicate });
  }
  if (!rows.length) {
    return { ok: false, error: examples
      ? "The file only has the template's example row. Add your own rows under the heading row."
      : "The file has no rows." };
  }
  return { ok: true, rows, at,
    columns: s.fields.filter((f) => at[f.key] != null).map((f) => f.key) };
}

const rowId = (service, key) => crypto.createHash("sha1")
  .update(`${service}|${key}`).digest("hex").slice(0, 32);

/** A visa type as two of them are compared: "Umrah Visa" is "Umrah". */
const visaKind = (v) => flat(String(v == null ? "" : v)
  .replace(/\bvisas?\b/gi, " ")) || flat(v);

/** Which field says the day of a booking. */
const DAY = { visa: "travelDate", ticket: "travelDate", hotel: "checkIn",
  transport: "date", umrah: "travelDate", tour: "travelDate" };

/**
 * Every travel date the visa [row] has or had: tracking writes each change
 * down. The sheet it came from still says the first one.
 */
function travelDates(row) {
  const { fields, travel } = row;
  const was = [((travel || {}).history || [])].flat()
    .filter((h) => h && h.action === "dates").flatMap(({ text }) => {
      const days = String(text).match(/\d{2} [A-Z][a-z]{2} \d{4}|—/g) || [];
      // "Travel dates changed from 10 Jan 2027 to — to 12 Jan 2027 to —"
      return [days[0], / changed from /.test(text) ? days[2] : ""];
    });
  return [...new Set([datesOf(row).departure, (fields || {}).travelDate,
    ...was.map((d) => sheetDate(d))])].filter(Boolean);
}

/**
 * Whether the stored [row] and one with [fields], which have one key, are two
 * bookings all the same (`apart` of the service).
 */
function isApart(service, row, fields) {
  const { apart } = serviceOf(service);
  const had = row.fields || {};
  const dates = service === "visa" ? travelDates(row) : [];
  return !!apart && (dates.length ? dates : [had.travelDate]).every((d) =>
    apart({ ...had, travelDate: d }, fields));
}

/**
 * The document a new row with [fields] is stored under: named by its key or,
 * when another booking of that key has the name, by all it says. [taken]
 * knows which names are used.
 */
function freeId(service, fields, taken) {
  const key = serviceOf(service).key(fields);
  const all = `${key}|${JSON.stringify(fields)}`;
  let id = rowId(service, key);
  for (let n = 1; taken(id); n++) {
    id = rowId(service, n === 1 ? all : `${all}|${n}`);
  }
  return id;
}

const sumOfLines = (inv) => (Array.isArray(inv.items) ? inv.items : [])
  .reduce((a, i) =>
    a + (Number(i.qty == null ? 1 : i.qty) || 0) * (Number(i.unitPkr) || 0), 0);

/** The rupees [inv] takes off its lines: by the hundred, and as a sum. */
const discountOf = (inv) =>
  Math.round(sumOfLines(inv) * (Number(inv.discountPct) || 0) / 100) +
    (Number(inv.discountPkr) || 0);

/** What the customer owes on an invoice (same sum as the console). */
function invoiceTotal(inv) {
  return Math.round((sumOfLines(inv) - discountOf(inv) +
    (Number(inv.marginPkr) || 0) + (Number(inv.taxPkr) || 0)) * 100) / 100;
}

/**
 * The four facts of a row as badges. [invoice] is the row's invoice
 * document (or null) and [submittedPkr] what waits there for Accounts.
 */
function statuses(row, invoice, submittedPkr) {
  const failed = row.state === "failed" || row.state === "rejected";
  const posted = !!(row.posting && row.posting.invoice);
  let payment = "";
  if (posted) {
    const inv = invoice || {};
    const total = invoiceTotal(inv);
    const paid = Number(inv.paidPkr) || 0;
    if (inv.status === "cancelled") payment = "Invoice cancelled";
    else if (inv.status === "paid" || (total > 0 && paid >= total)) payment = "Fully Paid";
    else if (paid > 0) payment = "Partially Paid";
    else if ((Number(submittedPkr) || 0) > 0) payment = "Payment Submitted";
    else payment = "Payment Pending";
  }
  return {
    import: row.state === "rejected" ? "Rejected"
      : failed ? "Failed" : "Imported",
    allocation: failed ? ""
      : row.agentId || row.customer ? "Allocated" : "Not Allocated",
    posting: failed ? "" : !posted ? "Not Posted to Agent Account"
      : row.posting.via === "invoice" && row.posting.reserved
        ? "Reserved, awaiting approval"
        : row.posting.account === "customer" ? "Posted to Customer Account"
          : "Posted to Agent Account",
    payment,
    paymentPosted: payment === "Fully Paid" || payment === "Partially Paid",
    submitted: posted && (Number(submittedPkr) || 0) > 0,
  };
}

/**
 * Every reason a row is not posted yet, in the words of the Unposted
 * Entries badges; empty when it can be posted (or is posted).
 */
function postReasons(row) {
  if (row.posting && row.posting.invoice) return [];
  if (row.state === "rejected") return ["Set aside"];
  if (row.state !== "imported") return ["Validation required"];
  // Details still missing (nationality, passport expiry…) never hold a
  // posting back: they are a reminder (`missing` on the row), filled
  // in later. Owner decision 2026-12-17.
  const out = [];
  if (!row.agentId) out.push("Agent not selected");
  // The sheet says something about its rooms, and nobody knows how many.
  const unread = unreadOf(row);
  const lost = serviceOf(row.service).fields.filter((f) =>
    f.holds && unread[f.key]);
  out.push(...lost.map((f) => notCounted(f, unread[f.key])));
  // A stay priced per room, night or person waits for that count, on the
  // selling side and on the cost side.
  const waits = hp.waitingFor(hp.pricingFor(row), row.fields);
  // What is said of the count above is not said again as "not stated".
  const other = (w) => !lost.some((f) => w.startsWith(`${f.label} not `));
  if (waits.length) out.push(...waits.filter(other));
  else if (!(Number(row.fields && row.fields.salePkr) > 0)) out.push("Rate required");
  const c = row.cost || {};
  const costWaits = hp.waitingFor(hp.costPricingFor(row), row.fields);
  out.push(...costWaits.filter((w) => !waits.includes(w) && other(w)));
  if ((Number(c.costPkr) > 0 || costWaits.length > 0) !== !!c.vendorId) {
    out.push(c.vendorId ? "Cost missing" : "Vendor missing");
  }
  return out;
}

/** Why a row cannot be posted yet; "" when it can. */
function postBlock(row) {
  return postReasons(row).join(". ");
}

/**
 * A price typed in another currency, kept as it was typed:
 * { currency, amount, rate } or null when it is not one.
 */
function cleanFx(raw) {
  const x = raw && typeof raw === "object" ? raw : {};
  const currency = String(x.currency || "").toUpperCase().slice(0, 3);
  const amount = Number(String(x.amount == null ? "" : x.amount).replace(/,/g, ""));
  const rate = Number(String(x.rate == null ? "" : x.rate).replace(/,/g, ""));
  if (!/^[A-Z]{3}$/.test(currency) || currency === "PKR") return null;
  if (!(amount > 0) || !(rate > 0)) return null;
  return { currency, amount: Math.round(amount * 100) / 100,
    rate: Math.round(rate * 1e6) / 1e6 };
}

/**
 * The same, while it comes to the rupees [pkr]; null when it does not:
 * the rupees were changed since.
 */
function fxForPkr(raw, pkr) {
  const fx = cleanFx(raw);
  return fx && Math.abs(fx.amount * fx.rate - (Number(pkr) || 0)) < 1
    ? fx : null;
}

/** "SAR 470 at ROE 77" for an amount typed in another currency. */
function fxNote(fx) {
  return fx && fx.currency
    ? `${fx.currency} ${fx.amount} at ROE ${fx.rate}` : "";
}

/** The same read back from what an invoice line was "Priced at". */
function lineFx(item) {
  const d = ((item || {}).details || []).find((x) => x && x.l === "Priced at");
  const m = /^([A-Z]{3}) ([0-9.]+) at ROE ([0-9.]+)$/.exec(
    String((d || {}).v || ""));
  return m && cleanFx({ currency: m[1], amount: m[2], rate: m[3] });
}

/**
 * The price in another currency behind the selling rate of [row]: that of
 * its price per room, night or person, when it has one; else the one kept
 * on it (`pricedAt`), else (posted before it was kept there) the one its
 * own invoice [line] says. Null when it does not come to the rate: the
 * rupees were changed since.
 *
 * On a big stay the rounding of each night can come to more than the rupee
 * [fxForPkr] allows, so a price that holds is asked first.
 */
function pricedAt(row, line) {
  const priced = hp.pricingFor(row);
  if (priced) return hp.priceNote(priced);
  const pkr = ((row || {}).fields || {}).salePkr;
  const kept = (row || {}).pricedAt;
  const own = fxForPkr(kept, pkr);
  return own ? { ...own, ...marksOn(kept) } : fxForPkr(lineFx(line), pkr);
}

/** Where a price's rate of exchange came from, as it stands on [note]. */
const marksOn = (note) => (note && note.roeSource ? {
  roeSource: String(note.roeSource), roeDate: String(note.roeDate || ""),
  roeReason: String(note.roeReason || "") } : {});

/**
 * What a posted row takes along when it goes back to Unposted, to be
 * said again when it is posted again: the Description written at
 * posting, and the price in another currency ([line] is its own line,
 * while the invoice still has it).
 */
function keptOnReturn(row, line) {
  const description = clip(((row || {}).posting || {}).description, 500);
  const price = pricedAt(row, line);
  return { ...(description ? { description } : {}),
    ...(price ? { pricedAt: price } : {}) };
}

/** True for one price in another currency said twice. */
const sameNote = (a, b) => !!a && !!b && a.currency === b.currency &&
  Number(a.amount) === Number(b.amount) && Number(a.rate) === Number(b.rate);

/**
 * True when a window sent back the vendor cost of [row] as the entry has
 * it: the same vendor and the same rupees, and the same price in another
 * currency when the window says one ([fx] undefined: it shows rupees
 * alone). Such a cost keeps the currency it was entered in.
 *
 * [pricing] is how a stay's cost is charged, when the window says that too:
 * another way to the same rupees is a change. A cost from before there were
 * ways to charge is a total.
 */
function sameCost(row, vendorId, costPkr, fx, pricing) {
  const was = (row || {}).cost;
  if (!was || was.vendorId !== vendorId ||
      (Number(was.costPkr) || 0) !== costPkr) return false;
  if (pricing) return hp.samePrice(costPricing(row), pricing);
  return fx === undefined || (was.fx ? sameNote(fx, was.fx) : !fx);
}

/**
 * [pkr] for the whole stay of [row], with its price in another currency
 * [note], as the price it is: a total.
 */
function asTotal(row, pkr, note) {
  const fx = cleanFx(note);
  return { ...hp.workOut({ basis: "total", rate: fx ? fx.amount : pkr,
    currency: fx ? fx.currency : "PKR", roe: fx ? fx.rate : 1,
    ...marksOn(note) }, hp.stayOf(row.fields)), amountPkr: pkr };
}

/**
 * The price behind the vendor cost of a hotel [row]: as it was entered, or
 * the whole amount as a total. Null for every other service.
 */
const costPricing = (row) => (row && row.cost && row.service === "hotel"
  ? hp.costPricingFor(row) ||
    asTotal(row, Number(row.cost.costPkr) || 0, row.cost.fx) : null);

/** The same behind its selling amount. */
const sellingPricing = (row) => (row && row.service === "hotel"
  ? hp.pricingFor(row) || asTotal(row,
    Number((row.fields || {}).salePkr) || 0, pricedAt(row)) : null);

/**
 * Counts for the Unposted Entries Center, from the stored rows.
 * `noVendor` (the "Vendor not entered" badge) counts unposted rows with
 * no vendor chosen; `noCost` (Service Costing, "Imported entries with no
 * vendor cost") counts unposted rows with no cost amount, vendor chosen
 * or not.
 */
function summarise(rows) {
  const z = () => ({ total: 0, posted: 0, unposted: 0, ready: 0,
    incomplete: 0, noAgent: 0, noRate: 0, noVendor: 0, noCost: 0,
    invalid: 0, failed: 0 });
  const by = {};
  const all = z();
  for (const r of rows) {
    if (r.state === "rejected" || !serviceOf(r.service)) continue;
    const c = by[r.service] || (by[r.service] = z());
    for (const t of [c, all]) {
      t.total++;
      if (r.posting && r.posting.invoice) {
        t.posted++;
        continue;
      }
      t.unposted++;
      const why = postReasons(r);
      if (!why.length) t.ready++;
      if (r.state !== "imported") t.invalid++;
      if (missingOf(r.service, r.fields).length) t.incomplete++;
      if (why.includes("Agent not selected")) t.noAgent++;
      if (why.includes("Rate required")) t.noRate++;
      if (!(r.cost && r.cost.vendorId)) t.noVendor++;
      if (!(Number((r.cost || {}).costPkr) > 0)) t.noCost++;
      if (r.postError && r.postError.reason) t.failed++;
    }
  }
  return { all, services: by };
}

/** Invoice status from its total and what has been paid on it. */
function statusForInvoice(total, paid) {
  const t = Number(total) || 0;
  const p = Number(paid) || 0;
  if (t > 0 && p >= t) return "paid";
  return p > 0 ? "partial" : "unpaid";
}

/**
 * Which invoice line is this posting row's: the line stamped with the
 * row id when it was posted, else (postings from before the stamp) the
 * line with the row's title that charges its posted amount in all. -1 when
 * none matches.
 */
function lineIndexForRow(items, rowId, title, amountPkr) {
  const list = Array.isArray(items) ? items : [];
  const stamped = list.findIndex((i) => i && i.postingRowId === rowId);
  if (stamped >= 0) return stamped;
  return list.findIndex((i) => i && i.title === title &&
    Math.abs(lineTotal(i) - (Number(amountPkr) || 0)) < 0.005);
}

/** What of a row is no fact of the customer's line: who supplies us, too. */
const NOT_ON_LINE = ["agent", "salePkr", "note", "gender", "supplier"];

/**
 * The invoice line of one row: title, amount and every fact as a detail.
 *
 * A stay with a price per room, night or person is written as the invoice
 * editor writes a hotel line: the rate in rupees, times what it is charged
 * for, with its Rate basis and Calculation. The amount of the row is the
 * line's total, never its unit price. Any other row is one line of one.
 */
function invoiceItem(service, row, rowId, description) {
  const s = serviceOf(service);
  const f = withNights(service, counted(service, row.fields));
  const details = s.fields
    .filter((x) => !NOT_ON_LINE.includes(x.key))
    .flatMap((x) => [{ l: x.label, v: String(f[x.key] == null ? "" : f[x.key]) },
      ...(service === "hotel" && x.key === "checkOut"
        ? [{ l: "Nights", v: String(f.nights) }] : [])])
    .filter((d) => d.v && d.v !== "0");
  const price = hp.pricingFor(row);
  if (price && price.qty) details.push(...hp.priceFacts(price));
  const priced = fxNote(pricedAt(row));
  if (priced) details.push({ l: "Priced at", v: priced });
  // Extra information written at posting (owner, 21 Dec): on the
  // invoice line itself, so the invoice and the statement carry it,
  // not only the traveller's name.
  const desc = clip(description, 500);
  if (desc) details.push({ l: "Description", v: desc });
  return { title: s.title(f).slice(0, 200),
    ...(price && price.qty ? { qty: price.qty, unitPkr: price.unitPkr }
      : { qty: 1, unitPkr: cents(f.salePkr) }),
    details, ...(rowId ? { postingRowId: rowId } : {}) };
}

/**
 * The line of a posted row after a correction of the row: it takes the
 * place of [was] on the invoice. The Description written at posting
 * stays on it. A visa's travel date is on it when it was [changed] just
 * now (field keys) or stood there already; one that was only typed in
 * tracking is not put on this one line of the invoice. A quantity typed on
 * the invoice ("3 nights x 10,000") stays while the entry's amount does,
 * unless the entry has a price per night, room or person of its own, or had
 * one ([before], the row until now): then the quantity is that price's.
 */
function correctedLine(service, row, rowId, was, changed, before) {
  const line = invoiceItem(service, row, rowId,
    ((row || {}).posting || {}).description || "");
  if (qtyOf(was) !== 1 && !hp.pricingFor(row) && !hp.pricingFor(before) &&
      Math.abs(lineTotal(was) - lineTotal(line)) < 0.005) {
    Object.assign(line, { qty: was.qty, unitPkr: was.unitPkr });
  }
  if (service !== "visa") return line;
  const had = new Set(((was || {}).details || []).map((d) => d && d.l));
  const off = new Set(serviceOf(service).fields.filter((f) =>
    ["travelDate", "returnDate"].includes(f.key) &&
    !changed.includes(f.key) && !had.has(f.label)).map((f) => f.label));
  return { ...line, details: line.details.filter((d) => !off.has(d.l)) };
}

const cents = (n) => Math.round((Number(n) || 0) * 100) / 100;
/** How many a line is for; a line without a quantity is for one. */
const qtyOf = (item) => (item && item.qty != null
  ? Number(item.qty) || 0 : 1);
/** What a whole line charges. */
const lineTotal = (item) =>
  cents(qtyOf(item) * (Number((item || {}).unitPkr) || 0));

/** True when [item] is stamped with row [id]: proof that it is its line. */
const stampedFor = (item, id) => !!item && (item.postingRowId === id ||
  item.rowId === id || item.rowId === `row:${id}`);

/** The names listed on a line apart from its text. */
const namesOn = (item) => ["travellers", "passengers", "names", "guests"]
  .flatMap((k) => (item && Array.isArray(item[k]) ? item[k] : []))
  .flatMap((t) => (typeof t === "string" ? [t]
    : t ? [t.name, t.passportNumber, t.passport] : []))
  .filter(Boolean);

const detailsOn = (item) => (item && Array.isArray(item.details)
  ? item.details : []).filter(Boolean);
/** One text as it is compared: small letters, single spaces. */
const flat = (v) => String(v == null ? "" : v).toLowerCase()
  .replace(/\s+/g, " ").trim();

/**
 * The line [item] of a posted row after somebody changed its price on the
 * invoice, where it now charges [amountPkr]: without the words of the old
 * price. `Priced at` goes when it does not come to the amount any more. The
 * sum of a stay is worked again at the line's own price, as the invoice
 * editor does for a line it prices again (factsAtPrice), for as long as the
 * quantity is what the stay is charged for; else it goes, with its basis.
 */
function atNewPrice(item, amountPkr) {
  const details = detailsOn(item);
  if (!details.length) return item;
  const said = (label) => (details.find((d) => d.l === label) || {}).v;
  const basis = Object.keys(hp.BASES)
    .find((b) => hp.BASES[b] === said("Rate basis"));
  const [rooms, nights, persons] = ["Rooms", "Nights", "Guests"]
    .map((label) => Number(said(label)) || 0);
  const sum = basis && hp.workOut({ basis, rate: cents(item.unitPkr),
    currency: "PKR", roe: 1 }, { rooms, nights, persons });
  const holds = !!sum && sum.qty === qtyOf(item);
  return { ...item, details: details.filter((d) => (d.l === "Priced at"
    ? !!fxForPkr(lineFx(item), amountPkr)
    : holds || !["Rate basis", "Calculation"].includes(d.l)))
    .map((d) => (d.l === "Calculation" && holds
      ? { ...d, v: hp.hotelWorking(sum) } : d)) };
}

/**
 * The texts of an invoice line that say whose line it is: its title, its
 * notes, the values of its details and the names listed on it. Never a
 * label ("Nationality" is not a traveller called Ali) and never the
 * Description: that is written once for a whole posting and stands on
 * every line of it, so a name in it ("Ali and family") says nothing about
 * this line's traveller. Nor the words of its price.
 */
const lineTexts = (item) => [
  ...["title", "description", "detail", "note"].map((k) => (item || {})[k]),
  ...detailsOn(item).filter((d) => !["description", "rate basis",
    "calculation", "priced at"].includes(flat(d.l))).map((d) => d.v),
  ...namesOn(item)].filter((v) => String(v || "").trim());

/** How many travellers a line lists by itself: "Traveller 3". */
const listedOn = (item) => Math.max(0, ...detailsOn(item).map((d) =>
  Number((/^traveller (\d+)$/.exec(flat(d.l)) || [])[1]) || 0));

/** The service a line's first words name; "" when they name none. */
function lineService(title) {
  const first = flat(title).split(/ · | — | - /)[0].replace(/ x ?\d+$/, "");
  if (/^visas?\b/.test(first) || /\bvisas?$/.test(first)) return "visa";
  if (/^(air ticket|group ticket|ticket)\b/.test(first)) return "ticket";
  if (/^hotel\b/.test(first)) return "hotel";
  if (/^transport\b/.test(first)) return "transport";
  if (/^(umrah|hajj)( \/ hajj)? package\b/.test(first)) return "umrah";
  if (/^tour\b|\btour$/.test(first)) return "tour";
  return "";
}

/** What tells one line of a traveller from another of the same service. */
const MARKS = { ticket: ["pnr", "ticketNumber", "sector"],
  hotel: ["hotel"], umrah: ["package"], tour: ["destination"] };
/** Those of one row; a visa has its type, whether the word "visa" is written
 * with it or not, and a transfer its route, in either spelling. */
function marksOf({ service, fields }) {
  const f = fields || {};
  const route = [flat(f.pickup), flat(f.dropoff)];
  if (service === "transport") {
    return route[0] && route[1]
      ? [route.join(" to "), route.join(" › ")] : [];
  }
  if (service === "visa") return [visaKind(f.visaType)].filter(Boolean);
  return (MARKS[service] || []).map((k) => flat(f[k])).filter(Boolean);
}

/** The PNRs and the ticket numbers the line [item] says are its own. */
function numbersOn(item) {
  const under = (label) => detailsOn(item).filter((d) => label.test(flat(d.l)))
    .map((d) => squeezed(d.v)).filter(Boolean);
  const [, inTitle] = /\bpnr[ :]+([a-z0-9]{5,8})\b/.exec(
    flat((item || {}).title)) || [];
  return { pnr: [...under(/\bpnr\b/), ...(inTitle ? [inTitle] : [])],
    ticketNumber: under(/\bticket (no|number)\b/) };
}
const squeezed = (v) => flat(v).replace(/[^\p{L}\p{N}]/gu, "");

/** [name] as whole words, in any script: "Ali" is not in "Alina". */
const asWords = (name) => new RegExp(
  `(^|[^\\p{L}\\p{N}])${name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}` +
  "(?=$|[^\\p{L}\\p{N}])", "gu");
/** A passport number as it is compared: "ZZ 000 0001" is ZZ0000001. */
const passportCode = (v) => String(v == null ? "" : v).toUpperCase()
  .replace(/[^A-Z0-9]/g, "");
/** The passport of a row, "" for a word such as "N/A". */
const passportOf = (fields) => {
  const code = passportCode((fields || {}).passportNumber ||
    (fields || {}).passport);
  return /\d/.test(code) && code.length > 4 ? code : "";
};

/**
 * The invoice line that carries this row, for rows posted before the
 * line was stamped with the row id: the stamped line, else the line
 * naming this traveller (title or a detail), else the invoice's only
 * line. Null when nothing identifies it — never a guess.
 */
function lineForRow(id, r, invoice) {
  const items = invoice && Array.isArray(invoice.items) ? invoice.items : [];
  const stamped = items.find((i) => stampedFor(i, id));
  if (stamped) return stamped;
  const name = flat((r.fields || {}).name);
  const passport = passportOf(r.fields);
  const named = items.filter((i) => lineTexts(i).some((t) =>
    (passport && passportCode(t).includes(passport)) ||
    (name && asWords(name).test(flat(t)))));
  if (named.length === 1) return named[0];
  return items.length === 1 ? items[0] : null;
}

/** The lines of an invoice as they were compared until 22 December. */
const linesAsWritten = (invoice) =>
  (invoice && Array.isArray(invoice.items) ? invoice.items : [])
    .map((i) => [(i && i.title) || "", Number(i && i.qty) || 1,
      Number(i && i.unitPkr) || 0].join("|")).join("~");

/**
 * An invoice in one text, so that a row a person confirmed stays
 * confirmed only while the invoice is as it was checked (owner, 22 Dec):
 * whose it is, whether it is cancelled, and the title, the quantity, the
 * unit price and the names on every line. Its payment status is not in
 * it: a receipt changes no line.
 */
function invoiceFingerprint(invoice) {
  const inv = invoice || {};
  const items = Array.isArray(inv.items) ? inv.items : [];
  const names = items.map((i) => [...namesOn(i), ...detailsOn(i)
    .filter((d) => /name|passport|travell?er|passenger|pilgrim|guest|pax/i
      .test(String(d.l || ""))).map((d) => d.v)].join(","));
  return ["lines", inv.status === "cancelled" ? "cancelled" : "",
    flat(inv.agentId || inv.customerName), linesAsWritten(inv), ...names]
    .join("~");
}

/**
 * True while [invoice] still is as a person confirmed it. The first form
 * began with the payment status; what comes after it is compared.
 */
function stillAsChecked(confirmed, invoice) {
  const f = String((confirmed || {}).fingerprint || "");
  return !!f && (f === invoiceFingerprint(invoice) || (f.includes("~") &&
    f.slice(f.indexOf("~") + 1) === linesAsWritten(invoice)));
}

/**
 * What invoice sync should do with every posting row stamped on one
 * invoice (owner, 21 Dec): a visa taken off the invoice in Invoices &
 * Receipts must come back Unposted in the Posting Center — agent
 * cleared, selling amount retained, ready to repost to the right
 * account — instead of staying "Posted" to the wrong agent forever.
 *
 * Identity is never guessed. A row's line is certain
 *  1. by its row-id stamp, or, when one line has it, by the very title
 *     the Posting Center gives the row or the title of the line a person
 *     said is its own (posting.lineTitle): the console's invoice editor
 *     keeps a title and drops the stamp. Of two trips with one title the
 *     day on the line says whose it is;
 *  2. by a passport, then a name, that stands on exactly one line with
 *     room for it, wherever on the line (owner, 22 Dec). A visa is never
 *     on the hotel line that lists the same guests: a line that names a
 *     service holds rows of that service only. And a traveller may have
 *     another line there, a second ticket or a fee: a line found by the
 *     name must have a mark of the row ([MARKS]) or its price too. A
 *     passport on one line only of the row's own service needs none, unless
 *     that line says it is another visa or ticket.
 * A hotel or a transport line holds one booking, whatever its quantity
 * (nights, rooms, vehicles); a line of travellers holds as many as its
 * quantity, or as it names. Two rows of one name are one traveller there,
 * unless both passports stand on it.
 *
 * A row with no line is certainly REMOVED only when no line could still
 * be its own: none has room for it and none of its service names it.
 * Else it is `manual`, left exactly as it is for a person, who may
 * confirm it as it stands.
 *
 * The amount follows the line. For a booking that is the whole line, for
 * one of several travellers the unit price. Nothing is written when the
 * amounts agree already, nor from a line without a price for each: a
 * quantity that is not a whole number, a price of 0 or less, one price
 * for a group. For a stay whose quantity was kept when it was posted
 * (posting.qty) only the whole line agrees: its total typed as the price of
 * one night is a change, and not a small one.
 *
 * [rows] is [{ id, row }]; [invoice] the invoice document or null.
 * Returns [{ id, action, amountPkr, paidPkr, reason, line, open, named }]
 * with action one of "keep", "amount" (sync the selling amount),
 * "unpost", "manual"; and with `account` { id, name } when the invoice now
 * belongs to another account than the row (`opts.account`, see [holderOf];
 * without it, the agent the invoice names). `line` is the index of the row's
 * own line; without one, `open` are the lines with room for it and `named` those
 * that carry its name, each { line, title, amountPkr, room, single }: `single`
 * when it is for one entry, so that a person can say it is this one's.
 */
function syncDecisions(rows, invoice, opts) {
  const list = (Array.isArray(rows) ? rows : [])
    .filter((x) => x && x.row && x.row.posting && x.row.posting.invoice);
  const inv = invoice || null;
  const paidPkr = inv ? Number(inv.paidPkr) || 0 : 0;
  const amountOf = (x) => Number(x.row.posting.amountPkr) ||
    Number((x.row.fields || {}).salePkr) || 0;
  const out = (x, action, amountPkr, reason) => ({ id: x.id, action,
    amountPkr: amountPkr || 0, paidPkr, reason: reason || "" });
  if (!inv) {
    // Invoice gone with no word why: manual, never a guess. But a
    // delete path that KNOWS it deleted the invoice (invoice delete,
    // booking delete) says so, and then every row certainly comes
    // back Unposted at once — no click, nothing left Posted. A row
    // whose bill was held at that moment remembers it
    // (posting.invoiceDeleted), so it can still come back later.
    const deleted = !!(opts && opts.deleted);
    return list.map((x) => (!deleted && !x.row.posting.invoiceDeleted
      ? { ...out(x, "manual", 0, "invoice-missing"), open: [], named: [] }
      : out(x, x.row.posting.reserved ? "keep" : "unpost", amountOf(x),
        "deleted")));
  }
  if (inv.status === "cancelled") {
    return list.map((x) => out(x, x.row.posting.reserved ? "keep" : "unpost",
      amountOf(x), "cancelled"));
  }
  const items = Array.isArray(inv.items) ? inv.items : [];
  const said = items.map((i) => lineTexts(i).map(flat));
  const codes = items.map((i) => lineTexts(i).map(passportCode));
  const service = items.map((i) => lineService(i && i.title));
  const fits = (x, n) => !service[n] || service[n] === x.row.service;
  /** A booking or a transfer takes its line whole. */
  const whole = (x) => ["hotel", "transport"].includes(x.row.service);
  const needleOf = (x, key) => (key === "passport"
    ? passportOf(x.row.fields) : flat((x.row.fields || {}).name));
  const once = (f) => {
    const known = new Map();
    return (x, ...k) => {
      const at = [x.id, ...k].join("|");
      if (!known.has(at)) known.set(at, f(x, ...k));
      return known.get(at);
    };
  };
  // The names of other rows that this one is a part of: "Muhammad Ali
  // Khan" is not "Muhammad Ali", so it is taken out before looking.
  const longer = once((x) => {
    const name = needleOf(x, "name");
    return !name ? [] : list.map((y) => needleOf(y, "name")).filter((l) =>
      l !== name && l.includes(name) && asWords(name).test(l));
  });
  const says = once((x, n, key) => {
    const needle = needleOf(x, key);
    if (!needle) return false;
    if (key === "passport") return codes[n].some((t) => t.includes(needle));
    return said[n].some((t) => t.includes(needle) && asWords(needle)
      .test(longer(x).reduce((left, l) => left.replace(asWords(l), " "), t)));
  });
  const names = (x, n) => fits(x, n) &&
    (says(x, n, "passport") || says(x, n, "name"));

  const on = items.map(() => []); // the rows matched to each line
  const lineOf = new Map(); // row id -> line index
  const stamped = new Set();
  let people = [];
  const claim = (x, n) => { on[n].push(x); lineOf.set(x.id, n); people = []; };
  /**
   * The travellers line [n] is for by the names on it. One who has his
   * own line elsewhere does not count.
   */
  const namedOn = (n) => {
    if (people[n] === undefined) {
      const by = new Map(); // name -> which of its passports are there
      for (const y of list) {
        if (whole(y) || !names(y, n) || (lineOf.get(y.id) ?? n) !== n) continue;
        const name = needleOf(y, "name") || needleOf(y, "passport");
        by.set(name, by.get(name) || new Set());
        if (says(y, n, "passport")) by.get(name).add(needleOf(y, "passport"));
      }
      people[n] = [...by.values()].reduce((sum, k) =>
        sum + Math.max(1, k.size), 0);
    }
    return people[n];
  };
  /** How many more rows like [x] line [n] holds. */
  const room = (x, n) => {
    if (whole(x)) return on[n].length ? 0 : 1;
    if (on[n].some(whole)) return 0;
    return Math.max(0, Math.max(1, Math.floor(qtyOf(items[n])) || 1,
      namedOn(n)) - on[n].length);
  };
  const near = (a, b) => Math.abs(a - b) < 0.005;
  // A name is no proof of which line of a traveller it is. A booking is
  // told by its hotel, in full ("Test Hotel" is not "Second Test Hotel"),
  // or by its route. For the rest the price is as good as a mark, unless
  // the line has a mark of its own before the name ("Air ticket JED-LHE
  // — his name"): that is something else of his.
  const sure = (x, n) => {
    const marks = marksOf(x.row);
    const marked = marks.some((m) => said[n].some((t) =>
      (x.row.service === "hotel"
        ? t.split(/[·,—|()]| - /).some((part) => part.trim() === m)
        : t.includes(m) && asWords(m).test(t))));
    if (marked || (marks.length && whole(x))) return marked;
    if (near(lineTotal(items[n]), amountOf(x)) ||
        near(cents((items[n] || {}).unitPkr), amountOf(x))) {
      return !marks.length || !service[n] || !titledElse(x, n);
    }
    return !marks.length && !!service[n] && !whole(x);
  };
  /** True for "Air ticket JED-LHE — his name": it says what else it is. */
  const titledElse = (x, n) => {
    const [what, who] = flat((items[n] || {}).title).split(" — ");
    return who === needleOf(x, "name") && !!what
      .replace(/\b(visas?|air|group|tickets?|tour|package)\b/g, "").trim();
  };
  // His passport on one line of the service, and on no other of it, is proof
  // without a mark: a form need not say the visa type or the PNR as the sheet
  // does. Not when the line itself says it is something else of his, and a
  // line of a hotel or a transfer always says which one it is.
  const his = (x) => {
    if (whole(x)) return null;
    const found = items.map((_, n) => n).filter((n) =>
      service[n] === x.row.service && says(x, n, "passport"));
    const [n] = found;
    if (found.length !== 1 || !room(x, n) || titledElse(x, n)) return null;
    // It is the line of another entry of his already.
    const passport = needleOf(x, "passport");
    if (on[n].some((y) => needleOf(y, "passport") === passport)) return null;
    const theirs = numbersOn(items[n]);
    const other = Object.keys(theirs).some((k) => {
      const own = squeezed((x.row.fields || {})[k]);
      return own && theirs[k].length && !theirs[k].some((v) => v.includes(own));
    });
    return other ? null : n;
  };
  const free = () => list.filter((x) => !lineOf.has(x.id));
  // 1. The row-id stamp is proof, and so is the row's own title.
  for (const x of list) {
    const n = items.findIndex((i) => stampedFor(i, x.id));
    if (n >= 0) { claim(x, n); stamped.add(x.id); }
  }
  const titlesOf = (x) => {
    const s = serviceOf(x.row.service);
    // Its title now, and as it was written on lines posted before.
    return [...(s ? [s.title, s.titleWas] : []).filter(Boolean)
      .map((title) => title(x.row.fields || {}).slice(0, 200)),
    x.row.posting.lineTitle].map(flat).filter(Boolean);
  };
  // Two trips of one traveller have one title: the day tells their lines
  // apart, the one the row has now or had before it was moved.
  const onDay = (x, n) => {
    const { service: is, fields } = x.row;
    const { label } = serviceOf(is).fields.find((f) => f.key === DAY[is]);
    const days = is === "visa" ? travelDates(x.row) : [(fields || {})[DAY[is]]];
    return detailsOn(items[n]).some((d) => flat(d.l) === flat(label) &&
      !!clip(d.v, 40) && days.includes(sheetDate(d.v)));
  };
  for (const x of free()) {
    for (const title of titlesOf(x)) {
      const hits = items.map((_, n) => n).filter((n) =>
        !on[n].length && flat((items[n] || {}).title) === title);
      const like = free().filter((y) => titlesOf(y).includes(title));
      if (lineOf.has(x.id) || !hits.length) continue;
      if (hits.length === 1 && like.length === 1) claim(x, hits[0]);
      else {
        const mine = hits.filter((n) => onDay(x, n));
        if (mine.length === 1 &&
            like.filter((y) => onDay(y, mine[0])).length === 1) {
          claim(x, mine[0]);
        }
      }
    }
  }
  // 2. A passport, then a name, matching exactly one line with room
  //    and wanted by exactly one row (two travellers of the same name
  //    are never told apart by the name alone). The longest names first.
  for (const key of ["passport", "name"]) {
    const order = free().sort((a, b) =>
      needleOf(b, key).length - needleOf(a, key).length);
    for (const x of order) {
      const needle = needleOf(x, key);
      if (!needle ||
          free().filter((y) => needleOf(y, key) === needle).length !== 1) {
        continue;
      }
      const hits = items.map((_, n) => n).filter((n) => fits(x, n) &&
        says(x, n, key) && room(x, n) > 0 && sure(x, n));
      const own = hits.filter((n) => service[n] === x.row.service);
      const n = hits.length === 1 ? hits[0] : own.length === 1 ? own[0]
        : key === "passport" ? his(x) : null;
      if (n != null) claim(x, n);
    }
  }
  // The invoice moved to another account: the decision about a row that is
  // certainly on it names the new one beside the action. A traveller added on
  // a customer's invoice keeps the agent he goes back to.
  const account = opts && opts.account !== undefined ? opts.account
    : inv.agentId ? { id: inv.agentId,
      name: String(inv.agencyName || inv.customerName || "").trim() } : null;
  const follow = (x, d) => (account && x.row.agentId &&
    account.id !== x.row.agentId &&
    (inv.agentId || x.row.posting.via !== "invoice") ? { ...d, account } : d);

  return list.map((x) => {
    if (x.row.posting.reserved) return out(x, "keep");
    const was = amountOf(x);
    // A person checked this row and confirmed it is posted correctly: it
    // is not asked again until a line of the invoice changes.
    const manual = (reason) => (stillAsChecked(
      x.row.posting.manualConfirmed, inv)
      ? out(x, "keep", was, "confirmed") : out(x, "manual", was, reason));
    const n = lineOf.get(x.id);
    if (n === undefined) {
      const show = (m) => ({ line: m, amountPkr: lineTotal(items[m]),
        title: String((items[m] || {}).title || ""), room: room(x, m),
        single: lineTotal(items[m]) > 0 &&
          (whole(x) || qtyOf(items[m]) === 1) && !on[m].length });
      const all = items.map((_, m) => m).filter((m) => fits(x, m));
      const named = all.filter((m) => names(x, m));
      const open = all.filter((m) => room(x, m) > 0);
      const d = named.length ? manual("named-not-certain")
        : open.length ? manual("no-line-match")
          : out(x, "unpost", was, "taken-off");
      return { ...d, open: open.map(show), named: named.map(show) };
    }
    const qty = qtyOf(items[n]);
    const unit = cents((items[n] || {}).unitPkr);
    const total = lineTotal(items[n]);
    const mine = (d) => follow(x, { ...d, line: n });
    if (!Number.isInteger(qty) || qty < 1 || !(unit > 0)) {
      return mine(manual("line-not-a-price"));
    }
    const amount = (value) => mine(near(value, was)
      ? out(x, "keep", was) : out(x, "amount", value));
    if (on[n].length === 1) {
      if (near(total, was) || (x.row.posting.qty == null && near(unit, was))) {
        return amount(was);
      }
      // One price for everybody the line names is not this one's.
      if (!whole(x) && qty < Math.max(namedOn(n), listedOn(items[n]))) {
        return mine(manual("group-price"));
      }
      return amount(qty === 1 || (!whole(x) && !stamped.has(x.id))
        ? unit : total);
    }
    if (near(on[n].reduce((sum, y) => sum + amountOf(y), 0), total) ||
        on[n].every((y) => near(amountOf(y), unit))) return amount(was);
    return qty >= on[n].length ? amount(unit) : mine(manual("group-price"));
  });
}

/**
 * True when row [id] can be confirmed as posted too ([decisions] of all
 * rows of the invoice): it finds a place on the lines nobody is matched
 * to beside every row a person confirmed there before. Two travellers
 * are never both confirmed on one line for one.
 */
function roomToConfirm(decisions, id) {
  const taken = new Map(); // "line/place" -> the row on it
  const place = (d, tried) => (d.open || []).some(({ line, room }) => {
    for (let k = 0; k < room; k++) {
      const at = `${line}/${k}`;
      if (tried.has(at)) continue;
      tried.add(at);
      if (!taken.has(at) || place(taken.get(at), tried)) {
        taken.set(at, d);
        return true;
      }
    }
    return false;
  });
  for (const d of decisions) {
    if (d.id !== id && d.reason === "confirmed") place(d, new Set());
  }
  return place(decisions.find((d) => d.id === id) || {}, new Set());
}

/**
 * The index of posted row [id]'s own line, as the invoice sync finds it
 * among all [rows] of the invoice, or -1 with the sync's `reason`;
 * `shared` when other rows are on that line too.
 */
function lineAmong(rows, invoice, id) {
  const all = syncDecisions(rows, invoice);
  const { line, reason } = all.find((d) => d.id === id) || {};
  return { index: line === undefined ? -1 : line, reason: reason || "",
    shared: line !== undefined && all.filter((d) => d.line === line).length > 1 };
}

/** Why a row waits for a person, as the manual-check card says it. */
function manualReason(d, { account, invoice, line } = {}) {
  const on = `Posted to ${account || "the account"} on invoice ${invoice}`;
  const [his, more] = d.named || [];
  if (d.reason === "invoice-missing") {
    return `Invoice ${invoice} was not found in the system, but this row ` +
      `still shows posted to ${account || "an account"}.`;
  }
  if (d.reason === "named-not-certain" && more) {
    return `${on}. More than one line there carries this traveller's name ` +
      "or passport, so which one is this entry's is not certain.";
  }
  if (d.reason === "named-not-certain" && his) {
    return `${on}. One line there carries this traveller's name or ` +
      `passport ("${his.title}", ${pkr(his.amountPkr)}), but ` +
      (his.room > 0 ? "it may be for something else."
        : "it is another entry's.");
  }
  if (d.reason === "line-not-a-price") {
    return `${on}, but its line there ("${(line || {}).title || ""}", ` +
      `${qtyOf(line)} at ${pkr((line || {}).unitPkr)}) has no price for ` +
      "one entry.";
  }
  if (d.reason === "group-price") {
    return `${on}, and its line there ("${(line || {}).title || ""}", ` +
      `${pkr(lineTotal(line))}) has one price for several travellers.`;
  }
  return `${on}, but no line on that invoice carries this traveller's ` +
    "name or passport — the line may be grouped or renamed.";
}

const pkr = (n) => `PKR ${(Number(n) || 0).toLocaleString("en-US")}`;

/**
 * Why the Posting Center may not void vendor bill [bill] by itself, or
 * null when it may: a payment that is not voided names it (posted or
 * still waiting for approval), or it is dated in a closed month
 * ([closedLabel], "November 2026", else ""). Accounts decides then.
 * Only a bill that still stands can hold a row: one already voided, or
 * [reversed] by its `-REV` entry, is never voided again.
 */
function billHold(billId, bill, payments, closedLabel, reversed) {
  if (!billId || !bill || bill.voided === true || reversed) return null;
  const paid = (Array.isArray(payments) ? payments : [])
    .filter((p) => p && p.voucher === "payment" && p.voided !== true &&
      p.billId === billId)
    .map((p) => ({ ref: String(p.refNo || p.id || ""),
      amountPkr: Number(p.amountPkr) || 0 }));
  if (!paid.length && !closedLabel) return null;
  const ref = String(bill.refNo || billId);
  const why = [
    ...(paid.length ? [`is paid (${paid[0].ref}, ${pkr(paid[0].amountPkr)}` +
      `${paid.length > 1 ? ` and ${paid.length - 1} more` : ""})`] : []),
    ...(closedLabel ? [`is dated in ${closedLabel}, which is closed`] : [])];
  return { ref, paid, closed: closedLabel || "",
    words: `Vendor bill ${ref} ${why.join(" and ")}` };
}

/** The records [refs] in one question where [tx] can ask it, else at once. */
const readAll = async (tx, refs) => (!refs.length ? []
  : typeof tx.getAll === "function" ? tx.getAll(...refs)
    : Promise.all(refs.map((ref) => tx.get(ref))));

/** [list] in groups of [n]: Firestore takes thirty values in one "in". */
const groupsOf = (list, n = 30) => Array.from(
  { length: Math.ceil(list.length / n) },
  (_, i) => list.slice(i * n, (i + 1) * n));

/**
 * The vendor bills of posting rows as the books have them now, a Map by the
 * ids in [billIds]: `standing` while one still counts (not voided, not taken
 * out by its `-REV` entry, which carries the bill's NUMBER), then `entry` as
 * it is written, and `hold` (see [billHold]).
 *
 * `ref` without `standing`: Costs and vendors took it out, or asked to.
 * Its `-REV` entry stands, whatever became of the bill itself.
 * `unsaid`: it was voided by hand, where nobody writes why. The console
 * offers to un-void such an entry, so whoever replaces it or gives its
 * service back writes his reason on it (`voidReason`).
 * [tx] reads: a transaction, or the database itself ([plainly]). However many
 * bills there are, they are read in three steps, not one after another.
 */
async function vendorBillsOf(db, tx, billIds, books) {
  const fin = db.collection("finTxns");
  const ids = [...new Set(billIds.filter(Boolean))];
  const found = (await readAll(tx, ids.map((id) => fin.doc(id))))
    .map((snap) => (snap.exists ? snap.data() || {} : null));
  const refs = found.map((bill, n) => String((bill || {}).refNo || ids[n]));
  const revs = await readAll(tx, refs.map((ref) =>
    fin.doc(`${ref}-REV`.replace(/\//g, "_"))));
  const taken = revs.map((rev) => rev.exists &&
    (rev.data() || {}).voided !== true);
  const stands = (n) => found[n] && !taken[n] && found[n].voided !== true;
  const pays = (await Promise.all(groupsOf(ids.filter((_, n) => stands(n)))
    .map((some) => tx.get(db.collection("finTxns")
      .where("billId", "in", some)))))
    .flatMap(({ docs }) => docs.map((d) => ({ id: d.id, ...(d.data() || {}) })));
  const none = (id) => ({ id, ref: "", amountPkr: 0, standing: false,
    hold: null });
  return new Map([["", none("")], ...ids.map((id, n) => {
    const [bill, ref] = [found[n], refs[n]];
    if (taken[n]) return [id, { ...none(id), ref }];
    if (!stands(n)) {
      return [id, bill ? { ...none(id), unsaid: !bill.voidReason } : none(id)];
    }
    return [id, { id, ref, amountPkr: Number(bill.amountPkr) || 0,
      standing: true, entry: bill, hold: billHold(id, bill, pays,
        isClosed(books, bill.date) ? monthLabel(monthOf(bill.date)) : "",
        false) }];
  })]);
}
/** What reads outside of a transaction. */
const plainly = { get: (what) => what.get() };
/** [vendorBillsOf] for one bill, or for a row without one. */
const vendorBillOf = async (db, tx, billId, books) =>
  (await vendorBillsOf(db, tx, [billId || ""], books)).get(billId || "");

/**
 * Whose the invoice [inv] is by now, { id, name } as the list of accounts has
 * him: the agent chosen on it or, for a direct customer, the account its sale
 * entry is on. null when nobody in the book is that. [tx] as above.
 */
async function holderOf(db, tx, number, inv) {
  let id = clip((inv || {}).agentId, 80);
  if (inv && !id) {
    const sale = await tx.get(db.collection("finTxns").doc(`sale_${number}`));
    const t = sale.exists ? sale.data() || {} : {};
    id = t.voided !== true && String(t.invoiceId || number) === number
      ? clip(t.partyId, 80) : "";
  }
  const party = id ? await tx.get(db.collection("parties").doc(id)) : null;
  const name = party && party.exists
    ? String((party.data() || {}).name || "").trim() : "";
  return name ? { id, name } : null;
}

/**
 * The vendor bills of [invoice] that still count: not voided, and not
 * taken out by their `-REV` entry. [entries] are the invoice's cost
 * entries, reversals included.
 */
function standingCosts(entries, invoice) {
  const list = (Array.isArray(entries) ? entries : []).filter(Boolean);
  const reversed = new Set(list
    .filter((t) => t.voucher === "journal" && t.voided !== true)
    .map((t) => String(t.refNo || "")));
  return list.filter((t) => t.voucher === "bill" && t.voided !== true &&
    String(t.refNo || "").startsWith(`${invoice}-COST-`) &&
    !reversed.has(`${t.refNo}-REV`));
}

/** The lines a cost bill is for, by its note alone (" — Line 3: "). */
const linesOf = (bill) => [...String(bill.description || "")
  .matchAll(/ — Line (\d+): /g)].map((m) => Number(m[1]));

/**
 * The tax entries of [invoice]: a tax added in the invoice form has an entry
 * of its own beside the sale, and goes wherever the sale goes. It is known by
 * its number; one that names another invoice is that one's, and one voided
 * with a reason is settled. [tx] as above.
 */
const taxEntriesOf = async (db, tx, invoice) => (await tx.get(
  db.collection("finTxns").where("refNo", "==", `${invoice}-TAX`)))
    .docs.map((d) => ({ id: d.id, ...(d.data() || {}) }))
    .filter((t) => t.voucher === "journal" &&
      String(t.invoiceId || invoice) === invoice &&
      !(t.voided === true && t.voidReason));

/** The cost entries of [invoice], reversals included. [tx] as above. */
const costsOf = async (db, tx, invoice) => (await tx.get(
  db.collection("finTxns").where("refNo", ">=", `${invoice}-COST-`)
    .where("refNo", "<", `${invoice}-COST-\uf8ff`))).docs
  .map((d) => ({ id: d.id, ...(d.data() || {}) }));

/**
 * On which line (from 1) of [invoice] the bills of its posted entries [rows]
 * are now: bill id -> line. The number in a bill's note is of the day it was
 * written and stays as it was written; a line taken off the invoice since
 * moves the later ones up. An entry knows its own bill, and the invoice sync
 * its line. A bill that Costs and vendors entered in the place of another
 * names it (`replacesRef`), and is the same entry's. [entries] as [costsOf]
 * reads them.
 */
function billPlaces(entries, rows, invoice) {
  const at = new Map();
  const byId = new Map(rows.map((x) => [x.id, x.row]));
  for (const { id, line } of syncDecisions(rows, invoice)) {
    const { bill } = (byId.get(id) || {}).cost || {};
    if (bill && line !== undefined) at.set(bill, line + 1);
  }
  const bills = entries.filter((t) => t.voucher === "bill");
  const byRef = new Map(bills.map((t) => [String(t.refNo || ""), t]));
  for (const t of bills) {
    let from = t;
    for (let n = 0; from && !at.has(from.id) && n < bills.length; n++) {
      from = from.replacesRef ? byRef.get(String(from.replacesRef)) : null;
    }
    if (from && at.has(from.id)) at.set(t.id, at.get(from.id));
  }
  return at;
}

/**
 * The lines [bill] is for as the invoice stands now: where its entry is
 * ([places], see [billPlaces]), else what its note says. A bill entered for
 * several lines at once goes by its note.
 */
const linesNow = (bill, places) => {
  const said = linesOf(bill);
  return places && places.has(bill.id) && said.length < 2
    ? [places.get(bill.id)] : said;
};

/**
 * The vendor bills that hold line [fromLine] of [invoice], and the lines
 * after it, in their places. A bill finds its line by the number in its
 * note alone, so when a line leaves the invoice the bills after it would
 * point at the wrong travellers. [exceptId] is a bill that goes with the
 * line; [places] as in [linesNow].
 */
const laterLineBills = (entries, invoice, fromLine, exceptId, places) =>
  standingCosts(entries, invoice).filter((t) => t.id !== exceptId &&
    linesNow(t, places).some((k) => k >= fromLine));

/**
 * The cost line [line] of [invoice] has already on cost account
 * [account], or null. A service has one cost, wherever it was entered:
 * Costs and vendors refuses a second one by the same rule. [exceptId] is
 * the bill that is being replaced; [places] as in [linesNow].
 */
const standingCostOnLine = (entries, invoice, line, account, exceptId,
  places) => standingCosts(entries, invoice).find((t) => t.id !== exceptId &&
    t.debitAccountId === account && linesNow(t, places).includes(line)) ||
  null;

/** The next free cost number of [invoice]: voided ones are used too. */
function nextCostNo(entries, invoice) {
  const prefix = `${invoice}-COST-`;
  return 1 + Math.max(0, ...(Array.isArray(entries) ? entries : [])
    .map((t) => String((t || {}).refNo || ""))
    .filter((ref) => ref.startsWith(prefix) &&
      /^\d+$/.test(ref.slice(prefix.length)))
    .map((ref) => Number(ref.slice(prefix.length))));
}

/**
 * The rate of exchange a bill is kept at: the one the cost was priced at.
 * The rupees of a stay are rounded per night, so a big one can differ from
 * amount x rate by more than a rupee; the database then refuses every later
 * change of that bill, its voiding too. Such a bill has the rate its own
 * two amounts give; its words still say the one that was typed.
 */
const billRate = (fx, costPkr) =>
  (Math.abs(fx.amount * fx.rate - costPkr) > 1
    ? Math.round(costPkr / fx.amount * 1e6) / 1e6 : fx.rate);

/**
 * The vendor bill of line [line] of [invoice]: cost of sales up, payable
 * to the vendor up. Named and worded as the console names a cost line,
 * so Costs and vendors, profit and the vendor's statement read it. Post
 * raises it, and so does a correction of a posted entry; [n] is its cost
 * number there ([nextCostNo]).
 *
 * [pricing] is how the cost of a stay is charged ([costPricing]): the bill
 * then says its sum, in the words Costs and vendors reads back. For the
 * other services one posting row is one traveller.
 */
function costBill({ invoice, n, line, title, dept, cost, pricing, by, at }) {
  const { costPkr, fx } = cost;
  const each = fx ? `${fx.currency} ${fx.amount}` : `PKR ${costPkr}`;
  const working = pricing ? hp.hotelWorking(pricing)
    : `${each} per person × 1 person = ${each}` +
      `${fx ? ` at ${fx.rate} = PKR ${costPkr}` : ""}`;
  return { voucher: "bill", date: at,
    debitAccountId: `cos_${dept}`, creditAccountId: "ap",
    amountPkr: costPkr, partyId: cost.vendorId, dept, invoiceId: invoice,
    description: `Cost of invoice ${invoice} — Line ${line}: ${title} — ` +
      `${cost.vendorName} — ${working}` +
      `${cost.billRef ? ` — Bill ${cost.billRef}` : ""}`,
    refNo: `${invoice}-COST-${n}`, currency: fx ? fx.currency : "PKR",
    fxRate: fx ? billRate(fx, costPkr) : 1, amountFx: fx ? fx.amount : 0,
    createdBy: by, createdAt: at, voided: false, approved: true,
    reconciled: false, attachmentData: "", attachmentName: "" };
}

/**
 * The account a row stands on. A traveller picked into a customer's
 * invoice is on that customer's account, whatever agent the visa was
 * allocated to before; else it is the row's own, else the invoice's.
 */
function accountOf(row, invoice) {
  const r = row || {}, p = r.posting || {}, inv = invoice || {};
  const customer = r.customer ? `${r.customer} (customer)` : "";
  if (customer && p.via === "invoice" && p.account === "customer") {
    return { id: "", name: customer };
  }
  return { id: r.agentId || inv.agentId || "",
    name: r.agentName || customer ||
      String(inv.customerName || inv.agencyName || "").trim() };
}

/** What is sold by itself. A package may have any of them in it. */
const SINGLE = ["visa", "ticket", "hotel", "transport"];
/**
 * True when a line of [invoice] carries the name [name]. Asked for an entry
 * of [service], a line for something else of his is not it: his visa was
 * billed there, and this is his ticket.
 */
const billsName = (invoice, name, service = "") =>
  ((invoice || {}).items || []).some((i) => {
    const sold = lineService((i || {}).title);
    return (sold === service || ![sold, service].every((s) =>
      SINGLE.includes(s))) &&
      lineTexts(i).some((t) => asWords(flat(name)).test(flat(t)));
  });

/**
 * The mark of a row that is not posted: a traveller of its name is on an
 * invoice, and only a person can say whether it is the same one. It is
 * written when that invoice is saved (`linkCheck`, see postUseDecisions in
 * traveller-lists.js). Null without one, for a row that was set aside, and
 * for one that stands on an invoice itself.
 */
function sameNameMark(row) {
  const { linkCheck: c, posting, state } = row || {};
  return c && !(posting || {}).invoice && state !== "rejected" ? c : null;
}

/**
 * True while [invoice], the one the mark [c] of [row] names, may bill this
 * entry: it is not cancelled, not gone, and his line for it is there.
 */
const stillBills = (c, invoice, { service } = {}) => !!invoice &&
  invoice.status !== "cancelled" &&
  (!c.onLine || billsName(invoice, c.name, service));

/** "Same name as Test Traveller One on invoice MF-INV-1 (Test Agent One)" */
const sameNameWords = (c) => `Same name as ${c.name} on invoice ${c.invoice}` +
  `${c.account ? ` (${c.account})` : ""}`;

/** The answer to that, as it stays in the history of the row. */
const otherPersonWords = (c) => "A different person from the one on " +
  `${c.invoice}${c.account ? ` (${c.account})` : ""}`;

/**
 * Why a row that is not posted waits for a person ([sameNameMark]), in the
 * words of the Posting Center; "" when it does not, and as soon as
 * [invoice], the one its mark names, does not bill him.
 */
function linkWords(row, invoice) {
  const c = sameNameMark(row);
  if (!c || !stillBills(c, invoice, row)) return "";
  return `${sameNameWords(c)}, ` +
    (c.why === "twins"
      ? "and another traveller or row has that name too, with no passport " +
        "to tell them apart. "
      : "but there is no passport to compare and this row " +
        `${row.agentId ? "had no agent then" : "has no agent"}. `) +
    "Post it only if it is a different person. If it is the same person, " +
    `set it aside: ${c.invoice} already bills them.`;
}

/**
 * What persons said about a [row], with one more: that it is somebody else,
 * or another booking. [who] is { email, name }.
 */
const withHistory = (row, who, at, words) =>
  [...(Array.isArray((row || {}).history) ? row.history : []),
    { at, by: who.email, byName: who.name || who.email, words }].slice(-50);

/**
 * What the console is shown of one stored row. [marked] is the invoice
 * its mark names, for a row that has one ([linkWords]).
 */
function publicRow(id, d, invoice, submittedPkr, marked) {
  const r = d || {};
  const inv = invoice || {};
  // Rows linked through an invoice (picked into it, or posted by the
  // traveller register) never had the account, rate or reference
  // stamped on the row — those live on the invoice. Resolve them
  // here so a posted entry never shows blank account/rate/reference
  // while its invoice carries them. Fields truly empty stay empty.
  const line = r.posting && r.posting.invoice ? lineForRow(id, r, inv) : null;
  // A booking, and a line stamped as this row's, charge for it in all; on a
  // line that only names a visa among others the unit price is one visa's.
  const whole = ["hotel", "transport"].includes(r.service) ||
    stampedFor(line, id);
  const rate = Number((r.fields || {}).salePkr) ||
    Number((r.posting || {}).amountPkr) ||
    (line ? whole ? lineTotal(line) : Number(line.unitPkr) || 0 : 0);
  const kept = withNights(r.service, counted(r.service, r.fields));
  const unread = unreadOf(r);
  const fields = rate > 0 && !(Number(kept.salePkr) > 0)
    ? { ...kept, salePkr: rate } : kept;
  // The sum behind the rate, never beside another amount: a traveller
  // picked into an invoice may have been priced anew there.
  const charged = Number((r.posting || {}).amountPkr) || 0;
  const pricing = charged && Math.abs(charged - (Number(kept.salePkr) || 0)) >=
    0.005 ? null : hp.shown(hp.pricingFor(r));
  const account = accountOf(r, inv);
  return {
    id, service: r.service || "", batch: r.batch || "", line: r.line || 0,
    // Travelling dates as tracking reads them, and the day a return was
    // confirmed: a visa that is back needs no reminder of its dates.
    travel: { ...datesOf(r),
      returned: ((r.travel || {}).returned || {}).actual || "" },
    fields, errors: Array.isArray(r.errors) ? r.errors : [],
    // What the sheet says where a whole number belongs.
    unread,
    // Worth a look since the import; never a reason to hold it back. A count
    // that does hold it is among its `reasons`.
    notes: (Array.isArray(r.notes) ? r.notes : []).filter((n) =>
      !/ is not a whole number\.$/.test(n)),
    // For the next posting of an entry that is not posted: the price in
    // another currency behind its rate, and its Description.
    pricedAt: pricedAt(r), pricing,
    description: r.posting ? "" : r.description || "",
    state: r.state || "imported", duplicateOf: r.duplicateOf || "",
    agentId: account.id, agentName: account.name,
    allocatedBy: r.allocatedBy || "", allocatedAt: r.allocatedAt || "",
    importedBy: r.importedBy || "", importedAt: r.importedAt || "",
    source: r.source || "",
    posting: r.posting ? {
      ref: r.posting.ref || inv.postingRef ||
        (r.posting.via === "invoice" ? "Posted via invoice" : ""),
      invoice: r.posting.invoice || "",
      amountPkr: r.posting.amountPkr || rate || 0,
      by: r.posting.byName || r.posting.by || "",
      description: r.posting.description || "",
      at: r.posting.at || "" } : null,
    reversals: (Array.isArray(r.reversals) ? r.reversals : []).map((x) => ({
      invoice: x.invoice || "", by: x.byName || x.by || "", at: x.at || "",
      reason: x.reason || "" })),
    // What persons said of it: that it is somebody else, another booking.
    history: (Array.isArray(r.history) ? r.history : []).map((x) => ({
      at: x.at || "", by: x.byName || x.by || "", words: x.words || "" })),
    // Every correction made after posting: who, when, what changed.
    edits: (Array.isArray(r.edits) ? r.edits : []).map((x) => ({
      by: x.byName || x.by || "", at: x.at || "",
      reason: x.reason || "", changed: Array.isArray(x.changed)
        ? x.changed.map(String) : [],
      fromAgent: (x.from || {}).agentName || "",
      toAgent: (x.to || {}).agentName || "",
      fromAmountPkr: Number((x.from || {}).amountPkr) || 0,
      toAmountPkr: Number((x.to || {}).amountPkr) || 0,
      fromInvoice: (x.from || {}).invoice || "",
      toInvoice: (x.to || {}).invoice || "" })),
    missing: missingOf(r.service, r.fields), reasons: postReasons(r),
    postError: r.postError && !(r.posting && r.posting.invoice)
      ? String(r.postError.reason || "") : "",
    // The CEO's import keeps a cost whose vendor nobody named: the window
    // shows it and asks for the vendor.
    cost: r.cost && (r.cost.vendorId || Number(r.cost.costPkr) > 0 ||
      hp.costPricingFor(r)) ? {
        vendorId: r.cost.vendorId || "", vendorName: r.cost.vendorName || "",
        costPkr: Number(r.cost.costPkr) || 0, bill: r.cost.bill || "",
        fx: r.cost.fx || null,
        pricing: hp.shown(hp.costPricingFor(r)) } : null,
    paidPkr: invoice ? Number(invoice.paidPkr) || 0 : 0,
    invoiceTotalPkr: invoice ? invoiceTotal(invoice) : 0,
    status: statuses(r, invoice, submittedPkr),
    block: postBlock(r),
    linkCheck: linkWords(r, marked),
  };
}

/**
 * Delete (owner, 22 Dec): the CEO removes imported traveller rows from
 * the Posting Center in bulk. Each entry is { id, row } with row null
 * when the document does not exist. A row posted to an account (its
 * posting carries an invoice) never goes: the invoice line points at
 * it, so it is reversed first, then deleted. A row of a service the
 * caller's login does not see stays too. Returns the ids that go and,
 * for each that stays, why.
 */
function deleteDecisions(entries, who) {
  const services = (who && Array.isArray(who.services)) ? who.services : [];
  const go = [];
  const stay = [];
  for (const e of entries || []) {
    const id = String(e && e.id || "");
    const row = e ? e.row : null;
    if (!row) stay.push({ id, why: "not found" });
    else if (!services.includes(row.service)) stay.push({ id, why: "service not open" });
    else if (row.posting && row.posting.invoice) stay.push({ id, why: "posted" });
    else go.push(id);
  }
  return { go, stay };
}

module.exports = { MAX_ROWS, MAX_POST, NOTHING, SERVICES, serviceOf, template,
  columnsOf, norm,
  sheetDate, typedDate, money, currencyIn, cleanRow, headingsAt, parseTable,
  rowId, freeId, isApart, travelDates, visaKind, DAY, statuses,
  postBlock,
  invoiceItem, invoiceTotal, discountOf, publicRow, clip, missingOf, postReasons,
  isExampleRow, statusForInvoice, lineIndexForRow, correctedLine,
  withNights, typedOver, notesLeft, marksOn, sameNote, costPricing, atNewPrice,
  sellingPricing,
  summarise, cleanFx, fxForPkr, fxNote, pricedAt, keptOnReturn,
  syncDecisions, roomToConfirm, lineAmong, manualReason, invoiceFingerprint,
  accountOf, lineForRow, qtyOf, lineTotal, pkr,
  stampedFor, billHold, readAll, plainly, vendorBillsOf, vendorBillOf,
  holderOf, costsOf, taxEntriesOf, billPlaces,
  laterLineBills, standingCostOnLine,
  nextCostNo, costBill, sameCost, flat, passportOf, billsName, linkWords,
  sameNameMark, stillBills, sameNameWords, otherPersonWords, withHistory,
  unreadOf, counted,
  deleteDecisions };
