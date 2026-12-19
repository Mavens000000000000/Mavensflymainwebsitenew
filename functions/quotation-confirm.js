/**
 * Confirming a quotation: the one controlled step that turns a
 * proposal into a sale. One quotation, one confirmation, one invoice.
 *
 * A quotation posts nothing. Confirming it writes ONE invoice that
 * carries the quotation number, posts the sale to the agent's or the
 * customer's ledger, and sets the quotation to Confirmed. Confirming
 * again returns the invoice already standing. Payment is not touched:
 * it is recorded on the invoice, in Invoices & Receipts.
 */
"use strict";

const CLOSED = ["Cancelled", "Expired", "Rejected"];

const text = (v, max = 300) => String(v == null ? "" : v).trim().slice(0, max);
const whole = (v) => Math.round((Number(v) || 0) * 100) / 100;

/** The invoice lines as the server will store them. */
function cleanItems(raw) {
  return (Array.isArray(raw) ? raw : []).slice(0, 200).map((i) => ({
    title: text((i || {}).title, 400),
    qty: Math.max(1, whole((i || {}).qty) || 1),
    unitPkr: whole((i || {}).unitPkr),
    details: (Array.isArray((i || {}).details) ? i.details : [])
      .slice(0, 40).map((d) => ({ l: text((d || {}).l || (d || {}).label, 80),
        v: text((d || {}).v || (d || {}).value, 400) }))
      .filter((d) => d.v),
  })).filter((i) => i.title && i.unitPkr > 0);
}

const isPkr = (c) => String(c == null ? "" : c).trim().toUpperCase() === "PKR";
const num = (v) => Number(v) || 0;
const named = (v) => String(v == null ? "" : v).trim() !== "";
const nightsOf = (h) => {
  const a = Date.parse(String((h || {}).checkIn || ""));
  const b = Date.parse(String((h || {}).checkOut || ""));
  return Number.isFinite(a) && Number.isFinite(b)
    ? Math.max(0, Math.round((b - a) / 86400000)) : 0;
};

/**
 * QA-02: the currency a quotation is invoiced in, from its saved lines.
 * "PKR" as soon as one priced line is priced in rupees (a rupee price
 * never becomes a SAR amount); otherwise "SAR", at the quotation's own
 * rate of exchange. A line with a blank name, or one that comes to 0,
 * counts for nothing, as in the quotation's own totals. The builder
 * makes the same choice (document_wiring.dart quotationHasRupeeLine).
 */
function quotationInvoiceCurrency(payload) {
  const lines = ((payload || {}).lines) || {};
  const list = (k) => (Array.isArray(lines[k]) ? lines[k] : []);
  const rupeeHotel = list("hotels").some((h) => isPkr(h.currency) &&
    named(h.hotel) && nightsOf(h) * (num(h.rateSar) *
      num(/room/i.test(String(h.basis || "Per Room")) ? h.rooms : h.pax) +
      num(h.extraBeds) * num(h.extraBedRatePerNightSar)) > 0);
  const rupeeLine = (l, name) => isPkr(l.currency) && named(name) &&
    num(l.rate) * num(l.qty) > 0;
  return rupeeHotel ||
    list("transport").some((t) => rupeeLine(t, t.service)) ||
    list("services").some((x) => rupeeLine(x, x.service)) ? "PKR" : "SAR";
}

/**
 * QA-04/QR-3: the first priced transport or service line in a currency
 * other than SAR or PKR (blank reads as SAR), as { name, currency }; or
 * null. Such a line, saved before the rate pick turned dollars and
 * dirhams into rupees, was priced as if in riyals: USD 150 would be
 * invoiced as SAR 150. The builder refuses the same lines
 * (quotation_to_invoice.dart quotationInvoiceRefusal).
 */
function quotationOtherCurrencyLine(payload) {
  const lines = ((payload || {}).lines) || {};
  const list = (k) => (Array.isArray(lines[k]) ? lines[k] : []);
  for (const l of [...list("transport"), ...list("services")]) {
    const c = String((l || {}).currency == null ? "" : l.currency)
      .trim().toUpperCase();
    if (named(l.service) && num(l.rate) * num(l.qty) > 0 &&
        c !== "" && c !== "SAR" && c !== "PKR") {
      return { name: String(l.service).trim(), currency: c };
    }
  }
  return null;
}

/** The plain refusal for [quotationOtherCurrencyLine]'s line. */
const otherCurrencyError = (l) => `The line "${l.name}" is in ` +
  `${l.currency}. A quotation is priced in SAR or PKR: open the ` +
  "quotation, choose one for that line, type the price in it and save. " +
  "Then try again.";

/**
 * QA-01/QA-02: the SAR fields of the invoice raised from a quotation:
 * the quotation's own rate of exchange and its NET in riyals, when the
 * quotation is priced in riyals only; none for a quotation invoiced in
 * rupees.
 */
