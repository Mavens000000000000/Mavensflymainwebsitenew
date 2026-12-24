/**
 * A vendor's statement for a login the CEO gave "Vendor statements".
 *
 * The ledger (`finTxns`) and the vendors (`parties`) are closed to every
 * department but Accounts. This builds, on the server, what the vendor
 * himself is sent: each bill, payment and adjustment with its reference,
 * its amount and the balance, in rupees and in the currency he bills in.
 * Above zero is what we owe him. A payment is one line with all of its
 * money, however many of his bills it went on (payment-rows.js): the bank
 * has it once, and so have his own books.
 *
 * Never in it: what we sell the service for, the customer or agent the
 * invoice is made out to, a passport, another vendor, a ledger account,
 * who made an entry, or what Accounts wrote on it. A bill of an invoice
 * is told by its service, the travellers it is for and his own cost.
 *
 * Sums and words are those of Accounts' own vendor statement:
 * lib/features/admin/finance_statement.dart, and `costStatementDetails`
 * in lib/data/invoice_costs.dart. Both sides are checked against one
 * table, tool/rules/fixtures/vendor-statement.json: change them together.
 */
"use strict";

const { agingOf, isoDay, live } = require("./agent-statement.js");
const { paymentRows, paymentNumberOf, wholePayments } =
  require("./payment-rows.js");
const { costedWords, costedNames, factsBehind } =
  require("./booking-costs.js");
const { subHeadOf } = require("./party-accounts.js");

/** The services a cost can belong to (kCostServices). */
const COST_SERVICES = { ticketing: "Air ticket", hotels: "Hotel",
  transport: "Transport", visas: "Visa", umrah: "Umrah / Hajj package",
  tours: "Tour" };
/** The methods the voucher form offers (kPaymentMethods, entry_shell.dart). */
const METHODS = ["Cash", "Bank Transfer", "Cheque", "Online / IBFT", "Card"];

const money2 = (v) => Math.round((Number(v) || 0) * 100) / 100;
/** 1500 as "1,500", 1500.5 as "1,500.50" (MoneyFormat). */
const money = (v) => {
  const m = money2(v);
  return m.toLocaleString("en-US", Number.isInteger(m) ? {}
    : { minimumFractionDigits: 2, maximumFractionDigits: 2 });
};
/** 77 as "77", 75.5 as "75.50", 75.255 as it is (costRateWords). */
const rateWords = (rate) => {
  const all = (Number(rate) || 0).toFixed(6).replace(/0+$/, "");
  return all.length - all.indexOf(".") > 3 ? all : money(rate);
};
const ref = (t) => String((t || {}).refNo || "");
const round4 = (v) => Math.round(v * 10000) / 10000;
/** The rate of a payment in his currency: the one all its parts have, or
 * what the whole comes to where a part was paid at another. */
const rateOf = (row) => {
  const rates = new Set(row.map((t) => Number(t.fxRate) || 0));
  if (rates.size === 1) return [...rates][0];
  return round4(row.reduce((s, t) => s + money2(t.amountPkr), 0) /
    row.reduce((s, t) => s + Number(t.amountFx), 0));
};

/** The general payable account or any of its sub-heads. */
const payable = (id) => id === "ap" || String(id || "").startsWith("ap_");

/** What an entry does to what we owe the vendor (partySignedAmount). */
function signed(t) {
  const amount = money2(t.amountPkr);
  if (t.voucher === "bill") return amount;
  if (t.voucher === "payment") return -amount;
  if (payable(t.creditAccountId)) return amount;
  return payable(t.debitAccountId) ? -amount : 0;
}

/** The instant of an entry; a day on its own starts in Pakistan. */
function instant(v) {
  const s = v && typeof v.toDate === "function" ? v.toDate().toISOString()
    : String(v || "");
  const ms = Date.parse(/^\d{4}-\d{2}-\d{2}$/.test(s) ? `${s}T00:00:00+05:00`
    : s);
  return Number.isFinite(ms) ? ms : null;
}
/** The day an entry carries, in Pakistan: a day picked in the console is
 * stored as its midnight there, which is still the day before in UTC. */
const dayOf = (v) => {
  const ms = instant(v);
  return ms == null ? ""
    : new Date(ms + 5 * 36e5).toISOString().slice(0, 10);
};

/** A sale before anything else of the same moment, a receipt after it. */
const rank = (t) => (t.voucher === "sale" ? 0 : t.voucher === "receipt" ? 2 : 1);
/** Date, then when it was entered, then its kind, then id
 * (compareEntryDisplay). */
