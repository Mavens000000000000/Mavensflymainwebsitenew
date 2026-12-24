/**
 * CEO delete for good (owner, 25 Dec 2026): a duplicate cancelled
 * booking is purged everywhere — invoice, receipts, ledger entries,
 * vendor bills and their payments, posting rows — and nothing of
 * anybody else's books goes with it. Run:
 *   node test/booking_purge_test.js
 */
const assert = require("assert");
const bp = require("../functions/booking-purge.js");

const INV = "MF-INV-261225-0001";
const RCP = "MF-RCP-261225-0001";
const BKG = "MF-BKG-261225-0001";

const booking = { invoiceNumber: INV, stage: "cancelled",
  cancellation: { at: "2026-12-25T00:00:00Z" }, customerName: "Test Guest" };
assert.strictEqual(bp.bookingCancelled(booking), true);
assert.strictEqual(bp.bookingCancelled({ stage: "confirmed" }), false);

const invoices = [
  { id: "inv1", data: { number: INV, kind: "invoice", bookingNumber: BKG,
    status: "cancelled", paidPkr: 50000,
    items: [{ totalPkr: 100000 }] } },
  { id: "rcp1", data: { number: RCP, kind: "receipt", relatedNumber: INV,
    paidPkr: 50000 } },
  // Another invoice that happens to share the number (old numbering)
  // is not linked to this booking and must stay.
  { id: "inv-other", data: { number: INV, kind: "invoice",
    bookingNumber: "MF-BKG-OTHER", status: "paid", paidPkr: 7000,
    items: [{ totalPkr: 7000 }] } },
  { id: "inv-keep", data: { number: "MF-INV-261225-0002", kind: "invoice",
    status: "partial", paidPkr: 30000, items: [{ totalPkr: 80000 }] } },
];

const txn = (id, data) => ({ id, data });
const txns = [
  txn("sale", { refNo: INV, invoiceId: "inv1", voucher: "sale",
    debitAccountId: "agent", creditAccountId: "sales", amountPkr: 100000 }),
  txn("adv", { refNo: `${INV}-ADV`, invoiceId: "inv1", voucher: "receipt",
    debitAccountId: "cash", creditAccountId: "agent", amountPkr: 20000 }),
  txn("rcp", { refNo: RCP, invoiceId: "inv1", voucher: "receipt",
    debitAccountId: "bank", creditAccountId: "agent", amountPkr: 30000,
    invoiceAllocations: [{ invoiceNumber: "MF-INV-261225-0002",
      amountPkr: 10000 }] }),
  txn("fxd", { refNo: `FXD-${RCP}`, invoiceId: "inv1", voucher: "journal",
    debitAccountId: "fx", creditAccountId: "agent", amountPkr: 500 }),
  txn("bill", { refNo: `${INV}-COST-1`, invoiceId: "inv1",
    voucher: "journal", debitAccountId: "cost", creditAccountId: "vendor",
    amountPkr: 60000 }),
  txn("bill-rev", { refNo: `${INV}-COST-1-REV`, invoiceId: "inv1",
    voucher: "journal", debitAccountId: "vendor", creditAccountId: "cost",
    amountPkr: 60000 }),
  // The vendor payment that settled the bill goes with it.
  txn("vendor-pay", { refNo: "MF-VCH-1", billId: "bill",
    voucher: "payment", debitAccountId: "vendor",
    creditAccountId: "bank", amountPkr: 60000 }),
  // The other invoice under the same number keeps its entry.
  txn("other-sale", { refNo: INV, invoiceId: "inv-other", voucher: "sale",
    debitAccountId: "agent2", creditAccountId: "sales", amountPkr: 7000 }),
  // Excess money allocated to the purged invoice returns to excess:
  // the entry stays, the allocation is stripped.
  txn("excess", { refNo: "MF-VCH-2", voucher: "receipt",
    debitAccountId: "bank", creditAccountId: "agent", amountPkr: 40000,
    invoiceAllocations: [{ invoiceNumber: INV, amountPkr: 15000 },
      { invoiceNumber: "MF-INV-261225-0002", amountPkr: 5000 }] }),
  txn("keep", { refNo: "MF-INV-261225-0002", invoiceId: "inv-keep",
    voucher: "sale", debitAccountId: "agent", creditAccountId: "sales",
    amountPkr: 80000 }),
];

const plan = bp.planBookingPurge({
  number: BKG, booking, invoices, txns,
  postingRows: [
    { id: "row1", data: { posting: { invoice: INV } } },
    { id: "row2", data: { posting: { invoice: "MF-INV-261225-0002" } } },
  ],
  paymentSubmissions: [
    { id: "sub1", data: { invoice: INV } },
    { id: "sub2", data: { invoice: "MF-INV-261225-0002" } },
  ],
  accountTravellers: [
    { id: "t1", data: { posted: [{ booking: BKG, invoice: INV },
      { booking: "MF-BKG-KEEP", invoice: "MF-INV-261225-0002",
        via: "invoice" }] } },
    { id: "t2", data: { posted: [{ booking: "MF-BKG-KEEP" }] } },
  ],
});

// The duplicate's invoice and receipt go; the same-number invoice of
// another booking is not linked, so it stays. (Its number matches,
// so the planner names it — the route deletes by id, and only the
// linked id is in invoiceIds.)
assert.deepStrictEqual(plan.invoiceIds, ["inv1"]);
assert.deepStrictEqual(plan.receiptIds, ["rcp1"]);
assert.deepStrictEqual(new Set(plan.txnIds), new Set(
  ["sale", "adv", "rcp", "fxd", "bill", "bill-rev", "vendor-pay"]));
assert.strictEqual(plan.counts.vendorBills, 2);
assert.deepStrictEqual(plan.postingRowIds, ["row1"]);
assert.deepStrictEqual(plan.paymentSubmissionIds, ["sub1"]);
assert.deepStrictEqual(plan.allocationStrips, [{
  id: "excess",
  invoiceAllocations: [{ invoiceNumber: "MF-INV-261225-0002",
    amountPkr: 5000 }],
}]);
assert.deepStrictEqual(plan.paidAdjustments,
  [{ invoiceNumber: "MF-INV-261225-0002", amountPkr: 10000 }]);
assert.deepStrictEqual(plan.travellerUpdates, [{
  id: "t1",
  posted: [{ booking: "MF-BKG-KEEP", invoice: "MF-INV-261225-0002",
    via: "invoice" }],
  invoiceLinked: true,
}]);

// Balances: what survives is exactly the books without the
// duplicate — the agent owes the kept invoice less the excess that
// is still allocated to it, the vendor is owed nothing, cash and
// bank hold only real money.
const surviving = txns.filter((d) => !plan.txnIds.includes(d.id));
const balance = (account) => surviving.reduce((s, d) => {
  const t = d.data;
  return s + (t.debitAccountId === account ? t.amountPkr : 0) -
    (t.creditAccountId === account ? t.amountPkr : 0);
}, 0);
assert.strictEqual(balance("vendor"), 0);
assert.strictEqual(balance("cash"), 0);
assert.strictEqual(balance("agent"), 80000 - 40000);
assert.strictEqual(balance("sales"), -80000 - 7000);

// Paid on the surviving invoice comes down by the purged allocation.
assert.deepStrictEqual(
  bp.paidAfterPurge(invoices[3].data, 10000),
  { paidPkr: 20000, status: "partial" });
assert.deepStrictEqual(
  bp.paidAfterPurge({ ...invoices[3].data, paidPkr: 10000 }, 10000),
  { paidPkr: 0, status: "unpaid" });

console.log("booking_purge_test: ok");
