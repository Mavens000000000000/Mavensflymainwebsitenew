/**
 * One quotation and everything that came from it: its invoice, the
 * payments, the vendor costs Operations entered, the booking, and what
 * happened when. Read from the records; nothing here is a second copy.
 *
 * `quotationCosts` is opened by no Firestore rule: only the API server
 * reads and writes it. A cost entered here is NOT a ledger entry. It
 * becomes one when Accounts posts the vendor bill on the invoice, and
 * the server marks the entry posted only after it finds that bill
 * carrying the entry's number.
 */
const crypto = require("crypto");

const SERVICES = ["ticketing", "hotels", "transport", "visas", "umrah",
  "tours"];
const CURRENCIES = ["PKR", "SAR", "USD"];
const GENERAL = "general";

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);

/** `QC-` and ten characters: written into the vendor bill. */
function newCostId() {
  return `QC-${crypto.randomBytes(5).toString("hex").toUpperCase()}`;
}

const SERVICE_LABELS = { ticketing: "Air ticket", hotels: "Hotel",
  transport: "Transport", visas: "Visa", umrah: "Umrah / Hajj package",
  tours: "Tour" };
const CATEGORY_SERVICE = { HOTEL: "hotels", VISA: "visas",
  TRANSPORT: "transport", ZIYARAT: "transport", FLIGHT: "ticketing",
  TOUR: "tours" };

/**
 * The one service a quotation line is costed as: from the category
 * Sales gave it, else from its wording, else "" (any service).
 * `costServiceForCategory` in lib/data/invoice_costs.dart mirrors it.
 */
function serviceForLine(category, title) {
  const known = CATEGORY_SERVICE[String(category || "").toUpperCase()];
  if (known) return known;
  const t = String(title || "").toLowerCase();
  if (t.includes("hotel")) return "hotels";
  if (t.includes("visa")) return "visas";
  if (t.includes("transport") || t.includes("ziyarat") ||
      t.includes("transfer")) return "transport";
  if (t.includes("ticket") || t.includes("flight") ||
      t.includes("airline")) return "ticketing";
  return "";
}

/** The lines of a quotation, without prices: what Operations works on. */
function quotationLines(services) {
  const seen = {};
  return (services || []).map((s) => {
    const base = crypto.createHash("sha1").update([s.category, s.service,
      s.details, s.checkIn, s.checkOut, s.roomType].join("|")).digest("hex")
      .slice(0, 10);
    seen[base] = (seen[base] || 0) + 1;
    const title = [s.service, s.city, s.roomType, s.details, s.vehicle,
      s.checkIn && s.checkOut ? `${s.checkIn} to ${s.checkOut}` : s.checkIn]
      .map((x) => String(x || "").trim()).filter(Boolean).join(", ");
    return { key: seen[base] > 1 ? `${base}-${seen[base]}` : base,
      category: String(s.category || ""), title: title.slice(0, 200),
      service: serviceForLine(s.category, title) };
  });
}

/** Checks a cost Operations enters against the quotation's lines. */
function validateCost(body, lines, vendor, allowed) {
  const b = body || {};
  const lineKey = clip(b.lineKey, 40) || GENERAL;
  const line = lines.find((l) => l.key === lineKey);
  if (lineKey !== GENERAL && !line) {
    return { ok: false, error: "Choose the line this cost belongs to." };
  }
  if (!vendor) return { ok: false, error: "Choose the vendor." };
  const asked = SERVICES.includes(b.service) ? b.service : "";
  // A line that is a hotel is costed as a hotel: the service is the
  // line's own, never a second choice that can disagree with it.
  const own = line ? (line.service ||
    serviceForLine(line.category, line.title)) : "";
  if (own && asked && asked !== own) {
    return { ok: false, error: `This line is costed as ${
      SERVICE_LABELS[own]}. Choose another line for a different service.` };
  }
  const service = own || asked;
  if (!service) return { ok: false, error: "Choose the service." };
  const currency = (allowed || CURRENCIES).includes(b.currency)
    ? b.currency : "";
  if (!currency) return { ok: false, error: "Choose the currency." };
  const amount = Number(b.amount);
  if (!Number.isFinite(amount) || amount <= 0) {
    return { ok: false, error: "Enter the amount." };
  }
  const rate = currency === "PKR" ? 1 : Number(b.rate);
  if (!(rate > 0) || rate > 100000) {
    return { ok: false, error: `Enter the rate of one ${currency} in rupees.` };
  }
  return { ok: true, value: { lineKey,
    lineTitle: line ? line.title : "Whole quotation",
    vendorId: vendor.id, vendorName: vendor.name, service, currency, amount,
    rate, amountPkr: Math.round(amount * rate * 100) / 100,
    reference: clip(b.reference, 80), note: clip(b.note, 300) } };
}

