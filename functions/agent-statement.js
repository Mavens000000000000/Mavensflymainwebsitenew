/**
 * An agent's or customer's statement for a selling desk.
 *
 * The ledger (`finTxns`) and the accounts (`parties`) are closed to
 * every department but Accounts. This builds, on the server, only what
 * the agent himself is sent: each invoice, receipt and refund with its
 * reference and amount, and the balance. No vendor, cost, profit,
 * ledger account or narration ever leaves here.
 */

const { paymentRows, wholePayments, paymentParts, paymentNumberOf, onAccount,
  money2, dayOf } = require("./payment-rows.js");

const AR = "ar";

const live = (t) => t && t.voided !== true && t.approved !== false;

/** What a voucher does to what the party owes us; 0 when it is not theirs. */
function signed(t) {
  const amount = Math.round((Number(t.amountPkr) || 0) * 100) / 100;
  if (t.voucher === "sale") return amount;
  if (t.voucher === "receipt") return -amount;
  // The general receivable account or any of its sub-heads.
  const ar = (id) => id === AR || String(id || "").startsWith(`${AR}_`);
  if (ar(t.debitAccountId)) return amount;
  if (ar(t.creditAccountId)) return -amount;
  return 0;
}

const label = (t) => ({ sale: "Invoice", receipt: "Receipt",
  payment: "Refund" })[t.voucher] || "Adjustment";

/** A real `yyyy-MM-dd`, or "". */
function isoDay(v) {
  const s = String(v || "").trim();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return "";
  return Number.isNaN(Date.parse(`${s}T00:00:00Z`)) ? "" : s;
}

/** One invoice line in words: the service, then every fact of it. */
function itemWords(item) {
  const title = String((item && item.title) || "").trim();
  const qty = Math.round(Number(item && item.qty) || 1);
  // A word said twice running is said once ("Umrah Visa visa"), and a
  // fact the heading already gives is not printed again.
  const head = title.split(" · ")[0].split(/\s+/).filter((w, i, all) =>
    i === 0 || w.toLowerCase() !== all[i - 1].toLowerCase()).join(" ");
  const said = head.toLowerCase();
  const facts = Array.isArray(item && item.details) ? item.details
    .filter((d) => d && String(d.v || "").trim() &&
      !said.includes(String(d.v).trim().toLowerCase()))
    .map((d) => `${String(d.l || "").trim()}: ${String(d.v).trim()}`) : [];
  // A line that bills an imported traveller names the traveller in its
  // description, which the desk may have added to: keep it whole.
  const linked = !!(item && item.rowId);
  const rest = linked ? facts.filter((f) =>
    !/^(Traveller|Passport|Passenger name|Guest name|Passport number):/
      .test(f)) : facts;
  // The entered wording no fact already says — hotel name, airline,
  // visa type — prints however sparse the stored facts are. A segment
  // counts as said only when every word of it stands in the heading
  // or a fact.
  const words = (s) => new Set(String(s).toLowerCase()
    .split(/[^a-z0-9]+/).filter(Boolean));
  const saidWords = new Set([...words(head),
    ...facts.flatMap((f) => [...words(f)])]);
  const entered = title.split(" · ").slice(1).map((s) => s.trim())
    .filter((s) => s && ![...words(s)].every((w) => saidWords.has(w)));
  const text = linked ? [title, ...rest].join(" · ")
    : facts.length || entered.length
      ? `${head} - ${[...entered, ...facts].join(" · ")}` : title;
  return qty > 1 ? `${qty} x ${text}` : text; // owner: unlimited detail
}

/**
 * What a statement line is for, from the invoice or receipt it names:
 * each service with its traveller, passport, sector, dates. Nothing
 * of cost, vendor or margin is on an invoice line, so none is here.
 */
function documentDetails(doc) {
  if (!doc) return [];
  if ((doc.kind || "invoice") === "receipt") {
    // On no invoice: received like that (onAccount), or its invoice went to
    // another account and the money stayed (offInvoice).
    return [doc.relatedNumber ? `Against invoice ${doc.relatedNumber}`
      : doc.onAccount === true || doc.offInvoice ? "On account" : "",
      doc.paymentMethod ? `Method: ${doc.paymentMethod}` : ""]
      .filter(Boolean);
  }
  const traveller = /Traveller: ([^.\n]{1,80})/.exec(String(doc.notes || ""));
  return [
    ...(traveller ? [`Traveller: ${traveller[1].trim()}`] : []),
    ...(Array.isArray(doc.items) ? doc.items : [])
      .map(itemWords).filter(Boolean), // every line, no cap
  ];
}

/** 200000 as 200,000. */
const grouped = (v) => money2(v).toLocaleString("en-US",
  { maximumFractionDigits: 2 });

/** The invoice a part of a payment is on, or "" for one on none. */
function invoiceOf(t, docs) {
  const doc = docs && docs.get(String(t.refNo || ""));
  if (onAccount(t) || (doc && (doc.onAccount === true || doc.offInvoice))) {
    return "";
  }
  if (doc && doc.relatedNumber) return String(doc.relatedNumber);
  const said = /MF-INV-[A-Z0-9-]*[A-Z0-9]/.exec(String(t.description || ""));
  return said ? said[0] : "";
}