function quotationFxFields(q, payload, totalPkr, lineCount) {
  // eslint-disable-next-line global-require
  const fx = require("./fx.js");
  const roe = ((payload || {}).pricing || {}).roe;
  const sar = Number((q || {}).netTotalSar) || 0;
  const net = whole((q || {}).netTotalPkr);
  if (quotationInvoiceCurrency(payload) !== "SAR") return {};
  return fx.rateMicro(roe) != null && sar > 0 && net > 0 &&
    Math.abs(totalPkr - net) <= Math.max(5, lineCount)
    ? { currency: "SAR", fxRate: fx.rateText(fx.rateMicro(roe)),
      totalFx: sar, rateSource: "quotation" } : {};
}

const liveInvoice = (d) => {
  const x = d.data() || {};
  return (x.kind || "invoice") === "invoice" && x.status !== "cancelled";
};

/**
 * [deps]: nextInvoiceNumber(db), setConfirmed(number) -> {bookingNo},
 * postSale(invoiceId) -> {status, body}, audit({action, number, detail}),
 * staffOf(email) -> the `staff/{email}` document's data or null.
 *
 * [saleAgent]: whom the sale counts for in Sales performance (owner,
 * 19 Dec 2026; functions/sale-agent.js). A sale agent's address, or ''
 * for "No sale agent (office sale)"; anyone else is refused. A sale
 * agent confirming is locked to themselves: naming anyone else is
 * refused. When the screen sends none, the first sale agent of: the
 * quotation's maker, the sale agent the CEO linked to the B2B travel
 * agent (not for a sale agent confirming: they are credited, not a
 * colleague), the person confirming. When none is, the invoice is saved
 * without a sale agent and reads "Sale agent not set" (never the office
 * sale nobody picked, never an Accounts login).
 *
 * [preview]: answer whom the sale would count for, `{ ok, preview,
 * saleAgent, from }` (saleAgent null when nobody applies; from 'maker',
 * 'link', 'confirmer' or ''), and write nothing. The confirm screen
 * starts its Sale agent box on it.
 */