/** The vendor bill that carries this cost entry's number, if any. */
function billFor(cost, txns) {
  return txns.find((t) => t.voucher === "bill" && t.voided !== true &&
    String(t.description || "").includes(cost.id)) || null;
}

const live = (c) => c.status !== "withdrawn";

/**
 * The badges of one quotation. `invoices` are its invoices with their
 * transaction status; `see` says what the caller may be told: `ops`
 * (vendor cost entries) and `finance` (posting and reconciliation).
 */
function quotationBadges(q, invoices, costs, booking, see) {
  const out = { quotation: String(q.status || "Draft") };
  const standing = invoices.filter((i) =>
    i.status.badges.invoice !== "Cancelled");
  const inv = standing[0] || invoices[0] || null;
  out.invoice = !inv ? "Not invoiced"
    : standing.length > 1 ? "Duplicate invoices"
      : inv.status.badges.invoice === "Cancelled" ? "Cancelled" : "Invoiced";
  out.payment = inv ? inv.status.badges.payment : "No invoice";
  out.operations = !booking ? "Not booked"
    : /cancel/i.test(String(booking.status || "")) ? "Cancelled"
      : String(booking.voucherStatus || "Not issued") !== "Not issued"
        ? "Voucher issued" : "Booked";
  if (see.finance) {
    out.posting = !inv ? "No invoice"
      : inv.status.badges.invoice === "Accounts posted" ? "Accounts posted"
        : inv.status.badges.invoice === "Cancelled" ? "Cancelled"
          : "Not posted";
    out.reconciliation = inv ? inv.status.badges.reconciliation
      : "Not started";
  }
  if (see.vendorCost) {
    const mine = costs.filter(live);
    out.vendor = !mine.length ? "No cost entered"
      : mine.every((c) => c.status === "posted") ? "Cost posted"
        : mine.some((c) => c.status === "posted") ? "Partly posted"
          : "Cost entered";
  }
  return out;
}

/** A cost entry as the console shows it. */
function publicCost(id, c) {
  return { id, quotation: c.quotation, lineKey: c.lineKey,
    lineTitle: c.lineTitle || "", vendorId: c.vendorId,
    vendorName: c.vendorName || "", service: c.service, currency: c.currency,
    amount: c.amount, rate: c.rate, amountPkr: c.amountPkr,
    reference: c.reference || "", note: c.note || "", status: c.status,
    enteredBy: c.enteredByName || "", enteredAt: c.enteredAt || "",
    postedRef: c.postedRef || "", postedBy: c.postedBy || "",
    postedAt: c.postedAt || "" };
}

/** Vendor by vendor: what was entered, what is posted. */
function vendorSummary(costs) {
  const by = {};
  for (const c of costs.filter(live)) {
    const v = by[c.vendorId] || (by[c.vendorId] = { vendorId: c.vendorId,
      vendor: c.vendorName || "", enteredPkr: 0, postedPkr: 0, entries: 0 });
    v.entries += 1;
    v.enteredPkr += Number(c.amountPkr) || 0;
    if (c.status === "posted") v.postedPkr += Number(c.amountPkr) || 0;
  }
  return Object.values(by).sort((a, b) => a.vendor.localeCompare(b.vendor));
}

/**
 * Everything that happened, oldest first. Each source is a record that
 * already exists; an event the caller may not see is not passed in.
 */
function timeline({ audit = [], invoices = [], payments = [], costs = [],
  recons = [], emails = [], booking = null }) {
  const ev = [];
  const add = (at, what, by, dept, ref, note) => {
    if (at) {
      ev.push({ at: String(at), what, by: String(by || ""), dept,
        ref: String(ref || ""), note: String(note || "") });
    }
  };
  for (const a of audit) {
    add(a.at, `Quotation: ${a.action}`, a.actor, "Sales", a.number, a.detail);
  }
  for (const i of invoices) {
    add(i.createdAt, "Invoice created", i.createdBy, "Sales", i.number, "");
    if (i.sale) {
      add(i.sale.at || i.sale.date, "Sale posted to the ledger", i.sale.by,
        "Accounts", i.sale.ref, "");
    }
    for (const r of i.receipts || []) {
      add(r.at || r.date, "Receipt posted to the ledger", r.by, "Accounts",
        r.ref, `Rs ${Number(r.amountPkr).toLocaleString("en-US")}`);
    }
  }
  for (const p of payments) {
    for (const h of p.history || []) {
      add(h.at, h.what, h.by,
        h.what === "Payment submitted" || h.what === "Evidence added"
          ? "Sales" : "Accounts", p.id,
        [`Rs ${Number(p.amountPkr).toLocaleString("en-US")}`, h.note]
          .filter(Boolean).join(". "));
    }
  }
  for (const c of costs) {
    for (const h of c.history || []) {
      add(h.at, h.what, h.by,
        h.what === "Vendor cost posted" ? "Accounts" : "Operations", c.id,
        `${c.vendorName}, Rs ${Number(c.amountPkr).toLocaleString("en-US")}`);
    }
  }
  for (const r of recons) {
    for (const h of r.history || []) {
      add(h.at, h.what || `Reconciliation: ${h.status || ""}`, h.by,
        "Accounts", r.invoice, h.note);
    }
  }
  for (const e of emails) {
    add(e.at, `Emailed: ${e.kind}`, e.by, "Sales", e.number, e.to);
  }
  if (booking) {
    add(booking.confirmationDate, "Booking confirmed", booking.preparedBy,
      "Operations", booking.number, "");
  }
  return ev.sort((a, b) => a.at.localeCompare(b.at));
}