const inOrder = (a, b) => {
  const [da, db] = [instant(a.date) || 0, instant(b.date) || 0];
  if (da !== db) return da - db;
  const [ca, cb] = [instant(a.createdAt), instant(b.createdAt)];
  if (ca != null && cb != null && ca !== cb) return ca - cb;
  if ((ca == null) !== (cb == null)) return ca == null ? 1 : -1;
  return rank(a) - rank(b) || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
};

/** The service a cost was entered as, from its cost account: never the
 * department of its invoice (costServiceOf). */
const costService = (t) => Object.keys(COST_SERVICES).find((s) =>
  [t.debitAccountId, t.creditAccountId].includes(`cos_${s}`)) || "";

/** What the entry is under, as a department id. */
const serviceOf = (t) => (ref(t).includes("-COST-") && costService(t)) ||
  String(t.dept || "").slice(0, 40);

/** The number of the invoice a cost entry was posted for, or "". */
const invoiceNumberOf = (t) => {
  const at = ref(t).lastIndexOf("-COST-");
  return at > 0 ? ref(t).slice(0, at) : "";
};

/** The working a cost was entered with, from its text (costWorkingWords). */
const WORKING = [/ per person × /, / per person for the stay × /,
  / per vehicle × /, / per room per night × /,
  /^[A-Z]{3} ([\d,.]+) × \d+ rooms? × \d+ nights? = /,
  /^Total for the stay/, /^Total cost/];
const workingOf = (t) => String(t.description || "").split(" — ")
  .map((p) => p.trim()).find((p) => WORKING.some((w) => w.test(p))) || "";

const headingOf = (item) =>
  String((item || {}).title || "").split(" · ")[0].trim();
const factLabels = (item) => (Array.isArray((item || {}).details)
  ? item.details : []).filter((d) => d && String(d.v ?? "").trim());
const isTransport = (item) =>
  headingOf(item).toLowerCase().includes("transport");
/** A line with a stay, a hotel's name first, or a hotel's rate basis. */
function isHotel(item) {
  if (isTransport(item)) return false;
  const facts = factLabels(item);
  const has = (...labels) =>
    labels.every((l) => facts.some((d) => String(d.l) === l));
  if (has("Check-in", "Check-out") ||
      headingOf(item).toLowerCase().startsWith("hotel")) return true;
  const basis = String((facts.find((d) => d.l === "Rate basis") || {}).v || "")
    .trim().toLowerCase().replaceAll(" / ", " per ")
    .replace(/\s*\(sharing\)$/, "").trim();
  return ["per person per night", "per person", "per person sharing",
    "per person for the stay", "per person per stay", "per room per night",
    "total", "total for the stay", "total amount"].includes(basis) ||
    has("Rooms", "Nights");
}
/** The persons a cost posted as a total is shared over; 0 for a vehicle
 * and for a hotel, whose quantity is its room nights. */
function personsSharing(item) {
  if (isTransport(item)) return 0;
  const named = costedNames(item).length;
  if (named > 0) return named;
  return isHotel(item) ? 0 : Math.trunc(Number((item || {}).qty ?? 1)) || 0;
}

const namesSuffix = (names) => {
  const once = [...new Set(names)];
  return once.length ? ` — ${once.join(", ")}` : "";
};

/** One costed service as the vendor reads it: the line's name with what
 * tells it apart, then the travellers. Neither a passport nor our rate. */
function serviceLine(items, i, service) {
  const words = costedWords({ title: items[i].title,
    details: factsBehind(items, i) });
  const [first, ...more] = words.split(" · ").map((s) => s.trim());
  const head = first.split(/\s+/).filter((w, k, all) =>
    !k || w.toLowerCase() !== all[k - 1].toLowerCase()).join(" ");
  const rest = more.filter(Boolean).slice(0, 2).join(" · ");
  const label = !words ? service : rest ? `${head} — ${rest}` : head;
  const said = label.toLowerCase();
  return label + namesSuffix(costedNames(items[i])
    .filter((n) => !said.includes(n.toLowerCase())));
}

/** The lines of the invoice a cost was entered for, from its text. */
const costedLines = (t, items) =>
  [...String(t.description || "").matchAll(/ — Line (\d+): /g)]
    .map((m) => parseInt(m[1], 10) - 1)
    .filter((i) => i >= 0 && i < items.length);

