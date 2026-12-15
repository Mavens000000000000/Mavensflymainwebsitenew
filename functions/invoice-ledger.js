/**
 * Posts a sales invoice to the customer ledger the moment Sales
 * confirms it (owner decision 2026-12-14). Only the sale and its tax:
 * money received is still verified and posted by Accounts.
 *
 * Mirrors AdminRepo._postInvoiceLedger: same accounts, same reference
 * numbers, so a later save by Accounts finds these vouchers and does
 * not post them twice.
 */

const { subHeadOf } = require("./party-accounts.js");

const SALES = { umrah: "sales_umrah", tours: "sales_tours",
  visas: "sales_visas", ticketing: "sales_ticketing",
  hotels: "sales_hotels", transport: "sales_transport" };

const phoneKeyOf = (raw) => {
  const d = String(raw || "").replace(/[^0-9]/g, "");
  return d.length > 10 ? d.slice(-10) : d;
};
const nameKeyOf = (raw) => String(raw || "").toLowerCase()
  .replace(/[^a-z0-9 ]/g, " ").replace(/\s+/g, " ").trim();

/** The invoice's figures, as InvoiceDoc computes them. */
function totals(inv) {
  const n = (v) => Math.round(Number(v) || 0);
  const subtotal = (inv.items || []).reduce(
    (a, i) => a + n(i.qty === undefined ? 1 : i.qty) * n(i.unitPkr), 0);
  const discount = Math.round(subtotal * (Number(inv.discountPct) || 0) / 100)
    + n(inv.discountPkr);
  const tax = n(inv.taxPkr);
  const total = subtotal - discount + n(inv.marginPkr) + tax;
  return { total, tax, revenue: total - tax, paid: n(inv.paidPkr) };
}

async function partyIdFor(db, inv) {
  // The saved travel agent chosen on the invoice, when it still exists.
  if (inv.agentId) {
    const a = await db.collection("parties").doc(String(inv.agentId)).get();
    if (a.exists && (a.data() || {}).type === "agent") return a.id;
  }
  const name = String(inv.customerName || "").trim();
  if (!name) return null;
  const col = db.collection("parties");
  const pk = phoneKeyOf(inv.phone);
  const nk = nameKeyOf(name);
  const first = async (field, value) => {
    const s = await db.collection("parties")
      .where(field, "==", value).limit(1).get();
    return s.empty ? null : s.docs[0].id;
  };
  const found = (pk && await first("phoneKey", pk))
    || (nk && await first("nameKey", nk));
  if (found) return found;
  const doc = await col.add({ name, phone: String(inv.phone || "").trim(),
    type: inv.partyType === "b2b" ? "agent" : "customer",
    email: String(inv.email || "").trim(), phoneKey: pk, nameKey: nk,
    address: "", cnic: "", note: "", openingPkr: 0, order: 0,
    enabled: true });
  return doc.id;
}

/**
 * @param who { email, all } `all` for Accounts, Admin and the CEO;
 *   anyone else posts only an invoice they raised.
 * @return { status, body }
 */
