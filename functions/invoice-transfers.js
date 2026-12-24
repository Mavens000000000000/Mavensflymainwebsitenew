/**
 * The transfers of an invoice, kept on its booking (Transport dispatch).
 *
 * The same work as the hotel stays, by the same engine (planServices of
 * invoice-stays.js): a transfer IS a transport service of a booking, and
 * the board reads nothing else. Here stands what is different: which lines
 * are a transfer, which facts they tell, and where a service keeps them.
 *
 * Nothing is guessed. A day, an hour or a route nobody wrote stays empty,
 * and the board says so. A line that only has words keeps them as its
 * route, and never a price: the board shows no money.
 *
 * In this order: the words of a line, reading an invoice, a transfer on a
 * booking, the trade the engine asks.
 */
"use strict";

const { dayOf, isoOfDay, pkDay, near, count, namesOf, nameOnly, stayOfItem,
  planServices } = require("./invoice-stays.js");

const MONTH = "(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*";
const A_DAY = `\\d{1,2} ${MONTH} \\d{4}|\\d{4}-\\d{2}-\\d{2}`;
const CLOCK = /^([01]\d|2[0-3]):[0-5]\d$/;

const text = (v, n = 200) => String(v == null ? "" : v).trim().slice(0, n);
const isMap = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const maps = (v) => (Array.isArray(v) ? v.filter(isMap) : []);
const money = (v) => Math.round((Number(v) || 0) * 100) / 100;

// ── The words of a line ────────────────────────────────────────────────
//
// Twin of lib/features/admin/ops/trip_words.dart: the console reads the
// same words on a booking whose services have no facts yet. Both answer
// the `words` of tool/rules/transfers.fixtures.json.

/** "x 1 @ SAR 350", "Rs 22,000/-", "350 SAR": what a price looks like. */
const PRICES = [
  /(?:\s+x\s*1)?\s*@\s*(?:[A-Z]{2,3}\.?\s*)?\d[\d,]*(?:\.\d+)?(?![\d:.,]|\s*[ap]m\b)(?:\/-)?/gi,
  /\b(?:PKR|SAR|USD|AED|EUR|GBP|SR|Rs\.?)\s*\d[\d,]*(?:\.\d+)?(?:\/-)?/gi,
  /\b\d[\d,]*(?:\.\d+)?\s*(?:PKR|SAR|USD|AED|EUR|GBP|SR|Rs)\b/gi,
  /\b\d[\d,]*\s*\/-/g,
];

/** The words of a line without their price: the board shows no money. */
function withoutPrice(words) {
  return PRICES.reduce((s, re) => s.replace(re, ""), text(words, 400))
    .split(" · ").map((p) => p.replace(/\s{2,}/g, " ")
      .replace(/[\s,;:@–—-]+$/, "").trim()).filter(Boolean).join(" · ");
}

const ONLY_DAYS = new RegExp(
  `^(${A_DAY})(?:\\s*(?:›|\\u2192|–|-|to)\\s*(?:${A_DAY}))?$`, "i");
const FIRST_DAY = new RegExp(`(?<![\\d-])(${A_DAY})(?![\\d-])`, "i");
const PEOPLE = /^(\d{1,3}) (?:persons?|travellers?|passengers?|guests?|pax)\b/i;
/** "2 vehicles (per vehicle)": a count, and no place. */
const COUNTED = /^\d{1,3} [a-z]+(?: \([^)]*\))?$/i;
const VEHICLES = /^(\d{1,2}) vehicles?\b/i;

/** How many vehicles, said only when it is not one: "HiAce × 2". */
const fleet = (vehicle, n) => (!(Number(n) > 1 && Number(n) < 100) ? vehicle
  : vehicle ? `${vehicle} × ${Number(n)}` : `${Number(n)} vehicles`);

/** Whether the words bill one person ("… · Passport …"), which is no transfer. */
const billsOne = (title) => / · Passport /i.test(title);

