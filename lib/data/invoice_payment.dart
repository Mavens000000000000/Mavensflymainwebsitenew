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
/// figure AFTER this instalment, which makes it deterministic: a
/// retry of the same instalment (voucher posted, invoice not yet
/// updated) comes to the same reference and re-syncs instead of
/// doubling.
///
/// ── WHEN TWO PAYMENTS COME TO THE SAME FIGURE ────────────────────────
///
/// Paid can also go DOWN: money taken off with Excess Amount, a receipt
/// voided or corrected, a lower Paid typed in the editor. A later
/// payment then comes to a figure an earlier receipt already has, and
/// posted under that number it would replace the earlier receipt: money
/// received, and no trace of it. So a number that is taken is followed
/// by `-2`, `-3` … and only a payment that stopped half-way takes its
/// own number again ([receiptNumberFor]).
library;

import 'dart:math' show min;

import 'package:intl/intl.dart' show DateFormat;

import '../core/utils/format.dart';
import 'models/cms_models.dart' show InvoiceDoc, StaffMember;
import 'models/finance_models.dart' show FinTxn, VoucherType;
import 'models/permissions.dart' show kPermCatalog, staffCan;

/// The receipt number (and voucher reference) for one instalment:
/// the invoice's RCP number, suffixed with the cumulative paid
/// figure after this payment. `MF-INV-260821-000001` paid to 65,000
/// so far › `MF-RCP-260821-000001-P65000`.
String instalmentReceiptNumber(String invoiceNumber, num paidAfterPkr) =>
    '${invoiceNumber.replaceFirst('INV', 'RCP')}-P$paidAfterPkr';

/// The one line a receipt for money on account prints.
const kOnAccountLine = 'Payment on account (advance)';

/// The reference prefix every instalment voucher of one invoice
/// shares — what a save ranges over (`ownMoneyOf`, and the same by query
/// in the repository) so an invoice re-save counts instalment cash as
/// settled and never re-posts it as an advance.
String instalmentRefPrefix(String invoiceNumber) =>
    '${invoiceNumber.replaceFirst('INV', 'RCP')}-P';

/// The invoice a receipt was issued against, read from the receipt's own
/// number: `MF-RCP-260821-000001-P65000-2` was received on
/// `MF-INV-260821-000001`, and so was the riyal settle receipt
/// `MF-RCP-260821-000001-F1` (functions/fx-ledger.js numbers them `-F<n>`;
/// Release 3 reads them back here too, the one place for the guess).
String invoiceNumberFromReceipt(String receiptNumber) => receiptNumber
    .replaceFirst('RCP', 'INV')
    .replaceAll(RegExp(r'-[PF][\d.]+(-\d+)?$'), '');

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

/// What goes when [receipt] is deleted, for the question before it. The
/// invoice is named: what it shows as paid changes too.
///
/// [invoice] is the receipt's invoice when the window has it. Of a
/// cancelled invoice the money was paid back, and the refund stays: the
/// question says what the account then shows (the deletion itself is
/// refused while the refund stands, [refundedReceiptText]).
String receiptDeleteWords(InvoiceDoc receipt, {InvoiceDoc? invoice}) {
  final on = receipt.relatedNumber ?? '';
  if (invoice != null && invoice.status == 'cancelled') {
    return 'This is permanent. The receipt and its entry in the ledger are '
        'removed together. ${invoice.number} was cancelled and the '
        'Rs ${money(receipt.paidPkr)} it received was paid back; that refund '
        'stays in the books, so the account of ${receipt.customerName.trim()} '
        'would then show Rs ${money(receipt.paidPkr)} owed for money that was '
        'received and paid back.';
  }
  return 'This is permanent. The receipt and its entry in the ledger are '
      'removed together'
      '${receipt.moneyOnAccount ? ', and the money is off the account.' : ', and its amount comes off what ${on.isEmpty ? 'its invoice' : on} '
          'shows as paid.'}';
}

/// Why a receipt of a cancelled invoice is neither deleted nor changed in
/// its amount or its money account while the refund of that cancellation
/// stands: [paidBackPkr] was paid back on [on] by the entry [entry]. For a
/// receipt whose money was applied to the invoice with Excess Amount,
/// [whole] is false: only that share of it was paid back. A void says so with
/// [notDone].
String refundedReceiptText({
  required String invoiceNumber,
  required num paidBackPkr,
  required DateTime on,
  required String entry,
  bool whole = true,
  bool delete = true,
  String notDone = '',
}) =>
    '${notDone.isNotEmpty ? notDone : delete ? 'Not deleted' : 'Not corrected'}: '
    '$invoiceNumber was '
    'cancelled and ${whole ? 'this ' : ''}Rs ${money(paidBackPkr)}'
    '${whole ? '' : ' of this receipt'} was paid back on '
    '${DateFormat('d MMM yyyy').format(on.toLocal())} (entry $entry). Money '
    'that was paid back stays in the books.';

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
    return 'That would make Rs ${money(paidAfter)} received on an invoice '
        'of Rs ${money(totalPkr)}.';
  }
  return null;
}

/// The one sentence for a month the CEO has closed, after what was not done
/// ([notDone], "Not voided"): the same words on every screen, before the
/// database refuses the write. That refusal read as a missing permission.
String closedMonthText(String notDone, String month) =>
    '$notDone: $month is closed. Ask the CEO to reopen the month.';

/// [error] from [paymentAmountError] with "Nothing was posted." after it,
/// unless it says so already. Said twice, it read as two faults.
String andNothingPosted(String error) {
  final said = error.toLowerCase();
  return said.contains('nothing was posted') ||
          said.contains('no payment was recorded')
      ? error
      : '$error Nothing was posted.';
}