/**
 * The words of a vendor's bill, or of the entry that takes one back
 * (costStatementDetails): its number and invoice, the costed services
 * with their travellers, and his cost. Empty for every other entry.
 */
function costDetails(t, invoice) {
  const cost = ref(t).includes("-COST-");
  const own = invoiceNumberOf(t);
  if ((t.voucher !== "bill" && !cost) || (!invoice && !own)) return [];
  const items = invoice && Array.isArray(invoice.items) ? invoice.items : [];
  const lines = costedLines(t, items);
  const service = COST_SERVICES[costService(t)] || "Service";
  const cur = String(t.currency || "PKR");
  const fx = Number(t.amountFx) || 0;
  const working = workingOf(t);
  const persons = lines.reduce((sum, i) => sum + personsSharing(items[i]), 0);
  const [unit, amount] = cur !== "PKR" && fx > 0 ? [cur, fx]
    : ["PKR", Number(t.amountPkr) || 0];
  const share = persons > 1 ? `${unit} ${money(amount / persons)} per person ` +
    `× ${persons} persons = ` : "";
  const rupees = unit === "PKR" ? ""
    : ` at ${rateWords(t.fxRate ?? 1)} = PKR ${money(t.amountPkr)}`;
  return [
    `${ref(t).endsWith("-REV")
      ? `Reversal of vendor bill ${ref(t).slice(0, -4)}`
      : `Vendor bill ${ref(t)}`} · Against invoice ` +
      `${invoice ? String(invoice.number || "") : own}`,
    ...(lines.length ? lines.map((i) => serviceLine(items, i, service))
      : [service + namesSuffix(items.flatMap((x) => costedNames(x)))]),
    `Cost: ${working || `${share}${unit} ${money(amount)}${rupees}`}`,
  ];
}

/** The travellers of the services a bill is for, each once, or none. */
function namesOf(t, invoice) {
  const items = invoice && Array.isArray(invoice.items) ? invoice.items : [];
  return [...new Set(costedLines(t, items)
    .flatMap((i) => costedNames(items[i])))];
}

/** What the paper calls an entry. */
function labelOf(t) {
  if (t.voucher === "bill") return "Bill";
  if (t.voucher === "payment") return "Payment";
  if (t.voucher === "receipt") return "Refund received";
  if (ref(t).startsWith("FXD-")) return "Exchange difference";
  if (ref(t).includes("-COST-") && ref(t).endsWith("-REV")) return "Reversal";
  const note = /^(Credit|Debit) note /.exec(String(t.description || ""));
  return note ? note[0].trim() : "Adjustment";
}

/** What the "Pay a vendor" window writes on a part of a payment. */
const AGAINST = /^Payment to .*? against (\S*\d\S*)(?= · |$)/;

/**
 * The number of the bill an entry is for: the bill it names, and of a part
 * of a payment the one its own words name when that bill is gone. "" when it
 * is for none.
 */
function billOf(t, bills) {
  const paid = bills.get(String(t.billId || ""));
  if (paid) return ref(paid);
  const said = t.payGroup ? AGAINST.exec(String(t.description || "")) : null;
  return t.voucher === "payment" && said ? said[1] : "";
}

/** Each bill the payment of [row] went on, once, and how much of it that
 * took, in his currency too; "" for money that is for no bill. None for an
 * entry that is no payment, or a payment that names no bill. */
function partsOf(row, bills) {
  if (row[0].voucher !== "payment") return [];
  const taken = new Map();
  for (const t of row) {
    const bill = billOf(t, bills);
    const was = taken.get(bill) || { amount: 0, fx: 0 };
    taken.set(bill, { amount: money2(was.amount + money2(t.amountPkr)),
      fx: money2(was.fx + (Number(t.amountFx) || 0)) });
  }
  if (row.length === 1 && taken.has("")) return [];
  // What is for no bill stands last.
  return [...taken].sort(([a], [b]) => (a === "") - (b === ""))
    .map(([invoice, { amount, fx }]) =>
      ({ invoice, amount, ...(fx ? { fx } : {}) }));
}

/**
 * Every other entry: how a payment was made, its bank reference and the
 * bills it paid. The rest of what Accounts wrote on it stays with them.
 * [of]: the whole payment, where this line has only a part of it.
 */
