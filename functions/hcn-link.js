/**
 * One hotel confirmation number (HCN), everywhere: typed on the
 * quotation's hotel line or on the booking's hotel service, it is kept
 * the same on the quotation, the invoice line and the Booking CRM.
 * No amount is touched.
 */
"use strict";

const { staysOfInvoice, otherHotel } = require("./invoice-stays.js");

const LABEL = "Hotel confirmation no. (HCN)";
/** The other labels a hotel line carries its number under. */
const ALSO = ["Hotel confirmation number", "Confirmation number",
  "Booking reference"];
const clip = (v) => String(v == null ? "" : v).trim().slice(0, 60);
const detailsOf = (it) => (Array.isArray((it || {}).details)
  ? it.details : []);

/** The HCN printed on an invoice line, '' when none. */
function hcnOfItem(it) {
  const d = detailsOf(it).find((x) => String((x || {}).l || "") === LABEL);
  return clip(d && d.v);
}

function withHcn(it, hcn) {
  const rest = detailsOf(it).filter((x) => String((x || {}).l || "") !== LABEL);
  return { ...it, details: hcn ? [...rest, { l: LABEL, v: hcn }] : rest };
}

const live = (d) => {
  const x = d.data() || {};
  return (x.kind || "invoice") === "invoice" && x.status !== "cancelled";
};

async function findInvoice(db, { quotation, booking, invoiceId }) {
  if (invoiceId) {
    const s = await db.collection("invoices").doc(String(invoiceId)).get();
    return s.exists ? s : null;
  }
  if (quotation) {
    const s = await db.collection("invoices")
      .where("quotationNumber", "==", String(quotation)).get();
    return s.docs.find(live) || null;
  }
  const b = await db.collection("confirmedBookings").doc(String(booking)).get();
  const n = String((b.data() || {}).invoiceNumber || "");
  if (!n) return null;
  const s = await db.collection("invoices").where("number", "==", n).get();
  return s.docs.find(live) || null;
}

/** The fact that holds a hotel line's number, under whichever label. */
const numberFact = (it) => detailsOf(it).find((d) => (d || {}).l === LABEL) ||
  detailsOf(it).find((d) => ALSO.includes((d || {}).l));
/** The line with its number written where it stands: never twice. */
const renumber = (it, hcn) => {
  const fact = numberFact(it);
  return !fact || fact.l === LABEL ? withHcn(it, hcn) : { ...it,
    details: detailsOf(it).map((d) => (d === fact ? { ...d, v: hcn } : d)) };
};

/**
 * The invoice lines that are hotels: {at, hotel}, their place on the invoice
 * and the hotel each names, "" when it names none. Not a billed traveller, a
 * price by age or a transfer, which only begin with the word.
 */
const hotelLines = (inv) => staysOfInvoice({ items: inv.items })
  .filter((x) => !x.s.weak && /^hotel\b/i.test(x.s.title))
  .map((x) => ({ at: x.at, hotel: x.s.hotelName || "" }));

/**
 * The service of line [i], as its place among the booking's services. On
 * the invoice's own copy a line may have moved while its service keeps its
 * id: the link says which is which. Everywhere else it is inv<line number>.
 */
function serviceOfLine(booking, number, i) {
  const comps = Array.isArray(booking.components) ? booking.components : [];
  const links = booking.fromInvoice === true && booking.invoiceStays
    ? Object.entries(booking.invoiceStays).filter(([id, l]) => id !== "header" &&
      l && l.invoice === number && !l.gone && l.from === "line") : [];
  const id = links.length ? (links.find(([, l]) => l.at === i) || [])[0]
    : `inv${i + 1}`;
  return comps.findIndex((c) => (c || {}).id === id);
}

/** Who wins where two places disagree: where it was just typed first. */
const ORDER = { booking: ["booking", "quotation", "invoice"],
  quotation: ["quotation", "booking", "invoice"],
  invoice: ["invoice", "quotation", "booking"] };