/// The number of the receipt that settles an invoice: the plain
/// `…RCP…` one, unless a receipt already holds it.
String receiptNumberForSettling(String invoiceNumber, num totalPkr,
        {required bool plainTaken}) =>
    plainTaken
        ? instalmentReceiptNumber(invoiceNumber, totalPkr)
        : invoiceNumber.replaceFirst('INV', 'RCP');

/// One receipt number of an invoice, as the books hold it.
class HeldReceipt {
  const HeldReceipt(
    this.number, {
    this.amountPkr,
    this.voided = false,
    this.ours = true,
    this.documented = true,
    this.same = false,
  });

  final String number;

  /// What its live entry stands at in the ledger; null when there is none.
  final num? amountPkr;

  /// An entry under this number was voided.
  final bool voided;

  /// Its entry is this invoice's, not one of another invoice that carries
  /// the same number.
  final bool ours;

  /// Its receipt document is there. It is written together with the
  /// invoice's Paid, so an entry without one stopped half-way. (An earlier
  /// version wrote the document first and Paid after it.)
  final bool documented;

  /// Its details are the ones being recorded now ([samePayment]).
  final bool same;

  /// Whether it is a live receipt of [amount] on this invoice.
  bool holds(num amount) => !voided && ours && amountPkr == amount;
}

/// 1 for [base] itself, 2 for `[base]-2` and so on; null for a number of
/// another run.
int? _placeIn(String base, String number) {
  if (number == base) return 1;
  if (!number.startsWith('$base-')) return null;
  return int.tryParse(number.substring(base.length + 1));
}

/// The last one taken of [base], `[base]-2`, `[base]-3` …; null when all
/// of them are free.
HeldReceipt? lastReceiptOf(String base, Iterable<HeldReceipt> held) {
  HeldReceipt? last;
  var place = 0;
  for (final r in held) {
    final at = _placeIn(base, r.number);
    if (at == null || at <= place) continue;
    last = r;
    place = at;
  }
  return last;
}

/// Whether [number] is the number of the payment [payment], or the `-2`,
/// `-3` … that another desk's payment of the same second took after it.
bool isNumberOfPayment(String number, String payment) =>
    _placeIn(payment, number) != null;

/// The other receipts of the payment [receipt] is a part of, among [all]. One
/// payment that is shared over invoices and the account has a receipt for each
/// part, all under one number. [voided]: the numbers whose entry the ledger
/// has as voided; money that is gone is no part any more.
///
/// The screens hold the newest papers only. Who can read the [ledger] gives it
/// too: a part whose paper is not in [all] is then written from its entry, so
/// that the parts always come to the whole payment.
///
/// With [gone] it is the other way round: the parts that were voided, for the
/// paper of a payment that was voided.
List<InvoiceDoc> otherPartsOf(InvoiceDoc receipt, Iterable<InvoiceDoc> all,
    {Set<String> voided = const {},
    Iterable<FinTxn> ledger = const [],
    bool gone = false}) {
  final payment = receipt.receiptGroup;
  if (receipt.kind != 'receipt' || payment.isEmpty) return const [];
  final entries = {
    for (final t in ledger)
      if (t.voucher == VoucherType.receipt &&
          t.createdBy == receipt.createdBy &&
          t.description.contains(payment) &&
          saysPartOf(t.description, payment))
        t.refNo: t,
  };
  final papers = {
    for (final d in all)
      if (d.kind == 'receipt' &&
          d.receiptGroup == payment &&
          d.createdBy == receipt.createdBy)
        d.number: d,
  };
  return [
    for (final d in [
      ...papers.values,
      for (final t in entries.values)
        if (!papers.containsKey(t.refNo)) _paperOfEntry(t, receipt),
    ])
      if (d.number != receipt.number &&
          (d.status == 'cancelled' ||
                  voided.contains(d.number) ||
                  (entries[d.number]?.voided ?? false)) ==
              gone)
        d,
  ]..sort((a, b) => a.againstText.compareTo(b.againstText));
}

/// The receipt of the entry [t], a part of the same payment as [like], written
/// from the entry: what is the same on every part of a payment is taken from
/// [like].
InvoiceDoc _paperOfEntry(FinTxn t, InvoiceDoc like) => InvoiceDoc(
      number: t.refNo,
      kind: 'receipt',
      partyType: like.partyType,
      agentId: like.agentId,
      customerName: like.customerName,
      agencyName: like.agencyName,
      phone: like.phone,
      email: like.email,
      dept: t.dept ?? like.dept,
      items: const [],
      currency: t.currency,
      fxRate: t.isForeign ? '${t.fxRate}' : '',
      totalFx: t.isForeign ? t.amountFx : 0,
      paidPkr: t.amountPkr,
      status: t.voided ? 'cancelled' : 'paid',
      notes: like.notes,
      payerName: like.payerName,
      receiptGroup: like.receiptGroup,
      onAccount: t.onAccount,
      offInvoice: t.offInvoice,
      createdBy: t.createdBy,
      createdAt: t.createdAt,
      paidAt: t.date,
      paymentMethod: like.paymentMethod,
      relatedNumber:
          t.moneyOnAccount ? null : invoiceNumberFromReceipt(t.refNo),
    );

