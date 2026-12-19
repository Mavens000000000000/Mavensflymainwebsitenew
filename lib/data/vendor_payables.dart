/// What is owed to a vendor, bill by bill, and how a payment is shared
/// over the bills it settles.
///
/// A bill is a Vendor Bill voucher on the vendor's account. A payment
/// share is a Payment voucher that names its bill (`billId`). Payments
/// posted before shares existed name no bill: they are counted against
/// the oldest bills first, and nothing stored is changed.
library;

import '../core/utils/format.dart';
import 'finance_providers.dart';
import 'invoice_costs.dart';
import 'models/finance_models.dart';

class VendorPayable {
  const VendorPayable({
    required this.bill,
    required this.paid,
    required this.earlier,
    required this.shares,
    this.pending = 0,
  });
  final FinTxn bill;

  /// Paid so far, in the bill's own currency (rupees on a rupee bill):
  /// posted payments only, as the vendor's balance counts them.
  final num paid;

  /// The part of [paid] that comes from payments naming no bill.
  final num earlier;

  /// Paid by payments still awaiting approval, in the bill's currency.
  /// Not paid yet (the books do not count them), but not to be paid a
  /// second time either.
  final num pending;

  /// The payments that name this bill, oldest first.
  final List<FinTxn> shares;

  bool get foreign => bill.currency != 'PKR' && bill.amountFx > 0;
  String get currency => foreign ? bill.currency : 'PKR';

  /// The bill's amount in its own currency.
  num get total => foreign ? bill.amountFx : bill.amountPkr;
  num get outstanding => money2(total - paid) < 0 ? 0 : money2(total - paid);
  bool get settled => outstanding <= 0;

  /// What may still be paid: the outstanding less what is awaiting
  /// approval.
  num get payable =>
      money2(outstanding - pending) < 0 ? 0 : money2(outstanding - pending);

  /// What is still owed in rupees, at the rate the bill was booked at.
  num get outstandingPkr =>
      foreign ? money2(outstanding * bill.fxRate) : outstanding;

  /// The sale invoice this bill is the cost of; '' on a bill with none.
  String get invoiceNumber {
    final at = bill.refNo.lastIndexOf('-COST-');
    return at > 0 ? bill.refNo.substring(0, at) : '';
  }

  String get service => kCostServices[bill.dept] ?? (bill.dept ?? '');
}

/// Every standing bill of [vendorId] with what has been paid on it,
/// oldest first. Settled bills are included: filter on `settled`.
List<VendorPayable> vendorPayables(List<FinTxn> txns, String vendorId) {
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV'))
        t.refNo,
  };
  final bills = [
    for (final t in txns)
      if (t.voucher == VoucherType.bill &&
          !t.voided &&
          t.partyId == vendorId &&
          !reversed.contains(costReversalRef(t.refNo)))
        t,
  ]..sort((a, b) => a.date.compareTo(b.date));
  // A payment debits the payable: the general account, or the vendor
  // sub-head the party sync files it under (ap_vendors, or the vendor's
  // own). Matching 'ap' alone lost every payment once it was re-filed,
  // and a paid bill was offered for payment again.
  final payments = [
    for (final t in txns)
      if (t.voucher == VoucherType.payment &&
          !t.voided &&
          t.partyId == vendorId &&
          // The server re-files a payment from 'ap' to the vendor's own
          // sub-head (ap_vendors, ap_…) within seconds; it still pays
          // the bill.
          isPayableControl(t.debitAccountId))
        t,
  ]..sort((a, b) => a.date.compareTo(b.date));
  final ids = {for (final b in bills) b.id};
  // Rupees paid with no bill named (or naming one no longer standing):
  // posted, and awaiting approval.
  num looseOf(bool live) => payments
      .where((p) => isLiveTxn(p) == live && !ids.contains(p.billId))
      .fold<num>(0, (s, p) => s + p.amountPkr);
  var loose = looseOf(true);
  var loosePending = looseOf(false);
  final out = <VendorPayable>[];
  for (final b in bills) {
    final foreign = b.currency != 'PKR' && b.amountFx > 0;
    final shares = [
      for (final p in payments)
        if (p.billId == b.id && b.id.isNotEmpty) p,
    ];
    num inBill(FinTxn p) => !foreign
        ? p.amountPkr
        : p.currency == b.currency && p.amountFx > 0
            ? p.amountFx
            : p.amountPkr / b.fxRate;
    // Only a posted payment (approved, not voided) pays the bill, as
    // the vendor's balance and the trial balance count it.
    var paid = shares
        .where(isLiveTxn)
        .fold<num>(0, (s, p) => s + inBill(p));
    var pending = shares
        .where((p) => !isLiveTxn(p))
        .fold<num>(0, (s, p) => s + inBill(p));
    final total = foreign ? b.amountFx : b.amountPkr;
    final rate = foreign ? b.fxRate : 1;
    var earlier = 0 as num;
    if (loose > 0 && paid < total) {
      final room = (total - paid) * rate;
      final take = loose < room ? loose : room;
      loose -= take;
      earlier = money2(take / rate);
      paid += earlier;
    }
    if (loosePending > 0 && paid + pending < total) {
      final room = (total - paid - pending) * rate;
      final take = loosePending < room ? loosePending : room;
      loosePending -= take;
      pending += money2(take / rate);
    }
    out.add(VendorPayable(
        bill: b,
        paid: money2(paid),
        earlier: earlier,
        shares: shares,
        pending: money2(pending)));
  }
  return out;
}

