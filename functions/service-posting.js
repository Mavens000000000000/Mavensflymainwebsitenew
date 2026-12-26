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

const MAX_ROWS = 2000;
const MAX_POST = 200;

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
const norm = (h) => String(h || "").toLowerCase().replace(/[^a-z0-9]/g, "");

// Excel's own day count of a date cell, read from 2000 on: a bare "10" is a
// day of the month and no date, not January 1900. People are born earlier:
// their count goes back to 1 Jan 1920, and a bare "1985" is still no date.
const SERIAL_FROM = 36526;
const BIRTH_SERIAL_FROM = 7306;

/**
 * `yyyy-MM-dd` from the ways a sheet writes a date; null when not one. A
 * [birth] lies behind us: "15/03/85" is 1985, not 2085.
 */
function sheetDate(raw, birth = false) {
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
  const serial = /^[1-9]\d*(\.\d+)?$/.test(s) ? Number(s) : NaN;
  if (serial >= (birth ? BIRTH_SERIAL_FROM : SERIAL_FROM) && serial < 110000) {
    const d = new Date(Date.UTC(1899, 11, 30) + Math.floor(serial) * 86400000);
    return ymd(d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate());
  }
  return null;
}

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
// "saleamountpkr" is this column's heading until 25 Dec 2026, "Sale amount
// (PKR)": every template downloaded before then carries it, and a sheet
// that does must not come in with its amounts dropped in silence.
const SALE = F("salePkr", "Selling amount (PKR)", "money", ["sale", "saleamount",
  "saleamountpkr", "amount", "price", "sellingprice", "sellingamount", "salepkr",
  "fare", "total", "rate"]);
const NOTE = F("note", "Note", "text", ["notes", "remarks", "remark"]);

/** "issued", "void" or "refund" from the ways a sheet writes it. */
function ticketStatus(f) {
  const t = String((f && f.status) || "").trim().toLowerCase();
  if (/^void/.test(t) || t === "cancelled" || t === "canceled") return "void";
  if (/^refund/.test(t)) return "refund";
  return "issued";
}
const isVoidRefund = (row) => row && row.service === "ticket" &&
  ticketStatus(row.fields) !== "issued";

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
      F("sector", "Sectors", "text", ["sector", "route", "segments", "routing",
        "fromto"]),
      F("travelDate", "Travel date", "date", ["departure", "departuredate",
        "date", "flightdate"]),
      F("returnDate", "Return date", "date", ["return", "arrivaldate"]),
      F("flightNumber", "Flight number", "text", ["flight", "flightno"]),
      F("baggage", "Baggage", "text", ["luggage"]),
      // CEO ticket import (owner, 25 Dec): status and the amounts are
      // the CEO's alone; the server strips them from a staff import
      // and the normal template never carries them.
      F("status", "Status", "text", ["ticketstatus", "type"]),
      F("farePkr", "Fare (PKR)", "money", ["fare", "basefare"]),
      F("taxesPkr", "Taxes (PKR)", "money", ["taxes", "tax", "taxamount"]),
      F("costPkr", "Cost amount (PKR)", "money", ["costamount", "cost",
        "netamount", "netticketamount", "airlinecost"]),
      F("vendor", "Vendor", "text", ["supplier", "vendorname"]),
      F("refundDate", "Void/Refund date", "date", ["voiddate",
        "refunddate", "voidrefunddate"]),
      F("airlineRefundPkr", "Refund from airline (PKR)", "money",
        ["airlinerefund", "refundfromairline", "airlinerefundamount"]),
      F("refundToCustomerPkr", "Refund to customer (PKR)", "money",
        ["refundtocustomer", "refundtoagent", "refundtoagentcustomer",
          "customerrefund", "agentrefund"]),
      F("refundReason", "Refund reason", "text", ["reason",
        "voidreason", "refundreason"]),
      AGENT, SALE, NOTE,
    ],
    template: ["name", "passportNumber", "pnr", "ticketNumber", "sector"],
    // CEO template: ticket information simple (status, name, ticket
    // number, sectors, date), then the amounts, then the void/refund
    // section. Selling may stay blank; it is added at posting.
    ceoTemplate: ["status", "name", "ticketNumber", "sector", "travelDate",
      "pnr", "airline", "passportNumber", "returnDate", "agent", "vendor",
      "farePkr", "taxesPkr", "costPkr", "salePkr", "refundDate",
      "airlineRefundPkr", "refundToCustomerPkr", "refundReason", "note"],
    need: ["pnr", "airline", "sector", "travelDate"],
    // Status is part of the key: the issued ticket and its void or
    // refund are separate rows, both shown (owner, 25 Dec).
    key: (f) => (f.ticketNumber
      ? `t:${f.ticketNumber.replace(/\s/g, "")}`
      : `${f.pnr.toUpperCase()}|${f.name.toLowerCase()}|${f.travelDate}`) +
      `|${ticketStatus(f)}`,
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
  status: "Issued", farePkr: "90000", taxesPkr: "30000",
  costPkr: "120000", salePkr: "", refundDate: "",
  airlineRefundPkr: "", refundToCustomerPkr: "",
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
function template(service, ceo = false) {
  const s = serviceOf(service);
  if (!s) return [];
  const cols = (ceo && s.ceoTemplate ? s.ceoTemplate : s.template).map((k) => s.fields.find((f) => f.key === k));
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
    const d = sheetDate(v, field.key === "dateOfBirth");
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
  if (service === "ticket") {
    fields.status = ticketStatus(fields);
    // Cost is the airline net: fare + taxes when the sheet left the
    // cost itself blank. A missing amount never holds the import
    // back (owner, 25 Dec); it is completed at posting.
    if (!(fields.costPkr > 0) && (fields.farePkr > 0 || fields.taxesPkr > 0)) {
      fields.costPkr = Math.round((fields.farePkr + fields.taxesPkr) * 100) / 100;
    }
  }
  return { fields, errors };
}

