/**
 * An agent's or customer's statement for a selling desk.
 *
 * The ledger (`finTxns`) and the accounts (`parties`) are closed to
 * every department but Accounts. This builds, on the server, only what
 * the agent himself is sent: each invoice, receipt and refund with its
 * reference and amount, and the balance. No vendor, cost, profit,
 * ledger account or narration ever leaves here.
 */

const AR = "ar";

const live = (t) => t && t.voided !== true && t.approved !== false;

/** What a voucher does to what the party owes us; 0 when it is not theirs. */
function signed(t) {
  const amount = Math.round(Number(t.amountPkr) || 0);
  if (t.voucher === "sale") return amount;
  if (t.voucher === "receipt") return -amount;
  if (t.debitAccountId === AR) return amount;
  if (t.creditAccountId === AR) return -amount;
  return 0;
}

const label = (t) => ({ sale: "Invoice", receipt: "Receipt",
  payment: "Refund" })[t.voucher] || "Adjustment";

const day = (v) => String(v || "").slice(0, 10);

/** A real `yyyy-MM-dd`, or "". */
function isoDay(v) {
  const s = String(v || "").trim();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return "";
  return Number.isNaN(Date.parse(`${s}T00:00:00Z`)) ? "" : s;
}

/**
 * The statement of [party] over [from]..[to] (both `yyyy-MM-dd`, both
 * optional), as of [today] for the ageing.
 */
function buildStatement(party, txns, { from = "", to = "", today }) {
  const mine = txns
    .filter((t) => live(t) && signed(t) !== 0)
    .map((t) => ({ date: day(t.date), ref: String(t.refNo || ""),
      type: label(t), amount: signed(t) }))
    .sort((a, b) => a.date.localeCompare(b.date) ||
      a.ref.localeCompare(b.ref));
  let opening = Math.round(Number(party.openingPkr) || 0);
  let balance = opening;
  let invoiced = 0;
  let received = 0;
  const lines = [];
  for (const t of mine) {
    if (to && t.date > to) continue;
    if (from && t.date < from) {
      opening += t.amount;
      balance = opening;
      continue;
    }
    balance += t.amount;
    if (t.amount > 0) invoiced += t.amount; else received += -t.amount;
    lines.push({ date: t.date, type: t.type, ref: t.ref,
      debit: t.amount > 0 ? t.amount : 0,
      credit: t.amount < 0 ? -t.amount : 0, balance });
  }

  // Oldest charges are settled first; what is left ages from its date.
  const asOf = to && to < today ? to : today;
  const charges = [];
  let payments = 0;
  const open0 = Math.round(Number(party.openingPkr) || 0);
  if (open0 > 0) charges.push({ date: "2000-01-01", amount: open0 });
  else payments += -open0;
  for (const t of mine) {
    if (t.date > asOf) continue;
    if (t.amount > 0) charges.push({ date: t.date, amount: t.amount });
    else payments += -t.amount;
  }
  const aging = [0, 0, 0, 0];
  for (const c of charges) {
    let left = c.amount;
    const settled = Math.min(payments, left);
    left -= settled;
    payments -= settled;
    if (left <= 0) continue;
    const age = Math.floor((Date.parse(`${asOf}T00:00:00Z`) -
      Date.parse(`${c.date}T00:00:00Z`)) / 864e5);
    aging[age <= 30 ? 0 : age <= 60 ? 1 : age <= 90 ? 2 : 3] += left;
  }
  return { opening, invoiced, received, balance, lines, aging };
}

/**
 * The accounts a login may open. Accounts, the CEO and system admins:
 * every customer and agent. Anyone else: those their department has
 * invoiced, or whom they invoiced themselves.
 */
function allowedPartyIds({ all, department, saleTxnsOfDept, ownInvoiceNumbers,
  saleTxnsByRef }) {
  if (all) return null;
  const ids = new Set();
  for (const t of saleTxnsOfDept) {
    if (live(t) && t.voucher === "sale" && t.dept === department && t.partyId) {
      ids.add(t.partyId);
    }
  }
  for (const n of ownInvoiceNumbers) {
    const t = saleTxnsByRef.get(n);
    if (t && live(t) && t.partyId) ids.add(t.partyId);
  }
  return ids;
}

module.exports = { signed, label, live, isoDay, buildStatement,
  allowedPartyIds };
