/**
 * The one-time repair of older bookings (owner, 19 Dec; D17, 21 Dec; the
 * transfers 23 Dec).
 *
 * Invoices saved before invoice-stays.js was there may have hotel stays that
 * Hotel check-ins does not show, or shows with old dates, and transfers that
 * Transport dispatch knows only by their words. The CEO first reads
 * what would change (planOldStays, which writes nothing), then has it put
 * right, at most fifty invoices at a time (repairStays). A second check that
 * finds nothing is the proof that it is done.
 *
 * Both decide with the same code as a save, `decide` of invoice-stays.js: the
 * plan on the two lists it has read, the repair on the database, in one
 * transaction for each invoice.
 *
 * Only bookings and their timeline are written, never an invoice, the ledger,
 * a cost or the desk's marks. `updatedAt` does not move: hundreds of older
 * bookings would push today's work out of the newest 300 of the Booking CRM.
 */
"use strict";

const { count } = require("./read-meter");
const { isTestName } = require("./quotation-migrate.js");
const { bookingNumberOf } = require("./invoice-booking.js");
const { staysOfInvoice, read, linkOf, inWords, decide, syncInvoiceStays, OWNED } =
  require("./invoice-stays.js");
const { transfersOfInvoice, readTransfer, OWNED: OWN_TRIP } =
  require("./invoice-transfers.js");

const HOUR = 3600000;
/** The board shows a stay until this many days after its check-out. */
const SHOWN_DAYS = 16;
/** A check-in this many days back has no mark, because nobody could give it. */
const ASKED_DAYS = 15;
const MAX_NUMBERS = 50;
const MAX_ROWS = 300;
const SITE = "repair:hotel-stays";

const text = (v) => String(v == null ? "" : v).trim();
const list = (v) => (Array.isArray(v) ? v : []).filter((x) => x && typeof x === "object");
/** The Pakistan day [n] days from [now]. */
const dayFrom = (now, n) => new Date(now.getTime() + (5 + 24 * n) * HOUR)
  .toISOString().slice(0, 10);
const usedUp = (e) => /RESOURCE_EXHAUSTED|Quota exceeded/.test(String(e));

/**
 * Why no machine touches a sale, or "" when one may. The owner's August test
 * numbers and anything marked TEST stay as they are. [number]: the booking's
 * number, or the one a new booking would get.
 */
function skipReason(number, booking, invoice) {
  const b = booking || {}; const inv = invoice || {};
  if ([text(number), bookingNumberOf(text(inv.number))].some((n) => /^MF-BKG-2608/.test(n))) {
    return "August test number";
  }
  const services = list(b.components).map((c) => c.fields || {});
  const words = [inv.customerName, inv.agencyName, inv.notes, b.customerName, b.notes,
    ...list(inv.items).map((i) => i.title),
    ...[...staysOfInvoice(inv), ...transfersOfInvoice(inv)].map((x) => x.s.travellers),
    ...services.map((f) => f.title), ...services.map((f) => f.travellers)];
  return b.isTest === true || inv.isTest === true || words.some(isTestName)
    ? "marked TEST" : "";
}

/** What the plan and the repair keep to beyond the rules of a save. */
const rulesOf = (now) => ({ oldest: dayFrom(now, -SHOWN_DAYS), skip: skipReason });

/**
 * The look-ups of `decide`, answered from two lists that are read already.
 * Costs and bills are asked of the database: only a stay that would be
 * cancelled needs them.
 */
function fromLists(db, invoices, bookings) {
  const held = (docs) => docs.map((d) => {
    const data = d.data() || {};
    return { id: d.id, exists: true, data: () => data };
  });
  const by = (docs, field) => {
    const groups = new Map();
    for (const d of docs) {
      const k = text(d.data()[field]);
      if (k) groups.set(k, [...(groups.get(k) || []), d]);
    }
    return groups;
  };
  const sales = held(invoices).filter((d) => (d.data().kind || "invoice") === "invoice");
  const all = held(bookings); const byId = new Map(all.map((d) => [d.id, d]));
  const byNumber = by(sales, "number"); const billed = by(all, "invoiceNumber");
  const quoted = by(all, "quotationNumber");
  return {
    read: { invoices: sales.length, bookings: all.length },
    /** Every invoice, and every invoice a booking names that is gone. */
    numbers: [...new Set([...byNumber.keys(), ...billed.keys()])],
    invoicesOf: (n) => byNumber.get(n) || [],
    booking: (n) => byId.get(n) || { id: n, exists: false, data: () => undefined },
    bookingsOf: (n) => billed.get(n) || [],
    bookingsOfQuotation: (q) => quoted.get(q) || [],
    cost: async (n) => count(SITE, await db.collection("bookingCosts").doc(n).get()),
    bills: async (n) => count(SITE, await db.collection("finTxns")
      .where("refNo", ">=", `${n}-COST-`).where("refNo", "<", `${n}-COST-\uf8ff`).get()).docs,
    rows: () => [],
  };
}

