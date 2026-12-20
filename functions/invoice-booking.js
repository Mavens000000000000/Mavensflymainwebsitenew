/**
 * An invoice IS a confirmed booking (owner decision 2026-12-15): saving
 * one puts it on the Booking CRM. One booking per invoice, found by its
 * `invoiceNumber`, so a booking made from a quotation and invoiced later
 * is never doubled. Written once; the desk owns it afterwards.
 */
"use strict";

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
    components: items.slice(0, 40).map((it, i) => ({
      id: `inv${i + 1}`,
      kind: kindOfItem(it, dept),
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

/** Puts the invoice on the Booking CRM unless it is there already. */
async function ensureInvoiceBooking(db, id, now = new Date()) {
  const snap = await db.collection("invoices").doc(String(id || "x")).get();
  if (!snap.exists) return { created: false };
  const inv = snap.data() || {};
  const booking = bookingOf(inv, now.toISOString());
  if (!booking) return { created: false };
  const col = db.collection("confirmedBookings");
  // Raised FROM a booking: that booking is the record; none is made.
  const from = text(inv.bookingNumber, 60);
  if (from && (await col.doc(from).get()).exists) {
    return { created: false, number: from };
  }
  const linked = await col.where("invoiceNumber", "==",
    booking.invoiceNumber).limit(1).get();
  if (!linked.empty) return { created: false, number: linked.docs[0].id };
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
  travelComponents, syncInvoiceTravel,
  runInvoiceBookingSweep };