function entryDetails(t, bills, parts = [], of = 0) {
  const said = String(t.description || "").split(" · ").map((p) => p.trim());
  const method = said.map((p) => (/^via (.+)$/.exec(p) || [])[1])
    .filter((m) => METHODS.includes(m)).at(-1);
  const bank = said.map((p) => (/^Ref: (.+)$/.exec(p) || [])[1])
    .filter(Boolean).at(-1);
  const bill = billOf(t, bills);
  return [...(parts.length > 1 || of
    ? parts.map((p) => `${p.invoice ? `Against vendor bill ${p.invoice}`
      : "On account"}: Rs ${money(p.amount)}`)
    : [bill ? `Against vendor bill ${bill}` : ""]),
  of ? `Part of a payment of Rs ${money(of)}` : "",
  t.voucher === "payment" && method ? `Method: ${method}` : "",
  bank ? `Reference: ${bank.slice(0, 80)}` : ""].filter(Boolean);
}

/**
 * The corrections that are left out of the rows: a cost bill and the
 * entry that takes it back net to nothing. Only where both lie on the
 * same side of the period's first day and agree in every amount, and
 * never for a bill that was voided by hand: its reversal still counts.
 */
function takenBack(entries, from) {
  const back = new Map(entries.filter((t) => t.voucher === "journal" &&
    ref(t).endsWith("-REV") && ref(t).includes("-COST-"))
    .map((t) => [ref(t), t]));
  const out = new Set();
  for (const bill of entries) {
    const rev = bill.voucher === "bill" ? back.get(`${ref(bill)}-REV`) : null;
    if (rev && (bill.day < from) === (rev.day < from) &&
        bill.amountPkr === rev.amountPkr &&
        String(bill.currency || "PKR") === String(rev.currency || "PKR") &&
        (Number(bill.amountFx) || 0) === (Number(rev.amountFx) || 0)) {
      out.add(ref(rev));
    }
  }
  return (t) => out.has(t.voucher === "journal" ? ref(t)
    : t.voucher === "bill" ? `${ref(t)}-REV` : "");
}

/**
 * The statement of vendor [party] over [from]..[to] (both `yyyy-MM-dd`,
 * both optional; no last day is [today], as Accounts' own window ends: a
 * cheque dated later is not in it), as of [today]. [entries]: his ledger
 * entries with their `id`; [invoiceOf] gives the invoice a bill is for.
 * The keys are the agent statement's: `invoiced` is what he billed,
 * `received` what was paid. `fx` is his own currency, null when every
 * entry on show is in rupees.
 */
