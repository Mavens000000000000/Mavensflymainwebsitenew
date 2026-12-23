/// Where a voided receipt stops counting (Release 3, L-1; brief P15).
///
/// Voiding a receipt's ledger line marks its document `cancelled` and
/// lowers Paid on its invoice in the same write; of money on account there
/// is no Paid to lower. Invoices & Receipts then keeps the receipt in its
/// list and in its invoice's peek, marked VOID, leaves it out of the
/// "n receipts" count, Collected and outstanding, and the receipt's own
/// paper prints VOID RECEIPT. A receipt on account whose document still says
/// `paid`, because whoever voided its entry may not change papers, is read
/// as void too ([withVoidedOnAccount], lib/data/invoice_allocation.dart).
/// Agent statements, reports and the booking window read the ledger's voided
/// lines already; nothing there changes.
library;

import '../../data/models/cms_models.dart' show InvoiceDoc;

/// A receipt whose entry was voided: its document stands `cancelled`.
bool isVoidReceipt(InvoiceDoc d) =>
    d.kind == 'receipt' && d.status == 'cancelled';

/// The pill on a document: RECEIPT, VOID for a voided receipt, else the
/// invoice's own status.
String docStatusLabel(InvoiceDoc d) => d.kind == 'receipt'
    ? (isVoidReceipt(d) ? 'VOID' : 'RECEIPT')
    : d.status.toUpperCase();

/// The receipts that still count: the live ones.
List<InvoiceDoc> liveReceipts(Iterable<InvoiceDoc> receipts) => [
  for (final r in receipts)
    if (!isVoidReceipt(r)) r,
];

/// The words of an invoice's receipt count: the voided ones are listed
/// but not counted.
String receiptCountLabel(Iterable<InvoiceDoc> receipts) {
  final all = receipts.length;
  final live = liveReceipts(receipts).length;
  if (all == 0) return 'No receipt';
  if (live == 0) return 'No live receipt';
  return '$live receipt${live == 1 ? '' : 's'}';
}
