/**
 * One payment is one line: the server's half of lib/data/payment_rows.dart.
 *
 * What an agent or a customer hands over once is posted as one ledger entry
 * for each invoice it pays, and what we pay a vendor once as one for each
 * bill. A person who reconciles needs the opposite: the bank shows one deposit
 * of Rs 200,000, and so does the agent's own paper. So a statement shows the
 * payment once, with all of its money, and names the invoices inside it.
 *
 * For reading only: no entry is changed, none is left out. The console and the
 * server must gather the same entries, so both are held to the same cases,
 * tool/rules/paymentrows.fixtures.json. Change the two together.
 */

const RECEIPT = /· Receipt (MF-CRV-[0-9-]+)/;

const money2 = (v) => Math.round((Number(v) || 0) * 100) / 100;

/**
 * The number of the payment `t` is a part of, "" when it stands alone. Until
 * 23 December 2026 Edit receipt wrote the words of a part afresh, without the
 * number; its own paper, one of `docs` by its number, still has it.
 */
function paymentNumberOf(t, docs) {
  if (t.voucher === "receipt") {
    const said = RECEIPT.exec(String(t.description || ""));
    const paper = said ? null : docs && docs.get(String(t.refNo || ""));
    return said ? said[1] : String((paper && paper.receiptGroup) || "");
  }
  return t.voucher === "payment" ? String(t.payGroup || "") : "";
}

/** The day in Lahore, where the books are kept. */
function dayOf(v) {
  const at = Date.parse(String(v || ""));
  return Number.isNaN(at) ? String(v || "").slice(0, 10)
    : new Date(at + 5 * 36e5).toISOString().slice(0, 10);
}

/**
 * Two entries with the same key are parts of one payment; "" stands alone.
 * More than the number has to agree: a part whose day or bank account was
 * corrected is another deposit, one that was voided or still waits does not
 * count like the others, and two desks that drew one number in the same
 * second are two payments.
 */
function keyOf(t, docs) {
  const number = paymentNumberOf(t, docs);
  if (!number) return "";
  return JSON.stringify([number, t.voucher, dayOf(t.date),
    t.voucher === "receipt" ? t.debitAccountId : t.creditAccountId,
    t.currency || "PKR", t.createdBy || "", t.voided === true,
    t.approved !== false, t.partyId || ""]);
}

/**
 * `txns` as the lines a person reads: the parts of one payment together, at
 * the place of its first part and in the order they were posted, everything
 * else alone. `docs` as in paymentNumberOf.
 */
function paymentRows(txns, docs = null) {
  const rows = [];
  const byKey = new Map();
  for (const t of txns) {
    const key = keyOf(t, docs);
    const there = key ? byKey.get(key) : null;
    if (there) {
      there.push(t);
      continue;
    }
    const row = [t];
    rows.push(row);
    if (key) byKey.set(key, row);
  }
  const posted = (t) => String(t.createdAt || t.date || "");
  for (const row of byKey.values()) {
    row.sort((a, b) => posted(a).localeCompare(posted(b)));
  }
  return rows;
}

/**
 * The payments of `txns`, entries that count, each whole: a map from an entry
 * to every part of its payment, whatever day or bank account a part stands on
 * by now. A line that has not all of them says of how much it is a part: the
 * bank and the agent have the one deposit.
 */
function wholePayments(txns, docs = null) {
  const byPayment = new Map();
  const whole = new Map();
  for (const t of txns) {
    const number = paymentNumberOf(t, docs);
    if (!number) continue;
    // Two desks could draw one number in one second (before 23 Dec 2026).
    const key = JSON.stringify([number, t.voucher, t.createdBy || ""]);
    if (!byPayment.has(key)) byPayment.set(key, []);
    byPayment.get(key).push(t);
    whole.set(t, byPayment.get(key));
  }
  return whole;
}

/** Whether the money is on the account and on no invoice. */
const onAccount = (t) => t.onAccount === true || !!t.offInvoice;

/**
 * What the money of a row went on, an invoice once: `[{invoice, amount}]`,
 * with `invoice` "" for what stays on the account. Money on account that was
 * put on an invoice since (Excess Amount) counts under that invoice.
 */
function paymentParts(row, invoiceOf) {
  const taken = new Map();
  const on = (invoice, amount) =>
    taken.set(invoice, money2((taken.get(invoice) || 0) + amount));
  let rest = 0;
  for (const t of row) {
    let left = money2(t.amountPkr);
    for (const a of Array.isArray(t.invoiceAllocations)
      ? t.invoiceAllocations : []) {
      const part = Math.min(money2(a && a.amountPkr), left);
      if (part <= 0 || !a.invoiceNumber) continue;
      on(String(a.invoiceNumber), part);
      left = money2(left - part);
    }
    if (left <= 0) continue;
    const invoice = onAccount(t) ? "" : invoiceOf(t);
    if (invoice) on(invoice, left); else rest = money2(rest + left);
  }
  return [...[...taken].map(([invoice, amount]) => ({ invoice, amount })),
    ...(rest > 0 ? [{ invoice: "", amount: rest }] : [])];
}

module.exports = { paymentNumberOf, paymentRows, wholePayments, paymentParts,
  onAccount, money2, dayOf };