/// Said wherever one receipt of a payment is shown, corrected or deleted while
/// the payment has [others]: this is a part, how much the whole was, and where
/// the rest of it stands. The part that stays on the account has the number of
/// the whole payment, and looked like all of it. '' for a receipt that is a
/// whole payment. [then]: what becomes of the rest here. A void takes the
/// whole payment and names every part itself (lib/data/ledger_entry.dart).
String partOfPaymentText(InvoiceDoc receipt, List<InvoiceDoc> others,
    {String then = ''}) {
  if (others.isEmpty) return '';
  final rest = others.fold<num>(0, (s, r) => s + r.paidPkr);
  return 'Part of one payment of Rs ${money(receipt.paidPkr + rest)} (receipt '
      '${paymentNumberOf([receipt, ...others])}). The other '
      'Rs ${money(rest)} is ${partsStandText(others)}$then.';
}

/// The same for a receipt that was voided, with the parts [gone] together with
/// it: the paper it opens says VOID for the whole payment. [stands] is what of
/// the payment still counts, where a part was voided by itself (before 24
/// December 2026). '' for a receipt that is a whole payment.
String voidPartOfPaymentText(InvoiceDoc receipt, List<InvoiceDoc> gone,
    {List<InvoiceDoc> stands = const []}) {
  if (gone.isEmpty && stands.isEmpty) return '';
  final all = [receipt, ...gone, ...stands];
  num sum(List<InvoiceDoc> of) => of.fold<num>(0, (s, r) => s + r.paidPkr);
  return 'Was part of one payment of Rs ${money(sum(all))} (receipt '
      '${paymentNumberOf(all)})'
      '${stands.isEmpty ? ', which is void.' : '. Rs ${money(sum(stands))} of it '
          'still stands ${partsStandText(stands)}.'}';
}

/// Where the parts of a payment stand: `on MF-INV-…-0001 and MF-INV-…-0002`,
/// `on account`, or both.
String partsStandText(List<InvoiceDoc> parts) {
  final on = [
    for (final r in parts)
      if (!r.moneyOnAccount) r.relatedNumber ?? '',
  ];
  return [
    if (on.length == 1) 'on ${on.single}',
    if (on.length > 1)
      'on ${on.sublist(0, on.length - 1).join(', ')} and ${on.last}',
    if (parts.any((r) => r.moneyOnAccount)) 'on account',
  ].join(' and ');
}

/// The number on the paper of a payment, of all its [parts]: the payment's
/// own, or that of its part on account when another desk's payment of the
/// same moment holds the first.
String paymentNumberOf(List<InvoiceDoc> parts) =>
    parts.where((r) => r.onAccount).firstOrNull?.number ??
    parts.first.receiptGroup;

/// Whether the words of a ledger entry say that it is a part of the payment
/// [payment]: its whole number, not that of the neighbour's payment beside it
/// (`Receipt MF-CRV-…-2` is not a part of `MF-CRV-…`).
bool saysPartOf(String description, String payment) =>
    RegExp('Receipt ${RegExp.escape(payment)}(?![0-9-])').hasMatch(description);

/// The number a payment goes under, all of its parts: [payment], made from the
/// second it was asked in, or the next free `-2`, `-3` … when somebody else's
/// payment has that one. [taken] is every number the books hold, of an entry,
/// live or voided, or of a receipt.
String freePaymentNumber(String payment, Iterable<String> taken) {
  final places = {for (final n in taken) ?_placeIn(payment, n)};
  var at = 1;
  while (places.contains(at)) {
    at++;
  }
  return at == 1 ? payment : '$payment-$at';
}

/// How a payment stands to the number it is given ([receiptNumberFor]).
enum ReceiptNumberUse {
  /// Nobody holds the number: the payment is posted under it.
  free,

  /// The ledger holds this payment under it already. It stopped half-way
  /// and is finished, not posted a second time.
  again,

  /// The ledger holds a receipt under it that Paid does not count, with
  /// other details. It may be this payment, or another one: nothing may
  /// be posted until Paid is put right.
  unclear,
}

/// The number a payment of [amountPkr] is posted under.
///
/// [wanted] is what its number should be, in the order to try; [held] is
/// every number of this invoice that is taken, by an entry in the ledger,
/// live or voided, or by a receipt document.
///
/// A number that is taken belongs to another payment, and this one takes
/// the next free `-2`, `-3` … A voided number is never used again. The one
/// exception is a payment that stopped after its entry was posted and is
/// recorded once more: it must finish under its own number and must not be
/// posted twice. It is told from another payment by three signs:
///
///  * the same amount;
///  * no receipt document yet. (An earlier version could leave one and
///    not raise Paid: that is looked at only under the very number this
///    payment comes to);
///  * the invoice's own figures. [uncountedPkr] is what the ledger holds
///    for the invoice (its live receipts, its advance and the money applied
///    with Excess Amount) less its Paid: a payment that stopped half-way is
///    the money Paid does not count yet, and 0 says that all of it is
///    counted. It is asked for only when there is something to decide.
Future<({String number, ReceiptNumberUse use})> receiptNumberFor({
  required List<String> wanted,
  required List<HeldReceipt> held,
  required num amountPkr,
  required Future<num> Function() uncountedPkr,
}) async {
  final here = [for (final w in wanted) ?lastReceiptOf(w, held)];
  final elsewhere = [
    for (final r in held)
      if (!here.contains(r) && !r.documented) r,
  ];
  if ([...here, ...elsewhere].any((r) => r.holds(amountPkr))) {
    final uncounted = money2(await uncountedPkr());
    // A receipt voided by hand used to leave its money in Paid, which can
    // hide what Paid does not count: there 0 proves nothing.
    final counted = uncounted == 0 && !held.any((r) => r.voided);
    for (final r in here) {
      if (!r.documented && r.holds(amountPkr) && !counted) {
        return (number: r.number, use: ReceiptNumberUse.again);
      }
    }
    for (final r in elsewhere) {
      if (r.holds(amountPkr) && uncounted >= amountPkr) {
        return (number: r.number, use: ReceiptNumberUse.again);
      }
    }
    for (final r in here) {
      if (r.documented && r.holds(amountPkr) && uncounted == amountPkr) {
        return (
          number: r.number,
          use: r.same ? ReceiptNumberUse.again : ReceiptNumberUse.unclear,
        );
      }
    }
  }
  for (final w in wanted) {
    if (lastReceiptOf(w, held) == null) {
      return (number: w, use: ReceiptNumberUse.free);
    }
  }
  final base = wanted.last;
  final last = lastReceiptOf(base, held)!;
  return (
    number: '$base-${_placeIn(base, last.number)! + 1}',
    use: ReceiptNumberUse.free,
  );
}

