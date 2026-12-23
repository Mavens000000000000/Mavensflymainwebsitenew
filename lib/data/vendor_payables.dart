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
  });
  final FinTxn bill;

  /// Paid so far, in the bill's own currency (rupees on a rupee bill).
  final num paid;

  /// The part of [paid] that comes from payments naming no bill.
  final num earlier;

  /// The payments that name this bill, oldest first.
  final List<FinTxn> shares;

  bool get foreign => bill.currency != 'PKR' && bill.amountFx > 0;
  String get currency => foreign ? bill.currency : 'PKR';

  /// The bill's amount in its own currency.
  num get total => foreign ? bill.amountFx : bill.amountPkr;
  num get outstanding => money2(total - paid) < 0 ? 0 : money2(total - paid);
  bool get settled => outstanding <= 0;

  /// What is still owed in rupees, at the rate the bill was booked at.
  num get outstandingPkr =>
      foreign ? money2(outstanding * bill.fxRate) : outstanding;

  /// The sale invoice this bill is the cost of; '' on a bill with none.
  String get invoiceNumber {
    final at = bill.refNo.lastIndexOf('-COST-');
    return at > 0 ? bill.refNo.substring(0, at) : '';
  }

  /// What was bought, by the cost account it was booked to; the invoice's
  /// department only when the account says nothing.
  String get service =>
      kCostServices[costServiceOf(bill)] ??
      kCostServices[bill.dept] ??
      (bill.dept ?? '');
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
  final payments = [
    for (final t in txns)
      if (t.voucher == VoucherType.payment &&
          !t.voided &&
          t.partyId == vendorId &&
          isPayableControl(t.debitAccountId))
        t,
  ]..sort((a, b) => a.date.compareTo(b.date));
  // Rupees paid with no bill named. Money for a bill that was voided or
  // replaced later stays on the account: it never pays another bill by
  // itself, and the window says so.
  var loose = payments
      .where((p) => p.billId.isEmpty)
      .fold<num>(0, (s, p) => s + p.amountPkr);
  final out = <VendorPayable>[];
  for (final b in bills) {
    final foreign = b.currency != 'PKR' && b.amountFx > 0;
    final shares = [
      for (final p in payments)
        if (p.billId == b.id && b.id.isNotEmpty) p,
    ];
    var paid = shares.fold<num>(
        0,
        (s, p) =>
            s +
            (!foreign
                ? p.amountPkr
                : p.currency == b.currency && p.amountFx > 0
                    ? p.amountFx
                    : p.amountPkr / b.fxRate));
    final total = foreign ? b.amountFx : b.amountPkr;
    var earlier = 0 as num;
    if (loose > 0 && paid < total) {
      final rate = foreign ? b.fxRate : 1;
      final room = (total - paid) * rate;
      final take = loose < room ? loose : room;
      loose -= take;
      earlier = money2(take / rate);
      paid += earlier;
    }
    out.add(VendorPayable(
        bill: b, paid: money2(paid), earlier: earlier, shares: shares));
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
    if (s.amount > s.bill.outstanding + 0.005) {
      return '${s.bill.bill.refNo}: ${s.bill.currency} ${s.amount} is more '
          'than the ${s.bill.currency} ${s.bill.outstanding} outstanding.';
    }
  }
  return null;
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