/**
 * What the words of a transport line tell: {day, route, vehicle, pax}, each
 * "" when they do not say it. The console writes three shapes:
 *
 *   Transport · Jeddah Airport › Makkah hotel · HiAce · 10 Jan 2027 · 6 persons
 *   Transport · HiAce, Jeddah Airport to Makkah · 10 Jan 2027 to 10 Jan 2027
 *   Transport: Airport transfer - Jeddah Airport to Makkah - GMC x 1 @ SAR 350
 *
 * and a desk types its own. Two words before the day are the route and the
 * vehicle, as the invoice form writes them; anything else is the route as it
 * stands, because nobody can tell the parts of it apart.
 */
function wordsOf(title) {
  const words = withoutPrice(title);
  const out = { day: "", route: "", vehicle: "", pax: "" };
  const parts = words.split(" · ");
  const [, first] = FIRST_DAY.exec(words) || [];
  out.day = dayOf(first);
  if (!/^transport$/i.test(parts[0]) || parts.length < 2) {
    out.route = text(words.replace(/^transport\s*[:·–—-]\s*/i, "")
      .replace(/^[Tt]ransport(?:\s+(?=[A-Z0-9])|$)/, ""), 160);
    return out;
  }
  const told = []; let over = false; let cars = 1;
  for (const p of parts.slice(1)) {
    const [, n] = PEOPLE.exec(p) || [];
    if (n) out.pax = out.pax || count(n);
    [, cars] = VEHICLES.exec(p) || [p, cars];
    if (n || ONLY_DAYS.test(p) || COUNTED.test(p)) over = true;
    else if (!over) told.push(p);
  }
  const [route, vehicle] = told.length === 2 ? told : [told.join(" · "), ""];
  return { ...out, route: text(route, 160), vehicle: fleet(text(vehicle, 80), cars) };
}

// ── Reading a transfer out of an invoice ───────────────────────────────

/** Every label a writer of invoice lines uses for a fact of a transfer. */
const LABELS = {
  "service": "service", "route": "route", "pickup": "pickupPoint",
  "pick-up point": "pickupPoint", "drop-off": "dropPoint",
  "drop-off point": "dropPoint", "vehicle": "vehicle",
  "vehicle or service": "vehicle", "vehicles": "vehicles",
  "quantity": "vehicles", "service date": "day", "date": "day",
  "pick-up": "day", "time": "time", "pick-up time": "time",
  "persons": "people", "travellers": "people", "passengers": "people",
  "flight number": "flightNo", "operator reference": "ref",
};
/** A title that begins with one of these words sells a transfer. */
const SOLD = /^(?:(?:airport|hotel|city|intercity|private|group|return|arrival|departure|makkah|madinah|jeddah|ziyarat)\s+)?(?:transport(?:ation)?|transfers?)\b/i;
/** "Visa · …", "Air ticket …": it names another service, whatever it says. */
const OTHER = /^(?:air tickets?|flights?|tickets?|(?:umrah |hajj )?visas?|hotel\b(?!\s+(?:transfers?|to)\b))/i;

/** "14:30" of "14:30:00", "2.30 pm", "1430" and Excel's 0.604; else as typed. */
function clockOf(v) {
  const s = text(v, 40);
  const day = Number(s);
  if (/^0?\.\d+$/.test(s) && day < 1) {
    const m = Math.round(day * 1440) % 1440;
    return `${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}`;
  }
  const m = /^(\d{1,2})[:.]?(\d{2})(?::\d{2})?\s*(am|pm)?$/i.exec(s) ||
    /^(\d{1,2})()\s*(am|pm)$/i.exec(s);
  if (!m) return s;
  let h = Number(m[1]); const half = (m[3] || "").toLowerCase();
  if (half && (h < 1 || h > 12)) return s;
  if (half) h = (h % 12) + (half === "pm" ? 12 : 0);
  const clock = `${String(h).padStart(2, "0")}:${m[2] || "00"}`;
  return CLOCK.test(clock) ? clock : s;
}