/**
 * Quotations and what became of them, per person. A quotation counts
 * once, by its number; a cancelled invoice is not a conversion.
 */
const WON = ["Confirmed", "Partially Paid", "Fully Paid", "Paid Closed"];
const TYPE_LABELS = { UMR: "Umrah Full Package", HAJ: "Hajj Package",
  HTL: "Hotel", VSA: "Umrah Visa", TRN: "Transport+Ziyarat",
  TUR: "Tour Package", VIS: "Visit Visa", TKT: "Air Ticket",
  GRP: "Group Ticket", OTH: "Custom/Other" };
const typeLabel = (code) => TYPE_LABELS[String(code || "")] ||
  String(code || "");

/** What stands invoiced on each quotation; cancelled is not counted. */
function invoicedBy(invoices) {
  const byQ = {};
  for (const i of invoices || []) {
    const n = String(i.quotationNumber || "");
    if (!n || i.kind === "receipt" || i.status === "cancelled") continue;
    const cur = byQ[n] || (byQ[n] = { totalPkr: 0, paidPkr: 0 });
    cur.totalPkr += Number(i.totalPkr) || 0;
    cur.paidPkr += Number(i.paidPkr) || 0;
  }
  return byQ;
}

/**
 * The confirmed sale of a quotation: its invoice, since that is what
 * was sold; the quotation's own total when it has no invoice yet.
 */
function confirmedSale(q, byQ) {
  const inv = byQ[String(q.number || "")];
  return Math.round((inv ? inv.totalPkr : Number(q.netTotalPkr) || 0) * 100) / 100;
}

/**
 * QA-15: the one conversion figure of the quotation reports: quotations
 * confirmed out of quotations made, in whole percent.
 */
const conversionPct = (confirmed, made) =>
  made > 0 ? Math.round((confirmed / made) * 100) : 0;

/** Conversion by one field of the quotation (type, clientType). */
function conversionBy(quotations, field, invoices) {
  const byQ = invoicedBy(invoices);
  const rows = {};
  for (const q of quotations) {
    const k = String(q[field] || "").trim() || "Not set";
    const r = rows[k] || (rows[k] = { name: k, quotations: 0, confirmed: 0,
      confirmedPkr: 0 });
    r.quotations += 1;
    if (WON.includes(String(q.status || ""))) {
      r.confirmed += 1;
      r.confirmedPkr += confirmedSale(q, byQ);
    }
  }
  return Object.values(rows).map((r) => ({ ...r,
    conversionPct: conversionPct(r.confirmed, r.quotations) }))
    .sort((x, y) => y.quotations - x.quotations);
}

function performance(quotations, invoices) {
  const byQ = invoicedBy(invoices);
  const rows = {};
  for (const q of quotations) {
    const who = String(q.preparedBy || "").trim() || "Not named";
    const r = rows[who] || (rows[who] = { name: who, quotations: 0, sent: 0,
      confirmed: 0, lost: 0, invoiced: 0, quotedPkr: 0, confirmedPkr: 0,
      invoicedPkr: 0,
      collectedPkr: 0 });
    const st = String(q.status || "");
    r.quotations += 1;
    r.quotedPkr += Math.round((Number(q.netTotalPkr) || 0) * 100) / 100;
    if (st !== "Draft") r.sent += 1;
    if (["Confirmed", "Partially Paid", "Fully Paid", "Paid Closed"]
      .includes(st)) {
      r.confirmed += 1;
      r.confirmedPkr += confirmedSale(q, byQ);
    }
    if (["Cancelled", "Expired", "Rejected"].includes(st)) r.lost += 1;
    if (st === "Rejected") r.rejected = (r.rejected || 0) + 1;
    if (st === "Expired") r.expired = (r.expired || 0) + 1;
    const inv = byQ[String(q.number || "")];
    if (inv) {
      r.invoiced += 1;
      r.invoicedPkr += inv.totalPkr;
      r.collectedPkr += inv.paidPkr;
    }
  }
  // QA-15: one "Conversion" on the report: quotations confirmed out of
  // quotations made, in whole percent, as conversionBy and the screen's
  // summary count it. (It was invoiced out of made, to one decimal, so
  // a confirmed quotation whose invoice was cancelled read 0 here and
  // 100 a few rows down.) What was invoiced stays its own column.
  return Object.values(rows).map((r) => ({ ...r,
    conversionPct: conversionPct(r.confirmed, r.quotations) }))
    .sort((a, b) => b.invoicedPkr - a.invoicedPkr ||
      b.quotations - a.quotations || a.name.localeCompare(b.name));
}

