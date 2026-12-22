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
///
/// ── THE REFUND IS WHAT THE LEDGER HOLDS, WHERE IT HOLDS IT ─────────────
///
/// The refund used to be Paid, paid out of the account the invoice's last
/// payment method names, to the account the invoice was opened on. Paid is
/// not always money in the ledger (Sales types an advance the server does
/// not post; a receipt is voided and Paid stays), the money is not always in
/// that one account (cash first, then bank), and the invoice may have gone
/// to another account while the question stood open. So the refund is
/// worked out from the receipt entries themselves ([refundPlan]): one
/// refund per account and money account, each for exactly what its entries
/// hold. Nothing in the ledger, nothing paid back, and the result says so.
library;

import '../core/utils/format.dart' show money, money2;
import 'finance_providers.dart' show kBankId, kCashId;
import 'invoice_allocation.dart' show appliedToInvoice;
import 'invoice_payment.dart' show instalmentRefPrefix;
import 'models/cms_models.dart' show InvoiceDoc;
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

/// Whether [t] is a receipt entry that holds money of the invoice: one of
/// its own receipts (`…RCP…`, `-P…`, `-F…`) or the advance taken with it
/// (`-ADV`), posted by the console or by the server. Money that stayed on
/// account when the invoice went to another account is not the invoice's
/// any more, nor is an entry somebody typed under one of its numbers, nor
/// a receipt of another invoice that carries the same number.
///
/// Whether the entry is live is not decided here: a voided one is still the
/// invoice's, and holds nothing.
bool isInvoicesReceiptEntry(FinTxn t,
    {required String invoiceNumber, required String invoiceId}) {
  if (t.voucher != VoucherType.receipt || t.offInvoice.isNotEmpty) {
    return false;
  }
  final of = t.invoiceId ?? '';
  if (of.isNotEmpty && of != invoiceId) return false;
  final rcp = invoiceNumber.replaceFirst('INV', 'RCP');
  final own = t.refNo == rcp ||
      t.refNo.startsWith(instalmentRefPrefix(invoiceNumber)) ||
      t.refNo.startsWith('$rcp-F') ||
      t.refNo == '$invoiceNumber-ADV';
  if (!own) return false;
  return t.description.startsWith('AUTO ·') || of.isNotEmpty;
}

/// One share of a refund: what the account [partyId] has in the money
/// account [accountId] from the invoice's receipts, and gets back from
/// there. The names are for the question and the words of the entry.
typedef RefundShare = ({
  String partyId,
  String partyName,
  String accountId,
  String accountName,
  num amountPkr,
});

/// What a cancellation with a refund pays back, worked out from the ledger
/// as it stands: the invoice's live receipt entries and its live advance
/// ([isInvoicesReceiptEntry]), each to the account and the money account it
/// stands in, and the money applied to the invoice with Excess Amount as
/// far as Paid counts it (paid in full from a deposit, that deposit goes
/// back; an invoice whose Paid was typed down by hand does not count the
/// applied money, and it is not paid back). A credited source (a credit
/// note, a journal) was never in a money account: its share leaves the
/// account the invoice's payment method names.
///
/// One share per account and money account, the invoice's own account
/// first. Empty when the ledger holds nothing: Paid typed by Sales and never
/// posted, the advance still waiting for Accounts, the only receipt voided.
///
/// [entries] is the ledger as far as it is loaded: the invoice's own
/// entries and the vouchers of its account. [partyName] and [accountName]
/// give the names the list and the entry's words carry; without them the
/// invoice's own name and the ids stand.
List<RefundShare> refundPlan(Iterable<FinTxn> entries, InvoiceDoc invoice,
    {String Function(String partyId)? partyName,
    String Function(String accountId)? accountName}) {
  final own = invoice.agentId;
  final held = <(String, String), num>{};
  num receiptsPkr = 0;
  void add(String party, String account, num amount) {
    if (amount <= 0) return;
    held[(party, account)] = (held[(party, account)] ?? 0) + amount;
  }

  for (final t in entries) {
    if (t.voided ||
        !isInvoicesReceiptEntry(t,
            invoiceNumber: invoice.number, invoiceId: invoice.id)) {
      continue;
    }
    receiptsPkr += t.amountPkr;
    add((t.partyId ?? '').isEmpty ? own : t.partyId!, t.debitAccountId,
        t.amountPkr);
  }
  // Applied money, as far as Paid counts it, oldest voucher first.
  var counted = money2(invoice.paidPkr - receiptsPkr);
  final applied = appliedToInvoice(invoice.number, entries)
      .where((a) => !a.txn.voided)
      .toList()
    ..sort((a, b) => a.txn.date.compareTo(b.txn.date));
  final creditedFrom =
      cashAccountNameFor(invoice.paymentMethod) == 'Bank Account'
          ? kBankId
          : kCashId;
  for (final a in applied) {
    if (counted <= 0) break;
    final share = counted < a.amountPkr ? counted : a.amountPkr;
    add((a.txn.partyId ?? '').isEmpty ? own : a.txn.partyId!,
        a.credited ? creditedFrom : a.txn.debitAccountId, share);
    counted = money2(counted - share);
  }
  final keys = held.keys.toList()
    ..sort((a, b) {
      final mine = (a.$1 == own ? 0 : 1).compareTo(b.$1 == own ? 0 : 1);
      if (mine != 0) return mine;
      final account = a.$2.compareTo(b.$2);
      return account != 0 ? account : a.$1.compareTo(b.$1);
    });
  return [
    for (final (party, account) in keys)
      (
        partyId: party,
        partyName: partyName?.call(party) ??
            (party == own ? invoice.customerName.trim() : party),
        accountId: account,
        accountName: accountName?.call(account) ?? account,
        amountPkr: money2(held[(party, account)]!),
      ),
  ];
}