/** The facts of a line: {s, names, person}. */
function factsOf(details) {
  const s = {}; const names = []; let person = false;
  for (const d of details) {
    const l = text(d.l, 60).toLowerCase(); const v = text(d.v, 400);
    if (!v) continue;
    if (l === "passport no.") person = true;
    if (/^(passenger name|lead passenger|traveller( \d+)?)$/.test(l)) names.push(v);
    else if (l === "names") names.push(...v.split(","));
    // The invoice form's Passengers are names, everybody else's a number.
    else if (l === "passengers" && !/^\d+$/.test(v)) names.push(v);
    // A booking's Pick-up is the day; a place there is a place.
    else if (l === "pick-up" && !dayOf(v)) s.pickupPoint = s.pickupPoint || v;
    else if (l === "drop-off" && dayOf(v)) continue;
    // "Priced: 2 vehicles, per vehicle".
    else if (l === "priced") [, s.vehicles] = VEHICLES.exec(v) || [v, s.vehicles];
    else if (LABELS[l] && !s[LABELS[l]]) s[LABELS[l]] = v;
  }
  return { s, person, names: namesOf(names.join("\n")) };
}

/**
 * The transfer an invoice line tells of, or null when it tells of none.
 * [byDept]: the invoice's department sells transport and the line names no
 * other service. `bare`: a transfer, and not a word about it. `lost`: its
 * facts are gone, only its words speak.
 */
function transferOfItem(item, byDept = false) {
  const title = text((item || {}).title, 400);
  const details = maps((item || {}).details);
  const { s, person, names } = factsOf(details);
  const placed = !!(s.pickupPoint || s.dropPoint || (s.route && s.vehicle));
  if ((person || billsOne(title)) && !placed && !s.route) return null;
  if (OTHER.test(title) || !(placed || byDept || SOLD.test(title) ||
      /^hotel\s+to\b/i.test(title))) return null;
  const lost = !placed && !s.route && !s.vehicle && !s.day;
  const words = lost ? wordsOf(title) : {};
  const by = (re) => { const m = re.exec(s.people || ""); return m ? String(Number(m[1])) : ""; };
  const age = /adult|child|infant/.test(s.people || "");
  const out = { title,
    route: text(lost ? words.route : [s.service, s.route].filter(Boolean).join(" · "), 160),
    pickupPoint: text(s.pickupPoint, 120), dropPoint: text(s.dropPoint, 120),
    vehicle: text(lost ? words.vehicle : fleet(s.vehicle, s.vehicles), 80),
    day: lost ? words.day : dayOf(s.day), time: clockOf(s.time),
    adults: age ? by(/(\d+) adult/) || "0" : "",
    children: age ? by(/(\d+) child/) || "0" : "",
    infants: age ? by(/(\d+) infant/) || "0" : "",
    pax: age ? "" : count(s.people) || words.pax || "",
    flightNo: text(s.flightNo, 40), ref: text(s.ref, 60), travellers: names, lost,
    // "HiAce, Jeddah Airport to Makkah": which comma is whose, only a transfer
    // that is known already tells (planServices).
    named: lost && !words.vehicle ? words.route : "" };
  if (!out.route && !out.pickupPoint && !out.dropPoint && !out.vehicle && !out.day) {
    return { bare: true, title };
  }
  return out;
}

/** The transport rows of the Umrah travel box, read as lines are. */
const boxTransfers = (inv) => maps(((inv || {}).travel || {}).transport)
  .slice(0, 12).map((r, i) => {
    const s = transferOfItem({ title: "Transport", details: [["Route", r.route],
      ["Vehicle", r.vehicle], ["Service date", r.date], ["Time", r.time],
    ].map(([l, v]) => ({ l, v: v || "" })) });
    return s && !s.bare ? { from: "box", at: i, row: "", sell: 0, s } : null;
  }).filter(Boolean);

/** Two names of one place: how the desks type the cities and airports. */
const PLACES = { "jed": "jeddah", "jedda": "jeddah", "med": "madinah",
  "medina": "madinah", "madina": "madinah", "mak": "makkah", "makka": "makkah",
  "mecca": "makkah", "apt": "airport" };
const NO_PLACE = new Set(["the", "al", "hotel", "transfer", "transfers",
  "transport", "from", "by"]);
