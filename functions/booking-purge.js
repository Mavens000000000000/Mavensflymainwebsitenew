/**
 * CEO purge of a duplicate booking (owner, 25 Dec 2026): deleting the
 * duplicate removes it everywhere — the booking, its linked invoice
 * and receipt documents, every ledger entry those documents posted
 * (sale, tax, advance, receipts, refunds, vendor cost bills and the
 * vendor payments that settled them), its Posting Center rows and
 * payment submissions — so no trace of the duplicate is left in the
 * balances. The audit entry in `activity` is the one thing that
 * stays, saying who deleted it and when.
 *
 * This module only PLANS: given the documents, it says which ids go,
 * which surviving entries have an allocation to a purged invoice
 * stripped (that money returns to excess on its account; the entry
 * itself and its balance do not move), and which surviving invoices
 * had purged money allocated to them (their Paid comes down by that
 * amount). The route in server/app.js gathers and applies.
 *
 * Guards that keep the purge from eating somebody else's books:
 * - a ledger entry whose invoiceId names an invoice that is NOT
 *   being purged stays, even under a purged number (two invoices
 *   shared a number in the old numbering);
 * - a traveller in the register stays a person: only the Posted
 *   stamps naming this booking or its invoices are stripped.
 */

const text = (v) => String(v == null ? "" : v).trim();
const money2 = (n) => Math.round((Number(n) || 0) * 100) / 100;

/** Whether a booking document stands cancelled. */
function bookingCancelled(b) {
  const d = b || {};
  return text(d.stage) === "cancelled" ||
    !!(d.cancellation && text(d.cancellation.at));
}

/**
 * Plan the purge. Docs are {id, data}. `invoices` is every invoice
 * document that might belong (linked ones and their receipts);
 * `txns` the ledger; the rest their collections.
 */