function buildVendorStatement(party, entries, { from = "", to = "", today,
  service = "", invoiceOf = () => null }) {
  const every = entries.filter((t) => live(t) && signed(t) !== 0)
    .map((t) => ({ ...t, day: dayOf(t.date), amount: signed(t),
      service: serviceOf(t) })).sort(inOrder);
  const services = [...new Set(every.map((t) => t.service)
    .filter(Boolean))].sort();
  // One service only: its own entries, and no opening balance, because
  // an opening balance belongs to the whole account, not to a service.
  const mine = service ? every.filter((t) => t.service === service) : every;
  const partyOpening = service ? 0 : money2(party.openingPkr);
  const end = to || today;
  const upTo = every.filter((t) => t.day <= end);
  const hidden = takenBack(upTo, from);
  const bills = new Map(entries.map((t) => [String(t.id || ""), t]));

  // The currency he bills in: the one most of his foreign entries carry.
  const seen = new Map();
  for (const t of mine) {
    const cur = String(t.currency || "PKR");
    if (cur !== "PKR" && Number(t.amountFx) > 0) {
      seen.set(cur, (seen.get(cur) || 0) + 1);
    }
  }
  const [currency = ""] = [...seen].sort((a, b) => b[1] - a[1])[0] || [];
  const inFx = (t) => currency !== "" && t.currency === currency &&
    Number(t.amountFx) > 0;

  let opening = partyOpening;
  let invoiced = 0;
  let received = 0;
  const fx = { opening: 0, billed: 0, paid: 0, balance: 0 };
  let foreign = false;
  // The entries of the period, in the order of the books, each with what it
  // does in his currency.
  const shown = new Map();
  for (const t of mine) {
    if (t.day > end || hidden(t)) continue;
    const own = inFx(t) ? Math.sign(t.amount) * Number(t.amountFx) : null;
    if (own != null) foreign = true;
    if (from && t.day < from) {
      opening = money2(opening + t.amount);
      fx.opening = money2(fx.opening + (own || 0));
      continue;
    }
    if (t.amount > 0) invoiced += t.amount; else received -= t.amount;
    if (own > 0) fx.billed += own;
    if (own < 0) fx.paid -= own;
    shown.set(t, own);
  }

  // One payment is one line, at the place of its first part. The sums above
  // went through the entries one by one, and are what they were.
  const whole = wholePayments(every);
  const lineOf = new Map(); // of one service a line may have a part only
  for (const row of paymentRows(every)) for (const t of row) lineOf.set(t, row);
  let balance = opening;
  fx.balance = fx.opening;
  const lines = [];
  for (const row of paymentRows([...shown.keys()])) {
    const t = row[0];
    const amount = money2(row.reduce((s, x) => s + x.amount, 0));
    const inHis = row.filter((x) => shown.get(x) != null);
    const own = inHis.length
      ? round4(inHis.reduce((s, x) => s + shown.get(x), 0)) : null;
    balance = money2(balance + amount);
    fx.balance = money2(fx.balance + (own || 0));
    const all = whole.get(t) || row;
    const of = all.length > row.length
      ? money2(all.reduce((s, x) => s + money2(x.amountPkr), 0)) : 0;
    const parts = partsOf(row, bills);
    const ofServices = [...new Set(row.map((x) => x.service))];
    const cost = costDetails(t, invoiceOf(t));
    const names = cost.length ? namesOf(t, invoiceOf(t)) : [];
    lines.push({ date: t.day, type: labelOf(t),
      ref: lineOf.get(t).length > 1 ? paymentNumberOf(t) : ref(t),
      service: ofServices.length === 1 ? t.service : "",
      // A payment for several services names each of them.
      ...(ofServices.length > 1
        ? { services: ofServices.filter(Boolean).sort() } : {}),
      details: cost.length ? cost : entryDetails(t, bills, parts, of),
      ...(names.length ? { names } : {}),
      ...(parts.length ? { parts } : {}),
      ...(of ? { partOf: of, ...(all.every(inFx)
        ? { partOfFx: round4(all.reduce((s, x) => s + Number(x.amountFx), 0)) }
        : {}) } : {}),
      debit: amount > 0 ? amount : 0,
      credit: amount < 0 ? -amount : 0, balance,
      fx: own, fxBalance: fx.balance,
      fxRate: own == null ? 0 : rateOf(inHis) });
  }

  // What the account holds outside his currency, of whatever service. An
  // exchange difference is rupees by nature and leaves nothing out. Counted
  // as the lines are: a payment once.
  const others = upTo.filter((t) => !inFx(t) && !hidden(t) &&
    !ref(t).startsWith("FXD-"));
  const asOf = end < today ? end : today;
  return { opening, invoiced: money2(invoiced), received: money2(received),
    balance, lines, services, service,
    aging: agingOf(partyOpening, mine.map((t) =>
      ({ date: t.day, amount: t.amount })), asOf).map(money2),
    fx: foreign ? { currency, opening: fx.opening, billed: money2(fx.billed),
      paid: money2(fx.paid), balance: fx.balance,
      // Only then does his own currency close as the rupees do.
      whole: !others.length && !money2(party.openingPkr),
      others: paymentRows(others).length,
      othersPkr: money2(others.reduce((s, t) => s + money2(t.amountPkr), 0)),
      openingPkr: money2(party.openingPkr) }
      : null };
}

/**
 * The vendors a login may open, as with agents and customers: Accounts,
 * the CEO and whoever holds "Statements of every account" all of them
 * (null). Anyone else those with a standing bill under one of the login's
 * departments, for the service of one of them, or on an invoice it made.
 */
function allowedVendorIds({ all, departments = [], bills, invoiceIds,
  invoiceNumbers }) {
  if (all) return null;
  return new Set(bills.filter((t) => t.voucher === "bill" && live(t) &&
      t.partyId && (departments.includes(t.dept) ||
        departments.includes(costService(t)) ||
        invoiceIds.has(String(t.invoiceId || "")) ||
        invoiceNumbers.has(invoiceNumberOf(t))))
    .map((t) => String(t.partyId)));
}

/** Who asks: {email, departments, every, chart}. */
async function allowed(db, who, bills) {
  if (who.every) return null;
  const own = await db.collection("invoices")
    .where("createdBy", "==", who.email).get();
  return allowedVendorIds({ all: false, departments: who.departments, bills,
    invoiceIds: new Set(own.docs.map((d) => d.id)),
    invoiceNumbers: new Set(own.docs.map((d) =>
      String((d.data() || {}).number || "")).filter(Boolean)) });
}

