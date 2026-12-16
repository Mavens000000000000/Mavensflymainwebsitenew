/**
 * Amending a confirmed quotation: the invoice already standing is
 * brought to the quotation as it now reads, in one step, with the
 * reason kept. No second invoice: the same invoice, its ledger entry
 * moved by the difference, and a line of history on both documents.
 */
"use strict";

const { cleanItems } = require("./quotation-confirm.js");
const { totals } = require("./invoice-ledger.js");

const text = (v, max = 300) => String(v == null ? "" : v).trim().slice(0, max);
const whole = (v) => Math.round((Number(v) || 0) * 100) / 100;
const rs = (n) => `Rs ${whole(n).toLocaleString("en-US")}`;
const live = (d) => {
  const x = d.data() || {};
  return (x.kind || "invoice") === "invoice" && x.status !== "cancelled";
};

/** [deps]: postSale(invoiceId) -> {status, body}, audit({action, number, detail}). */
async function amendQuotation(db, { number, invoice, reason, by,
  now = new Date() }, deps) {
  const qRef = db.collection("quotations").doc(number);
  const qSnap = await qRef.get();
  if (!qSnap.exists) {
    return { status: 404, body: { error: `Quotation ${number} was not found.` } };
  }
  const q = qSnap.data() || {};
  const invSnap = (await db.collection("invoices")
    .where("quotationNumber", "==", number).get()).docs.find(live);
  if (!invSnap) {
    return { status: 409, body: { error: `Quotation ${number} has no ` +
      "invoice yet. Confirm it first." } };
  }
  const why = text(reason, 400);
  if (why.length < 5) {
    return { status: 400, body: { error: "Write the reason for the change." } };
  }
  const items = cleanItems((invoice || {}).items);
  if (!items.length) {
    return { status: 400, body: { error: "This quotation has no priced " +
      "line. Add a price in the builder, save, then update the invoice." } };
  }
  const inv = invSnap.data() || {};
  const discountPkr = Math.max(0, whole((invoice || {}).discountPkr));
  const next = { ...inv, items, discountPkr, discountPct: 0 };
  const before = totals(inv);
  const after = totals(next);
  const lines = items.reduce((a, i) => a + i.qty * i.unitPkr, 0) - discountPkr;
  const net = whole(q.netTotalPkr);
  if (after.total <= 0) {
    return { status: 400, body: { error: "The total to invoice is zero." } };
  }
  if (q.totalsSource === "client" && net > 0 &&
      Math.abs(lines - net) > Math.max(5, items.length)) {
    return { status: 409, body: { error: "The amounts no longer match the " +
      `saved quotation (${rs(net)}). Open it, save it, then update the ` +
      "invoice again." } };
  }
  const same = after.total === before.total &&
    JSON.stringify(items) === JSON.stringify(inv.items || []);
  const invoiceNumber = String(inv.number || "");
  if (same) {
    return { status: 200, body: { ok: true, unchanged: true, invoiceNumber,
      invoiceId: invSnap.id, beforePkr: before.total, afterPkr: after.total } };
  }
  if (before.paid > after.total) {
    return { status: 409, body: { error: `${rs(before.paid)} is already ` +
      `received on invoice ${invoiceNumber}, more than the new total ` +
      `${rs(after.total)}. Ask Accounts to refund or credit the ` +
      "difference first." } };
  }
  const status = ["unpaid", "partial", "paid"].includes(inv.status)
    ? (before.paid <= 0 ? "unpaid"
      : before.paid >= after.total ? "paid" : "partial")
    : inv.status;
  const entry = { at: now.toISOString(), by, reason: why,
    beforePkr: before.total, afterPkr: after.total,
    revision: Number(q.revision) || 0 };
  const sar = Number(q.netTotalSar) || 0;
  const change = { items, discountPkr, discountPct: 0, status,
    amendments: [...(Array.isArray(inv.amendments) ? inv.amendments : []),
      entry].slice(-50),
    amendedAt: entry.at, amendedBy: by,
    ...(String(inv.currency || "") === "SAR" && sar > 0
      ? { totalFx: sar } : {}) };
  await invSnap.ref.update(change);
  // The ledger follows the invoice. If it cannot (a closed month),
  // the invoice goes back to what it was: the two never disagree.
  let posted = { status: 200, body: {} };
  try {
    posted = await deps.postSale(invSnap.id);
  } catch (e) {
    posted = { status: 500, body: { error: String((e && e.message) || e)
      .slice(0, 200) } };
  }
  if (posted.status !== 200) {
    await invSnap.ref.update({ items: inv.items || [],
      discountPkr: whole(inv.discountPkr),
      discountPct: Number(inv.discountPct) || 0,
      status: inv.status || "unpaid",
      amendments: Array.isArray(inv.amendments) ? inv.amendments : [],
      amendedAt: inv.amendedAt || null, amendedBy: inv.amendedBy || null,
      ...(inv.totalFx !== undefined ? { totalFx: inv.totalFx } : {}) });
    return { status: posted.status === 500 ? 500 : 409, body: { error:
      (posted.body || {}).error || "The ledger could not be updated, so " +
        "the invoice was left as it was." } };
  }
  await qRef.update({ amendedAfterInvoice: false,
    confirmedRevision: Number(q.revision) || 0 });
  try {
    // eslint-disable-next-line global-require
    await require("./hcn-link.js").syncHcn(db, { invoiceId: invSnap.id,
      from: "quotation", now });
  } catch (e) {
    console.error("hcn sync failed", String(e).slice(0, 200));
  }
  const diff = after.total - before.total;
  await deps.audit({ action: "INVOICE AMENDED", number,
    detail: `Invoice ${invoiceNumber} changed from ${rs(before.total)} to ` +
      `${rs(after.total)} (${diff >= 0 ? "+" : "-"}${rs(Math.abs(diff))}) ` +
      `by ${by}. Reason: ${why}` });
  return { status: 200, body: { ok: true, unchanged: false, invoiceNumber,
    invoiceId: invSnap.id, beforePkr: before.total, afterPkr: after.total,
    differencePkr: diff, status } };
}

module.exports = { amendQuotation };
