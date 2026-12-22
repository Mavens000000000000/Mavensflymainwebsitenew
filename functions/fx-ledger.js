/**
 * Foreign-currency money in the ledger: the rate an invoice may be
 * posted at, a payment received in the invoice's own currency with its
 * exchange gain or loss, and the report of everything by currency.
 * The books stay in rupees; every entry keeps its own amount and rate.
 */
"use strict";

const fx = require("./fx.js");
const { subHeadOf } = require("./party-accounts.js");

const PK_MS = 5 * 3600 * 1000;
const pkDay = (v) => {
  const t = Date.parse(String(v || ""));
  return new Date((Number.isFinite(t) ? t : Date.now()) + PK_MS)
    .toISOString().slice(0, 10);
};
const whole = (v) => Math.round((Number(v) || 0) * 100) / 100;
const rs = (n) => `Rs ${whole(n).toLocaleString("en-US")}`;
/**
 * One line in rupees, as InvoiceDoc and invoice-ledger count it: a
 * missing quantity is 1, a quantity of 0 is 0. A line priced in the
 * invoice's own currency keeps its rupees to more than two places, so
 * it is rounded once as a whole line (qty × SAR × rate).
 */
const lineOf = (i) => {
  const qty = i.qty == null ? 1 : Number(i.qty) || 0;
  return Number(i.unitFx) > 0 ? whole(qty * (Number(i.unitPkr) || 0))
    : whole(qty) * whole(i.unitPkr);
};
const totalOf = (inv) => {
  const sub = (Array.isArray(inv.items) ? inv.items : [])
    .reduce((a, i) => a + lineOf(i || {}), 0);
  return whole(sub - Math.round(sub * (Number(inv.discountPct) || 0) / 100) -
    whole(inv.discountPkr) + whole(inv.marginPkr) + whole(inv.taxPkr));
};

/**
 * A hand-made foreign invoice is posted at the daily rate of its date,
 * or at a rate somebody allowed to typed for it with a reason.
 */
async function checkInvoiceRate(db, inv) {
  const cur = fx.code(inv.currency || fx.BASE);
  if (cur === fx.BASE || inv.rateSource === "quotation") return { ok: true };
  const m = fx.rateMicro(inv.fxRate);
  if (m == null) return { ok: true }; // refused by the caller, in its words
  const day = pkDay(inv.createdAt);
  const auto = await fx.resolve(db, { currency: cur, date: day });
  if (auto.ok && fx.rateMicro(auto.value.fxRate) === m) return { ok: true };
  const number = String(inv.number || "");
  const ov = await db.collection("fxOverrides")
    .where("document", "==", number).get();
  if (number && ov.docs.some((d) =>
    fx.rateMicro((d.data() || {}).appliedRate) === m &&
      (d.data() || {}).currency === cur)) return { ok: true };
  return { ok: false, error: `Invoice ${number} is at ${fx.rateText(m)} ` +
    `per ${cur}, which is not the daily rate for ${day}` +
    `${auto.ok ? ` (${auto.value.fxRate})` : ""} and has no approved ` +
    "change on record. Open the invoice and save it again." };
}

const CASH = { "Bank Transfer": "bank", Card: "bank", Cash: "cash" };

/**
 * Money received in the invoice's own currency. The receivable is
 * cleared at the invoice's rate; what the money is worth today goes to
 * cash or bank; the difference is the exchange gain or loss.
 *
 * The invoice is read again inside the transaction that writes the
 * receipt: Paid changed meanwhile (Excess Amount applied or taken off by
 * another desk) and the whole posting starts afresh from the invoice as
 * it stands, up to three times. `pressKey`, the console's key for one
 * press of the button, is kept on the receipt: the same key sent again
 * (the answer was lost on its way back) is answered with the first
 * receipt, and nothing is posted twice.
 */