/** The vendors this login may open: id, name, code, type. */
async function vendorAccounts(db, who) {
  const [parties, bills] = await Promise.all([
    db.collection("parties").where("type", "==", "vendor").get(),
    who.every ? { docs: [] }
      : db.collection("finTxns").where("voucher", "==", "bill").get()]);
  const mine = await allowed(db, who, bills.docs.map((d) => d.data() || {}));
  const accounts = parties.docs
    .map((d) => ({ id: d.id, ...(d.data() || {}) }))
    .filter((p) => String(p.name || "").trim() && (!mine || mine.has(p.id)))
    .map((p) => ({ id: p.id, name: String(p.name).trim(),
      code: String(p.code || ""), type: "vendor" }))
    .sort((a, b) => a.name.localeCompare(b.name));
  return { status: 200, body: { ok: true, accounts, every: who.every } };
}

/**
 * The invoices [entries] were posted for: the one an entry names by its
 * id, else the one with the number it carries. Two invoices can stand
 * under one number (functions/invoice-duplicates.js): then the newer, as
 * in Accounts' own window.
 */
async function invoicesBehind(db, entries) {
  const byNumber = new Map();
  const byId = new Map();
  const keep = (d) => {
    const inv = d.data() || {};
    if ((inv.kind || "invoice") !== "invoice") return;
    const number = String(inv.number || "");
    const was = byNumber.get(number);
    if (!was || (instant(inv.createdAt) || 0) > (instant(was.createdAt) || 0)) {
      byNumber.set(number, inv);
    }
    byId.set(d.id, inv);
  };
  const costs = entries.filter((t) => t.voucher === "bill" ||
    ref(t).includes("-COST-"));
  const numbers = [...new Set(costs.map(invoiceNumberOf).filter(Boolean))];
  const batches = [];
  for (let i = 0; i < numbers.length; i += 30) {
    batches.push(db.collection("invoices")
      .where("number", "in", numbers.slice(i, i + 30)).get());
  }
  for (const found of await Promise.all(batches)) found.docs.forEach(keep);
  const ids = [...new Set(costs.map((t) => String(t.invoiceId || ""))
    .filter((x) => x && !x.includes("/") && !byId.has(x)))];
  for (const d of await Promise.all(ids.map((x) =>
    db.collection("invoices").doc(x).get()))) if (d.exists) keep(d);
  return (t) => byId.get(String(t.invoiceId || "")) ||
    byNumber.get(invoiceNumberOf(t)) || null;
}

/** One vendor's statement; [query]: party, from, to, service. */
async function vendorStatement(db, who, query, now = Date.now()) {
  const id = String((query || {}).party || "").trim().slice(0, 80);
  const snap = id && !id.includes("/")
    ? await db.collection("parties").doc(id).get() : null;
  const p = snap && snap.exists ? snap.data() || {} : null;
  const none = { status: 404,
    body: { error: "This account is not available to you." } };
  // One answer for "not there", "no vendor" and "not yours".
  if (!p || p.type !== "vendor") return none;
  const entries = (await db.collection("finTxns").where("partyId", "==", id)
    .get()).docs.map((d) => ({ ...(d.data() || {}), id: d.id }));
  const mine = await allowed(db, who, entries);
  if (mine && !mine.has(id)) return none;
  const build = (invoiceOf) => buildVendorStatement(p, entries, {
    from: isoDay(query.from), to: isoDay(query.to),
    today: new Date(now + 5 * 36e5).toISOString().slice(0, 10),
    service: String(query.service || "").trim().slice(0, 40), invoiceOf });
  // Once to learn which rows are shown, then with the invoices of those:
  // one day of a busy vendor does not read the invoices of his whole year.
  const shown = [];
  build((t) => { shown.push(t); return null; });
  const statement = build(await invoicesBehind(db, shown));
  // The head of the chart he is filed under: for the logins that may read
  // the chart, as on an agent's statement.
  const head = who.chart
    ? await db.collection("finAccounts").doc(subHeadOf(p)).get() : null;
  return { status: 200, body: { ok: true,
    account: { id, name: String(p.name || ""), type: "vendor",
      phone: String(p.phone || ""), email: String(p.email || ""),
      address: String(p.address || ""),
      subHead: head && head.exists ? String((head.data() || {}).name || "")
        : "" },
    ...statement } };
}

module.exports = { signed, serviceOf, costDetails, entryDetails, labelOf,
  dayOf, buildVendorStatement, allowedVendorIds, vendorAccounts,
  vendorStatement };
