/**
 * FROZEN: never edit this file.
 *
 * How the Posting Center read a sheet until 22 December 2026. Everything
 * between the two lines below is functions/service-posting.js of commit
 * a4cebe3a, lines 17 to 434, word for word. tool/rules/postingimport.test.mjs
 * runs the same sheets through this reader and today's: whatever imported
 * with this one must import with today's, under the same identity.
 */
const crypto = require("crypto");

// ---- functions/service-posting.js at a4cebe3a, lines 17 to 434 ----
const MAX_ROWS = 2000;
const MAX_POST = 200;

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
const norm = (h) => String(h || "").toLowerCase().replace(/[^a-z0-9]/g, "");

/** `yyyy-MM-dd` from the ways a sheet writes a date; null when not one. */
function sheetDate(raw) {
  const s = clip(raw, 40);
  if (!s) return "";
  const ymd = (y, m, d) => {
    const yy = y < 100 ? 2000 + y : y;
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
  const serial = Number(s);
  if (Number.isFinite(serial) && serial >= 1 && serial < 110000) {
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

const F = (key, label, type, aliases, required = false) =>
  ({ key, label, type, required, aliases: [norm(label), ...aliases] });

const AGENT = F("agent", "Agent", "text", ["agentname", "agency", "account",
  "b2bagent", "party"]);
const SALE = F("salePkr", "Sale amount (PKR)", "money", ["sale", "saleamount",
  "amount", "price", "sellingprice", "salepkr", "fare", "total", "rate"]);
const NOTE = F("note", "Note", "text", ["notes", "remarks", "remark"]);

/** Each service: its ledger department, its columns, what makes a row unique. */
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
      "travelDate", "returnDate"],
    need: ["nationality", "passportExpiry", "country", "gender",
      "travelDate"],
    key: (f) => `${f.passportNumber}|${f.visaType.toLowerCase()}`,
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
    template: ["name", "passportNumber", "pnr", "ticketNumber", "sector"],
    need: ["pnr", "airline", "sector", "travelDate"],
    key: (f) => f.ticketNumber
      ? `t:${f.ticketNumber.replace(/\s/g, "")}`
      : `${f.pnr.toUpperCase()}|${f.name.toLowerCase()}|${f.travelDate}`,
    title: (f) => `Air ticket ${f.sector} — ${f.name}`,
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
      F("rooms", "Rooms", "int", ["room", "noofrooms"]),
      F("guests", "Guests", "int", ["pax", "persons", "noofguests"]),
      F("roomType", "Room type", "text", ["roomcategory", "sharing"]),
      F("confirmationNumber", "Confirmation number", "text", ["confirmation",
        "confirmationno", "hcn", "bookingreference"]),
      AGENT, SALE, NOTE,
    ],
    template: ["name", "hotel", "checkIn", "checkOut", "confirmationNumber"],
    need: ["city", "checkIn", "checkOut"],
    key: (f) => f.confirmationNumber
      ? `c:${f.confirmationNumber.toUpperCase()}`
      : `${f.name.toLowerCase()}|${f.hotel.toLowerCase()}|${f.checkIn}`,
    title: (f) => `${f.hotel}, ${f.city} — ${f.name}`,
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
    template: ["name", "pickup", "dropoff", "date"],
    need: ["pickup", "dropoff", "vehicle", "date"],
    key: (f) => [f.name, f.date, f.time, f.pickup, f.dropoff]
      .map((s) => String(s).toLowerCase()).join("|"),
    title: (f) => `${f.vehicle} ${f.pickup} to ${f.dropoff} — ${f.name}`,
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
      F("nights", "Nights", "int", ["days", "duration"]),
      F("makkahHotel", "Makkah hotel", "text", ["makkah", "hotelmakkah"]),
      F("madinahHotel", "Madinah hotel", "text", ["madinah", "madina",
        "hotelmadinah"]),
      F("roomType", "Room type", "text", ["room", "sharing"]),
      F("supplier", "Supplier", "text", ["vendor"]),
      AGENT, SALE, NOTE,
    ],
    template: ["name", "passportNumber", "package"], need: ["travelDate"],
    key: (f) => `${String(f.passportNumber).toUpperCase()}|${f.travelDate}`,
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
    template: ["name", "passportNumber", "destination"],
    need: ["travelDate"],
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
};
const EXAMPLE_BY_TYPE = { text: "", passport: "AB1234567",
  date: "2027-01-15", money: "45000", int: "1", gender: "Male" };
const exampleOf = (f) => EXAMPLE[f.key] != null ? EXAMPLE[f.key]
  : EXAMPLE_BY_TYPE[f.type];

