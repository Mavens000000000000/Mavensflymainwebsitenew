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

/** The service a line names in its first words, or "". */
function serviceOfTitle(title) {
  const t = String(title || "").trim().toLowerCase();
  if (t.startsWith("hotel")) return "hotels";
  if (t.startsWith("visa")) return "visas";
  if (t.startsWith("transport")) return "transport";
  if (t.startsWith("air ticket") || t.startsWith("group ticket") ||
    t.startsWith("ticket")) return "ticketing";
  if (t.startsWith("umrah") || t.startsWith("hajj")) return "umrah";
  if (t.startsWith("tour")) return "tours";
  return "";
}

/**
 * The income account of a sale: its department's when the department
 * sells one service; otherwise the one service every line names (a
 * hotel sold by the Sales desk is hotel income); else other income.
 */
function salesAccountOf(inv) {
  const dept = String((inv || {}).dept || "");
  if (SALES[dept]) return SALES[dept];
  const named = new Set((Array.isArray((inv || {}).items) ? inv.items : [])
    .map((i) => serviceOfTitle((i || {}).title)));
  if (named.size === 1 && SALES[[...named][0]]) return SALES[[...named][0]];
  return "other_income";
}

const phoneKeyOf = (raw) => {
  const d = String(raw || "").replace(/[^0-9]/g, "");
  return d.length > 10 ? d.slice(-10) : d;
};
const nameKeyOf = (raw) => String(raw || "").toLowerCase()
  .replace(/[^a-z0-9 ]/g, " ").replace(/\s+/g, " ").trim();

