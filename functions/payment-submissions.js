/**
 * Payments submitted by a selling desk for Accounts to verify, and the
 * status of one transaction read from the records themselves.
 *
 * `paymentSubmissions` and `transactionRecon` are opened by no Firestore
 * rule: only the API server reads and writes them.
 *
 * A submission is NOT money received. It becomes a receipt only when
 * Accounts verifies it, and the server marks it verified only after it
 * finds the receipt voucher in the ledger carrying the submission's
 * number. One submission, one voucher.
 */
const crypto = require("crypto");
const { appliedByExcess } = require("./invoice-ledger.js");

const METHODS = ["Bank Transfer", "Cash", "Card"];
const MAX_FILE_BYTES = 700 * 1024;
const FILE_MIMES = ["application/pdf", "image/jpeg", "image/png",
  "image/webp"];

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);

function isoDate(v) {
  const s = clip(v, 10);
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  if (!m) return "";
  const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3]));
  return d.getUTCFullYear() === +m[1] && d.getUTCMonth() === +m[2] - 1 &&
    d.getUTCDate() === +m[3] ? s : "";
}

/** `PS-` and ten characters: written into the receipt voucher. */
function newSubmissionId() {
  return `PS-${crypto.randomBytes(5).toString("hex").toUpperCase()}`;
}

function validateReceipt(body) {
  const dataUri = String((body || {}).receiptDataUri || "");
  if (!dataUri) return { ok: true, receipt: null };
  const name = clip(body.receiptName, 120).replace(/[\\/]/g, "_") || "receipt";
  const m = /^data:([a-z0-9.+/-]+);base64,([A-Za-z0-9+/=]+)$/.exec(dataUri);
  if (!m || !FILE_MIMES.includes(m[1])) {
    return { ok: false, error: "The receipt must be a PDF, JPG, PNG or WEBP." };
  }
  const size = Math.floor(m[2].length * 3 / 4);
  if (size > MAX_FILE_BYTES) {
    return { ok: false, error:
      "The receipt is larger than 700 KB. Compress it and upload again." };
  }
  return { ok: true, receipt: { name, mime: m[1], size, dataUri } };
}

/**
 * What the customer owes on an invoice: subtotal, less discounts, plus
 * margin and tax. The same sum as InvoiceDoc.totalPkr in the console;
 * an invoice stores its lines, not its total.
 */
function invoiceTotal(invoice) {
  if (Number.isFinite(Number(invoice.totalPkr)) && invoice.totalPkr != null) {
    return Number(invoice.totalPkr);
  }
  const items = Array.isArray(invoice.items) ? invoice.items : [];
  const subtotal = items.reduce((a, i) =>
    a + (Number(i.qty == null ? 1 : i.qty) || 0) * (Number(i.unitPkr) || 0), 0);
  const discount = Math.round(subtotal * (Number(invoice.discountPct) || 0) /
    100) + (Number(invoice.discountPkr) || 0);
  return Math.round((subtotal - discount +
    (Number(invoice.marginPkr) || 0) +
    (Number(invoice.taxPkr) || 0)) * 100) / 100;
}

/**
 * Checks a submission against its invoice. `pendingPkr` is what is
 * already waiting for verification on the same invoice.
 */
function validateSubmission(body, invoice, pendingPkr, today) {
  const b = body || {};
  if (!invoice || invoice.kind === "receipt") {
    return { ok: false, error: "Choose the invoice the payment is for." };
  }
  if (invoice.status === "cancelled") {
    return { ok: false, error: "This invoice is cancelled." };
  }
  const amount = Math.round(Number(b.amountPkr) * 100) / 100;
  if (!Number.isFinite(amount) || amount <= 0) {
    return { ok: false, error: "Enter the amount." };
  }
  const total = invoiceTotal(invoice);
  const paid = Number(invoice.paidPkr) || 0;
  const open = total - paid - pendingPkr;
  if (amount > open) {
    return { ok: false, error: open <= 0
      ? "Nothing is left to pay on this invoice once the payments " +
        "waiting for verification are counted."
      : `Rs ${amount.toLocaleString("en-US")} is more than the ` +
        `Rs ${open.toLocaleString("en-US")} still open on this invoice.` };
  }
  const paidOn = isoDate(b.paidOn);
  if (!paidOn) return { ok: false, error: "Enter the payment date." };
  if (paidOn > today) {
    return { ok: false, error: "The payment date is in the future." };
  }
  const method = METHODS.includes(b.method) ? b.method : "";
  if (!method) return { ok: false, error: "Choose how it was paid." };
  const reference = clip(b.reference, 80);
  if (method !== "Cash" && !reference) {
    return { ok: false, error: "Enter the bank or card reference." };
  }
  const r = validateReceipt(b);
  if (!r.ok) return r;
  return { ok: true, receipt: r.receipt, value: {
    amountPkr: amount, paidOn, method, reference,
    account: clip(b.account, 80), remarks: clip(b.remarks, 300) } };
}

