/// Instalment payments against an invoice — as arithmetic, so the
/// shapes a part-payment takes can be asserted without a database
/// behind them (the same reason `invoice_cancel.dart` exists).
///
/// ── WHY AN INSTALMENT NEEDS ITS OWN REFERENCE ────────────────────────
///
/// `markInvoicePaid` settles an invoice in ONE receipt: document
/// `MF-RCP-…` (the invoice number with INV swapped for RCP) and a
/// receipt voucher under that same reference. `autoPost` dedupes on
/// (refNo, voucher) by RE-SYNCING the existing voucher's amount — so
/// a second instalment posted under the same RCP reference would not
/// add cash, it would overwrite the first instalment's amount, and
/// the second receipt document would overwrite the first one's
/// record. Two instalments would leave one voucher and one document
/// claiming only the latest slice.
///
/// So each instalment carries its own reference: the RCP number plus
/// `-P<paid-so-far>`. The suffix is the invoice's cumulative paid
/// figure AFTER this instalment, which makes it deterministic — a
/// retry of the same instalment (voucher posted, invoice not yet
/// updated) recomputes the same reference and re-syncs instead of
/// doubling — and unique, because instalment amounts are positive,
/// so the cumulative figure strictly grows with every payment.
library;

import '../core/utils/format.dart';

/// The receipt number (and voucher reference) for one instalment:
/// the invoice's RCP number, suffixed with the cumulative paid
/// figure after this payment. `MF-INV-260821-000001` paid to 65,000
/// so far › `MF-RCP-260821-000001-P65000`.
String instalmentReceiptNumber(String invoiceNumber, num paidAfterPkr) =>
    '${invoiceNumber.replaceFirst('INV', 'RCP')}-P$paidAfterPkr';

/// The reference prefix every instalment voucher of one invoice
/// shares — what `_settledByReceipt` ranges over so an invoice
/// re-save counts instalment cash as settled and never re-posts it
/// as an advance.
String instalmentRefPrefix(String invoiceNumber) =>
    '${invoiceNumber.replaceFirst('INV', 'RCP')}-P';

/// The invoice a receipt was issued against, read from the receipt's own
/// number: `MF-RCP-260821-000001-P65000-2` was received on
/// `MF-INV-260821-000001`.
String invoiceNumberFromReceipt(String receiptNumber) => receiptNumber
    .replaceFirst('RCP', 'INV')
    .replaceAll(RegExp(r'-P[\d.]+(-\d+)?$'), '');

/// [wanted], or the first free `-2`, `-3` … after it when [taken] says it
/// is held by money that stayed with another account when the invoice went
/// from there (invoice_money_move.dart). Posted under that number, the new
/// payment would replace the other account's receipt.
Future<String> freeReceiptNumber(
    String wanted, Future<bool> Function(String number) taken) async {
  var number = wanted;
  for (var n = 2; await taken(number); n++) {
    number = '$wanted-$n';
  }
  return number;
}

/// Why a payment amount cannot be recorded, in the operator's words —
/// or null when it can. The same three refusals the Mark-paid path
/// and the editor's overpayment guard make: nothing, more than is
/// owed, or against a cancelled invoice.
String? paymentAmountError({
  required num amountPkr,
  required num totalPkr,
  required num paidPkr,
  required String status,
}) {
  if (status == 'cancelled') {
    return 'This invoice is cancelled. Raise a new invoice rather '
        'than recording a payment against it.';
  }
  if (amountPkr <= 0) {
    return 'Type the amount received — it must be more than zero.';
  }
  final outstanding = money2(totalPkr - paidPkr);
  if (outstanding <= 0) {
    return 'Nothing is outstanding on this invoice — no payment was '
        'recorded.';
  }
  if (amountPkr > outstanding) {
    return 'That is more than the amount outstanding. Reduce the '
        'payment to the outstanding amount or less — nothing was '
        'posted.';
  }
  return null;
}

/// The invoice status after a payment lands — recomputed from the
/// amounts, the same derivation the editor applies on every save
/// (audit D5): cancelled is never resurrected, paid in full is
/// 'paid', anything between is 'partial'.
String statusAfterPayment({
  required num totalPkr,
  required num paidAfterPkr,
  required String status,
}) {
  if (status == 'cancelled') return 'cancelled';
  if (paidAfterPkr <= 0) return 'unpaid';
  if (totalPkr > 0 && paidAfterPkr >= totalPkr) return 'paid';
  return 'partial';
}

/// What is wrong with a corrected receipt amount, else null.
///
/// [oldAmountPkr] is what the receipt stands at in the ledger;
/// [paidPkr] is everything received on the invoice so far, this
/// receipt included. Both are null for money on account, which is on
/// no invoice and has no limit.
String? receiptEditError({
  required num amountPkr,
  required num oldAmountPkr,
  required num? totalPkr,
  required num? paidPkr,
}) {
  if (amountPkr <= 0) {
    return 'Enter the amount received. To take a receipt out '
        'altogether, delete it.';
  }
  if (totalPkr == null || paidPkr == null) return null;
  final paidAfter = money2(paidPkr - oldAmountPkr + amountPkr);
  if (paidAfter > totalPkr) {
    return 'That would make PKR $paidAfter received on an invoice of '
        'PKR $totalPkr.';
  }
  return null;
}

/// The number of the receipt that settles an invoice: the plain
/// `…RCP…` one, unless a receipt already holds it.
String receiptNumberForSettling(String invoiceNumber, num totalPkr,
        {required bool plainTaken}) =>
    plainTaken
        ? instalmentReceiptNumber(invoiceNumber, totalPkr)
        : invoiceNumber.replaceFirst('INV', 'RCP');