async function settleInvoice(db, args, deps = {}) {
  for (let turn = 1; turn <= 3; turn += 1) {
    // eslint-disable-next-line no-await-in-loop
    const out = await settleOnce(db, args, deps);
    if (!out.again) return out;
  }
  return { status: 409, body: { error: "Paid on this invoice kept changing "
    + "while the payment was being recorded. Try again in a minute." } };
}

async function settleOnce(db, { invoiceId, receivedFx, method, rate,
  reason, who, mayOverride, accountId = "", pressKey = "",
  now = new Date() }, deps = {}) {
  const ref = db.collection("invoices").doc(String(invoiceId || "-"));
  const snap = await ref.get();
  const inv = snap.exists ? snap.data() || {} : null;
  if (!inv || (inv.kind || "invoice") !== "invoice") {
    return { status: 404, body: { error: "The invoice was not found." } };
  }
  const cur = fx.code(inv.currency || fx.BASE);
  const invRate = fx.rateMicro(inv.fxRate);
  if (cur === fx.BASE || invRate == null) {
    return { status: 400, body: { error: "This invoice is in rupees. " +
      "Use Mark paid." } };
  }
  if (inv.status === "cancelled") {
    return { status: 409, body: { error: `${inv.number} is cancelled.` } };
  }
  let cash = CASH[String(method || "")];
  if (!cash) return { status: 400, body: { error: "Choose how it was paid." } };
  // The cash or bank account the money went into, when one was chosen:
  // it must be one of the company's own cash or bank accounts.
  const picked = String(accountId || "").trim();
  if (picked && picked !== cash) {
    const acc = picked.includes("/") ? null
      : (await db.collection("finAccounts").doc(picked).get()).data();
    if (!["cash", "bank"].includes(picked) &&
      (!acc || acc.isCash !== true || acc.enabled === false)) {
      return { status: 400, body: { error:
        "Choose the cash or bank account the money went into." } };
    }
    cash = picked;
  }
  const units = whole(receivedFx);
  if (!(units > 0) || units !== Number(receivedFx)) {
    return { status: 400, body: { error: `Write the ${cur} received, ` +
      "with at most two decimal places." } };
  }
  const bookRate = Number(fx.rateText(invRate));
  const total = totalOf(inv);
  const duePkr = total - whole(inv.paidPkr);
  if (duePkr <= 0) {
    return { status: 409, body: { error: `${inv.number} has nothing ` +
      "outstanding." } };
  }
  const dueFx = whole(duePkr / bookRate);
  if (units > dueFx) {
    return { status: 409, body: { error: `${cur} ${units} is more than ` +
      `the ${cur} ${dueFx} still owed on ${inv.number}.` } };
  }
  const day = pkDay(now.toISOString());
  const r = await fx.resolve(db, { currency: cur, date: day,
    override: rate != null && rate !== "" ? { rate, reason } : null,
    who, mayOverride, document: `Payment on ${inv.number}` });
  if (!r.ok) {
    return { status: r.status, body: { error: r.error,
      missingRate: r.missingRate === true } };
  }
  const todayRate = Number(r.value.fxRate);
  const bookPkr = units === dueFx ? duePkr : whole(units * bookRate);
  const actualPkr = whole(units * todayRate);
  // To the paisa: the ledger never holds 2207.6199999.
  const diff = whole(actualPkr - bookPkr);
  if (deps.isClosed && await deps.isClosed(now.toISOString())) {
    return { status: 409, body: { error: "This month is closed. Ask the " +
      "CEO to reopen it." } };
  }
  const number = String(inv.number || "");
  const txns = db.collection("finTxns");
  let earlier = (await txns.where("invoiceId", "==", snap.id).get()).docs
    .filter((d) => (d.data() || {}).voucher === "receipt").length;
  // A payment that stayed with another account when the invoice went from
  // there (offInvoice) is not the invoice's any more and is not counted,
  // but it keeps its number: the next free one is taken.
  // eslint-disable-next-line no-await-in-loop
  while ((await txns.doc(`rcp_${snap.id}_${earlier + 1}`).get()).exists) {
    earlier += 1;
  }
  const rcp = `${number.replace("INV", "RCP")}-F${earlier + 1}`;
  const partyId = deps.partyIdFor ? await deps.partyIdFor(db, inv) : null;
  const arId = partyId ? subHeadOf((await db.collection("parties")
    .doc(partyId).get()).data() || {}) : "ar";
  const at = now.toISOString();
  const base = { date: at, partyId, dept: String(inv.dept || ""),
    invoiceId: snap.id, createdBy: who.email, createdAt: at, voided: false,
    approved: true, reconciled: false, attachmentData: "",
    attachmentName: "" };
  const paid = whole(inv.paidPkr) + bookPkr;
  const key = String(pressKey || "").trim().slice(0, 120);
  const rcpRef = txns.doc(`rcp_${snap.id}_${earlier + 1}`);
  return db.runTransaction(async (tx) => {
    // Reads first: the invoice as it stands, the number about to be taken
    // and the press this answers.
    const again = await tx.get(ref);
    const taken = await tx.get(rcpRef);
    const pressed = key ? await tx.get(txns.where("pressKey", "==", key))
      : null;
    const live = again.exists ? again.data() || {} : null;
    if (pressed && pressed.docs.length) {
      // The same press was answered once already: its answer was lost on
      // the way back, and the button was pressed again. The first receipt
      // is the answer; nothing more is posted.
      const first = pressed.docs[0];
      const e = first.data() || {};
      const n = String(first.id).split("_").pop();
      const fxd = await tx.get(txns.doc(`fxd_${snap.id}_${n}`));
      const f = fxd.exists ? fxd.data() || {} : null;
      const d = !f ? 0 : f.debitAccountId === "fx_loss"
        ? -whole(f.amountPkr) : whole(f.amountPkr);
      const livePaid = whole((live || {}).paidPkr);
      return { status: 200, body: { ok: true, repeated: true,
        receipt: String(e.refNo || ""), currency: e.currency || cur,
        receivedFx: Number(e.amountFx) || 0, rate: e.receivedRate,
        rateSource: e.receivedRateSource, bookPkr: whole(e.amountPkr),
        actualPkr: whole(whole(e.amountPkr) + d), differencePkr: d,
        remainingFx: whole(Math.max(0, total - livePaid) / bookRate),
        paid: livePaid >= total } };
    }
    // Paid moved, the invoice was cancelled, or the number was taken, while
    // this was worked out: nothing is written, and it starts afresh.
    if (!live || live.status === "cancelled" || taken.exists
      || whole(live.paidPkr) !== whole(inv.paidPkr)) {
      return { again: true };
    }
    tx.create(rcpRef, { ...base, voucher: "receipt", refNo: rcp,
      amountPkr: bookPkr, debitAccountId: cash, creditAccountId: arId,
      currency: cur, amountFx: units, fxRate: bookRate, rateSource: "invoice",
      receivedRate: todayRate, receivedRateSource: r.value.rateSource,
      ...(key ? { pressKey: key } : {}),
      description: `Payment ${number} — ${inv.customerName || ""} via ` +
        `${method}: ${cur} ${units} received at ${todayRate}, cleared at ` +
        `the invoice rate ${bookRate}` });
    if (diff !== 0) {
      const gain = diff > 0;
      tx.create(txns.doc(`fxd_${snap.id}_${earlier + 1}`),
        { ...base, partyId: null, voucher: "journal", refNo: `FXD-${rcp}`,
          amountPkr: Math.abs(diff),
          debitAccountId: gain ? cash : "fx_loss",
          creditAccountId: gain ? "fx_gain" : cash,
          description: `Exchange ${gain ? "gain" : "loss"} on ${number}: ` +
            `${cur} ${units} billed at ${bookRate}, received at ${todayRate}` });
    }
    tx.set(db.collection("invoices").doc(rcp), { number: rcp,
      kind: "receipt", partyType: inv.partyType || "b2c",
      customerName: inv.customerName || "", agencyName: inv.agencyName || "",
      agentId: inv.agentId || "", phone: inv.phone || "",
      email: inv.email || "", dept: inv.dept || "",
      serviceCategory: inv.serviceCategory || "",
      // The customer's copy: the amount beside the rate it is worked at
      // (the invoice's). The rate the money was received at, and the
      // exchange difference, stay in the books.
      items: [{ title: `Payment against ${number}: ${cur} ` +
        `${units.toLocaleString("en-US")}, cleared at the invoice rate of ` +
        `1 ${cur} = PKR ${bookRate}`, qty: 1, unitPkr: bookPkr }],
      discountPkr: 0, discountPct: 0, marginPkr: 0, taxPkr: 0,
      paidPkr: bookPkr, status: "paid", notes: "", terms: inv.terms || "",
      createdBy: who.email, createdAt: at, paidAt: at, paymentMethod: method,
      relatedNumber: number, currency: cur, fxRate: fx.rateText(invRate),
      totalFx: units, rateSource: "invoice" });
    tx.update(ref, { paidPkr: paid,
      status: paid >= total ? "paid" : "partial", paidAt: at,
      paymentMethod: method });
    tx.set(db.collection("activity").doc(), { user: who.email,
      action: "Foreign payment received", at, module: "fx",
      detail: `${number}: ${cur} ${units} at ${todayRate} = ${rs(actualPkr)}` +
        `${diff ? `, exchange ${diff > 0 ? "gain" : "loss"} ` +
          `${rs(Math.abs(diff))}` : ""}` });
    return { status: 200, body: { ok: true, receipt: rcp, currency: cur,
      receivedFx: units, rate: r.value.fxRate, rateSource: r.value.rateSource,
      bookPkr, actualPkr, differencePkr: diff,
      remainingFx: whole(dueFx - units), paid: paid >= total } };
  });
}