/// Whether two receipts are for one and the same payment, their amounts
/// aside: the same method, day, payer, currency, reference and remarks.
/// The number of a combined receipt is not compared; whether there is one
/// is.
bool samePayment(InvoiceDoc a, InvoiceDoc b) {
  String notes(InvoiceDoc d) =>
      d.notes.replaceFirst(RegExp(r'^Combined receipt \S+( · )?'), '');

  return (a.paymentMethod ?? '') == (b.paymentMethod ?? '') &&
      _dayOf(a.paidAt) == _dayOf(b.paidAt) &&
      a.payerName == b.payerName &&
      a.currency == b.currency &&
      a.totalFx == b.totalFx &&
      a.receiptGroup.isEmpty == b.receiptGroup.isEmpty &&
      notes(a) == notes(b);
}

/// The day money was received, to compare; '' when it is not known.
String _dayOf(DateTime? at) {
  final d = at?.toLocal();
  return d == null ? '' : '${d.year}-${d.month}-${d.day}';
}

/// Why a payment stopped when its number turned out to be voided.
String voidedReceiptText(String number) =>
    '$number is a voided receipt, so nothing was posted. Open the invoice '
    'again and record the payment once more.';

/// Why a payment stopped when somebody else's took its number at the same
/// moment.
String takenReceiptText(String number) =>
    'Number $number was taken by another payment a moment ago, so nothing '
    'was posted. Open the invoice again and record the payment once more.';

/// Why a payment is not recorded from a copy of the invoice that is older
/// than its Paid. A [combined] payment is typed in a window that is still
/// open, and part of it may be posted from an earlier press.
String paidMovedText(String invoiceNumber, num opened, num now,
        {bool combined = false}) =>
    'Paid on $invoiceNumber changed after the payment window was opened '
    '(Rs ${money(opened)} then, Rs ${money(now)} now), for example by Excess '
    'Amount, Take off or another payment. '
    '${combined ? 'Nothing was posted this time. Close this window, open it '
        'again and post only what is not posted yet.' : 'Nothing was posted. '
        'Open the invoice again and record the payment once more.'}';

/// Why nothing more is posted for now: [receipt], with everything that is
/// typed, is on the invoice already. After an answer that never came it is this
/// very payment; money that came in once more is the clerk's to say, and [way]
/// is how.
String alreadyOnInvoiceText(InvoiceDoc receipt, {required String way}) {
  final ref = referenceInNotes(receipt.notes);
  final on = receipt.relatedNumber ?? '';
  return 'Rs ${money(receipt.paidPkr)} '
      '${ref.isEmpty ? 'by ${receipt.paymentMethod ?? ''}' : 'with reference $ref'} '
      'is already on ${on.isEmpty ? 'this invoice' : on} (receipt '
      '${receipt.number}). Nothing was posted this time. $way';
}

/// Why a payment waits on an invoice whose Paid does not count the receipt
/// [number]: whoever records it is the only one who knows whether this is
/// that payment.
String uncountedReceiptText(
        String number, num amountPkr, String invoiceNumber, num paidPkr) =>
    'Receipt $number of Rs ${money(amountPkr)} is in the ledger, but Paid on '
    '$invoiceNumber does not count it, so nothing was posted. Put that right '
    'first: if that money came in, set Paid on the invoice to '
    'Rs ${money(paidPkr + amountPkr)}; if it did not, void that receipt. '
    'Then, if this is another payment, record it.';

/// Why a combined payment stops at an invoice that has its share already,
/// from an earlier press, when what is typed now is not the same: another
/// amount, day, method, account, reference or payer.
String shareAlreadyPostedText(
        String invoiceNumber, String receiptNumber, num postedPkr) =>
    'Rs ${money(postedPkr)} is already posted on $invoiceNumber (receipt '
    '$receiptNumber) from the last time Post was pressed, and what is typed '
    'now differs from it. Nothing was posted this time. Close this window, '
    'open it again and post only what is still missing.';

/// Why the part of a payment that stays on the account is not posted once
/// more: the same login has posted it under this number, and what is typed
/// now is not the same.
String onAccountPostedText(String name, String number, num postedPkr) =>
    'Rs ${money(postedPkr)} is already posted on account of $name (receipt '
    '$number) from the last time Post was pressed, and what is typed now '
    'differs from it. Nothing was posted this time. Close this window, open '
    'it again and post only what is still missing.';

/// Why a payment on account stopped when its receipt was voided since the
/// last press.
String voidedOnAccountText(String number) =>
    '$number is a voided receipt. Nothing was posted. Close this window, '
    'open it again and record the payment once more.';

/// Why nothing is posted on an account that is not there any more.
String accountGoneText(String name) =>
    'The account of $name was deleted. Nothing was posted. Close this '
    'window, open it again and choose the account.';