/// The sum of [plan].
num refundTotalPkr(List<RefundShare> plan) =>
    money2(plan.fold<num>(0, (s, r) => s + r.amountPkr));

/// The number of the [i]th refund entry of an invoice (from 0):
/// `MF-INV-…-REFUND`, `-REFUND-2`, `-REFUND-3` …
String refundNumber(String invoiceNumber, int i) =>
    '$invoiceNumber-REFUND${i == 0 ? '' : '-${i + 1}'}';

/// Whether [t] is a refund the cancellation of the invoice posted.
bool isRefundEntry(FinTxn t,
    {required String invoiceNumber, required String invoiceId}) {
  if (t.voucher != VoucherType.payment) return false;
  if (t.refNo != '$invoiceNumber-REFUND' &&
      !t.refNo.startsWith('$invoiceNumber-REFUND-')) {
    return false;
  }
  final of = t.invoiceId ?? '';
  if (of.isNotEmpty && of != invoiceId) return false;
  return t.description.startsWith('AUTO ·') || of.isNotEmpty;
}

/// The live refund entries of the invoice among [txns]: when there is one,
/// the invoice was cancelled and its money paid back.
List<FinTxn> refundEntriesOf(
        Iterable<FinTxn> txns, {required String invoiceNumber, required String invoiceId}) =>
    [
      for (final t in txns)
        if (!t.voided &&
            isRefundEntry(t,
                invoiceNumber: invoiceNumber, invoiceId: invoiceId))
          t,
    ];

/// What a cancellation did about the money: the refund entries it posted,
/// and what the clerk has to be told beyond "cancelled" ('' when the
/// refund was simply Paid).
class CancelResult {
  const CancelResult({this.refunded = const [], this.note = ''});

  /// What was paid back, share by share; empty when nothing was.
  final List<RefundShare> refunded;

  /// Why less, more or nothing was paid back, or that the refund stood
  /// already.
  final String note;

  num get refundedPkr => refundTotalPkr(refunded);
}

String _rs(num v) => 'Rs ${money(v)}';

/// `Rs 60,000 to Gill Travel (Bank Account)`, `… and Rs 40,000 to Gill
/// Travel (Cash in Hand)`.
String refundSharesWords(List<RefundShare> plan) {
  final parts = [
    for (final r in plan) '${_rs(r.amountPkr)} to ${r.partyName} (${r.accountName})',
  ];
  return parts.length < 2
      ? parts.join()
      : '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
}

/// What the clerk is told when the refund is not simply Paid: [askedPkr] is
/// the refund the question or the approval was for (Paid), [plan] what the
/// ledger held.
String refundNote(String invoiceNumber, num askedPkr, List<RefundShare> plan) {
  final total = refundTotalPkr(plan);
  if (plan.isEmpty) {
    return 'No refund was posted: the ledger holds no money received on '
        '$invoiceNumber, so there is nothing to pay back. The ${_rs(askedPkr)} '
        'it showed as paid was never posted, or its receipt was voided.';
  }
  if (total < money2(askedPkr)) {
    return '${_rs(total)} was paid back, not ${_rs(askedPkr)}: the other '
        '${_rs(money2(askedPkr - total))} that $invoiceNumber showed as paid '
        'is not in the ledger (never posted, or voided). Paid back: '
        '${refundSharesWords(plan)}.';
  }
  if (total > money2(askedPkr)) {
    return '${_rs(total)} was paid back, more than the ${_rs(askedPkr)} '
        '$invoiceNumber showed as paid: that is what its receipts hold in the '
        'ledger. Paid back: ${refundSharesWords(plan)}.';
  }
  return plan.length == 1 ? '' : 'Paid back: ${refundSharesWords(plan)}.';
}

/// Why a cancellation stops when the invoice went to another account after
/// the question, or the request for approval, was made.
String cancelMovedText(InvoiceDoc now) =>
    '${now.number} is on ${now.customerName.trim()} now: it was changed after '
    'you opened it. Nothing was changed. Open the invoice again and cancel '
    'it from there.';

/// Why a cancellation stops when the money it would pay back changed in
/// that very moment.
String cancelMoneyMovedText(String invoiceNumber) =>
    'The money received on $invoiceNumber changed just now. Nothing was '
    'changed. Open the invoice again and cancel it once more.';

/// The cash-side account a payment method lands in — the ONE answer
/// for the receipt at mark-paid, the advance at invoicing and the refund
/// at cancellation. The refund used to hard-code Cash in Hand, so a
/// bank-transfer invoice cancelled with a refund left Bank overstated
/// and Cash driven negative by the same amount.
///
/// Online / IBFT and Cheque are bank methods, as the receive window says
/// (lib/features/admin/widgets/entry_shell.dart, kPaymentMethods): choosing
/// either used to move a receipt's money from the bank to the till.
String cashAccountNameFor(String? paymentMethod) =>
    switch ((paymentMethod ?? '').toLowerCase().trim()) {
      'bank' ||
      'bank transfer' ||
      'transfer' ||
      'card' ||
      'cheque' ||
      'check' ||
      'online / ibft' ||
      'online/ibft' ||
      'online' ||
      'ibft' =>
        'Bank Account',
      _ => 'Cash in Hand',
    };

/// Whether [paymentMethod] puts money in the till rather than a bank.
bool isCashMethod(String? paymentMethod) =>
    cashAccountNameFor(paymentMethod) != 'Bank Account';
