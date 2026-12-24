/**
 * An invoice IS a confirmed booking (owner decision 2026-12-15): saving
 * one puts it on the Booking CRM. One booking per invoice, found by its
 * `invoiceNumber`, so a booking made from a quotation and invoiced later
 * is never doubled. Written once; the desk owns it afterwards.
 *
 * Its hotel stays and its transfers are the exception: they follow the
 * invoice for as long as nobody has worked on them (functions/invoice-stays.js,
 * owner, 21 Dec; functions/invoice-transfers.js, owner, 23 Dec).
 */
"use strict";

const { isDeepStrictEqual } = require("util");
const { count } = require("./read-meter");
const { stayOfItem, kindOfLine, workedOn, planInvoice, linkOf, isLinked,
  syncInvoiceStays, rollUpDates } = require("./invoice-stays.js");

const { transferOfItem } = require("./invoice-transfers.js");

const KIND = { ticketing: "flight", groupTickets: "flight", hotels: "hotel",
  visas: "visa", transport: "transport", tours: "tour" };
/** The service an entered line names, when the department does not
 * (an Accounts invoice of visas, hotels and tickets): without this
 * every leg became kind "other" and its invoice line regenerated as
 * "Other service", losing the entered detail. */
function kindOfItem(it, dept) {
  // The entered line names its own service and wins over the invoice
  // department: a ticketing-department invoice of hotels and visas is
  // not ten air tickets (Gill Travel Quick view, owner 20 Dec). The
  // department only answers when the line itself names nothing.
  const head = String((it || {}).title || "").split(/[·—-]/)[0].trim()
    .toLowerCase();
  if (/^(air ticket|flight|ticket)/.test(head)) return "flight";
  if (/^hotel/.test(head)) return "hotel";
  if (/^(umrah |hajj )?visa/.test(head)) return "visa";
  if (/^transport/.test(head)) return "transport";
  if (/^(umrah|hajj)/.test(head)) return "umrah";
  if (/^tour/.test(head)) return "tour";
  return KIND[dept] || "other";
}
const text = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
const num = (v) => (Number.isFinite(Number(v))
  ? Math.round(Number(v) * 100) / 100 : 0);

/** The booking number of an invoice: its own number, as MF-BKG. */
const bookingNumberOf = (number) =>
  String(number).replace(/^MF-INV/, "MF-BKG");

/** The booking a live invoice stands for, or null when it stands for none. */
function bookingOf(inv, at) {
  const number = text(inv.number, 60);
  if (inv.kind !== "invoice" || inv.status === "cancelled" ||
      !/^MF-INV-/.test(number)) return null;
  const dept = text(inv.dept, 30);
  const by = text(inv.createdBy, 120);
  const items = Array.isArray(inv.items) ? inv.items : [];
  // A price by age continues the stay of the line before it.
  let prev = null;
  const lines = items.map((it, i) => {
    const stay = stayOfItem(it, prev); const hotel = !!stay && !stay.weak;
    const named = kindOfItem(it, dept);
    const trip = !hotel && !!transferOfItem(it, named === "transport");
    const kind = trip ? "transport" : kindOfLine(it, prev, named);
    // "Transport · ADEEL SAMPLE · Passport …" bills one person: no transfer.
    const line = { it, i, kept: hotel || trip,
      kind: kind === "transport" && !trip ? "other" : kind };
    if (stay && !stay.bare) prev = stay;
    return line;
  });
  return {
    number: bookingNumberOf(number),
    stage: "confirmed",
    customerName: text(inv.agencyName, 120) || text(inv.customerName, 120),
    phone: text(inv.phone, 40),
    email: text(inv.email, 120),
    dept: dept || "sales",
    assignedTo: by,
    priority: "normal",
    invoiceNumber: number,
    partyType: inv.partyType === "b2b" ? "b2b" : "b2c",
    agentId: text(inv.agentId, 80),
    // The first forty lines, and after them every further stay and transfer.
    components: lines.filter((l) => l.i < 40 || l.kept).map(({ it, i, kind }) => ({
      id: `inv${i + 1}`,
      kind,
      status: "draft",
      supplierId: "", supplierName: "",
      // eslint-disable-next-line global-require
      supplierRef: require("./hcn-link.js").hcnOfItem(it),
      tzLabel: "PKT",
      pax: Math.max(1, num(it && it.qty)),
      sellPkr: num(it && it.unitPkr) * Math.max(1, num(it && it.qty)),
      deadlines: [],
      fields: { title: text(it && it.title, 200) },
    })),
    tasks: [],
    notes: `Created from invoice ${number}.`,
    createdBy: by,
    createdAt: at,
    confirmedAt: text(inv.createdAt, 40) || at,
    updatedAt: at,
    fromInvoice: true,
  };
}