async function postInvoiceSale(db, id, who) {
  const ref = db.collection("invoices").doc(String(id || "x"));
  const snap = await ref.get();
  if (!snap.exists) return { status: 404, body: { error: "No such invoice." } };
  const inv = snap.data() || {};
  if (!who.all && String(inv.createdBy || "") !== who.email) {
    return { status: 403, body: {
      error: "Only the person who raised this invoice can confirm it." } };
  }
  if (inv.kind !== "invoice" || inv.status === "cancelled") {
    return { status: 200, body: { ok: true, posted: false } };
  }
  const number = String(inv.number || "");
  const t = totals(inv);
  if (!number || t.revenue <= 0) {
    return { status: 200, body: { ok: true, posted: false } };
  }
  const partyId = await partyIdFor(db, inv);
  const dept = String(inv.dept || "");
  const at = new Date().toISOString();
  const base = { date: String(inv.createdAt || at), partyId, dept,
    invoiceId: snap.id };
  const fresh = { ...base, createdBy: who.email, createdAt: at,
    voided: false, approved: true, reconciled: false,
    attachmentData: "", attachmentName: "" };
  // Filed under the party's sub-head of the chart.
  const arId = partyId ? subHeadOf((await db.collection("parties")
    .doc(partyId).get()).data() || {}) : "ar";
  const saleFields = { amountPkr: t.revenue, debitAccountId: arId,
    creditAccountId: SALES[dept] || "other_income",
    description: `Invoice ${number} — ${inv.customerName || ""}` };
  const taxFields = { amountPkr: t.tax, debitAccountId: arId,
    creditAccountId: "taxes_payable",
    description: `Tax on ${number} — ${inv.customerName || ""}` };
  const col = { doc: (id2) => db.collection("finTxns").doc(id2) };
  const entries = (refNo, voucher) => db.collection("finTxns")
    .where("refNo", "==", refNo).where("voucher", "==", voucher);
  // One transaction: what is in the ledger for this number is read,
  // then this invoice's own entries are written. An entry is found by
  // the INVOICE it belongs to and created under the invoice's id,
  // create-only, so no other invoice's entry can be written over.
  // Required here, not at the top: safeguards.js requires this file.
  // eslint-disable-next-line global-require
  const { readBooks, isClosed, monthOf, monthLabel } = require("./safeguards.js");
  const books = await readBooks(db);
  const out = await db.runTransaction(async (tx) => {
    const [sales, taxes, advances, sameNumber] = [
      await tx.get(entries(number, "sale")),
      await tx.get(entries(`${number}-TAX`, "journal")),
      await tx.get(entries(`${number}-ADV`, "receipt")),
      await tx.get(db.collection("invoices").where("number", "==", number))];
    const shared = sameNumber.docs.filter((d) => d.id !== snap.id
      && (d.data() || {}).kind === "invoice");
    // Mine: stamped with this invoice, or from before entries were
    // stamped and no other invoice carries the number.
    const split = (q) => {
      const owner = (d) => String((d.data() || {}).invoiceId || "");
      return { mine: q.docs.find((d) => owner(d) === snap.id)
          || (shared.length ? null : q.docs.find((d) => !owner(d))) || null,
        other: q.docs.find((d) => owner(d) && owner(d) !== snap.id)
          || (shared.length ? q.docs.find((d) => !owner(d)) : null) || null };
    };
    const sale = split(sales);
    const tax = split(taxes);
    if (sale.mine && sale.mine.data().voided === true) {
      return { status: 409, body: { error: `The sale entry for ${number} was `
        + "voided, so this invoice is not in the ledger. Ask Accounts." } };
    }
    if (!sale.mine && (sale.other || shared.length)) {
      const o = shared[0] ? (shared[0].data() || {}) : {};
      return { status: 409, body: { numberTaken: true, error:
        `Invoice number ${number} is already used by another invoice`
        + `${o.customerName ? ` (${o.customerName})` : ""}. This invoice `
        + "was not posted to the ledger and the other one was not "
        + "changed. Give this invoice a new number, or ask Accounts." } };
    }
    // A closed month takes no new entry and no changed amount.
    const before = sale.mine ? (sale.mine.data() || {}) : null;
    if (isClosed(books, base.date) && (!before
        || Number(before.amountPkr) !== saleFields.amountPkr
        || (t.tax > 0) !== !!(tax.mine && tax.mine.data().voided !== true)
        || (tax.mine && Number(tax.mine.data().amountPkr) !== t.tax && t.tax > 0))) {
      return { status: 409, body: { monthClosed: true, error:
        `${monthLabel(monthOf(base.date))} is closed, so the ledger entry `
        + `for ${number} was not changed. Ask the CEO to reopen the month, `
        + "or raise a new invoice dated this month." } };
    }
    if (sale.mine) tx.update(sale.mine.ref, { ...base, ...saleFields });
    else {
      tx.create(col.doc(`sale_${snap.id}`), { voucher: "sale", refNo: number,
        ...fresh, ...saleFields });
    }
    if (t.tax > 0) {
      if (tax.mine && tax.mine.data().voided !== true) {
        tx.update(tax.mine.ref, { ...base, ...taxFields });
      } else if (!tax.mine && !tax.other) {
        tx.create(col.doc(`tax_${snap.id}`), { voucher: "journal",
          refNo: `${number}-TAX`, ...fresh, ...taxFields });
      }
    } else if (tax.mine && tax.mine.data().voided !== true) {
      tx.update(tax.mine.ref, { voided: true,
        voidReason: `tax on ${number} reduced to zero` });
    }
    return { advance: !!split(advances).mine };
  });
  if (out.status) return out;
  // Money taken with the invoice is Accounts' to verify and post.
  const advancePending = t.paid > 0 && !out.advance;
  await ref.set({ ledgerPending: advancePending,
    ledgerError: advancePending
      ? `PKR ${t.paid.toLocaleString("en-US")} received with this invoice `
        + "is waiting for Accounts to verify." : "",
    ledgerPostedBy: who.email, ledgerPostedAt: at }, { merge: true });
  return { status: 200, body: { ok: true, posted: true, advancePending,
    revenuePkr: t.revenue, taxPkr: t.tax } };
}

module.exports = { postInvoiceSale, totals };