/** The invoice's figures, as InvoiceDoc computes them. */
function totals(inv) {
  const n = (v) => Math.round((Number(v) || 0) * 100) / 100;
  // A line priced in the invoice's own currency (unitFx) keeps its
  // rupees to more than two places: rounded once, as the whole line.
  const line = (i) => {
    const q = i.qty === undefined ? 1 : i.qty;
    return Number(i.unitFx) > 0 ? n(n(q) * (Number(i.unitPkr) || 0))
      : n(q) * n(i.unitPkr);
  };
  const subtotal = (inv.items || []).reduce((a, i) => a + line(i || {}), 0);
  const discount = Math.round(subtotal * (Number(inv.discountPct) || 0) / 100)
    + n(inv.discountPkr);
  const tax = n(inv.taxPkr);
  const total = n(subtotal - discount + n(inv.marginPkr) + tax);
  return { total, tax, revenue: n(total - tax), paid: n(inv.paidPkr) };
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
 * Money applied to this invoice with Excess Amount: what the vouchers on
 * its account name it for in `invoiceAllocations`. It raised the invoice's
 * Paid and is in the ledger since the day it came in, so it is not an
 * advance. It counts until it is taken off, also when the voucher was
 * voided since. The console counts it the same way
 * (AdminRepo.excessAppliedTo; tool/rules/excessmoney.fixtures.json).
 *
 * The vouchers are read account by account, because no query can look
 * inside an allocation: every account the invoice may belong to, by its
 * agent, its phone and its names. No limit: a common name can belong to
 * many accounts, and the one left out would be the one the money came
 * from. An empty key is not asked for; it would match every account
 * without one. Reads only: no account is ever made here.
 */
async function appliedByExcess(db, inv, resolvedPartyId) {
  const number = String(inv.number || "");
  if (!number) return 0;
  const parties = db.collection("parties");
  const pk = phoneKeyOf(inv.phone);
  const names = new Set([nameKeyOf(inv.customerName),
    nameKeyOf(inv.agencyName)]);
  names.delete("");
  const matches = await Promise.all([
    ...(pk ? [parties.where("phoneKey", "==", pk).get()] : []),
    ...[...names].map((k) => parties.where("nameKey", "==", k).get()),
  ]);
  const ids = new Set([inv.agentId, resolvedPartyId].filter(Boolean)
    .map(String));
  matches.forEach((s) => s.docs.forEach((d) => ids.add(d.id)));
  const accounts = await Promise.all([...ids].map((id) =>
    db.collection("finTxns").where("partyId", "==", id).get()));
  const vouchers = new Map();
  accounts.forEach((s) => s.docs.forEach((d) =>
    vouchers.set(d.id, d.data() || {})));
  const sum = [...vouchers.values()]
    .flatMap((v) => (Array.isArray(v.invoiceAllocations)
      ? v.invoiceAllocations : []))
    .filter((a) => a && String(a.invoiceNumber || "") === number)
    .reduce((total, a) => total + (Number(a.amountPkr) || 0), 0);
  return Math.round(sum * 100) / 100;
}

/**
 * Whether the invoice changed, between the read a posting worked from and
 * the one inside its transaction, in what the sale entry is made of: the
 * account, the name and phone it is found by, the amounts, or it was
 * cancelled. Posted from the older read, the sale would stand on one account
 * or at one price while the invoice says another.
 */
function changedMeanwhile(before, now) {
  const s = (v) => String(v || "");
  const a = totals(before);
  const b = totals(now);
  return s(before.agentId) !== s(now.agentId)
    || s(before.customerName) !== s(now.customerName)
    || s(before.phone) !== s(now.phone)
    || s(before.kind || "invoice") !== s(now.kind || "invoice")
    || (before.status === "cancelled") !== (now.status === "cancelled")
    || a.revenue !== b.revenue || a.tax !== b.tax;
}

/**
 * @param who { email, all } `all` for Accounts, Admin and the CEO;
 *   anyone else posts only an invoice they raised.
 * @return { status, body }
 */
async function postInvoiceSale(db, id, who) {
  // The invoice is read again inside the transaction. Changed in between
  // (another desk gave it to another agent or corrected the price while
  // this posting ran), the whole posting starts afresh from the invoice as
  // it stands now, up to three times.
  for (let turn = 1; turn <= 3; turn += 1) {
    // eslint-disable-next-line no-await-in-loop
    const out = await postInvoiceSaleOnce(db, id, who);
    if (!out.again) return out;
  }
  return { status: 409, body: { error: "The invoice kept changing while it "
    + "was being posted to the ledger. Save it once more." } };
}

async function postInvoiceSaleOnce(db, id, who) {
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
  // An invoice issued in SAR or USD is posted in rupees at the rate
  // stamped on it, and the entry keeps the original amount and rate.
  // No rate, no posting: a foreign invoice is never posted at zero.
  const cur = String(inv.currency || "PKR").toUpperCase();
  let fxFields = {};
  if (cur !== "PKR") {
    // eslint-disable-next-line global-require
    const fx = require("./fx.js");
    if (fx.rateMicro(inv.fxRate) == null) {
      return { status: 409, body: { missingRate: true, error:
        `Invoice ${number} is in ${cur} and has no rate of exchange. ` +
        "Add the rate in Daily ROE Management, then save the invoice." } };
    }
    // eslint-disable-next-line global-require
    const rateOk = await require("./fx-ledger.js").checkInvoiceRate(db, inv);
    if (!rateOk.ok) return { status: 409, body: { error: rateOk.error } };
    fxFields = { currency: cur, fxRate: Number(inv.fxRate),
      amountFx: Number(inv.totalFx) || 0,
      rateSource: String(inv.rateSource || "daily") };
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
  const saleFields = { ...fxFields, amountPkr: t.revenue, debitAccountId: arId,
    creditAccountId: salesAccountOf(inv),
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
    // The invoice as it stands now, read with everything else this
    // transaction depends on: a change to it in between makes the
    // database run this again, and a changed invoice starts the posting
    // afresh (the sale follows the invoice as it stands).
    const again = await tx.get(ref);
    if (!again.exists || changedMeanwhile(inv, again.data() || {})) {
      return { again: true };
    }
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
    // The sale does not leave an account while money received on this
    // invoice stands there: the first account would keep the money, and
    // the new one would be asked for all of it again. Whether it goes too
    // is for Accounts to say (AdminRepo.moneyOnMovedInvoice).
    const held = sale.mine && (sale.mine.data() || {}).partyId;
    if (held && held !== partyId) {
      const own = (await tx.get(db.collection("finTxns")
        .where("invoiceId", "==", snap.id))).docs.map((d) => d.data() || {})
        .filter((x) => x.voucher === "receipt" && x.voided !== true
          && x.partyId === held)
        .reduce((a, x) => a + (Number(x.amountPkr) || 0), 0);
      // Money of that account applied to this invoice with Excess Amount
      // stays on that account too, and the invoice would go on counting it
      // on the new one.
      const lent = (await tx.get(db.collection("finTxns")
        .where("partyId", "==", held))).docs
        .map((d) => d.data() || {})
        .filter((x) => x.voided !== true)
        .flatMap((x) => (Array.isArray(x.invoiceAllocations)
          ? x.invoiceAllocations : []))
        .filter((a) => a && String(a.invoiceNumber || "") === number)
        .reduce((a, x) => a + (Number(x.amountPkr) || 0), 0);
      const got = own + lent;
      if (got > 0) {
        const from = (await tx.get(db.collection("parties").doc(held)))
          .data() || {};
        return { status: 409, body: { moneyStays: true, error:
          `Rs ${(Math.round(got * 100) / 100).toLocaleString("en-US")} `
          + `received on ${number} stands on the account of `
          + `${from.name || "another customer"}, so the ledger entries stay `
          + "there. Ask Accounts to open the invoice and save it: they are "
          + "asked whether the money goes to the new account too." } };
      }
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
  if (out.again || out.status) return out;
  // Money taken with the invoice is Accounts' to verify and post. What
  // a receipt has already settled (a payment received later, in rupees
  // or in the invoice's currency) is not an advance: only the rest is,
  // as InvoiceDoc.advanceGiven counts it in the console.
  const own = (await db.collection("finTxns")
    .where("invoiceId", "==", snap.id).get()).docs;
  // The other entries of the invoice follow it to its department, as its
  // sale did above: what was received on it, what its vendors billed. The
  // database holds each of them against the department of its invoice, and
  // one that stayed behind could be neither ticked nor voided any more
  // (AdminRepo._entriesFollow does the same for Accounts).
  await Promise.all(own
    .filter((d) => String((d.data() || {}).dept || "") !== dept)
    .map((d) => d.ref.update({ dept })));
  const settled = own
    .map((d) => d.data() || {})
    .filter((x) => x.voucher === "receipt" && x.voided !== true &&
      String(x.refNo || "") !== `${number}-ADV`)
    .reduce((a, x) => a + (Number(x.amountPkr) || 0), 0);
  // Money applied with Excess Amount is not an advance either. When it
  // cannot be read the invoice is flagged as before: only a flag, no
  // money is posted here.
  const applied = t.paid - settled > 0
    ? await appliedByExcess(db, inv, partyId).catch(() => 0) : 0;
  const advance = Math.max(0,
    Math.round((t.paid - settled - applied) * 100) / 100);
  const advancePending = advance > 0 && !out.advance;
  await ref.set({ ledgerPending: advancePending,
    ledgerError: advancePending
      ? `Rs ${advance.toLocaleString("en-US")} received with this invoice `
        + "is waiting for Accounts to verify." : "",
    ledgerPostedBy: who.email, ledgerPostedAt: at }, { merge: true });
  return { status: 200, body: { ok: true, posted: true, advancePending,
    revenuePkr: t.revenue, taxPkr: t.tax } };
}

module.exports = { salesAccountOf, postInvoiceSale, totals, partyIdFor,
  appliedByExcess, changedMeanwhile };