const KIND = { sale: "Invoices", receipt: "Receipts", payment: "Payments",
  purchase: "Supplier bills", vendorBill: "Supplier bills",
  expense: "Expenses", journal: "Journals" };

/** Everything recorded in a foreign currency between two days. */
async function currencyReport(db, { from = "", to = "" } = {}) {
  const snap = await db.collection("finTxns").get();
  const rows = {};
  let gain = 0;
  let loss = 0;
  for (const d of snap.docs) {
    const t = d.data() || {};
    if (t.voided === true || t.approved === false) continue;
    const day = pkDay(t.date);
    if ((from && day < from) || (to && day > to)) continue;
    const amount = whole(t.amountPkr);
    if (t.creditAccountId === "fx_gain") gain += amount;
    if (t.debitAccountId === "fx_gain") gain -= amount;
    if (t.debitAccountId === "fx_loss") loss += amount;
    if (t.creditAccountId === "fx_loss") loss -= amount;
    const cur = fx.code(t.currency || fx.BASE);
    const units = Number(t.amountFx) || 0;
    if (cur === fx.BASE || !(units > 0)) continue;
    const kind = KIND[t.voucher] || "Other";
    const k = `${cur}|${kind}`;
    const r = rows[k] || (rows[k] = { currency: cur, kind, count: 0,
      amountFx: 0, amountPkr: 0 });
    r.count += 1;
    r.amountFx += units;
    r.amountPkr += amount;
  }
  const list = Object.values(rows).map((r) => ({ ...r,
    averageRate: r.amountFx ? Math.round(r.amountPkr / r.amountFx * 10000) /
      10000 : 0 }))
    .sort((a, b) => a.currency.localeCompare(b.currency) ||
      a.kind.localeCompare(b.kind));
  return { rows: list, exchangeGainPkr: gain, exchangeLossPkr: loss,
    netPkr: gain - loss };
}

module.exports = { checkInvoiceRate, settleInvoice, currencyReport, totalOf };