/// Shares [amount] over [dues] in order: each takes what it is owed
/// until the money runs out.
List<num> allocateInOrder(num amount, List<num> dues) {
  var left = amount < 0 ? 0 as num : amount;
  return [
    for (final due in dues)
      () {
        final take = left < due ? left : due;
        left = money2(left - take);
        return money2(take);
      }(),
  ];
}

/// Why this allocation may not be posted, or null.
String? allocationProblem(List<({VendorPayable bill, num amount})> shares) {
  final live = shares.where((s) => s.amount > 0).toList();
  if (live.isEmpty) return 'Enter the amount being paid.';
  if ({for (final s in live) s.bill.currency}.length > 1) {
    return 'Bills in different currencies are paid separately.';
  }
  for (final s in live) {
    if (s.bill.settled) {
      return '${s.bill.bill.refNo} is already settled.';
    }
    if (s.bill.payable <= 0) {
      return '${s.bill.bill.refNo} is already being paid: '
          '${s.bill.currency} ${s.bill.pending} is awaiting approval.';
    }
    if (s.amount > s.bill.payable + 0.005) {
      return s.bill.pending > 0
          ? '${s.bill.bill.refNo}: ${s.bill.currency} ${s.amount} is more '
              'than the ${s.bill.currency} ${s.bill.payable} left to pay '
              '(${s.bill.currency} ${s.bill.pending} is awaiting approval).'
          : '${s.bill.bill.refNo}: ${s.bill.currency} ${s.amount} is more '
              'than the ${s.bill.currency} ${s.bill.outstanding} outstanding.';
    }
  }
  return null;
}

/// The vouchers that go with [txn] when it is voided. A vendor payment
/// share takes its own exchange-difference journal with it (the
/// `-FX` entry posted beside it), so the books never keep the exchange
/// loss or gain, and the extra payable, of a payment that was voided.
List<FinTxn> voidsWith(FinTxn txn, List<FinTxn> txns) {
  if (txn.voucher != VoucherType.payment || txn.payGroup.isEmpty) {
    return const [];
  }
  return [
    for (final t in txns)
      if (!t.voided &&
          t.voucher == VoucherType.journal &&
          t.id == '${txn.id}-FX' &&
          t.payGroup == txn.payGroup)
        t,
  ];
}

/// The ledger id of share [n] of payment [group].
String vendorPaymentDocId(String group, int n) => '$group-$n';

/// The vouchers one payment posts: a Payment per bill (Dr payable, Cr
/// cash or bank) and, on a foreign bill paid at another rate, the
/// exchange difference so the bill closes at the rate it was booked at.
List<FinTxn> buildVendorPayment({
  required String group,
  required String vendorId,
  required String vendorName,
  required List<({VendorPayable bill, num amount})> shares,
  required String cashAccountId,
  required DateTime date,
  required String method,
  required String by,
  required bool approved,
  double payRate = 0,
  String reference = '',
  String remarks = '',
}) {
  final out = <FinTxn>[];
  var n = 0;
  for (final s in shares) {
    if (s.amount <= 0) continue;
    n++;
    final b = s.bill;
    final rate = b.foreign ? (payRate > 0 ? payRate : b.bill.fxRate) : 1.0;
    final pkr = b.foreign ? money2(s.amount * rate) : s.amount;
    final after = money2(b.outstanding - s.amount);
    out.add(FinTxn(
      id: vendorPaymentDocId(group, n),
      voucher: VoucherType.payment,
      date: date,
      debitAccountId: kAccountsPayableId,
      creditAccountId: cashAccountId,
      amountPkr: pkr,
      partyId: vendorId,
      dept: b.bill.dept,
      description: [
        'Payment to $vendorName against ${b.bill.refNo}',
        if (b.foreign) '${b.currency} ${s.amount} at ROE $rate',
        after <= 0 ? 'settled' : '${b.currency} $after still outstanding',
        'via $method',
        if (reference.trim().isNotEmpty) 'Ref: ${reference.trim()}',
        if (remarks.trim().isNotEmpty) remarks.trim(),
      ].join(' · '),
      refNo: group,
      currency: b.foreign ? b.currency : 'PKR',
      fxRate: rate,
      amountFx: b.foreign ? s.amount : 0,
      createdBy: by,
      approved: approved,
      billId: b.bill.id,
      payGroup: group,
    ));
    final booked = b.foreign ? money2(s.amount * b.bill.fxRate) : pkr;
    final diff = money2(pkr - booked);
    if (diff != 0) {
      final loss = diff > 0;
      out.add(FinTxn(
        id: '${vendorPaymentDocId(group, n)}-FX',
        voucher: VoucherType.journal,
        date: date,
        debitAccountId: loss ? kFxLossId : kAccountsPayableId,
        creditAccountId: loss ? kAccountsPayableId : kFxGainId,
        amountPkr: diff.abs(),
        partyId: vendorId,
        description: 'Exchange ${loss ? 'loss' : 'gain'} on $group: '
            '${b.currency} ${s.amount} booked at ${b.bill.fxRate}, paid at '
            '$rate (${b.bill.refNo})',
        refNo: '$kFxDiffPrefix$group-$n',
        createdBy: by,
        approved: approved,
        billId: b.bill.id,
        payGroup: group,
      ));
    }
  }
  return out;
}