/**
 * [from] names the place the number was just typed: it wins where two
 * places disagree. Empty never overwrites a number, and a number never goes
 * to a place that names another hotel: a quotation changed to another hotel,
 * or a hotel changed on the booking, has none until it is typed there.
 *
 * The numbers are compared and written in one transaction on fresh data:
 * only the confirmation numbers of the paired hotels are changed, so a
 * date or a guest that changed in between is never put back.
 */
async function syncHcn(db, { quotation = "", booking = "", invoiceId = "",
  from = "invoice", now = new Date() } = {}) {
  const found = await findInvoice(db, { quotation, booking, invoiceId });
  if (!found) return { ok: true, changed: 0 };
  if (!hotelLines(found.data() || {}).length) return { ok: true, changed: 0 };
  return db.runTransaction(async (tx) => {
    const invSnap = await tx.get(db.collection("invoices").doc(found.id));
    const inv = invSnap.exists ? invSnap.data() || {} : {};
    const items = Array.isArray(inv.items) ? inv.items : [];
    const hotelIdx = hotelLines(inv);
    if (!hotelIdx.length) return { ok: true, changed: 0 };

    const qNo = String(inv.quotationNumber || "");
    const qRef = qNo && !qNo.includes("/")
      ? db.collection("quotations").doc(qNo) : null;
    const qSnap = qRef ? await tx.get(qRef) : null;
    const payload = qSnap && qSnap.exists
      ? ((qSnap.data() || {}).quotation || {}) : {};
    const allHotels = Array.isArray((payload.lines || {}).hotels)
      ? payload.lines.hotels : [];
    const priced = allHotels.map((h, i) => (clip((h || {}).hotel) &&
      Number((h || {}).rateSar) > 0 ? i : -1)).filter((i) => i >= 0);
    // The lines only pair up when the quotation still has the hotels
    // the invoice was raised from.
    const paired = priced.length === hotelIdx.length;

    const number = String(inv.number || "");
    const bSnap = number ? (await tx.get(db.collection("confirmedBookings")
      .where("invoiceNumber", "==", number).limit(1))).docs[0] : null;
    const bk = bSnap ? bSnap.data() || {} : {};
    const comps = Array.isArray(bk.components) ? bk.components : [];

    const nextItems = items.slice();
    const nextHotels = allHotels.map((h) => ({ ...h }));
    const nextComps = comps.map((c) => ({ ...c }));
    const wrote = { invoice: 0, quotation: 0, booking: 0 };
    hotelIdx.forEach(({ at: i, hotel }, k) => {
      const ci = serviceOfLine(bk, number, i);
      const places = {
        invoice: { hotel, v: clip((numberFact(items[i]) || {}).v),
          put: (hcn) => { nextItems[i] = renumber(items[i], hcn); } },
        quotation: paired && { hotel: allHotels[priced[k]].hotel,
          v: clip(allHotels[priced[k]].confirmationNo),
          put: (hcn) => { nextHotels[priced[k]].confirmationNo = hcn; } },
        booking: ci >= 0 && { hotel: (comps[ci].fields || {}).hotelName,
          v: clip(comps[ci].supplierRef),
          put: (hcn) => { nextComps[ci].supplierRef = hcn; } } };
      const order = (ORDER[from] || ORDER.invoice).filter((p) => places[p]);
      for (const p of order) {
        const said = order.find((o) => places[o].v &&
          !otherHotel(places[o].hotel, places[p].hotel));
        const hcn = said ? places[said].v : "";
        if (hcn && hcn !== places[p].v) { places[p].put(hcn); wrote[p] += 1; }
      }
    });
    const changed = wrote.invoice + wrote.quotation + wrote.booking;
    if (!changed) return { ok: true, changed: 0 };
    if (wrote.invoice) {
      tx.update(db.collection("invoices").doc(found.id), { items: nextItems });
    }
    if (wrote.quotation) {
      tx.update(qRef, { "quotation.lines.hotels": nextHotels });
    }
    if (wrote.booking) {
      tx.update(db.collection("confirmedBookings").doc(bSnap.id),
        { components: nextComps, updatedAt: now.toISOString() });
    }
    return { ok: true, changed, invoiceId: found.id };
  });
}

module.exports = { syncHcn, hcnOfItem, withHcn, LABEL };