/**
 * What a line of money received says of where it went. `parts` for a console
 * that draws them as tags; `details` in words, for one that does not know
 * `parts` yet. [whole] is all of the payment that counts on this account, of
 * which [row] may be only the entries of one service, of one day or in one
 * bank account.
 */
function paymentSays(row, whole, docs) {
  if (row[0].voucher !== "receipt") return {};
  const parts = paymentParts(row, (t) => invoiceOf(t, docs));
  const alone = row.length === 1 && whole.length === 1;
  // A receipt typed by hand that says nothing of an invoice: nothing is said
  // of it here either.
  if (alone && parts.length === 1 && !parts[0].invoice &&
      !onAccount(row[0])) return {};
  const method = row.map((t) => docs && docs.get(String(t.refNo || "")))
    .map((d) => (d && d.paymentMethod) || "").find(Boolean);
  const of = whole.length > row.length
    ? money2(whole.reduce((a, t) => a + money2(t.amountPkr), 0)) : 0;
  return { parts, ...(of ? { partOf: of } : {}),
    details: [
      // A console from before 23 Dec 2026 takes the first line for the heading
      // where the line has no one service, and leaves it out of its sentence.
      ...(new Set(row.map((t) => t.dept || "")).size > 1
        ? ["One payment for several services"] : []),
      ...parts.map((p) => {
        const what = p.invoice ? `Against invoice ${p.invoice}` : "On account";
        return parts.length > 1 || of
          ? `${what}: Rs ${grouped(p.amount)}` : what;
      }),
      ...(of ? [`Part of a payment of Rs ${grouped(of)}`] : []),
      ...(method ? [`Method: ${method}`] : [])] };
}

/**
 * The statement of [party] over [from]..[to] (both `yyyy-MM-dd`, both
 * optional), as of [today] for the ageing. A payment is one line with all of
 * its money, however many invoices it was shared over (payment-rows.js); the
 * sums, the balance and the ageing go through the entries as they are.
 */
function buildStatement(party, txns, { from = "", to = "", today,
  service = "", docs = null }) {
  const every = txns
    .filter((t) => live(t) && signed(t) !== 0)
    .map((t) => ({ date: dayOf(t.date), ref: String(t.refNo || ""),
      type: label(t), amount: signed(t),
      service: String(t.dept || "").slice(0, 40), entry: t }))
    .sort((a, b) => a.date.localeCompare(b.date) ||
      a.ref.localeCompare(b.ref));
  // The services this account has entries under, for the filter.
  const services = [...new Set(every.map((t) => t.service)
    .filter(Boolean))].sort();
  // One service only: its own entries, and no opening balance, because
  // an opening balance belongs to the whole account, not to a service.
  const mine = service ? every.filter((t) => t.service === service) : every;
  const partyOpening = service ? 0
    : Math.round((Number(party.openingPkr) || 0) * 100) / 100;
  let opening = partyOpening;
  let balance = opening;
  let invoiced = 0;
  let received = 0;
  const lines = [];
  const detailsByRef = new Map(); // one document, many lines: build once
  const detailsOf = (ref) => {
    if (!detailsByRef.has(ref)) {
      detailsByRef.set(ref, documentDetails(docs && docs.get(ref)));
    }
    return detailsByRef.get(ref);
  };
  const shown = new Map();
  for (const t of mine) {
    if (to && t.date > to) continue;
    // To the paisa at every step: 0.1 + 0.2 - 0.3 is not 0 to a computer.
    if (from && t.date < from) {
      opening = money2(opening + t.amount);
      balance = opening;
      continue;
    }
    if (t.amount > 0) invoiced = money2(invoiced + t.amount);
    else received = money2(received - t.amount);
    shown.set(t.entry, t);
  }
  // Of one service only a part of a payment may be on show: it still has the
  // payment's number.
  const lineOf = new Map();
  if (service) {
    for (const row of paymentRows(every.map((t) => t.entry), docs)) {
      for (const t of row) lineOf.set(t, row);
    }
  }
  const wholeOf = wholePayments(every.map((t) => t.entry), docs);
  for (const row of paymentRows([...shown.keys()], docs)) {
    const first = shown.get(row[0]);
    const line = lineOf.get(row[0]) || row;
    const whole = wholeOf.get(row[0]) || row;
    const amount = row.length === 1 ? first.amount
      : money2(row.reduce((a, t) => a + shown.get(t).amount, 0));
    const ofServices = new Set(row.map((t) => shown.get(t).service));
    balance = money2(balance + amount);
    lines.push({ date: first.date, type: first.type,
      ref: line.length > 1 ? paymentNumberOf(row[0], docs) : first.ref,
      service: ofServices.size === 1 ? first.service : "",
      // A payment for several services names each of them.
      ...(ofServices.size > 1
        ? { services: [...ofServices].filter(Boolean).sort() } : {}),
      details: detailsOf(first.ref),
      debit: amount > 0 ? amount : 0,
      credit: amount < 0 ? -amount : 0, balance,
      ...paymentSays(row, whole, docs) });
  }

  // Oldest charges are settled first; what is left ages from its date.
  const asOf = to && to < today ? to : today;
  const charges = [];
  let payments = 0;
  const open0 = partyOpening;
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
  return { opening, invoiced, received, balance, lines,
    aging: aging.map(money2), services, service };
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

module.exports = { itemWords, documentDetails, signed, label, live, isoDay, buildStatement,
  allowedPartyIds };