/**
 * Puts the invoice on the Booking CRM unless it is there already, and its
 * hotel stays on that booking. [by]: who saved it, for the history.
 */
async function ensureInvoiceBooking(db, id, now = new Date(), by = "") {
  const r = await syncInvoiceStays(db, { id: String(id || "x"), now, by });
  return { created: r.created, ...(r.number ? { number: r.number } : {}) };
}

const day = (v) => (/^\d{4}-\d{2}-\d{2}$/.test(text(v, 10)) ? text(v, 10) : "");
/** A picked day as Lahore's midnight, the way the booking form stores one. */
const at = (v) => (day(v) ? new Date(`${day(v)}T00:00:00+05:00`).toISOString()
  : "");

/** The price-free booking services of an invoice's travel details. */
function travelComponents(inv) {
  const t = (inv && inv.travel) || {};
  const rows = (k) => (Array.isArray(t[k]) ? t[k].slice(0, 12) : [])
    .filter((r) => r && typeof r === "object");
  const base = (id, kind) => ({ id, kind, status: "draft", supplierId: "",
    supplierName: "", supplierRef: "", tzLabel: "PKT", pax: 0, sellPkr: 0,
    deadlines: [] });
  const dated = (c, start, end) => {
    if (at(start)) c.startAt = at(start);
    if (at(end)) c.endAt = at(end);
    return c;
  };
  return [
    ...rows("hotels").map((h, i) => dated({ ...base(`trvH${i + 1}`, "hotel"),
      supplierRef: text(h.confirmNo, 60),
      fields: { hotelName: text(h.hotel, 120), city: text(h.city, 60),
        roomType: text(h.roomType, 60), mealPlan: text(h.mealPlan, 60),
        rooms: text(h.rooms, 6) } }, h.checkIn, h.checkOut)),
    ...rows("transport").map((r, i) => dated({
      ...base(`trvT${i + 1}`, "transport"),
      fields: { route: text(r.route, 160), vehicle: text(r.vehicle, 80) } },
    r.date, "")),
    ...rows("flights").map((f, i) => dated({ ...base(`trvF${i + 1}`, "flight"),
      fields: { flightNo: text(f.flightNo, 20), from: text(f.from, 60),
        to: text(f.to, 60), returnFlightNo: text(f.returnFlightNo, 20) } },
    f.departOn, f.returnOn)),
  ];
}

/** Why the travel details of an invoice were not put on a booking. */
const REFUSED = {
  "two live invoices share this number": (inv) =>
    `Two invoices have the number ${text(inv.number, 60)}. Tell Accounts: ` +
    "one of the two must be cancelled.",
  "its booking is billed on another live invoice": (inv) =>
    `Booking ${text(inv.bookingNumber, 60)} is already billed on another ` +
    "invoice. Tell Accounts: one of the two must be cancelled.",
};

/**
 * Puts the invoice's travel details on its booking (made if missing).
 * Its hotels and transfers go with those of its lines, each with its own id
 * for ever (invoice-stays.js, invoice-transfers.js). Its flights are replaced
 * here; what the desk added to one since (status, supplier, cost) is kept.
 */
