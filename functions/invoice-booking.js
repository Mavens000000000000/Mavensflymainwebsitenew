/**
 * An invoice IS a confirmed booking (owner decision 2026-12-15): saving
 * one puts it on the Booking CRM. One booking per invoice, found by its
 * `invoiceNumber`, so a booking made from a quotation and invoiced later
 * is never doubled. Written once; the desk owns it afterwards.
 */
"use strict";

const KIND = { ticketing: "flight", groupTickets: "flight", hotels: "hotel",
  visas: "visa", transport: "transport", tours: "tour" };
const text = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
const num = (v) => (Number.isFinite(Number(v))
  ? Math.round(Number(v) * 100) / 100 : 0);

/** The booking number of an invoice: its own number, as MF-BKG. */
const bookingNumberOf = (number) =>
  String(number).replace(/^MF-INV/, "MF-BKG");

/** The register records a line bills: its `travellers`, else its `rowId`. */
const lineTravellers = (it) => {
  const list = Array.isArray(it && it.travellers) ? it.travellers
    .filter((t) => t && (text(t.ref, 80) || text(t.key, 80))) : [];
  if (list.length) return list;
  return text(it && it.rowId, 80) ? [{ ref: text(it.rowId, 80), key: "" }] : [];
};

/** A fact of a line, by its label ("Passport no.", "Traveller"). */
const factOf = (it, re) => text(((Array.isArray(it && it.details)
  ? it.details : []).find((d) => d && re.test(String(d.l || ""))) || {}).v, 120);

/**
 * The invoice's register travellers as the booking's pilgrims, each once,
 * with the record it is: [people] maps a record (`row:…`, `list:…`) to
 * what the register holds of it ({name, passportNumber, passportExpiry}).
 * Without it, a line's own facts name its one traveller.
 */
function pilgrimsOf(items, people = new Map()) {
  const out = [];
  const seen = new Set();
  for (const it of items) {
    const list = lineTravellers(it);
    for (const t of list) {
      const ref = text(t.ref, 80);
      const key = text(t.key, 80);
      const id = key || ref;
      if (seen.has(id)) continue;
      const p = people.get(ref) || {};
      const passport = text(p.passportNumber, 40) ||
        (key.startsWith("P:") ? key.slice(2) : "") ||
        (list.length === 1 ? factOf(it, /^Passport/i).toUpperCase() : "");
      const name = text(p.name, 120) || text(t.name, 120) ||
        (list.length === 1 ? factOf(it,
          /^(Traveller|Passenger|Guest|Pilgrim)( name)?$/i) : "");
      if (!name) continue;
      seen.add(id);
      out.push({ name,
        ...(passport ? { passportNumber: passport } : {}),
        ...(text(p.passportExpiry, 20)
          ? { passportExpiry: text(p.passportExpiry, 20) } : {}),
        visa: "notApplied", ticket: "notIssued",
        ...(ref ? { ref } : {}), ...(key ? { key } : {}) });
    }
  }
  return out;
}

/** One booking service for one invoice line. */
const componentOf = (dept) => (it, i) => ({
  id: `inv${i + 1}`,
  kind: KIND[dept] || "other",
  status: "draft",
  supplierId: "", supplierName: "",
  // eslint-disable-next-line global-require
  supplierRef: require("./hcn-link.js").hcnOfItem(it),
  tzLabel: "PKT",
  pax: Math.max(1, num(it && it.qty)),
  sellPkr: num(it && it.unitPkr) * Math.max(1, num(it && it.qty)),
  deadlines: [],
  fields: { title: text(it && it.title, 200) },
});

/**
 * The booking services of an invoice: one a line, as always, for an
 * invoice of up to 40 lines. A longer one (100 travellers on 100 visa
 * lines) gets one service for each service it bills, with the lines'
 * people and amounts added up, so no line is left off the booking.
 */
function componentsOf(items, dept) {
  if (items.length <= 40) return items.map(componentOf(dept));
  // eslint-disable-next-line global-require
  const { serviceKeyOf } = require("./traveller-register.js");
  const groups = new Map();
  for (const it of items.slice(0, 500)) {
    const head = text(String((it && it.title) || "").split(/ · | — /)[0],
      120) || "Service";
    const k = serviceKeyOf(head) || head;
    const g = groups.get(k) || { head, lines: 0, pax: 0, sellPkr: 0, hcn: "" };
    g.lines++;
    g.pax += Math.max(1, num(it && it.qty));
    g.sellPkr = num(g.sellPkr + num(it && it.unitPkr) *
      Math.max(1, num(it && it.qty)));
    // eslint-disable-next-line global-require
    g.hcn = g.hcn || require("./hcn-link.js").hcnOfItem(it);
    groups.set(k, g);
  }
  return [...groups.values()].map((g, i) => ({
    id: `inv${i + 1}`, kind: KIND[dept] || "other", status: "draft",
    supplierId: "", supplierName: "", supplierRef: g.hcn, tzLabel: "PKT",
    pax: g.pax, sellPkr: g.sellPkr, deadlines: [],
    fields: { title: `${g.head} (${g.lines} lines)` },
  }));
}

/**
 * The booking a live invoice stands for, or null when it stands for none.
 * [people]: what the register holds of the records its lines bill.
 */