/**
 * Reads a sheet (first row = column names) for [service]. Every row
 * comes back, valid or not, with its sheet row number and its errors;
 * a row repeated inside the file is marked `duplicate`.
 */
function parseTable(service, table, opts = {}) {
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
      // CEO ticket sheet: "Fare" is the fare, never the selling
      // amount; the old sale aliases fare/total/rate do not apply.
      const aliases = opts.ceo && service === "ticket" && f.key === "salePkr"
        ? f.aliases.filter((a) => !["fare", "total", "rate", "amount"].includes(a))
        : f.aliases;
      if (at[f.key] == null && aliases.includes(n)) at[f.key] = i;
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
    const cleaned = cleanRow(service, values);
    const fields = cleaned.fields;
    // A CEO ticket row imports even when an amount is missing or
    // unreadable; the amount is written manually at posting.
    const errors = opts.ceo && service === "ticket"
      ? cleaned.errors.filter((e) => !/is not an amount/.test(e))
      : cleaned.errors;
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

/** What the customer owes on an invoice (same sum as the console). */
function invoiceTotal(inv) {
  const items = Array.isArray(inv.items) ? inv.items : [];
  const subtotal = items.reduce((a, i) =>
    a + (Number(i.qty == null ? 1 : i.qty) || 0) * (Number(i.unitPkr) || 0), 0);
  const discount = Math.round(subtotal * (Number(inv.discountPct) || 0) / 100) +
    (Number(inv.discountPkr) || 0);
  return Math.round((subtotal - discount + (Number(inv.marginPkr) || 0) +
    (Number(inv.taxPkr) || 0)) * 100) / 100;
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
  if (isVoidRefund(row)) {
    if (!(Number(row.fields && row.fields.refundToCustomerPkr) > 0)) {
      out.push("Refund to customer required");
    }
    const c = row.cost || {};
    if ((Number(row.fields && row.fields.airlineRefundPkr) > 0) !== !!c.vendorId &&
        (Number(row.fields && row.fields.airlineRefundPkr) > 0 || c.vendorId)) {
      out.push(c.vendorId ? "Refund from airline required" : "Vendor missing");
    }
    return out;
  }
  if (!(Number(row.fields && row.fields.salePkr) > 0)) {
    out.push(row.service === "ticket" &&
      Number(row.fields && row.fields.costPkr) > 0
      ? "Selling pending" : "Rate required");
  }
  const c = row.cost || {};
  if ((Number(c.costPkr) > 0) !== !!c.vendorId) {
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

/** "SAR 470 at ROE 77" for an amount typed in another currency. */
function fxNote(fx) {
  return fx && fx.currency
    ? `${fx.currency} ${fx.amount} at ROE ${fx.rate}` : "";
}

/** One row as it would be posted with what the posting screen entered. */
function withOverrides(row, { agent, ratePkr, cost, saleFx } = {}) {
  const out = { ...row, fields: { ...(row.fields || {}) } };
  if (agent) {
    out.agentId = agent.id;
    out.agentName = agent.name;
  }
  if (ratePkr !== undefined) out.fields.salePkr = ratePkr;
  if (saleFx) out.saleFx = saleFx;
  if (cost !== undefined) out.cost = cost;
  return out;
}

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
      if (why.includes("Rate required") || why.includes("Selling pending")) t.noRate++;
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
 * line with the row's title and posted amount. -1 when none matches.
 */
function lineIndexForRow(items, rowId, title, amountPkr) {
  const list = Array.isArray(items) ? items : [];
  const stamped = list.findIndex((i) => i && i.postingRowId === rowId);
  if (stamped >= 0) return stamped;
  return list.findIndex((i) => i && i.title === title &&
    Math.abs((Number(i.unitPkr) || 0) - (Number(amountPkr) || 0)) < 0.005);
}

/** The invoice line of one row: title, amount and every fact as a detail. */
function invoiceItem(service, row, rowId, description) {
  const s = serviceOf(service);
  const f = row.fields || {};
  const details = s.fields
    .filter((x) => !["agent", "salePkr", "note", "gender", "farePkr", "taxesPkr", "costPkr",
        "airlineRefundPkr", "refundToCustomerPkr", "vendor"].includes(x.key))
    .map((x) => ({ l: x.label, v: String(f[x.key] == null ? "" : f[x.key]) }))
    .filter((d) => d.v && d.v !== "0");
  const priced = fxNote(row.saleFx);
  if (priced) details.push({ l: "Priced at", v: priced });
  // Extra information written at posting (owner, 21 Dec): on the
  // invoice line itself, so the invoice and the statement carry it,
  // not only the traveller's name.
  const desc = clip(description, 500);
  if (desc) details.push({ l: "Description", v: desc });
  return { title: s.title(f).slice(0, 200), qty: 1,
    unitPkr: Math.round((Number(f.salePkr) || 0) * 100) / 100,
    details, ...(rowId ? { postingRowId: rowId } : {}) };
}

/**
 * The invoice line that carries this row, for rows posted before the
 * line was stamped with the row id: the stamped line, else the line
 * naming this traveller (title or a detail), else the invoice's only
 * line. Null when nothing identifies it — never a guess.
 */
function lineForRow(id, r, invoice) {
  const items = invoice && Array.isArray(invoice.items) ? invoice.items : [];
  const stamped = items.find((i) => i &&
    (i.postingRowId === id || i.rowId === id || i.rowId === `row:${id}`));
  if (stamped) return stamped;
  const f = r.fields || {};
  const name = String(f.name || "").trim().toLowerCase();
  const passport = String(f.passportNumber || f.passport || "")
    .trim().toLowerCase();
  const named = items.filter((i) => {
    if (!i) return false;
    const hay = [i.title || "",
      ...(Array.isArray(i.details) ? i.details.map((x) => x && x.v) : [])]
      .join(" ").toLowerCase();
    return (passport && hay.includes(passport)) ||
      (name && hay.includes(name));
  });
  if (named.length === 1) return named[0];
  return items.length === 1 ? items[0] : null;
}

/**
 * What invoice sync should do with every posting row stamped on one
 * invoice (owner, 21 Dec): a visa taken off the invoice in Invoices &
 * Receipts must come back Unposted in the Posting Center — agent
 * cleared, selling amount retained, ready to repost to the right
 * account — instead of staying "Posted" to the wrong agent forever.
 *
 * Identity is never guessed. A row's line is certain only by its
 * row-id stamp, or by a passport/name that matches exactly one line
 * no other row claims. A row with no certain line is certainly
 * REMOVED only when every line on the invoice is certainly another
 * row's (or the invoice is cancelled); an unclaimed line that could
 * be this traveller renamed makes the row `manual` — left exactly as
 * it is, for a person to check. Amounts follow the line when it is
 * certain and the amount changed.
 *
 * [rows] is [{ id, row }]; [invoice] the invoice document or null.
 * Returns [{ id, action, amountPkr, paidPkr }] with action one of
 * "keep", "amount" (sync the selling amount), "unpost", "manual"; and
 * with `account` { id, name } when the invoice now belongs to another
 * agent than the row.
 */
/** Fingerprint of an invoice's lines, so a person-confirmed manual
 * row stays confirmed only while the invoice is exactly as checked;
 * any line change brings it back for a fresh look (owner, 22 Dec). */
function invoiceFingerprint(invoice) {
  const inv = invoice || {};
  const items = Array.isArray(inv.items) ? inv.items : [];
  return [inv.status || "", ...items.map((i) => [
    (i && i.title) || "", Number(i && i.qty) || 1,
    Number(i && i.unitPkr) || 0].join("|"))].join("~");
}

function syncDecisions(rows, invoice, opts) {
  const list = (Array.isArray(rows) ? rows : [])
    .filter((x) => x && x.row && x.row.posting && x.row.posting.invoice);
  const inv = invoice || null;
  const paidPkr = inv ? Number(inv.paidPkr) || 0 : 0;
  const out = (x, action, amountPkr, reason) => ({ id: x.id, action,
    amountPkr: amountPkr || 0, paidPkr, reason: reason || "" });
  if (!inv) {
    // Invoice gone with no word why: manual, never a guess. But a
    // delete path that KNOWS it deleted the invoice (invoice delete,
    // booking delete) says so, and then every row certainly comes
    // back Unposted at once — no click, nothing left Posted.
    if (!(opts && opts.deleted)) {
      return list.map((x) => out(x, "manual", 0, "invoice-missing"));
    }
    return list.map((x) => out(x, x.row.posting.reserved ? "keep" : "unpost",
      Number(x.row.posting.amountPkr) ||
        Number((x.row.fields || {}).salePkr) || 0));
  }
  if (inv.status === "cancelled") {
    return list.map((x) => out(x, x.row.posting.reserved ? "keep" : "unpost",
      Number(x.row.posting.amountPkr) ||
        Number((x.row.fields || {}).salePkr) || 0));
  }
  const items = Array.isArray(inv.items) ? inv.items : [];
  // Every word a line carries: title, description, detail labels and
  // values, traveller/passenger names — a traveller named anywhere on
  // the line is on the invoice (owner, 22 Dec: rows correctly posted
  // sat in manual check because only title + detail values were read).
  const hay = items.map((i) => {
    const parts = [i && i.title || "", i && i.description || "",
      i && i.detail || "", i && i.note || ""];
    if (i && Array.isArray(i.details)) {
      // Values only: "Nationality" is not a traveller called Ali.
      for (const d of i.details) parts.push(d && d.v);
    }
    for (const key of ["travellers", "passengers", "names", "guests"]) {
      if (i && Array.isArray(i[key])) {
        for (const t of i[key]) {
          parts.push(typeof t === "string" ? t
            : t && (t.name || t.passportNumber || t.passport));
        }
      }
    }
    return parts.join(" ").toLowerCase();
  });
  // The service a line's first words name, or "": a visa is never on the
  // hotel line that lists the same guests.
  const kinds = items.map((i) => {
    const t = String((i && i.title) || "").trim().toLowerCase()
      .split(/ · | — /)[0].replace(/ x ?\d+$/, "");
    return /^visas?\b|\bvisas?$/.test(t) ? "visa"
      : /^(air ticket|group ticket|ticket)\b/.test(t) ? "ticket"
        : /^hotel\b/.test(t) ? "hotel" : /^transport\b/.test(t) ? "transport"
          : /^(umrah|hajj) package\b/.test(t) ? "umrah"
            : /^tour\b|\btour$/.test(t) ? "tour" : "";
  });
  const fits = (x, n) => !kinds[n] || kinds[n] === x.row.service;
  // A grouped line (qty 3, three travellers on one line) can be
  // claimed by that many rows; before, qty other than 1 sent every
  // correctly-posted traveller on it to manual check forever. A hotel
  // or transport quantity is nights, rooms or vehicles: one booking.
  const capacity = items.map((i, n) =>
    (["hotel", "transport"].includes(kinds[n]) ? 1
      : Math.max(1, Math.round(Number(i && i.qty) || 1))));
  const claimed = new Map(); // line index -> Set of row ids
  const lineOf = new Map(); // row id -> line index
  const claim = (x, idx) => {
    if (idx < 0 || lineOf.has(x.id)) return false;
    const set = claimed.get(idx) || new Set();
    if (set.size >= capacity[idx]) return false;
    set.add(x.id);
    claimed.set(idx, set);
    lineOf.set(x.id, idx);
    return true;
  };
  const roomOn = (idx) =>
    (claimed.get(idx) || new Set()).size < capacity[idx];
  // 1. The row-id stamp is proof.
  for (const x of list) {
    claim(x, items.findIndex((i) => i &&
      (i.postingRowId === x.id || i.rowId === x.id ||
        i.rowId === `row:${x.id}`)));
  }
  // 2. A passport, then a name, matching exactly one unclaimed line
  //    and wanted by exactly one unclaimed row (two travellers of
  //    the same name are never told apart by the name alone).
  const needleOf = (x, key) => {
    const f = x.row.fields || {};
    return String(key === "passport"
      ? f.passportNumber || f.passport || "" : f.name || "")
      .trim().toLowerCase();
  };
  for (const key of ["passport", "name"]) {
    for (const x of list) {
      if (lineOf.has(x.id)) continue;
      const needle = needleOf(x, key);
      if (!needle) continue;
      const rivals = list.filter((y) => !lineOf.has(y.id) &&
        needleOf(y, key) === needle);
      if (rivals.length !== 1) continue;
      const hits = items.map((_, n) => n)
        .filter((n) => fits(x, n) && roomOn(n) && hay[n].includes(needle));
      if (hits.length === 1) claim(x, hits[0]);
    }
  }
  // Named on a line of his own service: never taken off by itself.
  const named = (x, n) => fits(x, n) && ["passport", "name"].some((k) =>
    needleOf(x, k) && hay[n].includes(needleOf(x, k)));
  const mayBeOn = (x) => items.some((_, n) =>
    (fits(x, n) && roomOn(n)) || named(x, n));
  const fingerprint = invoiceFingerprint(inv);
  // The invoice moved to another agent: the decision about a row that is
  // certainly on it names the new account beside the action.
  const follow = (x, d) => inv.agentId && x.row.agentId &&
    inv.agentId !== x.row.agentId
    ? { ...d, account: { id: inv.agentId,
      name: String(inv.agencyName || inv.customerName || "").trim() } }
    : d;
  return list.map((x) => {
    if (x.row.posting.reserved) return out(x, "keep");
    const idx = lineOf.get(x.id);
    if (idx === undefined) {
      // A person already checked this row in the manual-check card
      // and confirmed it is posted correctly on this exact invoice:
      // it stays out of manual check until the invoice changes.
      const confirmed = x.row.posting.manualConfirmed;
      if (confirmed && confirmed.fingerprint === fingerprint) {
        return out(x, "keep",
          Number(x.row.posting.amountPkr) ||
            Number((x.row.fields || {}).salePkr) || 0, "confirmed");
      }
      // Certainly removed only when no unclaimed line could be this
      // traveller: every line left is another row's, proven above.
      const open = mayBeOn(x);
      return out(x, open ? "manual" : "unpost",
        Number(x.row.posting.amountPkr) ||
          Number((x.row.fields || {}).salePkr) || 0,
        open ? "no-line-match" : "taken-off");
    }
    const line = items[idx] || {};
    // What one row pays of a line with a quantity is not known here
    // (nights? travellers?), nor on a line several travellers share: the
    // amount it was posted at stands.
    const onIt = list.filter((y) => named(y, idx)).length;
    if (Number(line.qty == null ? 1 : line.qty) !== 1 || onIt > 1 ||
        !(Number(line.unitPkr) > 0)) {
      return follow(x, out(x, "keep", Number(x.row.posting.amountPkr) ||
        Number((x.row.fields || {}).salePkr) || 0));
    }
    const amount = Math.round((Number(line.unitPkr) || 0) * 100) / 100;
    const was = Number(x.row.posting.amountPkr) ||
      Number((x.row.fields || {}).salePkr) || 0;
    return follow(x, Math.abs(amount - was) < 0.005
      ? out(x, "keep", amount) : out(x, "amount", amount));
  });
}

/** What the console is shown of one stored row. */
function publicRow(id, d, invoice, submittedPkr) {
  const r = d || {};
  const inv = invoice || {};
  // Rows linked through an invoice (picked into it, or posted by the
  // traveller register) never had the account, rate or reference
  // stamped on the row — those live on the invoice. Resolve them
  // here so a posted entry never shows blank account/rate/reference
  // while its invoice carries them. Fields truly empty stay empty.
  const line = r.posting && r.posting.invoice ? lineForRow(id, r, inv) : null;
  const rate = Number((r.fields || {}).salePkr) ||
    Number((r.posting || {}).amountPkr) ||
    (line ? Number(line.unitPkr) || 0 : 0);
  const fields = rate > 0 && !(Number((r.fields || {}).salePkr) > 0)
    ? { ...(r.fields || {}), salePkr: rate } : (r.fields || {});
  const account = r.agentName ||
    (r.customer ? `${r.customer} (customer)` : "") ||
    String(inv.customerName || inv.agencyName || "").trim();
  const typedTravel = r.travel || {};
  return {
    id, service: r.service || "", batch: r.batch || "", line: r.line || 0,
    // Travelling dates as tracking reads them: typed at posting wins,
    // the row's own travel/return dates stand in.
    travel: {
      departure: typedTravel.departure || (r.fields || {}).travelDate || "",
      return: typedTravel.return || (r.fields || {}).returnDate || "",
    },
    fields, errors: Array.isArray(r.errors) ? r.errors : [],
    state: r.state || "imported", duplicateOf: r.duplicateOf || "",
    agentId: r.agentId || inv.agentId || "",
    agentName: account,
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
    ticketStatus: r.service === "ticket" ? ticketStatus(r.fields) : "",
    cost: r.cost && (r.cost.vendorId || Number(r.cost.costPkr) > 0) ? {
      vendorId: r.cost.vendorId, vendorName: r.cost.vendorName || "",
      costPkr: Number(r.cost.costPkr) || 0, bill: r.cost.bill || "" } : null,
    paidPkr: invoice ? Number(invoice.paidPkr) || 0 : 0,
    invoiceTotalPkr: invoice ? invoiceTotal(invoice) : 0,
    status: statuses(r, invoice, submittedPkr),
    block: postBlock(r),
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

module.exports = { MAX_ROWS, MAX_POST, SERVICES, serviceOf, template,
  sheetDate, money, cleanRow, parseTable, rowId, statuses, postBlock,
  invoiceItem, invoiceTotal, publicRow, clip, missingOf, postReasons,
  isExampleRow, statusForInvoice, lineIndexForRow,
  withOverrides, summarise, cleanFx, fxNote, syncDecisions, lineForRow,
  invoiceFingerprint, deleteDecisions, ticketStatus, isVoidRefund };