// ── The check ──────────────────────────────────────────────────────────

/** Why a stay ends, for the CEO's list. The row begins with the invoice. */
const WHY = { removed: "taken off the invoice", cancelled: "the invoice was cancelled",
  deleted: "the invoice was deleted", moved: "this sale is on another booking",
  twin: "a second record of the same stay" };
/** What a stay gets, for "gets its dates". */
const GETS = { checkIn: "dates", checkOut: "dates", hotelName: "hotel", city: "city",
  country: "country", roomType: "room type", mealPlan: "meal plan", rooms: "rooms",
  adults: "guests", children: "guests", infants: "guests", pax: "guests",
  hcn: "confirmation number", travellers: "guest names", day: "day", time: "time",
  route: "route", pickupPoint: "route", dropPoint: "route", vehicle: "vehicle",
  flightNo: "flight", ref: "company reference" };
/** Reasons of `decide` in the words of the CEO's list; others stand as they are. */
const LEFT = { "the number is taken": "its booking number is already used",
  "no booking": "its number is not an MF-INV number" };

const hotelsOf = (inv) => staysOfInvoice(inv).filter((x) => !x.s.weak);
const isTrip = (c) => c.kind === "transport";
/** The day a service is on its board, "" when it is on none. */
const boardDay = (c) => (isTrip(c) ? readTransfer(c, "day")
  : c.kind === "hotel" ? read(c, "checkIn") : "");
/** Where: the hotel's name, or the way of a transfer. */
const placeOf = (c) => (isTrip(c) ? readTransfer(c, "route") ||
  [readTransfer(c, "pickupPoint"), readTransfer(c, "dropPoint")].filter(Boolean).join(" › ") ||
  "Transfer" : read(c, "hotelName") || text(c.supplierName) || "Hotel");

/**
 * What one plan changes on one booking: {show, cancel, flag} rows. [was]: the
 * booking as it stands. A transfer without a day has its place too, in the
 * list above the board, but a sheet row was saved as "other" and is in none.
 */
function rowsOf({ number, booking, name, plan, was, created = false }) {
  const out = { show: [], cancel: [], flag: [] };
  const known = new Set(list((was || {}).components).filter(isTrip).map((c) => c.id));
  const about = new Set([...plan.events.map((e) => e.id), ...plan.changes.map((c) => c.componentId)]);
  for (const c of plan.components.filter((x) => about.has(x.id))) {
    const mine = plan.events.filter((e) => e.id === c.id);
    const has = (what) => mine.find((e) => e.what === what);
    const link = linkOf(plan, c.id);
    const changed = plan.changes.filter((x) => x.componentId === c.id);
    const row = (what) => ({ invoice: number, booking, name, hotel: placeOf(c),
      checkIn: boardDay(c), checkOut: isTrip(c) ? "" : read(c, "checkOut"), what });
    const lost = isTrip(c) && !boardDay(c) && !known.has(c.id);
    if (has("cancelled")) {
      out.cancel.push(row(WHY[has("cancelled").why].replace(/stay$/, isTrip(c) ? "transfer" : "stay")));
    } else if (has("kept")) {
      out.flag.push(row(WHY[has("kept").why] +
        (link.kept === "bill" ? "; a supplier's bill still stands" : "")));
    } else if (has("says")) out.flag.push(row(`the invoice says ${inWords(link.says, isTrip(c))}`));
    else if (c.status !== "cancelled" && (boardDay(c) || lost)) {
      const gets = [...new Set(changed.map((x) => (isTrip(c) && GETS[x.field] === "guests"
        ? "passengers" : isTrip(c) && x.field === "travellers" ? "passenger names" : GETS[x.field])))];
      out.show.push({ ...row(lost ? "new, without a day"
        : created || has("added") ? "new on the board" : has("back") ? "back on its invoice"
          : gets.includes("dates") ? "gets its dates" : gets.includes("day") ? "gets its day"
            : gets.length ? `gets its ${gets.join(", ").replace(/, ([^,]*)$/, " and $1")}`
              : "linked to its invoice"),
      // Nobody could mark a stay the board did not show.
      fresh: !isTrip(c) && (!!has("added") || changed.some((x) => x.field === "checkIn" && !x.from)) });
    }
  }
  return out;
}

/**
 * Whether a hotel of the invoice stays off the board because nobody wrote a
 * check-in for it, neither on the invoice nor on the booking.
 */
function undated({ number, invoice, booking, plan }) {
  const dated = plan.components.filter((c) => c.kind === "hotel" && read(c, "checkIn"));
  const shown = (x) => dated.some((c) => {
    const l = plan.invoiceStays[c.id] || {};
    return l.invoice === number && !l.gone && l.from === x.from && l.at === x.at;
  });
  // A booking of the desk may hold the stay the invoice only mentions.
  const byDesk = booking.fromInvoice !== true && dated.some((c) => c.status !== "cancelled");
  return !byDesk && hotelsOf(invoice).some((x) => !x.s.checkIn && !shown(x));
}