async function confirmQuotation(db, { number, invoice, by, saleAgent,
  preview = false, now = new Date() }, deps) {
  const qRef = db.collection("quotations").doc(number);
  const invoicesOf = () => db.collection("invoices")
    .where("quotationNumber", "==", number);
  const first = await qRef.get();
  if (!first.exists) {
    return { status: 404, body: { error: `Quotation ${number} was not found.` } };
  }
  const q0 = first.data() || {};
  const standing0 = (await invoicesOf().get()).docs.filter(liveInvoice);
  const existing = (d, q) => ({ status: 200, body: { ok: true, existing: true,
    invoiceId: d.id, invoiceNumber: String((d.data() || {}).number || ""),
    bookingNo: String(q.bookingNo || ""),
    confirmedBy: String(q.confirmedBy || (d.data() || {}).createdBy || ""),
    confirmedAt: String(q.confirmedAt || (d.data() || {}).createdAt || "") } });
  if (standing0.length) return existing(standing0[0], q0);
  if (CLOSED.includes(String(q0.status || ""))) {
    return { status: 409, body: { error: `Quotation ${number} is ` +
      `${q0.status}. Set it back to Draft or Shared before confirming.` } };
  }
  const items = cleanItems((invoice || {}).items);
  if (!items.length) {
    return { status: 400, body: { error: "This quotation has no priced " +
      "line. Add a price in the builder, save, then confirm." } };
  }
  const discountPkr = Math.max(0, whole((invoice || {}).discountPkr));
  const total = items.reduce((a, i) => a + i.qty * i.unitPkr, 0) - discountPkr;
  const net = whole(q0.netTotalPkr);
  if (total <= 0) {
    return { status: 400, body: { error: "The total to invoice is zero." } };
  }
  if (q0.totalsSource === "client" && net > 0 &&
      Math.abs(total - net) > Math.max(5, items.length)) {
    return { status: 409, body: { error: "The amounts no longer match the " +
      `saved quotation (Rs ${net.toLocaleString("en-US")}). Open it, save ` +
      "it, then confirm again." } };
  }
  const payload = (q0.quotation && typeof q0.quotation === "object")
    ? q0.quotation : {};
  const other = quotationOtherCurrencyLine(payload);
  if (other) {
    return { status: 409, body: { error: otherCurrencyError(other) } };
  }
  const b2b = String(q0.clientType || payload.clientType || "") === "B2B";
  const agentId = b2b ? text((payload.agent || {}).accountId ||
    (invoice || {}).agentId, 120) : "";
  if (b2b && !agentId) {
    return { status: 409, body: { error: "This B2B quotation has no travel " +
      "agent account. Choose the agent in the builder, save, then confirm." } };
  }
  // A quotation priced in riyals keeps its own rate of exchange on the
  // invoice and in the ledger: the rate frozen when it was saved, not
  // today's. A quotation with a line priced in rupees is invoiced in
  // rupees (QA-02): before, every quotation became a SAR invoice and
  // collecting the rupees posted a false exchange gain.
  const fxFields = quotationFxFields(q0, payload, total, items.length);
  // Whom the sale counts for (owner, 19 Dec 2026; D3).
  // eslint-disable-next-line global-require
  const rules = require("./sale-agent.js");
  let callerDoc = null;
  try {
    callerDoc = typeof deps.staffOf === "function"
      ? (await deps.staffOf(by)) || null : null;
  } catch (_) {
    callerDoc = null;
  }
  const mayChoose = rules.mayChooseSaleAgent(callerDoc, by);
  const asked = saleAgent === undefined || saleAgent === null ? null
    : saleAgent;
  if (!mayChoose && asked !== null &&
      !(typeof asked === "string" && rules.normEmail(asked) ===
        rules.normEmail(by))) {
    return { status: 400, body: { error: "A sale agent's confirmations " +
      "count for them, or for the sale agent who made the quotation. " +
      "Another sale agent cannot be named here. Nothing was confirmed." } };
  }
  let credit;
  let from = "";
  if (asked !== null) {
    credit = await rules.pickSaleAgent({ asked, staffOf: deps.staffOf });
    if (credit.error) {
      return { status: credit.status, body: { error: credit.error } };
    }
  } else {
    const maker = /@/.test(String(q0.createdBy || "")) ? String(q0.createdBy)
      : "";
    let link = "";
    if (mayChoose && agentId) {
      try {
        link = String(((await db.collection("parties").doc(agentId).get())
          .data() || {}).salesAgent || "");
      } catch (_) {
        link = "";
      }
    }
    const hit = await rules.firstSaleAgent([maker, link, by],
      deps.staffOf);
    credit = { saleAgent: hit.saleAgent };
    from = ["maker", "link", "confirmer"][hit.index] || "";
  }
  if (preview) {
    return { status: 200, body: { ok: true, preview: true,
      saleAgent: credit.saleAgent, from } };
  }
  const invoiceNumber = await deps.nextInvoiceNumber(db);
  const made = await db.runTransaction(async (tx) => {
    const qSnap = await tx.get(qRef);
    const q = qSnap.data() || {};
    const all = (await tx.get(invoicesOf())).docs;
    const live = all.filter(liveInvoice);
    if (live.length) return { existing: live[0], q };
    // The id is fixed by the quotation, so two confirmations at the
    // same moment cannot both be written.
    const ref = db.collection("invoices")
      .doc(`qtn_${number}${all.length ? `_${all.length + 1}` : ""}`);
    // The maker keeps sight of the invoice through createdBy, as
    // before; a chosen sale agent is createdBy instead, so they see it.
    const owner = /@/.test(String(q.createdBy || "")) ? String(q.createdBy) : by;
    tx.create(ref, {
      number: invoiceNumber, kind: "invoice",
      partyType: b2b ? "b2b" : "b2c",
      customerName: text((invoice || {}).customerName) || text(q.customer),
      agencyName: text((invoice || {}).agencyName),
      ...(agentId ? { agentId } : {}),
      phone: text((invoice || {}).phone, 60),
      email: text((invoice || {}).email, 160),
      dept: text((invoice || {}).dept, 40) || "sales",
      serviceCategory: text((invoice || {}).serviceCategory, 120),
      items, discountPkr, discountPct: 0, marginPkr: 0, taxPkr: 0,
      paidPkr: 0, status: "unpaid",
      notes: text((invoice || {}).notes, 600) || `Quotation ${number}`,
      terms: "",
      ...(credit.saleAgent === null ? {} : { saleAgent: credit.saleAgent }),
      createdBy: credit.saleAgent || owner, enteredBy: by,
      createdAt: now.toISOString(),
      paidAt: null, paymentMethod: null, relatedNumber: null,
      quotationNumber: number, confirmedBy: by, ...fxFields,
    });
    tx.update(qRef, { invoiceId: ref.id, invoiceNumber, confirmedBy: by,
      confirmedAt: now.toISOString(),
      confirmedRevision: Number(q.revision) || 0 });
    return { id: ref.id, q };
  });
  if (made.existing) return existing(made.existing, made.q);
  let bookingNo = String(made.q.bookingNo || "");
  let statusError = "";
  try {
    const s = await deps.setConfirmed(number);
    bookingNo = String((s || {}).bookingNo || bookingNo);
    statusError = String((s || {}).error || "");
  } catch (e) {
    statusError = String((e && e.message) || e).slice(0, 200);
  }
  let posted = false;
  let ledgerError = "";
  try {
    const out = await deps.postSale(made.id);
    posted = out.status === 200 && (out.body || {}).posted !== false;
    if (out.status !== 200) ledgerError = String((out.body || {}).error || "");
  } catch (e) {
    ledgerError = String((e && e.message) || e).slice(0, 200);
  }
  await deps.audit({ action: "CONFIRM", number,
    detail: `Confirmed by ${by}. Invoice ${invoiceNumber} raised for ` +
      `Rs ${total.toLocaleString("en-US")}` +
      `${posted ? " and posted to the ledger" : ""}.` });
  return { status: 200, body: { ok: true, existing: false,
    invoiceId: made.id, invoiceNumber, bookingNo, totalPkr: total,
    ledgerPosted: posted, ledgerError, statusError,
    confirmedBy: by, confirmedAt: now.toISOString() } };
}

module.exports = { confirmQuotation, cleanItems, CLOSED,
  quotationInvoiceCurrency, quotationFxFields, quotationOtherCurrencyLine,
  otherCurrencyError };