async function syncInvoiceTravel(db, id, now = new Date(), by = "") {
  const made = await syncInvoiceStays(db, { id: String(id || "x"), now, by });
  const inv = (await db.collection("invoices").doc(String(id)).get()).data() || {};
  if (REFUSED[made.note]) return { ok: false, error: REFUSED[made.note](inv) };
  if (!made.number) return { ok: false, error: "This invoice has no booking." };
  const all = travelComponents(inv);
  // The booking form rewrites a service whole, so they are known by their
  // id alone.
  const mine = (c) => /^trvF\d+$/.test(String((c || {}).id || ""));
  const want = all.filter(mine);
  const ref = db.collection("confirmedBookings").doc(made.number);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return;
    const booking = snap.data() || {};
    const have = booking.components || [];
    const old = new Map(have.filter(mine).map((c) => [c.id, c]));
    const next = [
      ...have.filter((c) => !mine(c)),
      ...want.map((c) => {
        const o = old.get(c.id);
        if (!o) return c;
        const merged = { ...o, ...c, status: o.status,
          supplierId: o.supplierId || "", supplierName: o.supplierName || "",
          supplierRef: c.supplierRef || o.supplierRef || "",
          fields: { ...(o.fields || {}), ...c.fields } };
        if (!c.startAt) delete merged.startAt;
        if (!c.endAt) delete merged.endAt;
        return merged;
      }),
    ];
    // Compared service by service: the database gives the keys of a map
    // back in an order of its own.
    const same = next.length === have.length && next.every((c) =>
      have.some((h) => (h || {}).id === (c || {}).id && isDeepStrictEqual(h, c)));
    if (same) return;
    tx.update(ref, { components: next, updatedAt: now.toISOString(),
      ...rollUpDates({ ...booking, components: next }, now.getTime()) });
    const n = (kind, word) => {
      const k = all.filter((c) => c.kind === kind).length;
      return `${k} ${word}${k === 1 ? "" : "s"}`;
    };
    tx.set(ref.collection("timeline").doc(), {
      what: "Travel details updated",
      detail: `From invoice ${text(inv.number, 60)}: ` +
        `${n("transport", "transfer")}, ${n("flight", "flight")}`,
      by: by || text(inv.createdBy, 120), at: now.toISOString() });
  });
  return { ok: true, number: made.number, services: all.length };
}

const HOUR = 3600000;
const isMap = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
/** Who the history names when nobody pressed anything. */
const BY = "automatic check";
/** What the check below remembers of a database until the process stops. */
const memory = new WeakMap();
const linked = (doc) => !!doc && isLinked(doc.data());

/**
 * Whether nobody has saved an invoice's own copy or worked on a service of
 * it. A check-in mark moves no `updatedAt`, so the services are looked at
 * as well; the program's own cancel of a stay is nobody's work.
 */
const untouched = (b) => text(b.updatedAt, 40) === text(b.createdAt, 40) &&
  !(Array.isArray(b.components) ? b.components : []).filter(isMap).some((c) => {
    const link = linkOf(b, c.id);
    return workedOn(b, link.by === "sync" ? { ...c, status: link.prev } : c, link);
  });

/**
 * Every recent invoice that has no booking yet gets one, and a booking this
 * build has linked is brought in step when a save's own call was missed.
 *
 * The newest [limit] invoices are read with their bookings once after a
 * start and once a day (Pakistan). Between, only the invoices made since
 * the run before, an hour of overlap included. Bookings from before this
 * build (no `invoiceStays`) are left to their next save or to the CEO's
 * one-time repair (stay-repair.js).
 *
 * Before, every run read all of them, one by one: 2,502 reads at 500
 * invoices, 48 times a day.
 */