/// Why a payment with a part on account is not posted when its invoices stand
/// on several accounts, each said as `MF-INV-… is on the account of …`
/// ([stands]): what stays on account goes on one of them only.
String severalAccountsText(List<String> stands) =>
    'These invoices are on different accounts: ${stands.join(', ')}. What '
    'stays on account can go on one account only. Nothing was posted. Tick '
    'the invoices of one account, and record the money of the other one by '
    'itself.';

/// Where a payment went, for the bell and the log: `over 2 invoices`, `on
/// account`, or `over 1 invoice and on account`.
String paymentWentText(int invoices, {bool onAccount = false}) => [
      if (invoices > 0) 'over $invoices invoice${invoices == 1 ? '' : 's'}',
      if (onAccount) 'on account',
    ].join(' and ');

/// What the bell says of a payment: `Gill Travel · PKR 80000 via Cash on
/// account`, and of one that counts only once somebody approves it, that it
/// waits for that.
String paymentBellText(String who, num pkr, String method,
        {String went = '', bool waits = false}) =>
    '$who · PKR $pkr via $method${went.isEmpty ? '' : ' $went'}'
    '${waits ? ' · waits for approval' : ''}';

/// Why [me] cannot take a payment here, or null: posting to the ledger is one
/// right, making and seeing receipts another, and the database refuses the
/// step that needs both as a whole. Said before anything is written, with the
/// way that needs no receipt.
///
/// [onInvoices]: a part of it is for an invoice, whose Paid changes with it.
/// That is a third right, which money kept on the account does not need.
String? noReceiptRightText(StaffMember me, {bool onInvoices = false}) {
  String tick(String perm) {
    final [module, action] = perm.split('.');
    return kPermCatalog
        .firstWhere((m) => m.id == module)
        .actions
        .firstWhere((a) => a.$1 == action)
        .$2;
  }

  for (final perm in const ['invoices.create', 'invoices.view']) {
    if (staffCan(me, perm)) continue;
    return 'A payment here makes a receipt, and your login has no tick for '
        '"${tick(perm)}". Post the money under Vouchers › New Voucher › '
        'Customer Receipt, or ask the CEO for the tick.';
  }
  if (onInvoices && !staffCan(me, 'invoices.edit')) {
    return 'Your login has no tick for "${tick('invoices.edit')}", so it '
        'cannot pay an invoice. Nothing was posted. Press Keep all on account '
        'to post the money on the account, or ask the CEO for the tick.';
  }
  return null;
}

/// `Rs 60,000`, `Rs 30,000 on account`, or `Rs 90,000 (Rs 30,000 of it on
/// account)`: [leftPkr] of a payment, of which [onAccountPkr] is on no
/// invoice.
String partOnAccount(num leftPkr, num onAccountPkr) {
  final left = 'Rs ${money(leftPkr)}';
  return onAccountPkr <= 0
      ? left
      : onAccountPkr == leftPkr
          ? '$left on account'
          : '$left (Rs ${money(onAccountPkr)} of it on account)';
}

/// Why a combined payment stopped, in amounts: what of it is in the ledger,
/// what is not, and that the same press carries on. [why] is what went
/// wrong at [atInvoice], or, with none, at the part that stays on the
/// account.
String combinedStoppedText(
    {required List<({String invoiceNumber, num amountPkr})> posted,
    required num leftPkr,
    required String atInvoice,
    required String why}) {
  final on = [for (final p in posted) p.invoiceNumber];
  final done = posted.fold<num>(0, (s, p) => s + p.amountPkr);
  return '${posted.isEmpty ? '' : 'Rs ${money(done)} is posted on '
      '${on.length == 1 ? on.single : '${on.sublist(0, on.length - 1).join(', ')} and ${on.last}'}. '}'
      '${partOnAccount(leftPkr, atInvoice.isEmpty ? leftPkr : 0)} is not '
      'posted yet: $why${atInvoice.isEmpty ? '' : ' at $atInvoice'}. Press '
      'Post payment again; what is posted is not posted twice.';
}

/// Asked before the window of a payment that stopped half-way is closed:
/// what stays in the ledger, and what is left to record, [onAccountPkr] of it
/// on no invoice. [unanswered]: the line broke, and the rest may be posted.
String leaveHalfPostedText(
    {required String group,
    required List<InvoiceDoc> posted,
    required num receivedPkr,
    num onAccountPkr = 0,
    bool unanswered = false}) {
  if (posted.isEmpty) {
    return 'The Rs ${money(receivedPkr)} is not posted yet. Record it again '
        'later.';
  }
  final done = posted.fold<num>(0, (s, r) => s + r.paidPkr);
  final leftPkr = money2(receivedPkr - done);
  return 'Rs ${money(done)} is posted on '
      '${[for (final r in posted) r.relatedNumber ?? ''].join(', ')} '
      '(receipt $group) and stays there. '
      '${unanswered ? 'It is not known whether '
          '${partOnAccount(leftPkr, onAccountPkr)} was posted: the '
          'connection failed. Look on the account first, and record it later '
          'only when it is not there.' : '${partOnAccount(leftPkr, onAccountPkr)} is not posted yet: record '
          'only that Rs ${money(leftPkr)} later, not the whole '
          'Rs ${money(receivedPkr)}.'}';
}

/// The receipts among [receipts] that look like the payment about to be
/// posted: the same [reference], or without one the same method and day.
List<InvoiceDoc> receiptsLike(Iterable<InvoiceDoc> receipts,
    {required String reference,
    required String method,
    required DateTime paidAt}) {
  final ref = reference.trim();
  bool same(InvoiceDoc r) {
    final notes = r.notes.split(' · ');
    return ref.isEmpty
        ? r.paymentMethod == method &&
            _dayOf(r.paidAt) == _dayOf(paidAt) &&
            !notes.any((n) => n.startsWith('Ref: '))
        : notes.contains('Ref: $ref');
  }

  return [
    for (final r in receipts)
      if (same(r)) r,
  ];
}