function planBookingPurge(input) {
  const number = text(input.number);
  const booking = input.booking || {};
  const invoices = input.invoices || [];
  const txns = input.txns || [];

  const linked = invoices.filter((d) => {
    const x = d.data || {};
    if (text(x.kind || "invoice") === "receipt") return false;
    if (text(x.bookingNumber) === number) return true;
    // Named on the booking, and not raised on a different booking:
    // two invoices shared a number in the old numbering, and the
    // other booking's invoice is not this duplicate's.
    return !!text(x.number) &&
      text(x.number) === text(booking.invoiceNumber) &&
      !text(x.bookingNumber);
  });
  const linkedNumbers = new Set(linked.map((d) => text((d.data || {}).number))
    .filter(Boolean));
  const linkedIds = new Set(linked.map((d) => d.id));
  const receipts = invoices.filter((d) => {
    const x = d.data || {};
    return text(x.kind) === "receipt" &&
      linkedNumbers.has(text(x.relatedNumber));
  });
  const receiptNumbers = new Set(receipts
    .map((d) => text((d.data || {}).number)).filter(Boolean));

  // Numbers whose ledger entries belong to the duplicate: the
  // invoices, their receipts, and the booking itself.
  const refNumbers = [...linkedNumbers, ...receiptNumbers, number]
    .filter(Boolean);
  const refMatches = (refNo) => refNumbers.some(
    (n) => refNo === n || refNo.startsWith(`${n}-`));
  const ownInvoice = (t) => {
    const of = text(t.invoiceId);
    return of && (linkedIds.has(of) || linkedNumbers.has(of));
  };
  const foreignInvoice = (t) => {
    const of = text(t.invoiceId);
    return of && !linkedIds.has(of) && !linkedNumbers.has(of);
  };

  const deleteTxnIds = new Set();
  for (const d of txns) {
    const t = d.data || {};
    const refNo = text(t.refNo);
    if (ownInvoice(t)) { deleteTxnIds.add(d.id); continue; }
    if (foreignInvoice(t)) continue;
    if (refMatches(refNo)) { deleteTxnIds.add(d.id); continue; }
    if (refNo.startsWith("FXD-") &&
      receiptNumbers.has(refNo.slice(4))) deleteTxnIds.add(d.id);
  }
  // Vendor payments that settled a purged bill go with the bill, or
  // the vendor's balance would keep a payment for a bill that is
  // gone. Repeat: a payment share can itself be settled onwards.
  let grew = true;
  while (grew) {
    grew = false;
    for (const d of txns) {
      const t = d.data || {};
      if (!deleteTxnIds.has(d.id) && text(t.billId) &&
        deleteTxnIds.has(text(t.billId))) {
        deleteTxnIds.add(d.id);
        grew = true;
      }
    }
  }

  // Surviving entries that had excess money allocated to a purged
  // invoice: the allocation goes, the money is excess again.
  const allocationStrips = [];
  // Surviving invoices that purged money was allocated to: Paid down.
  const paidAdjustments = new Map();
  for (const d of txns) {
    const t = d.data || {};
    const allocs = Array.isArray(t.invoiceAllocations)
      ? t.invoiceAllocations : [];
    if (!allocs.length) continue;
    if (deleteTxnIds.has(d.id)) {
      for (const a of allocs) {
        const n = text(a && a.invoiceNumber);
        if (n && !linkedNumbers.has(n)) {
          paidAdjustments.set(n,
            money2((paidAdjustments.get(n) || 0) + (Number(a.amountPkr) || 0)));
        }
      }
    } else if (allocs.some((a) => linkedNumbers.has(text(a && a.invoiceNumber)))) {
      allocationStrips.push({
        id: d.id,
        invoiceAllocations: allocs.filter(
          (a) => !linkedNumbers.has(text(a && a.invoiceNumber))),
      });
    }
  }

  const postingRowIds = (input.postingRows || [])
    .filter((d) => linkedNumbers.has(text(((d.data || {}).posting || {}).invoice)))
    .map((d) => d.id);
  const paymentSubmissionIds = (input.paymentSubmissions || [])
    .filter((d) => linkedNumbers.has(text((d.data || {}).invoice)))
    .map((d) => d.id);

  // The traveller stays; the Posted stamp naming the duplicate goes.
  const travellerUpdates = [];
  for (const d of input.accountTravellers || []) {
    const posted = Array.isArray((d.data || {}).posted) ? d.data.posted : [];
    const keep = posted.filter((p) =>
      text(p && p.booking) !== number &&
      !linkedNumbers.has(text(p && p.invoice)));
    if (keep.length !== posted.length) {
      travellerUpdates.push({
        id: d.id,
        posted: keep,
        invoiceLinked: keep.some((p) => text(p && p.via) === "invoice"),
      });
    }
  }

  const vendorBills = txns.filter((d) => deleteTxnIds.has(d.id) &&
    /-COST-\d+/.test(text((d.data || {}).refNo))).length;

  return {
    bookingNumber: number,
    invoiceNumbers: [...linkedNumbers],
    invoiceIds: linked.map((d) => d.id),
    receiptIds: receipts.map((d) => d.id),
    receiptNumbers: [...receiptNumbers],
    txnIds: [...deleteTxnIds],
    vendorBills,
    postingRowIds,
    paymentSubmissionIds,
    allocationStrips,
    paidAdjustments: [...paidAdjustments].map(
      ([invoiceNumber, amountPkr]) => ({ invoiceNumber, amountPkr })),
    travellerUpdates,
    counts: {
      invoices: linked.length,
      receipts: receipts.length,
      ledgerEntries: deleteTxnIds.size,
      vendorBills,
      postingRows: postingRowIds.length,
      paymentSubmissions: paymentSubmissionIds.length,
      allocationsCleaned: allocationStrips.length,
      invoicesAdjusted: paidAdjustments.size,
      travellerStampsRemoved: travellerUpdates.length,
    },
  };
}

/** An invoice's grand total from its stored items, as the console
 *  computes it: subtotal − discounts + margin + tax. */
function invoiceTotalPkr(inv) {
  const d = inv || {};
  const subtotal = money2((Array.isArray(d.items) ? d.items : [])
    .reduce((s, i) => s + (Number(i && i.totalPkr) || 0), 0));
  const discount = money2(Math.round(subtotal * (Number(d.discountPct) || 0) / 100) +
    (Number(d.discountPkr) || 0));
  return money2(subtotal - discount + (Number(d.marginPkr) || 0) +
    (Number(d.taxPkr) || 0));
}

/** Paid and status once purged money allocated to [inv] is taken off. */
function paidAfterPurge(inv, amountPkr) {
  const paid = Math.max(0, money2((Number((inv || {}).paidPkr) || 0) - amountPkr));
  let status = text((inv || {}).status) || "unpaid";
  if (status !== "cancelled") {
    status = paid >= invoiceTotalPkr(inv) && paid > 0 ? "paid"
      : paid > 0 ? "partial" : "unpaid";
  }
  return { paidPkr: paid, status };
}

module.exports = { bookingCancelled, planBookingPurge, invoiceTotalPkr,
  paidAfterPurge };