async function runInvoiceBookingSweep(db, { limit = 500, log, now = new Date() } = {}) {
  const today = new Date(now.getTime() + 5 * HOUR).toISOString().slice(0, 10);
  const last = memory.get(db);
  const full = !last || last.today !== today;
  let recent = db.collection("invoices");
  if (!full) recent = recent.where("createdAt", ">", last.since);
  const snap = count("cron:invoice-bookings",
    await recent.orderBy("createdAt", "desc").limit(limit).get());
  const rows = snap.docs.map((d) => ({ id: d.id, inv: d.data() || {} }))
    .filter((r) => (r.inv.kind || "invoice") === "invoice" &&
      /^MF-INV-/.test(text(r.inv.number, 60)));
  const live = (r) => r.inv.status !== "cancelled";
  // Two live invoices with one number: a machine does not choose.
  const times = new Map();
  for (const r of rows.filter(live)) {
    times.set(r.inv.number, (times.get(r.inv.number) || 0) + 1);
  }

  /* eslint-disable no-await-in-loop */
  const on = new Map();
  if (full) {
    const numbers = [...new Set(rows.map((r) => r.inv.number))];
    for (let i = 0; i < numbers.length; i += 30) {
      const s = count("cron:invoice-bookings", await db.collection("confirmedBookings")
        .where("invoiceNumber", "in", numbers.slice(i, i + 30)).get());
      for (const d of s.docs) {
        const n = d.data().invoiceNumber;
        on.set(n, [...(on.get(n) || []), d]);
      }
    }
  }
  const done = full ? new Set() : last.done;
  let made = 0; let caught = 0;
  const check = async (r) => {
    const mine = on.get(r.inv.number) || [];
    const staff = mine.find((d) => d.data().fromInvoice !== true);
    const copy = mine.find((d) => d.data().fromInvoice === true);
    const sync = () => syncInvoiceStays(db, { id: r.id, by: BY, now });
    const booking = staff || copy;
    if (!booking) {
      if (live(r) && (await sync()).created) made += 1;
      return;
    }
    const b = booking.data();
    const behind = () => linked(booking) && !["cancelled", "completed"].includes(b.stage) &&
      planInvoice({ booking: b, invoice: r.inv, number: r.inv.number,
        doc: r.id, mode: live(r) ? "live" : "cancelled" }).changed;
    // A booking of the staff that names the invoice of a copy is the same
    // sale: the copy's stays go to it first.
    let at = booking.id;
    if ((staff && linked(copy) && !linked(staff)) || behind()) {
      const s = await sync();
      at = s.number;
      if (s.changed) caught += 1;
    }
    // Then the copy goes, unless somebody has worked on it since.
    if (!staff || !copy || at !== staff.id || !untouched(copy.data())) return;
    const gone = await db.runTransaction(async (tx) => {
      const s = await tx.get(copy.ref);
      if (!s.exists || !untouched(s.data())) return false;
      tx.delete(copy.ref);
      return true;
    });
    if (gone && log) log.info("duplicate invoice booking removed", { id: copy.id, kept: staff.id });
  };
  for (const r of rows) {
    if (done.has(r.id) || times.get(r.inv.number) > 1) continue;
    try {
      await check(r);
    } catch (e) {
      // The allowance is used up: nothing is remembered, the next run starts anew.
      if (/RESOURCE_EXHAUSTED|Quota exceeded/.test(String(e))) throw e;
      // One invoice that fails must not stop the others, and must not make
      // every run read all of them again.
      if (log) log.error("invoice not checked", { id: r.id, error: String(e).slice(0, 300) });
    }
    done.add(r.id);
  }
  /* eslint-enable no-await-in-loop */
  memory.set(db, { today, since: new Date(now.getTime() - HOUR).toISOString(), done });
  if (log && (made || caught)) log.info("invoice booking sweep", { made, caught });
  return { ok: true, made, caught };
}

module.exports = { kindOfItem, bookingOf, bookingNumberOf, ensureInvoiceBooking,
  travelComponents, syncInvoiceTravel,
  runInvoiceBookingSweep };