/// The money received in [entries] that has no receipt among the ones numbered
/// [papers], as [receiptsLike] reads a receipt: a voucher typed in Vouchers
/// has none, and its words say how it came and its reference.
List<InvoiceDoc> receiptsWithoutPaper(
        Iterable<FinTxn> entries, Set<String> papers,
        {String customerName = ''}) =>
    [
      for (final t in entries)
        if (!t.voided && !papers.contains(t.refNo))
          InvoiceDoc(
            number: t.refNo,
            kind: 'receipt',
            customerName: customerName,
            phone: '',
            dept: '',
            items: const [],
            paidPkr: t.amountPkr,
            paidAt: t.date,
            onAccount: (t.invoiceId ?? '').isEmpty,
            relatedNumber: (t.invoiceId ?? '').isEmpty
                ? null
                : invoiceNumberFromReceipt(t.refNo),
            notes: [
              for (final said in t.description.split(' · '))
                if (said.startsWith('Ref: ')) said,
            ].join(' · '),
            paymentMethod: [
              for (final said in t.description.split(' · '))
                if (said.startsWith('via ')) said.substring(4),
            ].firstOrNull,
          ),
    ];

/// Said in the question before a payment is posted, when [like] of the same
/// account are posted already: part of it may be in the ledger from a
/// window that was closed half-way.
String alreadyPostedText(List<InvoiceDoc> like,
    {required String reference, required String method}) {
  String receipts(Iterable<InvoiceDoc> of) {
    final numbers = {
      for (final r in of) r.receiptGroup.isEmpty ? r.number : r.receiptGroup,
    };
    return 'receipt ${numbers.join(', ')}';
  }

  // A receipt that stayed with the account as money on account when its
  // invoice went to another account is on no invoice: it is named by the
  // account it is on, and the way to put it on an invoice.
  bool onAccount(InvoiceDoc r) =>
      r.moneyOnAccount || (r.relatedNumber ?? '').isEmpty;
  final onInvoices = [
    for (final r in like)
      if (!onAccount(r)) r,
  ];
  final left = [
    for (final r in like)
      if (onAccount(r)) r,
  ];
  final where = [
    if (onInvoices.isNotEmpty)
      'posted on ${[for (final r in onInvoices) r.relatedNumber].join(', ')} '
          '(${receipts(onInvoices)})',
    if (left.isNotEmpty)
      'on the account of ${left.first.customerName.trim()} '
          '(${receipts(left)})',
  ].join(' and ');
  return 'Rs ${money(like.fold<num>(0, (s, r) => s + r.paidPkr))} '
      '${reference.trim().isEmpty ? 'received by $method on the same day' : 'with reference ${reference.trim()}'} '
      'is already $where. If it is part of this payment, go back and post '
      'only what is not posted yet.'
      '${left.isEmpty ? '' : ' Use Excess Amount to put the money on account on an invoice.'}';
}

/// Why nothing more is posted under a combined receipt: what the books hold
/// under its number already, on the invoices [heldOn] and [onAccount], and
/// what is sent now come to more than was received.
String combinedTooMuchText(
        {required String group,
        required num heldPkr,
        required List<String> heldOn,
        bool onAccount = false,
        required num sentPkr,
        required num receivedPkr}) =>
    'Rs ${money(heldPkr)} of receipt $group is already posted '
    '${[
      if (heldOn.isNotEmpty) 'on ${heldOn.join(', ')}',
      if (onAccount) 'on account',
    ].join(' and ')}. With the Rs ${money(sentPkr)} sent now it would '
    'be more than the Rs ${money(receivedPkr)} received, so nothing was '
    'posted this time. Close this window, open it again and post only what '
    'is not posted yet.';

// ── What a corrected receipt says ─────────────────────────────────────────

const _refMark = 'Ref: ';

/// `SAR 500 at 76`: the riyals or dollars a payment came in, at the rate it
/// was taken at.
final _inCurrency = RegExp(r'\b([A-Z]{3}) [\d.,]+(?= at [\d.]+$)');

