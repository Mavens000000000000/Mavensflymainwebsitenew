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
library;

/// Whether one of an invoice's own ledger vouchers is voided by a
/// cancellation.
///
/// [refNo] and [description] are the voucher's; [invoiceNumber] the
/// invoice being cancelled; [refundPosted] whether this cancellation
/// posted a refund of the money received.
bool voidsOnCancel({
  required String refNo,
  required String description,
  required bool voided,
  required String invoiceNumber,
  required bool refundPosted,
}) {
  if (voided) return false;
  // Hand entries stay: only what the invoice posted for itself goes.
  if (!description.startsWith('AUTO ·')) return false;
  // The refund just posted is an AUTO entry under this invoice's own
  // number prefix. It is read BEFORE the refund posts, so it is never
  // in the batch — this guard says why that must stay true.
  if (description.contains('Refund —')) return false;
  // The advance receipt is real cash. A refund reverses it; voiding it
  // as well reverses it twice.
  if (refundPosted && refNo == '$invoiceNumber-ADV') return false;
  return true;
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
