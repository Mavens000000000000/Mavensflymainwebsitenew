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
    template: ["name", "passportNumber", "visaType", "gender"],
    need: ["nationality", "passportExpiry", "country", "gender"],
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
 * [sale] is the invoice's sale entry when the caller read the ledger;
 * left out, the stored facts stand in (traveller-register.js).
 *
 * The posting badge comes from the Traveller Register's own state
 * (`state`, one of the owner's seven words), in this screen's words:
 * only a live sale on a live invoice reads "Posted to ... Account", B2B
 * or B2C as the invoice says; a hold for an invoice waiting for
 * approval is not posted and has no payment yet.
 */
function statuses(row, invoice, submittedPkr, sale) {
  // Required here: traveller-register.js is plain and requires nothing.
  // eslint-disable-next-line global-require
  const tr = require("./traveller-register.js");
  const failed = row.state === "failed" || row.state === "rejected";
  const link = tr.rowLink(row);
  const st = tr.rowState(row, invoice || null, sale);
  const state = st.state;
  const posted = state === "Posted to Agent" ||
    state === "Posted to B2C Customer";
  const onInvoice = posted || state === "Allocated to Invoice";
  const inv = invoice || {};
  let payment = "";
  if (link && inv.status === "cancelled") payment = "Invoice cancelled";
  else if (onInvoice) {
    const total = invoiceTotal(inv);
    const paid = Number(inv.paidPkr) || 0;
    if (inv.status === "paid" || (total > 0 && paid >= total)) payment = "Fully Paid";
    else if (paid > 0) payment = "Partially Paid";
    else if ((Number(submittedPkr) || 0) > 0) payment = "Payment Submitted";
    else payment = "Payment Pending";
  }
  return {
    import: row.state === "rejected" ? "Rejected"
      : failed ? "Failed" : "Imported",
    allocation: failed ? ""
      : row.agentId || row.customer ? "Allocated" : "Not Allocated",
    posting: failed ? "" : posted
      ? (state === "Posted to B2C Customer" ? "Posted to Customer Account"
        : "Posted to Agent Account")
      : st.live && link.reserved ? "Reserved, awaiting approval"
        : "Not Posted to Agent Account",
    state: failed ? "" : state,
    payment,
    paymentPosted: payment === "Fully Paid" || payment === "Partially Paid",
    submitted: onInvoice && (Number(submittedPkr) || 0) > 0,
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
  if (!(Number(row.fields && row.fields.salePkr) > 0)) out.push("Rate required");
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
function summarise(rows, { invoices } = {}) {
  // eslint-disable-next-line global-require
  const tr = require("./traveller-register.js");
  const z = () => ({ total: 0, posted: 0, unposted: 0, ready: 0,
    incomplete: 0, noAgent: 0, noRate: 0, noVendor: 0, noCost: 0,
    invalid: 0, failed: 0, draft: 0, allocated: 0 });
  const by = {};
  const all = z();
  // Where a linked row stands. Posted only when it is posted (a live
  // sale, or a Posting Center posting); a hold for an invoice waiting
  // for discount approval is Selected in Draft, and one on a saved
  // invoice not yet in the ledger is Allocated to Invoice: neither is
  // counted as posted, nor as waiting to be posted. Without [invoices]
  // (number -> invoice) an invoice link is read from what it stores.
  const where = (r) => {
    const link = tr.rowLink(r);
    if (!link) return "";
    if (!invoices) {
      return link.via === "invoice" && link.reserved ? "draft" : "posted";
    }
    const inv = (invoices instanceof Map ? invoices.get(link.invoice)
      : invoices[link.invoice]) || null;
    const st = tr.rowState(r, inv, undefined);
    if (st.state === "Posted to Agent" ||
        st.state === "Posted to B2C Customer") return "posted";
    if (st.state === "Selected in Draft") return "draft";
    if (st.state === "Allocated to Invoice") return "allocated";
    return "";
  };
  for (const r of rows) {
    if (r.state === "rejected" || !serviceOf(r.service)) continue;
    const c = by[r.service] || (by[r.service] = z());
    const at = where(r);
    for (const t of [c, all]) {
      t.total++;
      if (at) {
        t[at]++;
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

/** The invoice line of one row: title, amount and every fact as a detail. */
function invoiceItem(service, row) {
  const s = serviceOf(service);
  const f = row.fields || {};
  const details = s.fields
    .filter((x) => !["agent", "salePkr", "note", "gender"].includes(x.key))
    .map((x) => ({ l: x.label, v: String(f[x.key] == null ? "" : f[x.key]) }))
    .filter((d) => d.v && d.v !== "0");
  const priced = fxNote(row.saleFx);
  if (priced) details.push({ l: "Priced at", v: priced });
  return { title: s.title(f).slice(0, 200), qty: 1,
    unitPkr: Math.round((Number(f.salePkr) || 0) * 100) / 100,
    details };
}

/**
 * What the console is shown of one stored row. [sale]: the invoice's
 * sale entry when the caller read the ledger (see statuses).
 */
function publicRow(id, d, invoice, submittedPkr, sale) {
  const r = d || {};
  return {
    id, service: r.service || "", batch: r.batch || "", line: r.line || 0,
    fields: r.fields || {}, errors: Array.isArray(r.errors) ? r.errors : [],
    state: r.state || "imported", duplicateOf: r.duplicateOf || "",
    agentId: r.agentId || "",
    agentName: r.agentName || (r.customer ? `${r.customer} (customer)` : ""),
    allocatedBy: r.allocatedBy || "", allocatedAt: r.allocatedAt || "",
    importedBy: r.importedBy || "", importedAt: r.importedAt || "",
    source: r.source || "",
    posting: r.posting ? {
      ref: r.posting.ref || "", invoice: r.posting.invoice || "",
      amountPkr: r.posting.amountPkr || 0,
      by: r.posting.byName || r.posting.by || "",
      at: r.posting.at || "" } : null,
    reversals: (Array.isArray(r.reversals) ? r.reversals : []).map((x) => ({
      invoice: x.invoice || "", by: x.byName || x.by || "", at: x.at || "",
      reason: x.reason || "" })),
    missing: missingOf(r.service, r.fields), reasons: postReasons(r),
    postError: r.postError && !(r.posting && r.posting.invoice)
      ? String(r.postError.reason || "") : "",
    cost: r.cost && r.cost.vendorId ? {
      vendorId: r.cost.vendorId, vendorName: r.cost.vendorName || "",
      costPkr: Number(r.cost.costPkr) || 0, bill: r.cost.bill || "" } : null,
    paidPkr: invoice ? Number(invoice.paidPkr) || 0 : 0,
    invoiceTotalPkr: invoice ? invoiceTotal(invoice) : 0,
    status: statuses(r, invoice, submittedPkr, sale),
    block: postBlock(r),
  };
}

module.exports = { MAX_ROWS, MAX_POST, SERVICES, serviceOf, template,
  sheetDate, money, cleanRow, parseTable, rowId, statuses, postBlock,
  invoiceItem, invoiceTotal, publicRow, clip, missingOf, postReasons,
  isExampleRow,
  withOverrides, summarise, cleanFx, fxNote };
