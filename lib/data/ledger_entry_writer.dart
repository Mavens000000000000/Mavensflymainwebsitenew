/// The one door every Release 3 action writes through, and the one it reads
/// an invoice through: interfaces, so the planners in ledger_entry.dart and
/// the widget tests see a fake, while `FirestoreLedgerEntryWriter` in
/// lib/features/admin/ledger_entry_actions.dart runs the real transaction
/// (brief P4, design R-7, the Paid writes of L-1).
///
/// One write, or nothing. The real writer runs `runTransaction`, does
/// `tx.get` of every planned line and checks it is still in the state it
/// was planned for ([FinTxn.voided], [FinTxn.approved], [FinTxn.amountPkr],
/// [FinTxn.date], [FinTxn.voidReason]; for Void and Correct the invoice of
/// every allocation re-read by id and missing or cancelled; for an Un-void
/// `invoices/<id>` re-read and not cancelled; for a receipt share the
/// invoice's `paidPkr` and `status` and the receipt document's `status` as
/// [ReceiptPaidChange] planned them). Any change throws
/// `StateError(EntryWords.changedWhileOpen(ref))`, which `failureText` shows
/// as it is. Then it writes every line, the receipt documents and invoices
/// of [ReceiptPaidChange], and ONE `activity` document. Nothing is written
/// through `AdminRepo.saveDoc`, so Release 2's backstop does not see it: the
/// writer re-checks open allocations itself. The closed month is refused in
/// words before the transaction (the planner, with `settings/books` as the
/// repository reads it: `refuseVoidInClosedMonth`), and by the database rule
/// `booksOpen` as a whole if a stale screen gets that far.
library;

import 'ledger_entry.dart' show InvoiceClaim, ReceiptPaidChange;
import 'models/cms_models.dart' show InvoiceDoc;
import 'models/finance_models.dart' show FinTxn;

/// What the actions write. [logAs] is the activity-log summary of the plan
/// ([EntryGo.activity] with the opener's suffix).
abstract class LedgerEntryWriter {
  /// Void ([voided] true) or un-void every line of [lines] in one
  /// transaction. On a void each line gets `voided: true`, `voidedBy` (the
  /// signed-in address) and `voidedAt`, never a `voidReason`; on an un-void
  /// `voided: false` and both fields removed. [receipts] carries, per
  /// receipt share, the receipt document's new `status`, the invoice's new
  /// `paidPkr` and `status` and the `paidLoweredPkr` mark on the line
  /// (L-1), written in the same transaction; empty for every other entry.
  /// At most [kEntryVoidMaxLines] lines (the planner refuses before).
  Future<void> setVoided(
    List<FinTxn> lines, {
    required bool voided,
    List<ReceiptPaidChange> receipts = const [],
    required String logAs,
  });

  /// `approved: true` on every line of [lines], in one transaction.
  Future<void> approve(List<FinTxn> lines, {required String logAs});

  /// The in-place edit of one line's [date] (null: unchanged; one-line
  /// entries only) and [description]; nothing else moves. Refused when the
  /// line is void or its amount changed since the window was drawn.
  Future<void> setDetails({
    required FinTxn line,
    DateTime? date,
    required String description,
    required String logAs,
  });

  /// The D8 correction in one transaction: [old] gets `voided: true`,
  /// `voidedBy`, `voidedAt`, `voidReason: "Corrected by <newRef>"` and
  /// `invoiceAllocations: []`; [copy] (from `buildCorrection`) is created as
  /// `finTxns/corr_<old.id>` (`correctionDocId`); [blob], when given, is
  /// written to the copy's `blob/main` (the old line's `blob/main` copied,
  /// or `{data, name}` from inline `attachmentData`). A copy that already
  /// exists writes nothing and throws
  /// `StateError(EntryWords.alreadyCorrected(old.refNo, newRef))`.
  Future<void> correct({
    required FinTxn old,
    required String newRef,
    required Map<String, dynamic> copy,
    Map<String, dynamic>? blob,
    required String logAs,
  });
}

/// The reading half of the door (R-2 step two): one document by id
/// (`invoices/<id>`; receipt documents are keyed by their number, so the
/// same call reads a receipt), and the documents that carry a number
/// (`where('number' == N).limit(2)`: two means the number is doubled). A
/// read that fails throws; [resolveEntryInvoice] turns that into
/// [InvoiceLookup.failed], and the action refuses with
/// `EntryWords.invoiceUnreadable`.
abstract class EntryInvoiceReader {
  Future<InvoiceDoc?> byId(String id);

  Future<List<InvoiceDoc>> byNumber(String number);
}

/// What the direct read found.
class InvoiceLookup {
  const InvoiceLookup({
    this.invoice,
    this.receiptDoc,
    this.doubled = false,
    this.failed = false,
  });

  /// The invoice, when exactly one was found.
  final InvoiceDoc? invoice;

  /// The receipt document read on the way, when the claim named one.
  final InvoiceDoc? receiptDoc;

  /// Two invoice documents carry the number: still an invoice line for R-3
  /// and R-5, and Edit says `EntryWords.twoInvoicesEdit`.
  final bool doubled;

  /// A read failed: nothing may be decided, nothing is changed.
  final bool failed;

  bool get found => invoice != null;
}

/// R-2 step two, with the brief's P3 order: `invoices/<id>` when the claim
/// carries an id; else the documents numbered [InvoiceClaim.number]; else,
/// for a receipt, its receipt document `invoices/<receiptNumber>` and the
/// invoice its `relatedNumber` names. A claim whose invoice really does not
/// exist (deleted) comes back as no invoice. Any failure is
/// [InvoiceLookup.failed], never a guess.
Future<InvoiceLookup> resolveEntryInvoice(
  InvoiceClaim claim,
  EntryInvoiceReader reader,
) async {
  try {
    if (claim.invoiceId.isNotEmpty) {
      final byId = await reader.byId(claim.invoiceId);
      if (byId != null) return InvoiceLookup(invoice: byId);
    }
    if (claim.number.isNotEmpty) {
      final byNumber = await _invoicesNumbered(reader, claim.number);
      if (byNumber != null) return byNumber;
    }
    if (claim.receiptNumber.isNotEmpty) {
      final receipt = await reader.byId(claim.receiptNumber);
      final related = receipt?.relatedNumber ?? '';
      if (receipt != null && related.isNotEmpty && related != claim.number) {
        final byRelated = await _invoicesNumbered(reader, related);
        if (byRelated != null) {
          return InvoiceLookup(
            invoice: byRelated.invoice,
            receiptDoc: receipt,
            doubled: byRelated.doubled,
          );
        }
      }
      return InvoiceLookup(receiptDoc: receipt);
    }
    return const InvoiceLookup();
  } catch (_) {
    return const InvoiceLookup(failed: true);
  }
}

/// The invoice documents (not receipts) numbered [number]: null when none,
/// the one found, or [InvoiceLookup.doubled].
Future<InvoiceLookup?> _invoicesNumbered(
  EntryInvoiceReader reader,
  String number,
) async {
  final found = [
    for (final d in await reader.byNumber(number))
      if (d.kind != 'receipt') d,
  ];
  if (found.isEmpty) return null;
  if (found.length > 1) return const InvoiceLookup(doubled: true);
  return InvoiceLookup(invoice: found.single);
}