/** What a decision does to a submission, or why it is refused. */
function decide(sub, action, note) {
  const st = sub.status;
  const bad = (error) => ({ ok: false, status: 400, error });
  switch (action) {
    case "verify":
      if (st === "verified") return { ok: true, already: true };
      if (st !== "pending") {
        return bad("Only a payment waiting for verification can be verified.");
      }
      return { ok: true, status: "verified", what: "Payment verified" };
    case "reject":
      if (st !== "pending" && st !== "evidence") {
        return bad("This payment is already decided.");
      }
      if (!note) return bad("Say why the payment is rejected.");
      return { ok: true, status: "rejected", what: "Payment rejected" };
    case "evidence":
      if (st !== "pending") return bad("This payment is already decided.");
      if (!note) return bad("Say what evidence is needed.");
      return { ok: true, status: "evidence", what: "More evidence requested" };
    default:
      return bad("Unknown action.");
  }
}

/** The receipt voucher that carries this submission's number, if any. */
function voucherFor(sub, txns) {
  return txns.find((t) => t.voucher === "receipt" && t.voided !== true &&
    Number(t.amountPkr) === Number(sub.amountPkr) &&
    String(t.description || "").includes(sub.id)) || null;
}

const live = (t) => t.voided !== true;

/** To the paisa: a sum of amounts is compared with a figure. */
const paisa = (n) => Math.round(n * 100) / 100;

/** What the invoice's own receipts brought, by its ledger rows. */
const receiptsPkr = (txns) => paisa(txns
  .filter((t) => live(t) && t.voucher === "receipt")
  .reduce((a, t) => a + Number(t.amountPkr), 0));

/**
 * transactionStatus, with what Excess Amount applied to the invoice read
 * from the database. That money is in the ledger under the vouchers of the
 * customer's account, and finding it reads the whole account: only for an
 * invoice whose own receipts do not come to its Paid, and only for a
 * caller who is told what does not match.
 */
async function statusWithApplied(db, invoice, txns, subs, recon, see) {
  const paid = paisa(Number(invoice.paidPkr) || 0);
  const applied = see.finance && receiptsPkr(txns) !== paid
    ? await appliedByExcess(db, invoice) : 0;
  return transactionStatus(invoice, txns, subs, recon, see, applied);
}

/**
 * The state of one invoice's transaction, from its ledger rows, its
 * payment submissions and its reconciliation record. `see` says what
 * the caller may be told: costs (Accounts with costing, the CEO) and
 * finance (Accounts, the manager, the CEO). `appliedPkr` is the money
 * applied with Excess Amount (statusWithApplied).
 */