/**
 * The header row and one example row of a service's template: only
 * what identifies the record. Rates, agents, vendors and the rest are
 * completed in the console before posting; a sheet that carries more
 * columns is still read. The example row is never imported (see
 * [isExampleRow]), so a sheet that keeps it imports only its own rows.
 */
function template(service) {
  const s = serviceOf(service);
  if (!s) return [];
  const cols = s.template.map((k) => s.fields.find((f) => f.key === k));
  return [cols.map((f) => f.label), cols.map(exampleOf)];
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
  const filled = s.fields.map((x) => String(f[x.key] == null ? "" : f[x.key]).trim())
    .filter((v) => v && v !== "0");
  return filled.length > 0 &&
    filled.every((v) => v === "AB1234567" || v === "2027-01-15");
}

/** Labels of what must still be filled in before a row can be posted. */
function missingOf(service, fields) {
  const s = serviceOf(service);
  const f = fields || {};
  return s ? s.need.filter((k) => !String(f[k] == null ? "" : f[k]).trim())
    .map((k) => s.fields.find((x) => x.key === k).label) : [];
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

/** One field cleaned; `error` in plain words when it cannot be. */
function cleanField(field, raw) {
  const v = clip(raw, 200);
  if (!v) {
    return field.required
      ? { value: field.type === "money" ? 0 : "", error: `${field.label} is missing.` }
      : { value: field.type === "money" || field.type === "int" ? 0 : "" };
  }
  if (field.type === "date") {
    const d = sheetDate(v);
    return d ? { value: d }
      : { value: v, error: `${field.label} "${v}" is not a date.` };
  }
  if (field.type === "money") {
    const n = money(v);
    return n == null
      ? { value: 0, error: `${field.label} "${v}" is not an amount.` }
      : { value: n };
  }
  if (field.type === "int") {
    const n = Number(v);
    return Number.isInteger(n) && n >= 0 && n < 1000 ? { value: n }
      : { value: 0, error: `${field.label} "${v}" is not a whole number.` };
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

/** Cleans one row of named values. Returns { fields, errors }. */
function cleanRow(service, values) {
  const s = serviceOf(service);
  const fields = {};
  const errors = [];
  for (const f of s.fields) {
    const c = cleanField(f, (values || {})[f.key]);
    fields[f.key] = c.value;
    if (c.error) errors.push(c.error);
  }
  for (const [a, b, what] of [["checkIn", "checkOut", "Check-out"],
    ["travelDate", "returnDate", "Return date"]]) {
    if (fields[a] && fields[b] && /^\d{4}-/.test(fields[a]) &&
        /^\d{4}-/.test(fields[b]) && fields[b] < fields[a]) {
      errors.push(`${what} is before ${a === "checkIn" ? "check-in" : "the travel date"}.`);
    }
  }
  return { fields, errors };
}

/**
 * Reads a sheet (first row = column names) for [service]. Every row
 * comes back, valid or not, with its sheet row number and its errors;
 * a row repeated inside the file is marked `duplicate`.
 */
function parseTable(service, table) {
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
  const at = {};
  (Array.isArray(t[0]) ? t[0] : []).forEach((h, i) => {
    const n = norm(h);
    for (const f of s.fields) {
      if (at[f.key] == null && f.aliases.includes(n)) at[f.key] = i;
    }
  });
  const missing = s.fields.filter((f) => f.required && at[f.key] == null);
  if (missing.length) {
    return { ok: false, error:
      `The heading row has no column for: ${missing.map((f) => f.label).join(", ")}. Start from the template.` };
  }
  const seen = new Set();
  const rows = [];
  let examples = 0;
  for (let r = 1; r < t.length; r++) {
    const line = Array.isArray(t[r]) ? t[r] : [];
    if (!line.some((c) => clip(c, 5))) continue;
    const values = {};
    for (const f of s.fields) {
      values[f.key] = at[f.key] == null ? "" : line[at[f.key]];
    }
    const { fields, errors } = cleanRow(service, values);
    if (isExampleRow(service, fields)) {
      examples++;
      continue;
    }
    const key = errors.length ? "" : s.key(fields);
    const duplicate = !!key && seen.has(key);
    if (key) seen.add(key);
    rows.push({ line: r + 1, fields, errors, key, duplicate });
  }
  if (!rows.length) {
    return { ok: false, error: examples
      ? "The file only has the template's example row. Add your own rows under the heading row."
      : "The file has no rows." };
  }
  return { ok: true, rows,
    columns: s.fields.filter((f) => at[f.key] != null).map((f) => f.key) };
}

const rowId = (service, key) => crypto.createHash("sha1")
  .update(`${service}|${key}`).digest("hex").slice(0, 32);
// ---- end of the copy ----

module.exports = { SERVICES, serviceOf, template, parseTable, rowId };
