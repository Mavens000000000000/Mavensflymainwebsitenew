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
  runInvoiceBookingSweep };
