// Two numbers that disagreed with the numbers beside them.
//
// ── SALES TODAY ────────────────────────────────────────────────────────
//
// The dashboard's Accounts Pulse filtered on voucher type and date only,
// bypassing `isLiveTxn` — the single definition of "counts toward
// balances and reports". So cancelling a PKR 250,000 Umrah invoice voids
// its sale voucher, the P&L and Sales by Department drop it, and the
// tile went on reading Rs 250,000 — beside Outstanding and Bank & cash,
// which both filter properly, under a comment promising the numbers
// agree.
//
// ── AGING vs CLOSING ───────────────────────────────────────────────────
//
// The two halves of one statement used two different period ends. Lines
// and closing stop at `range.end + 1 day`; the aging strip was handed
// the bare `range.end`, and showDateRangePicker returns MIDNIGHT. A
// payment timestamped any time on the closing day was therefore in the
// lines and absent from the buckets — a statement printing "Closing
// balance Rs 0" beside an aging strip showing the same customer 80,000
// overdue, on one page, handed to that customer.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';

final today0 = DateTime(2026, 8, 21);

FinTxn txn({
  VoucherType voucher = VoucherType.sale,
  int amount = 250000,
  DateTime? date,
  bool voided = false,
  bool approved = true,
  String? partyId,
  String debit = 'ar',
  String credit = 'sales_umrah',
}) =>
    FinTxn(
      voucher: voucher,
      date: date ?? DateTime(2026, 8, 21, 11),
      debitAccountId: debit,
      creditAccountId: credit,
      amountPkr: amount,
      partyId: partyId,
      voided: voided,
      approved: approved,
      refNo: 'MF-INV-1',
    );

/// The dashboard tile, as the screen now computes it.
num sumToday(List<FinTxn> txns, VoucherType t) {
  final today1 = today0.add(const Duration(days: 1));
  return txns
      .where((x) =>
          x.voucher == t &&
          isLiveTxn(x) &&
          !x.date.isBefore(today0) &&
          x.date.isBefore(today1))
      .fold<num>(0, (s, x) => s + x.amountPkr);
}

void main() {
  group('Sales today counts what the rest of the screen counts', () {
    test('an ordinary sale is counted', () {
      expect(sumToday([txn()], VoucherType.sale), 250000);
    });

    test('a VOIDED voucher is not — cancelling an invoice must move '
        'this tile too', () {
      expect(sumToday([txn(voided: true)], VoucherType.sale), 0);
    });

    test('nor an UNAPPROVED one — a posting-only sub-user must not '
        'move the owner\'s headline figure', () {
      expect(sumToday([txn(approved: false)], VoucherType.sale), 0);
    });

    test('a FUTURE-dated voucher is not counted in today', () {
      // With no upper bound this was counted in "today" every day
      // until its own date finally arrived.
      expect(
          sumToday([txn(date: DateTime(2026, 9, 1))], VoucherType.sale), 0);
    });

    test('nor yesterday\'s', () {
      expect(
          sumToday([txn(date: DateTime(2026, 8, 20, 23, 59))],
              VoucherType.sale),
          0);
    });

    test('midnight today counts; one millisecond before does not', () {
      expect(sumToday([txn(date: today0)], VoucherType.sale), 250000);
      expect(
          sumToday([
            txn(date: today0.subtract(const Duration(milliseconds: 1)))
          ], VoucherType.sale),
          0);
    });

    test('the tile agrees with salesByPeriod, which is the point', () {
      final txns = [
        txn(),
        txn(voided: true),
        txn(approved: false),
      ];
      final byPeriod = salesByPeriod(
          txns, today0, today0.add(const Duration(days: 1)));
      final periodTotal =
          byPeriod.fold<num>(0, (s, b) => s + b.amount);
      expect(sumToday(txns, VoucherType.sale), periodTotal,
          reason: 'two tiles on one screen disagreeing is the defect');
    });
  });

  group('the aging strip ends where the statement ends', () {
    final party = Party(id: 'p1', name: 'Ayesha Khan');

    // An 80,000 charge from July, settled in full at 15:00 on 31 Aug.
    final txns = [
      txn(
          amount: 80000,
          date: DateTime(2026, 7, 5),
          partyId: 'p1',
          debit: 'ar',
          credit: 'sales_visas'),
      txn(
          voucher: VoucherType.receipt,
          amount: 80000,
          date: DateTime(2026, 8, 31, 15),
          partyId: 'p1',
          debit: 'cash',
          credit: 'ar'),
    ];

    test('a payment on the closing DAY is inside the buckets', () {
      // The picker returns midnight, so `range.end` alone cut the
      // payment out and aged the customer as still owing.
      final rangeEnd = DateTime(2026, 8, 31).add(const Duration(days: 1));
      final aging = partyAging(party, txns,
          rangeEnd.subtract(const Duration(milliseconds: 1)));
      final total = aging.fold<num>(0, (s, b) => s + b);
      expect(total, 0,
          reason: 'the customer owes nothing, and the closing balance '
              'on the same page says so');
    });

    test('and the old cut is what produced the contradiction', () {
      final aging = partyAging(party, txns, DateTime(2026, 8, 31));
      final total = aging.fold<num>(0, (s, b) => s + b);
      expect(total, 80000,
          reason: 'this is the number that used to print beside '
              '"Closing balance Rs 0"');
    });

    test('a payment AFTER the period still does not count — the cut '
        'is tightened, not removed', () {
      final rangeEnd = DateTime(2026, 8, 30).add(const Duration(days: 1));
      final aging = partyAging(party, txns,
          rangeEnd.subtract(const Duration(milliseconds: 1)));
      final total = aging.fold<num>(0, (s, b) => s + b);
      expect(total, 80000,
          reason: 'an August-30 statement must not show a payment made '
              'on the 31st');
    });
  });
}