/// The words of a payment in the ledger after its receipt was corrected:
/// paid another way, under another [reference], in another amount of its
/// currency ([amountFx]).
///
/// The rest stays as the payment wrote it. The words used to be written
/// afresh from those three, and the combined receipt, who paid and the
/// riyals were gone from the statement, which reads them here.
///
/// [name] is the name the payment was written under (the invoice's, as it
/// stands in [words]): the method is the word after `— <name> via`, so a
/// name that holds " via " or " · " itself keeps its middle. Without the
/// name, the method is taken as the last " via " of the first part that has
/// one. [oldReference] is the reference the receipt carried; given, exactly
/// that is cut, with every " · " it holds, and nothing else that begins with
/// "Ref:". Without it the first part that begins so is taken for it.
String correctedPaymentWords(String words,
    {required String method,
    required String reference,
    num? amountFx,
    String name = '',
    String? oldReference}) {
  var text = words.startsWith('AUTO · ') ? words.substring(7) : words;
  if (text == 'AUTO') text = '';
  // The part the method stands in; the reference and who paid come after it.
  var head = 0;
  final under = name.trim();
  final mark = under.isEmpty ? -1 : text.indexOf(' — $under via ');
  if (method.isEmpty) {
    // A receipt whose method was never recorded keeps its words as they are.
    if (mark >= 0) head = text.substring(0, mark).split(' · ').length - 1;
  } else if (mark >= 0) {
    final start = mark + ' — $under via '.length;
    final end = _methodEnd(text, start);
    text = '${text.substring(0, start)}$method${text.substring(end)}';
    head = text.substring(0, start).split(' · ').length - 1;
  } else {
    // `Payment MF-INV-… — name via Cash`, and from the server `… via Cash:
    // SAR 400 received at 76, …`.
    final parts = text.split(' · ');
    final how = parts.indexWhere((p) => p.contains(' via '));
    if (how < 0) {
      parts.first = '${parts.first} via $method';
    } else {
      final said = parts[how];
      final via = said.lastIndexOf(' via ');
      parts[how] = '${said.substring(0, via)} via $method'
          '${said.substring(_methodEnd(said, via + 5))}';
      head = how;
    }
    text = parts.join(' · ');
  }
  final parts = text.split(' · ');
  if (amountFx != null) {
    for (final (i, p) in parts.indexed) {
      parts[i] = withAmountFx(p, amountFx);
    }
  }
  _cutReference(parts, oldReference, from: head);
  if (reference.isNotEmpty) {
    var at = parts.length;
    for (var i = head; i < parts.length; i++) {
      if (parts[i].startsWith('Paid by ') || parts[i].startsWith('was on ')) {
        at = i;
        break;
      }
    }
    parts.insert(at, '$_refMark$reference');
  }
  return [
    for (final p in parts)
      if (p.isNotEmpty) p,
  ].join(' · ');
}

/// Where the method that starts at [from] in [text] ends: at the next
/// " · " or ": ", else at the end.
int _methodEnd(String text, int from) {
  final ends = [text.indexOf(' · ', from), text.indexOf(': ', from)]
      .where((i) => i >= 0);
  return ends.isEmpty ? text.length : ends.reduce(min);
}

/// Takes the reference out of [parts], from the part [from] on: exactly
/// [old] when it is known (empty: there is none to take out), else the first
/// part that begins with "Ref: ". Where it stood, or -1.
int _cutReference(List<String> parts, String? old, {int from = 0}) {
  if (old == null) {
    for (var i = from; i < parts.length; i++) {
      if (parts[i].startsWith(_refMark)) {
        parts.removeAt(i);
        return i;
      }
    }
    return -1;
  }
  if (old.isEmpty) return -1;
  final said = '$_refMark$old'.split(' · ');
  for (var i = from; i + said.length <= parts.length; i++) {
    if (parts.sublist(i, i + said.length).join(' · ') == said.join(' · ')) {
      parts.removeRange(i, i + said.length);
      return i;
    }
  }
  return -1;
}

/// The bank or cheque reference the ledger words of a payment say, or ''.
/// It stands after the method, before who paid; a reference that holds
/// " · " is read whole.
String referenceInWords(String description) {
  final parts = description.split(' · ');
  var how = parts.indexWhere((p) => p.contains(' via '));
  if (how < 0) how = 0;
  for (var i = how; i < parts.length; i++) {
    if (!parts[i].startsWith(_refMark)) continue;
    final rest = <String>[parts[i].substring(_refMark.length)];
    for (var j = i + 1; j < parts.length; j++) {
      if (parts[j].startsWith('Paid by ') || parts[j].startsWith('was on ')) {
        break;
      }
      rest.add(parts[j]);
    }
    return rest.join(' · ');
  }
  return '';
}

/// [text] with [amountFx] in the place of the riyals or dollars at its end
/// (`Payment against MF-INV-…: SAR 500 at 76`); unchanged when it says none.
String withAmountFx(String text, num amountFx) =>
    text.replaceFirstMapped(_inCurrency, (m) => '${m[1]} $amountFx');

/// The bank or cheque reference a receipt's notes say, or ''.
String referenceInNotes(String notes) {
  // The notes are written as [Combined receipt] · [Ref] · [Paid by] ·
  // [remarks]: a part that begins with "Ref:" after who paid is a remark.
  for (final p in notes.split(' · ')) {
    if (p.startsWith('Paid by: ')) break;
    if (p.startsWith(_refMark)) return p.substring(_refMark.length);
  }
  return '';
}

/// [notes] with [reference] in place of the one they say. The combined
/// receipt, who paid and the remarks beside it stay.
///
/// [oldReference] is the reference the receipt carried; given, exactly that
/// is taken out, and a remark that begins with "Ref:" stays. Without it the
/// first part that begins so is taken for the reference.
String notesWithReference(String notes, String reference,
    {String? oldReference}) {
  final parts = [
    for (final p in notes.split(' · '))
      if (p.isNotEmpty) p,
  ];
  var at = _cutReference(parts, oldReference);
  if (at < 0) {
    at = parts.isNotEmpty && parts.first.startsWith('Combined receipt ')
        ? 1
        : 0;
  }
  if (reference.isNotEmpty) parts.insert(at, '$_refMark$reference');
  return parts.join(' · ');
}

/// [amountPkr] in a currency at [rate]: to two decimals, as money is
/// counted out, or to four where two no longer come to [amountPkr]. An entry
/// must agree with itself to a rupee, and half a cent is worth more.
num amountInCurrency(num amountPkr, num rate) {
  final fx = money2(amountPkr / rate);
  return (fx * rate - amountPkr).abs() < 1
      ? fx
      : (amountPkr / rate * 10000).round() / 10000;
}

/// Whether a receipt's ledger [entry] was cleared at the rate of its
/// invoice (a riyal invoice paid in riyals, functions/fx-ledger.js): the
/// exchange difference beside it was worked out from its amount.
bool isSettledAtInvoiceRate(Map<String, dynamic> entry) =>
    entry['rateSource'] == 'invoice' && '${entry['currency'] ?? ''}' != 'PKR';