function transactionStatus(invoice, txns, subs, recon, see, appliedPkr = 0) {
  const number = String(invoice.number || invoice.id || "");
  const total = invoiceTotal(invoice);
  const paid = Number(invoice.paidPkr) || 0;
  const sale = txns.find((t) => live(t) && t.voucher === "sale");
  const receipts = txns.filter((t) => live(t) && t.voucher === "receipt");
  const pending = subs.filter((s) => s.status === "pending" ||
    s.status === "evidence");
  const pendingPkr = pending.reduce((a, s) => a + Number(s.amountPkr), 0);

  const invoiceBadge = invoice.status === "cancelled" ? "Cancelled"
    : sale ? "Accounts posted" : "Invoice generated";
  const paymentBadge = invoice.status === "cancelled" ? "Cancelled"
    : paid >= total && total > 0 ? "Fully paid"
      : pending.some((s) => s.status === "evidence") ? "Evidence requested"
        : pending.length ? "Verification pending"
          : paid > 0 ? "Partially paid" : "Unpaid";

  // Vendor bills posted for this invoice, less the reversed ones.
  const reversed = new Set(txns
    .filter((t) => live(t) && String(t.refNo || "").endsWith("-REV"))
    .map((t) => String(t.refNo).slice(0, -4)));
  const bills = txns.filter((t) => live(t) && t.voucher === "bill" &&
    String(t.refNo || "").startsWith(`${number}-COST-`) &&
    !reversed.has(String(t.refNo)));
  const costPkr = bills.reduce((a, t) => a + Number(t.amountPkr), 0);
  const vendorBadge = bills.length ? "Cost posted" : "No cost posted";

  const problems = [];
  if (!sale && invoice.status !== "cancelled") {
    problems.push("The sale is not posted to the ledger.");
  }
  const heldPkr = paisa(receiptsPkr(txns) + appliedPkr);
  if (sale && heldPkr !== paisa(paid)) {
    problems.push(`The invoice says Rs ${paid.toLocaleString("en-US")} ` +
      `received; the ledger has Rs ${heldPkr.toLocaleString("en-US")}.`);
  }
  if (pending.length) {
    problems.push(`${pending.length} payment` +
      `${pending.length === 1 ? " is" : "s are"} waiting for verification.`);
  }
  if (sale && !bills.length) problems.push("No vendor cost is posted.");

  const reconBadge = recon && recon.status === "reconciled" ? "Reconciled"
    : recon && recon.status === "exception" ? "Exception found"
      : sale ? "Pending" : "Not started";

  const out = {
    invoice: number,
    quotation: String(invoice.quotationNumber || invoice.relatedNumber || ""),
    booking: String(invoice.bookingNumber || ""),
    customer: String(invoice.customerName || ""),
    salesperson: String(invoice.createdBy || ""),
    totalPkr: total, paidPkr: paid, pendingPkr,
    // The total less the tax collected for the government: what the
    // agency earned (InvoiceDoc.revenuePkr). The customer owes totalPkr.
    revenuePkr: Math.round((total -
      Math.round((Number(invoice.taxPkr) || 0) * 100) / 100) * 100) / 100,
    outstandingPkr: Math.max(0, total - paid),
    badges: { invoice: invoiceBadge, payment: paymentBadge },
  };
  if (see.finance) {
    out.badges.vendor = vendorBadge;
    out.badges.reconciliation = reconBadge;
    out.problems = problems;
    out.ledger = {
      sale: sale ? { ref: String(sale.refNo || ""),
        date: String(sale.date || "").slice(0, 10),
        by: String(sale.createdBy || "") } : null,
      receipts: receipts.map((t) => ({ ref: String(t.refNo || ""),
        date: String(t.date || "").slice(0, 10),
        amountPkr: Number(t.amountPkr), by: String(t.createdBy || "") })),
    };
    out.recon = recon ? { status: recon.status, by: recon.by || "",
      at: recon.at || "", note: recon.note || "" } : null;
  }
  if (see.costs) {
    out.vendors = bills.map((t) => ({ ref: String(t.refNo || ""),
      partyId: String(t.partyId || ""), description: String(t.description || ""),
      amountPkr: Number(t.amountPkr), date: String(t.date || "").slice(0, 10),
      by: String(t.createdBy || "") }));
    out.costPkr = costPkr;
    // Profit is what the agency earned less the cost: the tax it only
    // collects is not earned (InvoiceDoc.revenuePkr).
    if (see.profit) {
      out.profitPkr = Math.round((out.revenuePkr - costPkr) * 100) / 100;
    }
  }
  return out;
}

/** A submission without its receipt bytes. */
function publicSubmission(id, s) {
  return { id, invoice: s.invoice, customer: s.customer || "",
    amountPkr: s.amountPkr, paidOn: s.paidOn, method: s.method,
    reference: s.reference || "", account: s.account || "",
    remarks: s.remarks || "", status: s.status,
    hasReceipt: !!s.receiptName, receiptName: s.receiptName || "",
    submittedBy: s.submittedBy || "", submittedByName: s.submittedByName || "",
    dept: s.dept || "", submittedAt: s.submittedAt || "",
    decidedBy: s.decidedBy || "", decidedAt: s.decidedAt || "",
    note: s.note || "", receiptNumber: s.receiptNumber || "",
    history: s.history || [] };
}

module.exports = { METHODS, invoiceTotal, newSubmissionId, validateSubmission,
  validateReceipt, decide, voucherFor, transactionStatus, statusWithApplied,
  publicSubmission, clip };