/**
 * What the repair would do. Reads every invoice and every booking once, and
 * two more for each booking that would lose a stay. Writes nothing.
 *
 * -> {read, show, cancel, flag, left, bookings, made, unmarked, todo}
 */
async function planOldStays(db, { now = new Date() } = {}) {
  const [invoices, bookings] = await Promise.all([
    db.collection("invoices").get(), db.collection("confirmedBookings").get()]);
  const look = fromLists(db, count(SITE, invoices).docs, count(SITE, bookings).docs);
  const repair = rulesOf(now);
  const sales = []; const left = []; let made = 0;
  const leave = (number, booking, b, inv, why) => left.push({ invoice: number, booking,
    name: text((b || {}).customerName) || text(inv.agencyName) || text(inv.customerName), why });

  for (const number of look.numbers) {
    let d;
    try {
      // eslint-disable-next-line no-await-in-loop
      d = await decide(look, { number, deleted: true, now, repair });
    } catch (e) {
      // One odd record must not hide the others. A database that does not
      // answer is no odd record.
      if (!(e instanceof TypeError || e instanceof RangeError)) throw e;
      leave(number, "", null, (look.invoicesOf(number)[0] || { data: () => ({}) }).data(),
        "something on it could not be read");
      continue;
    }
    if (d.note) {
      const b = d.number ? look.booking(d.number).data() : null;
      const docs = look.invoicesOf(number).map((x) => x.data());
      const live = docs.find((x) => x.status !== "cancelled" &&
        (hotelsOf(x).length || transfersOfInvoice(x).length));
      // An invoice that no longer stands is only named when its stay does.
      const stands = !docs.some((x) => x.status !== "cancelled") &&
        skipReason(d.number, b, d.invoice) !== "" && list((b || {}).components).some((c) =>
        c.status !== "cancelled" && (OWNED.test(c.id) || OWN_TRIP.test(c.id)) && boardDay(c));
      if (live || stands) {
        leave(number, b ? d.number : "", b, live || d.invoice, LEFT[d.note] || d.note);
      }
      continue;
    }
    const name = text(d.plan.header.customerName) || text(d.booking.customerName);
    const parts = [rowsOf({ number, booking: d.target.id, name, plan: d.plan,
      was: d.booking, created: d.created }),
    ...d.others.map((x) => rowsOf({ number, booking: x.copy.id, plan: x.plan,
      was: x.copy.data(), name: text(x.copy.data().customerName) }))];
    const sale = { number, show: parts.flatMap((p) => p.show),
      cancel: parts.flatMap((p) => p.cancel), flag: parts.flatMap((p) => p.flag) };
    const rows = [...sale.show, ...sale.cancel, ...sale.flag];
    if (rows.length) {
      sales.push({ ...sale, last: rows.map((r) => r.checkIn).sort().pop() });
      if (d.created) made += 1;
    }
    if (d.mode === "live" && undated(d)) {
      leave(number, d.created ? "" : d.target.id, d.booking, d.invoice,
        "no check-in date on the invoice");
    }
  }

  // The latest check-ins first: they are what the board needs, should the
  // day's allowance not reach for all.
  sales.sort((a, b) => b.last.localeCompare(a.last) || a.number.localeCompare(b.number));
  const fresh = sales.flatMap((s) => s.show).filter((r) => r.fresh &&
    r.checkIn >= dayFrom(now, -ASKED_DAYS) && r.checkIn < dayFrom(now, 0));
  const part = (rows) => ({ count: rows.length, rows: rows.slice(0, MAX_ROWS) });
  const rows = (k) => part(sales.flatMap((s) => s[k]).map(({ fresh: _, ...r }) => r));
  return { read: look.read, show: rows("show"), cancel: rows("cancel"), flag: rows("flag"),
    left: part(left), bookings: sales.length, made, unmarked: fresh.length,
    todo: sales.map((s) => s.number) };
}

// ── The repair ─────────────────────────────────────────────────────────

/**
 * Puts the bookings of these invoices right, one after another, each in its
 * own transaction. What planOldStays leaves alone is left alone here too,
 * whoever asks: the reasons are looked at again on fresh data.
 *
 * -> {changed, same, failed: [{invoice, error}], stopped}. `stopped`: the
 * database's allowance for the day is used up, the rest was not tried.
 */
async function repairStays(db, { numbers, by = "", now = new Date() }) {
  const out = { changed: 0, same: 0, failed: [], stopped: false };
  const repair = rulesOf(now);
  for (const number of numbers) {
    try {
      // eslint-disable-next-line no-await-in-loop
      const r = await syncInvoiceStays(db, { number, by, deleted: true, now, repair });
      if (r.changed) out.changed += 1; else out.same += 1;
    } catch (e) {
      if (usedUp(e)) { out.stopped = true; break; }
      out.failed.push({ invoice: number, error: String(e).slice(0, 200) });
    }
  }
  return out;
}

module.exports = { planOldStays, repairStays, skipReason, MAX_NUMBERS, MAX_ROWS };
