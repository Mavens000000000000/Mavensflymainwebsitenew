/**
 * Erasing the trading data: leads, bookings, quotations and the money
 * records made from them. The owner's decision, run once by the CEO.
 *
 * Kept on purpose: staff, customers and vendors (with their opening
 * balances), the chart of accounts, packages, rates, settings, the
 * activity log and the document number counters, so a new invoice
 * never reuses an old number.
 *
 * Imported travellers (visa entries) go too (owner, 2026-12-19): they
 * were linked to invoices that no longer exist.
 */
"use strict";

const ERASE_GROUPS = {
  leads: ["inquiries", "bookings"],
  bookings: ["confirmedBookings", "quotationBookings", "bookingDocuments",
    "voucherLog", "bookingMirrorLog", "bookingCosts"],
  // Imported travellers and the postings made from them: the rows of
  // Visa Travel Tracking and the Accounts posting queue.
  travellers: ["accountTravellers", "postingRows", "postingBatches",
    "postingReversals",
    // Copies of traveller rows the CEO deleted (owner, 22 Dec).
    "postingRowsBin"],
  // The hotel and vendor request pipeline of the erased bookings.
  requests: ["hotelRequests", "hotelQuotes", "hotelRequestStatus",
    "requestFanout", "quoteFallback", "vendorMessages", "vendorPulls",
    "approvals"],
  // Bell notifications, which point at records that are gone.
  notices: ["notifications"],
  quotations: ["quotations", "quotationRevisions", "quotationAudit",
    "quotationCosts", "quoteViews", "quotationIntegrityReports"],
  money: ["invoices", "finTxns", "paymentSubmissions", "transactionRecon",
    "documentEmails", "bookingFiles"],
};

const CONFIRM_WORD = "ERASE";

/** Deletes every document of [name], with what hangs under each. */
async function eraseCollection(db, name) {
  const col = db.collection(name);
  const snap = await col.get();
  const count = snap.docs.length;
  if (!count) return 0;
  if (typeof db.recursiveDelete === "function") {
    await db.recursiveDelete(col);
    return count;
  }
  for (const d of snap.docs) {
    // eslint-disable-next-line no-await-in-loop
    await col.doc(d.id).delete();
  }
  return count;
}

/** Erases every group; returns how many documents went, by collection. */
async function eraseTradingData(db, { restartNumbers = false } = {}) {
  const erased = {};
  for (const names of Object.values(ERASE_GROUPS)) {
    for (const name of names) {
      // eslint-disable-next-line no-await-in-loop
      erased[name] = await eraseCollection(db, name);
    }
  }
  // The owner may also start the document numbers again from 0001.
  // Safe only here: every document that carried an old number is gone.
  if (restartNumbers) erased.counters = await eraseCollection(db, "counters");
  return erased;
}

module.exports = { ERASE_GROUPS, CONFIRM_WORD, eraseTradingData };
