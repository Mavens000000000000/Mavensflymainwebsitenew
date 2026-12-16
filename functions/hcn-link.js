/**
 * One hotel confirmation number (HCN), everywhere: typed on the
 * quotation's hotel line or on the booking's hotel service, it is kept
 * the same on the quotation, the invoice line and the Booking CRM.
 * No amount is touched.
 */
"use strict";

const LABEL = "Hotel confirmation no. (HCN)";
const clip = (v) => String(v == null ? "" : v).trim().slice(0, 60);
const isHotelItem = (it) => /^hotel\b/i.test(String((it || {}).title || ""));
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

/**
 * [from] names the place the number was just typed: it wins where two
 * places disagree. Empty never overwrites a number.
 */
async function syncHcn(db, { quotation = "", booking = "", invoiceId = "",
  from = "invoice", now = new Date() } = {}) {
  const invSnap = await findInvoice(db, { quotation, booking, invoiceId });
  if (!invSnap) return { ok: true, changed: 0 };
  const inv = invSnap.data() || {};
  const items = Array.isArray(inv.items) ? inv.items : [];
  const hotelIdx = items.map((it, i) => (isHotelItem(it) ? i : -1))
    .filter((i) => i >= 0);
  if (!hotelIdx.length) return { ok: true, changed: 0 };

  const qNo = String(inv.quotationNumber || "");
  const qRef = qNo && !qNo.includes("/")
    ? db.collection("quotations").doc(qNo) : null;
  const qSnap = qRef ? await qRef.get() : null;
  const payload = qSnap && qSnap.exists
    ? ((qSnap.data() || {}).quotation || {}) : {};
  const allHotels = Array.isArray((payload.lines || {}).hotels)
    ? payload.lines.hotels : [];
  const priced = allHotels.map((h, i) => (clip((h || {}).hotel) &&
    Number((h || {}).rateSar) > 0 ? i : -1)).filter((i) => i >= 0);
  // The lines only pair up when the quotation still has the hotels
  // the invoice was raised from.
  const paired = priced.length === hotelIdx.length;

  const bSnap = (await db.collection("confirmedBookings")
    .where("invoiceNumber", "==", String(inv.number || "")).limit(1).get())
    .docs[0];
  const bk = bSnap ? bSnap.data() || {} : null;
  const comps = bk && Array.isArray(bk.components) ? bk.components : [];
  const compAt = (i) => comps.findIndex((c) => (c || {}).id === `inv${i + 1}`);

  const nextItems = items.slice();
  const nextHotels = allHotels.map((h) => ({ ...h }));
  const nextComps = comps.map((c) => ({ ...c }));
  let changed = 0;
  hotelIdx.forEach((i, k) => {
    const iv = hcnOfItem(items[i]);
    const qv = paired ? clip(allHotels[priced[k]].confirmationNo) : "";
    const ci = compAt(i);
    const bv = ci >= 0 ? clip(comps[ci].supplierRef) : "";
    const order = from === "booking" ? [bv, qv, iv]
      : from === "quotation" ? [qv, bv, iv] : [iv, qv, bv];
    const hcn = order.find((v) => v) || "";
    if (!hcn) return;
    if (iv !== hcn) { nextItems[i] = withHcn(items[i], hcn); changed += 1; }
    if (paired && qv !== hcn) {
      nextHotels[priced[k]].confirmationNo = hcn; changed += 1;
    }
    if (ci >= 0 && bv !== hcn) {
      nextComps[ci].supplierRef = hcn; changed += 1;
    }
  });
  if (!changed) return { ok: true, changed: 0 };
  const at = now.toISOString();
  const batch = db.batch();
  batch.update(invSnap.ref, { items: nextItems });
  if (paired && qRef) {
    batch.update(qRef, { "quotation.lines.hotels": nextHotels });
  }
  if (bSnap) batch.update(bSnap.ref, { components: nextComps, updatedAt: at });
  await batch.commit();
  return { ok: true, changed, invoiceId: invSnap.id };
}

module.exports = { syncHcn, hcnOfItem, withHcn, LABEL };
