/// What cancelling an invoice does to its vouchers — as arithmetic, so
/// the shape a real cancellation takes can be asserted without a
/// database behind it.
///
/// ── THE DOUBLE REVERSAL ────────────────────────────────────────────────
///
/// A customer who pays in full at invoicing has ONE receipt in the
/// ledger: the `<number>-ADV` voucher `_postInvoiceLedger` posts for cash
/// handed over at invoicing (Dr Cash, Cr Accounts Receivable). Cancel
/// that invoice with a refund and two things used to happen to the same
/// money: the refund voucher reversed it (Dr AR, Cr Cash) — and then the
/// void loop, which voids every AUTO voucher under the invoice's number
/// prefix, voided the -ADV receipt as well, reversing it a second time.
///
/// The live ledger was left holding only the refund: the customer's
/// statement showed a DEBIT for money they had just been handed back,
/// Cash in Hand was short by the same amount, and Outstanding on the
/// dashboard went up. The lifecycle test covered only the other shape —
/// paid later through a `MF-RCP-` receipt, which carries a different
/// prefix and so survives the void — and the comment beside the loop
/// reasoned only about that shape.
///
/// Money that really arrived and really went back should show as
/// exactly that: the receipt stands, the refund stands, and only the
/// SALE (and its tax split) is voided. So when a refund is posted the
/// -ADV receipt is kept. With no refund there is nothing to net it
/// against and it is voided as before — an advance edited to zero, say.
///
/// ── THE SALE THAT STAYED ───────────────────────────────────────────────
///
/// The invoice's own entries were told by their words: "AUTO ·", which the
/// console writes. The server writes others, and it posts the sale of every
/// invoice Sales confirm, of every one in riyals or dollars and of every one
/// from the Posting Center. Cancelled, those invoices gave the money back
/// and kept the sale: the customer went on owing all of it (audit LINK-07).
/// An entry is told by its invoice and its number now ([isInvoicesOwnEntry]).
library;

import 'models/finance_models.dart' show FinTxn, VoucherType;

/// Whether [t] is an entry the invoice posted for itself: its sale, its
/// tax, the advance taken with it, its refund.
///
/// An entry somebody typed against the number has neither the console's
/// mark nor the invoice, and is theirs. A vendor's cost bill carries the
/// invoice and a number of its own (`…-COST-1`): the vendor is still owed.
bool isInvoicesOwnEntry(FinTxn t,
    {required String invoiceNumber, required String invoiceId}) {
  if (t.refNo != invoiceNumber && !t.refNo.startsWith('$invoiceNumber-')) {
    return false;
  }
  // Another invoice under the same number, from before numbers were given
  // out one by one.
  final of = t.invoiceId ?? '';
  if (of.isNotEmpty && of != invoiceId) return false;
  if (t.description.startsWith('AUTO ·')) return true;
  return of.isNotEmpty &&
      (t.voucher == VoucherType.sale && t.refNo == invoiceNumber ||
          t.voucher == VoucherType.journal && t.refNo == '$invoiceNumber-TAX');
}

/// Whether [t] is voided when its invoice is cancelled. [refundPosted]:
/// this cancellation pays the money received back.
bool voidsOnCancel(FinTxn t,
    {required String invoiceNumber,
    required String invoiceId,
    required bool refundPosted}) {
  if (t.voided) return false;
  if (!isInvoicesOwnEntry(t,
      invoiceNumber: invoiceNumber, invoiceId: invoiceId)) {
    return false;
  }
  // The refund just posted is an AUTO entry under this invoice's own
  // number prefix. It is read BEFORE the refund posts, so it is never
  // in the batch — this guard says why that must stay true.
  if (t.description.contains('Refund —')) return false;
  // The advance receipt is real cash. A refund reverses it; voiding it
  // as well reverses it twice.
  if (refundPosted && t.refNo == '$invoiceNumber-ADV') return false;
  return true;
}

/// What the receipt [number] holds in the ledger, among [txns]: its own
/// entry, and the exchange difference posted beside it when the money came
/// in riyals or dollars. An entry somebody typed against the number is on
/// no invoice, carries no mark, and is theirs.
List<FinTxn> receiptsOwnEntries(String number, Iterable<FinTxn> txns) {
  final own = txns
      .where((t) =>
          t.refNo == number &&
          t.voucher == VoucherType.receipt &&
          (t.description.startsWith('AUTO ·') ||
              (t.invoiceId ?? '').isNotEmpty ||
              t.offInvoice.isNotEmpty))
      .firstOrNull;
  if (own == null) return const [];
  return [
    own,
    for (final t in txns)
      if (t.refNo == 'FXD-$number' &&
          t.voucher == VoucherType.journal &&
          t.invoiceId == own.invoiceId)
        t,
  ];
}

/// The cash-side account a payment method lands in — the ONE answer
/// for the receipt at mark-paid, the advance at invoicing and the refund
/// at cancellation. The refund used to hard-code Cash in Hand, so a
/// bank-transfer invoice cancelled with a refund left Bank overstated
/// and Cash driven negative by the same amount.
String cashAccountNameFor(String? paymentMethod) =>
    switch ((paymentMethod ?? '').toLowerCase()) {
      'bank' || 'bank transfer' || 'transfer' || 'card' => 'Bank Account',
      _ => 'Cash in Hand',
    };