const tokens = (v) => text(v, 200).toLowerCase()
  .replace(/[^a-z0-9\u0600-\u06ff]+/g, " ").trim().split(" ")
  .map((w) => PLACES[w] || w).filter((w) => w && !NO_PLACE.has(w));
/** "Jeddah Airport › Makkah" as [["jeddah","airport"],["makkah"]]. */
const legs = (s) => {
  const whole = s.route || [s.pickupPoint, s.dropPoint].join(" › ");
  return text(whole).split(/\s*(?:›|\u2192|–|—|\bto\b|\s-\s)\s*/i).map(tokens)
    .filter((l) => l.length);
};
const within = (a, b) => a.every((w) => b.includes(w));
/**
 * Whether two transfers go the same way: "JED › Makkah" and "Jeddah Airport
 * to Makkah hotel" do, "Makkah › Madinah" and "Madinah › Makkah" do not.
 */
function sameWay(a, b) {
  const pairs = (s) => [s, ...(s.route && s.pickupPoint && s.dropPoint
    ? [{ ...s, route: "" }] : [])].map(legs).filter((l) => l.length);
  return pairs(a).some((x) => pairs(b).some((y) => x.length === y.length &&
    x.every((leg, i) => within(leg, y[i]) || within(y[i], leg))));
}

/**
 * Every transfer of an invoice: [{from, at, row, sell, s}], its lines first,
 * then what only the travel box holds. A line and a box row that go the same
 * way are one transfer: the line's words win, the row fills what it leaves
 * out, above all the day.
 */
function transfersOfInvoice(inv) {
  // eslint-disable-next-line global-require
  const { kindOfItem } = require("./invoice-booking.js");
  const dept = text((inv || {}).dept, 30); let prev = null;
  const out = [];
  (Array.isArray((inv || {}).items) ? inv.items : []).forEach((it, i) => {
    const stay = stayOfItem(it, prev);
    if (stay && !stay.bare) prev = stay;
    if (stay && !stay.weak) return;
    const s = transferOfItem(it, kindOfItem(it, dept) === "transport");
    const line = it || {};
    if (s) {
      out.push({ from: "line", at: i, s,
        row: text(line.postingRowId || line.rowId, 60).replace(/^row:/, ""),
        sell: money((Number(line.unitPkr) || 0) * Math.max(1, Number(line.qty) || 1)) });
    }
  });
  const told = new Set();
  const spare = boxTransfers(inv).filter((r) => {
    const free = out.filter((x) => !told.has(x) && !x.s.bare && sameWay(x.s, r.s));
    const mine = free.find((x) => x.s.day && x.s.day === r.s.day) ||
      free.find((x) => !x.s.day || !r.s.day) || free.find((x) => near(x.s.day, r.s.day));
    if (!mine) return true;
    for (const k of FIELDS) if (!mine.s[k]) mine.s[k] = r.s[k];
    told.add(mine);
    return false;
  });
  // "Transport" and a price: the rows of the box say what was sold.
  return [...out.filter((x) => !(x.s.bare && spare.length)), ...spare];
}

// ── The transfer on the booking ────────────────────────────────────────

const FIELDS = ["route", "pickupPoint", "dropPoint", "vehicle", "day", "time",
  "adults", "children", "infants", "pax", "flightNo", "ref", "travellers"];
/** What was ordered with the driver: never changed under a transfer in work. */
const BOOKED = new Set(["route", "pickupPoint", "dropPoint", "vehicle", "day", "time"]);
/** Services an invoice made. Any other id is a service the staff made. */
const OWNED = /^(inv|trvT)\d+$/;

/** The moment of a day and an hour on a Lahore desk's clock. */
const momentOf = (day, clock) => (CLOCK.test(clock)
  ? new Date(`${day}T${clock}:00+05:00`).toISOString() : isoOfDay(day));