/// Why the amount of such a receipt cannot be corrected.
String settledAmountText(String receipt, String currency) =>
    '$receipt was received in $currency and cleared at the rate of the '
    'invoice, with an exchange difference posted beside it, so its amount '
    'cannot be corrected. Ask the CEO to delete it, then record the payment '
    'again. The method, the date and the reference can be corrected here.';

// ── A correction window and what it was opened on ──────────────────────

/// What the correction window showed when it was opened: the receipt as it
/// stood then, in the ledger (amount, money account) and on its paper
/// (method, day, reference). A correction saved from a window older than the
/// receipt is refused ([receiptChangedSince]): another desk corrected it in
/// the meantime, and the older window would write that correction over.
typedef ReceiptSeen = ({
  num amountPkr,
  String accountId,
  String method,
  DateTime? paidAt,
  String reference,
});

/// [receipt] as the window found it, standing at [amountPkr] in [accountId].
ReceiptSeen receiptSeen(InvoiceDoc receipt,
        {required num amountPkr, required String accountId}) =>
    (
      amountPkr: amountPkr,
      accountId: accountId,
      method: receipt.paymentMethod ?? '',
      paidAt: receipt.paidAt,
      reference: referenceInNotes(receipt.notes),
    );

/// What a caller that has only the receipt's paper saw: an approval asked
/// before windows said what they saw, or a correction made without the
/// window. The paper's amount stands for the entry's; the money account is
/// not on the paper and is not compared.
ReceiptSeen seenOnPaper(InvoiceDoc receipt) =>
    receiptSeen(receipt, amountPkr: receipt.paidPkr, accountId: '');

/// [seen] as an approval carries it.
Map<String, dynamic> receiptSeenToMap(ReceiptSeen seen) => {
      'amountPkr': seen.amountPkr,
      'accountId': seen.accountId,
      'method': seen.method,
      'paidAt': seen.paidAt?.toUtc().toIso8601String(),
      'reference': seen.reference,
    };

/// The other way; null for an approval asked before windows said what they
/// saw.
ReceiptSeen? receiptSeenFromMap(Object? m) {
  if (m is! Map) return null;
  return (
    amountPkr: (m['amountPkr'] as num?) ?? 0,
    accountId: '${m['accountId'] ?? ''}',
    method: '${m['method'] ?? ''}',
    paidAt: DateTime.tryParse('${m['paidAt'] ?? ''}'),
    reference: '${m['reference'] ?? ''}',
  );
}

/// Why a correction from a window opened on [seen] is refused now that the
/// receipt stands at [amountPkr] in [accountId] and its paper says [method],
/// [paidAt] and [notes]; null while the receipt is still what the window
/// showed.
///
/// [paperAmountPkr] is what the paper says now. An earlier version could
/// leave a correction half done, the entry changed and the paper not; a
/// window that saw the paper's amount is not refused for that, and the
/// correction then brings the paper in line with the entry.
String? receiptChangedSince(ReceiptSeen seen,
    {required num amountPkr,
    required String accountId,
    required String method,
    required DateTime? paidAt,
    required String notes,
    num? paperAmountPkr}) {
  final saw = money2(seen.amountPkr);
  final same = (saw == money2(amountPkr) ||
          (paperAmountPkr != null && saw == money2(paperAmountPkr))) &&
      (seen.accountId.isEmpty ||
          accountId.isEmpty ||
          seen.accountId == accountId) &&
      seen.method == method &&
      sameMoment(seen.paidAt, paidAt) &&
      seen.reference == referenceInNotes(notes);
  return same ? null : receiptCorrectedMeanwhileText(amountPkr, method);
}

/// The refusal, with what the receipt stands at now.
String receiptCorrectedMeanwhileText(num amountPkr, String method) =>
    'This receipt was corrected in the meantime (now Rs ${money(amountPkr)}'
    '${method.isEmpty ? '' : ' by $method'}). Nothing was changed. Open it '
    'again.';

/// Whether two moments are one; none and none are.
bool sameMoment(DateTime? a, DateTime? b) => a == null
    ? b == null
    : b != null && a.toUtc().isAtSameMomentAs(b.toUtc());

// ── What the invoice shows after its receipts changed ────────────────────

/// The method and day an invoice shows once a receipt of it was deleted or
/// corrected: those of the latest of [receipts] by the day it was paid (the
/// newer paper when two share a day). Null when no receipt remains.
({String? method, DateTime? paidAt})? latestReceipt(
    Iterable<InvoiceDoc> receipts) {
  InvoiceDoc? latest;
  for (final r in receipts) {
    if (latest == null || _receiptOrder(r, latest) > 0) latest = r;
  }
  return latest == null
      ? null
      : (method: latest.paymentMethod, paidAt: latest.paidAt);
}

/// The day [d] was paid, where it says one: a receipt, or an invoice on which
/// something is paid. A void takes the money off an invoice and leaves the day
/// it had come, and "Paid on 22 Dec 2026" stood beside "Paid PKR 0".
DateTime? paidOnOf(InvoiceDoc d) =>
    d.kind == 'receipt' || d.paidPkr > 0 ? d.paidAt : null;

int _receiptOrder(InvoiceDoc a, InvoiceDoc b) {
  final byDay = _when(a.paidAt, a).compareTo(_when(b.paidAt, b));
  return byDay != 0
      ? byDay
      : _when(a.createdAt, a).compareTo(_when(b.createdAt, b));
}

DateTime _when(DateTime? at, InvoiceDoc r) =>
    at ?? r.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
