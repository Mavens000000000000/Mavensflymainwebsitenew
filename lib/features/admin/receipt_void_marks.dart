/// How a voided receipt shows on Invoices & Receipts: marked VOID, and not
/// counted. Its document stands `cancelled`; one on account, whose void marks
/// only the ledger entry, is read so ([withVoidedOnAccount]).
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
