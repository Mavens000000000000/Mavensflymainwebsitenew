/**
 * Invoices that share a number, with the ledger entries on that number.
 *
 * READ-ONLY. Until December 2026 retail and agent invoices were
 * numbered from two counters in one format, so two invoices of a day
 * could carry the same number and one sale entry replaced the other.
 * This lists what is there so Accounts can correct it by hand; it
 * writes nothing.
 */
const { totals } = require("./invoice-ledger.js");

const text = (v) => String(v == null ? "" : v);

/** @return {{groups: Array, invoices: number}} */
async function invoiceNumberDuplicates(db) {
  const [invSnap, txnSnap] = await Promise.all([
    db.collection("invoices").get(), db.collection("finTxns").get()]);
  const byNumber = new Map();
  for (const d of invSnap.docs) {
    const inv = d.data() || {};
    const number = text(inv.number).trim();
    if (!number) continue;
    if (!byNumber.has(number)) byNumber.set(number, []);
    byNumber.get(number).push({ id: d.id, inv });
  }
  const groups = [];
  for (const [number, list] of byNumber) {
    if (list.length < 2) continue;
    const ids = new Set(list.map((x) => x.id));
    // Every entry on the number (the sale, and its -TAX, -ADV, -COST
    // and -REFUND entries) or stamped with one of these invoices.
    const entries = txnSnap.docs.map((d) => ({ id: d.id, t: d.data() || {} }))
      .filter(({ t }) => text(t.refNo) === number
        || text(t.refNo).startsWith(`${number}-`)
        || ids.has(text(t.invoiceId)))
      .map(({ id, t }) => ({ id, voucher: text(t.voucher),
        refNo: text(t.refNo), amountPkr: Number(t.amountPkr) || 0,
        invoiceId: text(t.invoiceId), partyId: text(t.partyId),
        dept: text(t.dept), date: text(t.date),
        debitAccountId: text(t.debitAccountId),
        creditAccountId: text(t.creditAccountId),
        description: text(t.description), voided: t.voided === true,
        createdBy: text(t.createdBy) }))
      .sort((a, b) => a.date.localeCompare(b.date));
    const invoices = list.map(({ id, inv }) => ({ id, kind: text(inv.kind),
      partyType: text(inv.partyType), customerName: text(inv.customerName),
      agencyName: text(inv.agencyName), dept: text(inv.dept),
      totalPkr: totals(inv).total, paidPkr: Number(inv.paidPkr) || 0,
      status: text(inv.status), createdBy: text(inv.createdBy),
      createdAt: text(inv.createdAt), postingRef: text(inv.postingRef),
      hasSale: entries.some((e) => e.voucher === "sale" && !e.voided
        && e.invoiceId === id) }))
      .sort((a, b) => a.createdAt.localeCompare(b.createdAt));
    groups.push({ number, invoices, entries });
  }
  groups.sort((a, b) => b.number.localeCompare(a.number));
  return { groups, invoices: groups.reduce((n, g) => n + g.invoices.length, 0) };
}

module.exports = { invoiceNumberDuplicates };
