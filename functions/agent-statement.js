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

const day = (v) => String(v || "").slice(0, 10);

/** A real `yyyy-MM-dd`, or "". */
function isoDay(v) {
  const s = String(v || "").trim();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return "";
  return Number.isNaN(Date.parse(`${s}T00:00:00Z`)) ? "" : s;
}

/**
 * The travellers a line bills, in words: "Travellers: Ali One
 * (AB1000001), Sara Two". A name comes from the line itself or, written
 * once per invoice, from [names] (register key -> name); the passport
 * from a `P:` key. Those the line's words already name are left out;
 * past [max], "and N more".
 */
function travellerWords(item, names = new Map(), max = 12) {
  const list = Array.isArray(item && item.travellers) ? item.travellers : [];
  if (!list.length) return "";
  const said = String((item && item.title) || "").toLowerCase();
  const out = [];
  const seen = new Set();
  for (const t of list) {
    if (!t) continue;
    const key = String(t.key || "").trim();
    const who = key || String(t.ref || "").trim();
    if (!who || seen.has(who)) continue;
    seen.add(who);
    const name = String(t.name || names.get(key) || "").trim();
    const pp = key.startsWith("P:") ? key.slice(2) : "";
    if (!name && !pp) continue;
    if ((name && said.includes(name.toLowerCase())) ||
        (!name && pp && said.includes(pp.toLowerCase()))) continue;
    out.push(name ? `${name}${pp ? ` (${pp})` : ""}` : `Passport ${pp}`);
  }
  if (!out.length) return "";
  const shown = out.slice(0, max);
  return `Travellers: ${shown.join(", ")}` +
    `${out.length > max ? ` and ${out.length - max} more` : ""}`;
}

/** The names an invoice's lines carry, by register key (once each). */
function travellerNames(items) {
  const names = new Map();
  for (const i of Array.isArray(items) ? items : []) {
    for (const t of Array.isArray(i && i.travellers) ? i.travellers : []) {
      const key = String((t && t.key) || "").trim();
      const name = String((t && t.name) || "").trim();
      if (key && name && !names.has(key)) names.set(key, name);
    }
  }
  return names;
}

/** One invoice line in words: the service, then every fact of it. */
function itemWords(item, names) {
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
  // A line that bills a register traveller (one `rowId`, or a list of
  // `travellers`) names the traveller in its description, which the
  // desk may have added to: keep it whole.
  const linked = !!(item && (item.rowId ||
    (Array.isArray(item.travellers) && item.travellers.length)));
  const rest = linked ? facts.filter((f) =>
    !/^(Traveller|Passport|Passenger name|Guest name|Passport number):/
      .test(f)) : facts;
  const who = travellerWords(item, names instanceof Map ? names : undefined);
  const text = linked ? [title, ...rest, who].filter(Boolean).join(" · ")
    : facts.length ? `${head} - ${facts.join(" · ")}` : title;
  return (qty > 1 ? `${qty} x ${text}` : text).slice(0, 900);
}

/**
 * What a statement line is for, from the invoice or receipt it names:
 * each service with its traveller, passport, sector, dates. Nothing
 * of cost, vendor or margin is on an invoice line, so none is here.
 */
function documentDetails(doc) {
  if (!doc) return [];
  if ((doc.kind || "invoice") === "receipt") {
    return [doc.relatedNumber ? `Against invoice ${doc.relatedNumber}` : "",
      doc.paymentMethod ? `Method: ${doc.paymentMethod}` : ""]
      .filter(Boolean);
  }
  const traveller = /Traveller: ([^.\n]{1,80})/.exec(String(doc.notes || ""));
  const items = Array.isArray(doc.items) ? doc.items : [];
  const names = travellerNames(items);
  return [
    ...(traveller ? [`Traveller: ${traveller[1].trim()}`] : []),
    // Every line, so an invoice of 100 or more travellers names each
    // one on the agent's statement (500 at most, a sheet's own limit).
    ...items.slice(0, 500).map((i) => itemWords(i, names)).filter(Boolean),
  ];
}

/**
 * The statement of [party] over [from]..[to] (both `yyyy-MM-dd`, both
 * optional), as of [today] for the ageing.
 */
function buildStatement(party, txns, { from = "", to = "", today,
  service = "", docs = null }) {
  const every = txns
    .filter((t) => live(t) && signed(t) !== 0)
    .map((t) => ({ date: day(t.date), ref: String(t.refNo || ""),
      type: label(t), amount: signed(t),
      service: String(t.dept || "").slice(0, 40) }))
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
      service: t.service,
      details: documentDetails(docs && docs.get(t.ref)),
      debit: t.amount > 0 ? t.amount : 0,
      credit: t.amount < 0 ? -t.amount : 0, balance });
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
  return { opening, invoiced, received, balance, lines, aging, services,
    service };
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