/** One fact of a service as text, "" when not set (voucherPickup's reading). */
function read(c, k) {
  const f = c.fields || {};
  if (k === "day") return dayOf(f.serviceDate) || pkDay(c.startAt);
  if (k === "time") {
    if (dayOf(f.serviceDate) || !c.startAt) return text(f.pickupTime, 40);
    const clock = new Date(Date.parse(c.startAt) + 5 * 3600000).toISOString().slice(11, 16);
    return clock === "00:00" ? "" : clock;
  }
  if (k === "ref") return text(c.supplierRef);
  // An invoice's own copy was given the quantity of its line: vehicles.
  if (k === "pax") {
    return count(f.pax) || (OWNED.test(c.id) || !(Number(c.pax) > 0) ? "" : String(c.pax));
  }
  if (k === "travellers") return namesOf(f.travellers);
  return text(f[k], 2000);
}

function put(c, k, v) {
  const f = { ...(c.fields || {}) };
  if (k === "ref") { c.supplierRef = v; return; }
  if (k === "day" || k === "time") {
    const was = read(c, "day"); const day = k === "day" ? v : was;
    const clock = k === "time" ? v : read(c, "time");
    if (clock) f.pickupTime = clock; else delete f.pickupTime;
    if (day) {
      const by = was ? Date.parse(day) - Date.parse(was) : 0;
      // A drop-off typed on the booking moves with its pick-up.
      if (by && c.endAt) c.endAt = new Date(Date.parse(c.endAt) + by).toISOString();
      const [, on, at] = /^(\d{4}-\d{2}-\d{2})( .+)$/.exec(text(f.dropoffTime)) || [];
      if (by && on) f.dropoffTime = new Date(Date.parse(on) + by).toISOString().slice(0, 10) + at;
      f.serviceDate = day; c.startAt = momentOf(day, clock);
    }
  } else if (k === "travellers") {
    // Whoever travels keeps what the desk typed beside the name.
    const typed = text(f.travellers, 4000).split("\n");
    f.travellers = v.split("\n").map((n) => typed.find((l) => nameOnly(l) === n) || n).join("\n");
  } else if (v) f[k] = v; else delete f[k];
  if (k === "pax") c.pax = Number(v) || 0;
  c.fields = f;
}

// ── What the engine asks of a transfer ─────────────────────────────────

/** The way of a service, as [sameWay] compares it. */
const wayOf = (c) => ({ route: read(c, "route"), pickupPoint: read(c, "pickupPoint"),
  dropPoint: read(c, "dropPoint") });
/** The quantity of a transport line is its vehicles, never its passengers. */
const uncount = (c) => { if (!count((c.fields || {}).pax)) c.pax = 0; };

const TRANSFER = {
  kind: "transport", map: "invoiceTransfers", beside: "invoiceStays",
  box: "trvT", owned: OWNED, fields: FIELDS, booked: BOOKED,
  place: "route", day: "day", sort: "vehicle", ref: "ref",
  names: () => ["vehicle", "route"], way: ["route", "pickupPoint", "dropPoint"],
  sources: transfersOfInvoice, read, put,
  where: (c) => wayOf(c), same: sameWay,
  moved: (was, is) => legs(was).length > 0 && !sameWay(was, is),
  uncount, uncountOld: uncount,
  /** A line that only says "Transport": the rows of the travel box tell it. */
  inBox: (title) => !!(transferOfItem({ title }) || {}).bare,
  /**
   * What is left over meets when nothing speaks against it: the same way
   * where one of the two has no day yet, the only one on its day, or one line
   * and one service in all. Two different days are never made one.
   */
  alone: ({ first, here, day, waiting, open }) => {
    first((x, c) => here(x, c) && (!x.s.day || !day(c)));
    first((x, c) => x.s.day !== "" && x.s.day === day(c) &&
      waiting().filter((y) => y.s.day === x.s.day).length === 1 &&
      open().filter((d) => day(d) === x.s.day).length === 1);
    if (waiting().length === 1 && open().length === 1) {
      first((x, c) => !x.s.day || !day(c));
    }
  } };

/** What a sync would change on one booking's transfers (planServices). */
const planInvoiceTransfers = (args) => planServices(TRANSFER, args);

module.exports = { withoutPrice, wordsOf, clockOf, transferOfItem,
  transfersOfInvoice, sameWay, readTransfer: read, planInvoiceTransfers,
  FIELDS, OWNED };
