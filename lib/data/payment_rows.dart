/// One payment is one line.
///
/// What a customer or an agent hands over once is posted as one ledger entry
/// for each invoice it pays (`recordCombinedPayment`), and what we pay a
/// vendor once as one for each bill. The books of every invoice need that. A
/// person who reconciles needs the opposite: the bank shows one deposit of
/// Rs 200,000 and so does the agent's own paper, never 15,250 and 110,880 and
/// 73,870 (owner, 23 Dec 2026). So every list a person reads shows the payment
/// once, with all of its money, and says inside it which invoices it went on.
///
/// This is for reading only. No entry is changed, none is left out, and the
/// rows come to exactly what the entries come to. Pure functions on [FinTxn],
/// so each case is a test without a database.
library;

import '../core/utils/format.dart' show money2;
import 'models/finance_models.dart';

final _receiptMark = RegExp(r'· Receipt (MF-CRV-[0-9-]+)');

/// The number of the payment [t] is a part of: `MF-CRV-…` for money received
/// (every part says it in its words), `MF-VPV-…` for money paid to a vendor.
/// '' for an entry that is no part of a payment made in one of the two
/// windows, which then stands for itself. The exchange line of a vendor
/// payment is no money paid: it stands for itself too.
String paymentNumberOf(FinTxn t) => switch (t.voucher) {
  VoucherType.receipt => _receiptMark.firstMatch(t.description)?[1] ?? '',
  VoucherType.payment => t.payGroup,
  _ => '',
};

/// The cash or bank account the money of [t] went into or came out of.
String moneyAccountOf(FinTxn t) =>
    t.voucher == VoucherType.receipt ? t.debitAccountId : t.creditAccountId;

/// Two entries with the same key are parts of one payment; '' stands alone.
///
/// More than the number has to agree. A part whose day or bank account was
/// corrected is another deposit on the bank's paper; a part that was voided,
/// or still waits for approval, does not count like the others; and two desks
/// that drew one number in the same second (before 23 Dec 2026) are two
/// payments. An invoice that went to another account took its part of the
/// money along: each account's statement shows its own part ([byParty]), the
/// bank still the one deposit.
String _keyOf(FinTxn t, {required bool byParty}) {
  final number = paymentNumberOf(t);
  if (number.isEmpty) return '';
  final d = t.date.toLocal();
  return [
    number,
    t.voucher.name,
    '${d.year}-${d.month}-${d.day}',
    moneyAccountOf(t),
    t.currency,
    t.createdBy,
    t.voided,
    t.approved,
    if (byParty) t.partyId ?? '',
  ].join('|');
}

/// One line of a list: an entry, or every part of one payment.
class LedgerRow {
  LedgerRow(this.txns) : assert(txns.isNotEmpty);

  /// The parts in the order they were given; one for a plain entry.
  final List<FinTxn> txns;

  FinTxn get first => txns.first;

  /// Whether several entries stand behind this one line.
  bool get isShared => txns.length > 1;

  /// What the line is known by: the payment's number when it has several
  /// parts, else the entry's own.
  String get number => isShared ? paymentNumberOf(first) : first.refNo;

  /// All the money of the payment, as it came.
  num get amountPkr => money2(txns.fold<num>(0, (sum, t) => sum + t.amountPkr));

  /// The same in the currency it came in; 0 for rupees.
  num get amountFx =>
      (txns.fold<num>(0, (sum, t) => sum + t.amountFx) * 10000).round() / 10000;

  /// Ticked against the bank's statement: every part of it is.
  bool get reconciled => txns.every((t) => t.reconciled);
}

