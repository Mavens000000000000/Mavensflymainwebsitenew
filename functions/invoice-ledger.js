/**
 * Posts a sales invoice to the customer ledger the moment Sales
 * confirms it (owner decision 2026-12-14). Only the sale and its tax:
 * money received is still verified and posted by Accounts.
 *
 * Mirrors AdminRepo._postInvoiceLedger: same accounts, same reference
 * numbers, so a later save by Accounts finds these vouchers and does
 * not post them twice.
 */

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
  const txns = { where: (...a) => db.collection("finTxns").where(...a),
    doc: (id2) => db.collection("finTxns").doc(id2) };
  const existing = async (refNo, voucher) => {
    const s = await txns.where("refNo", "==", refNo)
      .where("voucher", "==", voucher).limit(1).get();
    return s.empty ? null : s.docs[0];
  };
  const sale = await existing(number, "sale");
  if (sale && sale.data().voided === true) {
    return { status: 409, body: { error: `The sale entry for ${number} was `
      + "voided, so this invoice is not in the ledger. Ask Accounts." } };
  }
  const partyId = await partyIdFor(db, inv);
  const dept = String(inv.dept || "");
  const at = new Date().toISOString();
  const base = { date: String(inv.createdAt || at), partyId, dept,
    invoiceId: snap.id };
  const fresh = { ...base, createdBy: who.email, createdAt: at,
    voided: false, approved: true, reconciled: false,
    attachmentData: "", attachmentName: "" };
  const saleFields = { amountPkr: t.revenue, debitAccountId: "ar",
    creditAccountId: SALES[dept] || "other_income",
    description: `Invoice ${number} — ${inv.customerName || ""}` };
  if (sale) await sale.ref.update({ ...base, ...saleFields });
  else {
    await txns.doc(`sale_${number}`).set({ voucher: "sale", refNo: number,
      ...fresh, ...saleFields });
  }
  const taxDoc = await existing(`${number}-TAX`, "journal");
  const taxFields = { amountPkr: t.tax, debitAccountId: "ar",
    creditAccountId: "taxes_payable",
    description: `Tax on ${number} — ${inv.customerName || ""}` };
  if (t.tax > 0) {
    if (taxDoc && taxDoc.data().voided !== true) {
      await taxDoc.ref.update({ ...base, ...taxFields });
    } else if (!taxDoc) {
      await txns.doc(`tax_${number}`).set({ voucher: "journal",
        refNo: `${number}-TAX`, ...fresh, ...taxFields });
    }
  } else if (taxDoc && taxDoc.data().voided !== true) {
    await taxDoc.ref.update({ voided: true,
      voidReason: `tax on ${number} reduced to zero` });
  }
  // Money taken with the invoice is Accounts' to verify and post.
  const advancePending = t.paid > 0
    && !(await existing(`${number}-ADV`, "receipt"));
  await ref.set({ ledgerPending: advancePending,
    ledgerError: advancePending
      ? `PKR ${t.paid.toLocaleString("en-US")} received with this invoice `
        + "is waiting for Accounts to verify." : "",
    ledgerPostedBy: who.email, ledgerPostedAt: at }, { merge: true });
  return { status: 200, body: { ok: true, posted: true, advancePending,
    revenuePkr: t.revenue, taxPkr: t.tax } };
}

module.exports = { postInvoiceSale, totals };