/**
 * What a quotation earned: what was invoiced against the vendor bills
 * posted on its invoices. A cancelled invoice is not counted; a cost
 * Operations entered that Accounts has not posted is shown apart, since
 * it is not in the ledger yet.
 */
function profitSnapshot(invoices, costs) {
  const standing = invoices.filter((i) =>
    i.status.badges.invoice !== "Cancelled");
  const sum = (f) => standing.reduce((a, i) => a + (Number(f(i.status)) || 0),
    0);
  const invoicedPkr = sum((s) => s.totalPkr);
  // Earned: the invoiced total less the tax collected for the
  // government (InvoiceDoc.revenuePkr). Profit and margin are on it.
  const revenuePkr = Math.round(sum((s) => (s.revenuePkr != null
    ? s.revenuePkr : (Number(s.totalPkr) || 0) - (Number(s.taxPkr) || 0)))
    * 100) / 100;
  const postedCostPkr = sum((s) => s.costPkr);
  const waitingCostPkr = (costs || []).filter((c) => c.status === "entered")
    .reduce((a, c) => a + (Number(c.amountPkr) || 0), 0);
  const profitPkr = Math.round((revenuePkr - postedCostPkr) * 100) / 100;
  return { invoicedPkr, revenuePkr, collectedPkr: sum((s) => s.paidPkr),
    postedCostPkr, waitingCostPkr, profitPkr,
    marginPct: revenuePkr > 0
      ? Math.round(profitPkr * 1000 / revenuePkr) / 10 : null,
    expectedProfitPkr: profitPkr - waitingCostPkr,
    state: !standing.length ? "Not invoiced"
      : waitingCostPkr > 0 ? "Costs waiting"
        : postedCostPkr === 0 ? "No cost posted"
          : profitPkr < 0 ? "Loss" : "Profit" };
}

/** The same figures added up over many quotations. */
function profitTotal(rows) {
  const t = { invoicedPkr: 0, revenuePkr: 0, collectedPkr: 0,
    postedCostPkr: 0, waitingCostPkr: 0 };
  for (const r of rows) {
    for (const k of Object.keys(t)) {
      t[k] += Number(r[k] != null ? r[k]
        : k === "revenuePkr" ? r.invoicedPkr : 0) || 0;
    }
  }
  const profitPkr = Math.round((t.revenuePkr - t.postedCostPkr) * 100) / 100;
  return { ...t, profitPkr,
    marginPct: t.revenuePkr > 0
      ? Math.round(profitPkr * 1000 / t.revenuePkr) / 10 : null,
    expectedProfitPkr: profitPkr - t.waitingCostPkr };
}

/** Agents for the B2B picker, matched to what is typed. */
function agentBalance(party, txns, signed, liveTxn) {
  let balance = Math.round((Number(party.openingPkr) || 0) * 100) / 100;
  let invoices = 0;
  let last = "";
  for (const t of txns) {
    if (!liveTxn(t)) continue;
    balance += signed(t);
    if (t.voucher === "sale") {
      invoices += 1;
      const d = String(t.date || "").slice(0, 10);
      if (d > last) last = d;
    }
  }
  return { balancePkr: balance, invoices, lastInvoice: last };
}

/** The quotation an older invoice says it was made from, or "". */
function quotationFromNote(notes) {
  const m = /Created from quotation ([A-Za-z0-9][A-Za-z0-9-]{3,40})/
    .exec(String(notes || ""));
  return m ? m[1] : "";
}

module.exports = {
  conversionBy, typeLabel,
  quotationFromNote, SERVICES, CURRENCIES, GENERAL, clip, newCostId,
  serviceForLine,
  quotationLines, validateCost, billFor, quotationBadges, publicCost,
  vendorSummary, timeline, performance, agentBalance, profitSnapshot,
  profitTotal };