/// [txns] as the lines a person reads: the parts of one payment together, at
/// the place of its first part, everything else as it is. [byParty] for the
/// list of one account of ours with a customer, an agent or a vendor; without
/// it for the list of a bank or cash account.
List<LedgerRow> ledgerRows(Iterable<FinTxn> txns, {bool byParty = true}) {
  final rows = <LedgerRow>[];
  final byKey = <String, LedgerRow>{};
  for (final t in txns) {
    final key = _keyOf(t, byParty: byParty);
    final there = key.isEmpty ? null : byKey[key];
    if (there != null) {
      there.txns.add(t);
      continue;
    }
    final row = LedgerRow([t]);
    rows.add(row);
    if (key.isNotEmpty) byKey[key] = row;
  }
  return rows;
}

/// Where a part of a payment went: the invoice (for a vendor the bill), and
/// how much of the payment it took. [number] is '' for the money that stays on
/// the account.
typedef PaymentTag = ({String number, num amountPkr});

/// What [row] was used for, in the order it was shared, an invoice once.
///
/// [invoiceOf] names the invoice of a part (`statementInvoiceNo`). Money on
/// account that was put on invoices since with Excess Amount counts under
/// those invoices, and only what is left of it under "On account".
List<PaymentTag> paymentTags(
  LedgerRow row, {
  required String Function(FinTxn) invoiceOf,
}) {
  final onAccount = <num>[];
  final taken = <String, num>{};
  for (final t in row.txns) {
    var left = money2(t.amountPkr);
    for (final a in t.invoiceAllocations) {
      final part = a.amountPkr < left ? money2(a.amountPkr) : left;
      if (part <= 0 || a.invoiceNumber.isEmpty) continue;
      taken[a.invoiceNumber] = money2((taken[a.invoiceNumber] ?? 0) + part);
      left = money2(left - part);
    }
    if (left <= 0) continue;
    final invoice = t.moneyOnAccount ? '' : invoiceOf(t);
    if (invoice.isEmpty) {
      onAccount.add(left);
    } else {
      taken[invoice] = money2((taken[invoice] ?? 0) + left);
    }
  }
  final rest = money2(onAccount.fold<num>(0, (sum, v) => sum + v));
  return [
    for (final e in taken.entries) (number: e.key, amountPkr: e.value),
    if (rest > 0) (number: '', amountPkr: rest),
  ];
}

/// The words of a payment with several parts, for a person: how it came, its
/// reference and who paid. What its parts say of one invoice alone is left
/// out: the invoices stand in the tags, the whole amount in its own column.
///
/// `Payment received — Al Noor Travels via Bank Transfer · Ref: 554821 · Paid
/// by Kamran`; for a vendor `Payment to Makkah Rooms · via Bank Transfer · …`.
/// In riyals the whole amount at its rate: `SAR 2,000 at 76`.
String paymentWords(LedgerRow row) {
  final parts = row.first.narration.split(' · ');
  if (parts.isEmpty) return '';
  if (row.first.voucher == VoucherType.payment) {
    final to = parts.first.split(' against ').first;
    return [
      to,
      if (row.first.isForeign) _inCurrency(row),
      ...parts.skip(1).where((p) => !_ofOneBill.hasMatch(p)),
    ].join(' · ');
  }
  final dash = parts.first.indexOf(' — ');
  final who = dash < 0 ? '' : parts.first.substring(dash);
  return [
    'Payment received$who',
    if (row.first.isForeign) _inCurrency(row),
    ...parts.skip(1).where((p) => !_ofOneShare.hasMatch(p)),
  ].join(' · ');
}

String _inCurrency(LedgerRow row) =>
    '${row.first.currency} ${_plain(row.amountFx)} at ${row.first.fxRate}';

/// What only one share says: its part in riyals, and the number of the whole
/// payment, which the line carries in its own column.
final _ofOneShare = RegExp(r'^(?:[A-Z]{3} [\d.,]+ at [\d.]+|Receipt MF-CRV-)');

/// What only one bill's part says: its riyals, and what is left of that bill.
final _ofOneBill = RegExp(
  r'^(?:[A-Z]{3} [\d.,]+ at ROE [\d.]+|settled|.* still outstanding)$',
);

/// 2000 and not 2000.0; 26.5 stays.
String _plain(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