function bookingOf(inv, at, people) {
  const number = text(inv.number, 60);
  if (inv.kind !== "invoice" || inv.status === "cancelled" ||
      !/^MF-INV-/.test(number)) return null;
  const dept = text(inv.dept, 30);
  const by = text(inv.createdBy, 120);
  const items = Array.isArray(inv.items) ? inv.items : [];
  const pilgrims = pilgrimsOf(items, people);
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
    components: componentsOf(items, dept),
    // The invoice's register travellers, each with its record.
    ...(pilgrims.length ? { pilgrims } : {}),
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
 * What the register holds of the records [items] bill (name, passport,
 * expiry), read together; nothing is read for an invoice without them.
 */
async function registerPeople(db, items) {
  const refs = [...new Set(items.flatMap((it) => lineTravellers(it)
    .map((t) => text(t.ref, 80)).filter(Boolean)))].slice(0, 500);
  const out = new Map();
  const snaps = await Promise.all(refs.map((r) => (r.startsWith("list:")
    ? db.collection("accountTravellers").doc(r.slice(5))
    : db.collection("postingRows").doc(r.replace(/^row:/, ""))).get()
    .catch(() => null)));
  snaps.forEach((s, i) => {
    if (!s || !s.exists) return;
    const d = s.data() || {};
    const f = refs[i].startsWith("list:") ? d : d.fields || {};
    out.set(refs[i], { name: text(f.name || f.passenger || f.guest, 120),
      passportNumber: text(f.passportNumber || f.passport, 40),
      passportExpiry: text(f.passportExpiry || f.expiry, 20) });
  });
  return out;
}

/** Puts the invoice on the Booking CRM unless it is there already. */
async function ensureInvoiceBooking(db, id, now = new Date()) {
  const snap = await db.collection("invoices").doc(String(id || "x")).get();
  if (!snap.exists) return { created: false };
  const inv = snap.data() || {};
  if (!bookingOf(inv, now.toISOString())) return { created: false };
  const col = db.collection("confirmedBookings");
  // Raised FROM a booking: that booking is the record; none is made.
  const from = text(inv.bookingNumber, 60);
  if (from && (await col.doc(from).get()).exists) {
    return { created: false, number: from };
  }
  const linked = await col.where("invoiceNumber", "==",
    text(inv.number, 60)).limit(1).get();
  if (!linked.empty) return { created: false, number: linked.docs[0].id };
  const booking = bookingOf(inv, now.toISOString(),
    await registerPeople(db, Array.isArray(inv.items) ? inv.items : []));
  try {
    await col.doc(booking.number).create(booking);
  } catch (e) {
    if (e && (e.code === 6 || /ALREADY_EXISTS/.test(String(e)))) {
      return { created: false, number: booking.number };
    }
    throw e;
  }
  await col.doc(booking.number).collection("timeline").add({
    what: "Booking created", detail: `From invoice ${booking.invoiceNumber}`,
    by: booking.createdBy, at: now.toISOString() });
  return { created: true, number: booking.number };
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

/**
 * Puts the invoice's travel details on its booking (made if missing).
 * Only the services that came from the invoice are replaced; what the
 * desk added to one since (status, supplier, cost) is kept.
 */
async function syncInvoiceTravel(db, id, now = new Date()) {
  const made = await ensureInvoiceBooking(db, id, now);
  if (!made.number) return { ok: false, error: "This invoice has no booking." };
  const inv = (await db.collection("invoices").doc(String(id)).get()).data() || {};
  const want = travelComponents(inv);
  const ref = db.collection("confirmedBookings").doc(made.number);
  let changed = false;
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return;
    const have = (snap.data() || {}).components || [];
    // The booking form rewrites a service whole, so they are known by
    // their id alone.
    const mine = (c) => /^trv[HTF]\d+$/.test(String((c || {}).id || ""));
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
    changed = JSON.stringify(next) !== JSON.stringify(have);
    if (changed) {
      tx.update(ref, { components: next, updatedAt: now.toISOString() });
    }
  });
  if (changed) {
    await ref.collection("timeline").add({
      what: "Travel details updated",
      detail: `From invoice ${text(inv.number, 60)}: ${want.length} service(s)`,
      by: text(inv.createdBy, 120), at: now.toISOString() });
  }
  return { ok: true, number: made.number, services: want.length };
}

/** Every recent invoice that has no booking yet gets one. */
async function runInvoiceBookingSweep(db, { limit = 500, log } = {}) {
  const invoices = await db.collection("invoices")
    .orderBy("createdAt", "desc").limit(limit).get();
  // A booking made from an invoice that a staff-made booking also
  // names is a second copy of one sale: the untouched copy goes.
  const copies = await db.collection("confirmedBookings")
    .where("fromInvoice", "==", true).get();
  for (const c of copies.docs) {
    const b = c.data() || {};
    // eslint-disable-next-line no-await-in-loop
    const same = await db.collection("confirmedBookings")
      .where("invoiceNumber", "==", String(b.invoiceNumber || "")).get();
    const real = same.docs.find((d) => d.id !== c.id &&
      (d.data() || {}).fromInvoice !== true);
    const untouched = String(b.updatedAt || "") === String(b.createdAt || "");
    if (real && untouched) {
      // eslint-disable-next-line no-await-in-loop
      await c.ref.delete();
      if (log) log.info("duplicate invoice booking removed", { id: c.id,
        kept: real.id });
    }
  }
  let made = 0;
  for (const d of invoices.docs) {
    // eslint-disable-next-line no-await-in-loop
    if ((await ensureInvoiceBooking(db, d.id)).created) made += 1;
  }
  if (log && made) log.info("invoice booking sweep", { made });
  return { ok: true, made };
}

module.exports = { bookingOf, bookingNumberOf, ensureInvoiceBooking,
  travelComponents, syncInvoiceTravel, pilgrimsOf,
  runInvoiceBookingSweep };
