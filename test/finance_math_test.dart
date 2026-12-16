import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';

/// Pure accounting-engine tests: no Firebase, no widgets — the same
/// functions that drive every ledger, statement and report.

FinAccount acc(String id, AccountType type,
        {int opening = 0, bool isCash = false, String group = ''}) =>
    FinAccount(
        id: id,
        name: id,
        type: type,
        openingPkr: opening,
        isCash: isCash,
        group: group);

FinTxn txn(
  VoucherType v,
  String debit,
  String credit,
  int amount, {
  DateTime? date,
  String? partyId,
  String? dept,
  bool voided = false,
  bool approved = true,
}) =>
    FinTxn(
      voucher: v,
      date: date ?? DateTime(2026, 7, 1),
      debitAccountId: debit,
      creditAccountId: credit,
      amountPkr: amount,
      partyId: partyId,
      dept: dept,
      voided: voided,
      approved: approved,
    );

void main() {
  final cash = acc(kCashId, AccountType.asset, isCash: true);
  final bank = acc(kBankId, AccountType.asset, isCash: true);
  final ar = acc(kAccountsReceivableId, AccountType.asset);
  final ap = acc(kAccountsPayableId, AccountType.liability);
  final sales = acc('sales_umrah', AccountType.income, group: 'Sales');
  final cos = acc('cos_umrah', AccountType.expense,
      group: 'Cost of Sales');
  final rent =
      acc('rent', AccountType.expense, group: 'Operating Expenses');
  final capital =
      acc('owner_capital', AccountType.equity, opening: 100000);

  group('Account balances', () {
    test('opening balance sits on the natural side', () {
      final c = acc('c', AccountType.asset, opening: 5000);
      expect(accountDisplayBalance(c, const []), 5000);
      final l = acc('l', AccountType.liability, opening: 7000);
      expect(accountDisplayBalance(l, const []), 7000);
    });

    test('debits and credits move the balance correctly', () {
      final txns = [
        txn(VoucherType.receipt, kCashId, kAccountsReceivableId, 1000),
        txn(VoucherType.expense, 'rent', kCashId, 300),
      ];
      expect(accountDisplayBalance(cash, txns), 700);
      expect(accountDisplayBalance(rent, txns), 300);
    });

    test('voided and pending vouchers never count', () {
      final txns = [
        txn(VoucherType.receipt, kCashId, kAccountsReceivableId, 1000,
            voided: true),
        txn(VoucherType.receipt, kCashId, kAccountsReceivableId, 500,
            approved: false),
      ];
      expect(accountDisplayBalance(cash, txns), 0);
    });
  });

  group('Party balances', () {
    const customer = Party(id: 'c1', name: 'Ali', type: 'customer');
    const agent = Party(id: 'a1', name: 'AgencyX', type: 'agent');
    const vendor = Party(id: 'v1', name: 'Saudia', type: 'vendor');

    test('customer: sale raises, receipt settles', () {
      final txns = [
        txn(VoucherType.sale, kAccountsReceivableId, 'sales_umrah',
            90000,
            partyId: 'c1'),
        txn(VoucherType.receipt, kCashId, kAccountsReceivableId, 40000,
            partyId: 'c1'),
      ];
      expect(partyBalance(customer, txns), 50000);
    });

    test('agent behaves as receivable (B2B)', () {
      final txns = [
        txn(VoucherType.sale, kAccountsReceivableId, 'sales_umrah',
            200000,
            partyId: 'a1'),
      ];
      expect(partyBalance(agent, txns), 200000);
      expect(agent.isReceivable, isTrue);
    });

    test('vendor: bill raises what we owe, payment settles', () {
      final txns = [
        txn(VoucherType.bill, 'cos_umrah', kAccountsPayableId, 60000,
            partyId: 'v1'),
        txn(VoucherType.payment, kAccountsPayableId, kBankId, 25000,
            partyId: 'v1'),
      ];
      expect(partyBalance(vendor, txns), 35000);
    });

    test('journal against AR affects the customer', () {
      final txns = [
        txn(VoucherType.journal, kAccountsReceivableId, 'sales_umrah',
            15000,
            partyId: 'c1'),
      ];
      expect(partyBalance(customer, txns), 15000);
    });
  });

  group('FIFO aging', () {
    test('payments settle the oldest charges first', () {
      const customer = Party(id: 'c1', name: 'Ali', type: 'customer');
      final asOf = DateTime(2026, 7, 8);
      final txns = [
        txn(VoucherType.sale, kAccountsReceivableId, 'sales_umrah', 100,
            partyId: 'c1', date: DateTime(2026, 3, 1)), // ~129 days old
        txn(VoucherType.sale, kAccountsReceivableId, 'sales_umrah', 50,
            partyId: 'c1', date: DateTime(2026, 6, 28)), // 10 days old
        txn(VoucherType.receipt, kCashId, kAccountsReceivableId, 80,
            partyId: 'c1', date: DateTime(2026, 7, 1)),
      ];
      final buckets = partyAging(customer, txns, asOf);
      expect(buckets[3], 20); // remainder of the old charge → 90+
      expect(buckets[0], 50); // fresh charge untouched → 0–30
      expect(buckets[1] + buckets[2], 0);
      expect(buckets.fold<num>(0, (a, b) => a + b),
          partyBalance(customer, txns));
    });
  });

  group('Trial balance & balance sheet', () {
    // Opening balances must balance: owner capital 100k (credit) is
    // matched by 100k opening in the bank (debit) — as in real books.
    final bankOpen =
        acc(kBankId, AccountType.asset, opening: 100000, isCash: true);
    final accounts = [cash, bankOpen, ar, ap, sales, cos, rent, capital];
    final txns = [
      // Sell an Umrah package on credit, receive part payment, book
      // the vendor cost, pay rent.
      txn(VoucherType.sale, kAccountsReceivableId, 'sales_umrah', 90000),
      txn(VoucherType.receipt, kBankId, kAccountsReceivableId, 40000),
      txn(VoucherType.bill, 'cos_umrah', kAccountsPayableId, 60000),
      txn(VoucherType.expense, 'rent', kCashId, 5000),
    ];

    test('trial balance always balances', () {
      final rowsData = trialBalance(accounts, txns);
      final dr = rowsData.fold<num>(0, (s, r) => s + r.debit);
      final cr = rowsData.fold<num>(0, (s, r) => s + r.credit);
      expect(dr, cr);
    });

    test('balance sheet equation holds: A = L + E', () {
      final bs = balanceSheet(accounts, txns);
      expect(bs.totalAssets, bs.totalLiabilities + bs.totalEquity);
      // Net profit = 90k sales − 60k COS − 5k rent = 25k.
      expect(bs.retainedProfit, 25000);
    });

    test('P&L: gross and net profit', () {
      final pnl = profitAndLoss(
          accounts, txns, DateTime(2026, 6, 1), DateTime(2026, 8, 1));
      expect(pnl.totalIncome, 90000);
      expect(pnl.totalExpenses, 65000);
      expect(pnl.netProfit, 25000);
    });

    test('P&L respects the date range', () {
      final pnl = profitAndLoss(
          accounts, txns, DateTime(2027, 1, 1), DateTime(2027, 2, 1));
      expect(pnl.netProfit, 0);
    });
  });

  group('Cash book & sales reports', () {
    final accounts = [cash, bank, ar, sales];
    final txns = [
      txn(VoucherType.receipt, kCashId, kAccountsReceivableId, 1000,
          date: DateTime(2026, 7, 2)),
      txn(VoucherType.transfer, kBankId, kCashId, 400,
          date: DateTime(2026, 7, 3)),
      txn(VoucherType.sale, kAccountsReceivableId, 'sales_umrah', 5000,
          date: DateTime(2026, 7, 2), dept: 'umrah'),
      txn(VoucherType.sale, kAccountsReceivableId, 'sales_umrah', 7000,
          date: DateTime(2026, 8, 2), dept: 'tours'),
    ];

    test('cash book records both sides of a transfer', () {
      final book = cashBook(
          accounts, txns, DateTime(2026, 7, 1), DateTime(2026, 7, 31));
      // receipt into cash, transfer out of cash, transfer into bank.
      expect(book.length, 3);
      final net = book.fold<num>(0, (s, r) => s + r.signed);
      expect(net, 1000); // 1000 in, 400 moved cash→bank nets to zero
    });

    test('daily and monthly sales grouping', () {
      final daily = salesByPeriod(
          txns, DateTime(2026, 7, 1), DateTime(2026, 8, 31));
      expect(daily.length, 2);
      final monthly = salesByPeriod(
          txns, DateTime(2026, 7, 1), DateTime(2026, 8, 31),
          byMonth: true);
      expect(monthly.first.period, '2026-07');
      expect(monthly.first.amount, 5000);
    });

    test('sales report department filter', () {
      final umrahOnly = salesByPeriod(
          txns, DateTime(2026, 7, 1), DateTime(2026, 8, 31),
          dept: 'umrah');
      expect(umrahOnly.fold<num>(0, (s, r) => s + r.amount), 5000);
    });
  });

  group('File costing', () {
    test('file margin = sell − Σcosts', () {
      const file = BookingFile(
        fileNo: 'MF-FILE-1',
        customerName: 'Ali',
        sellPkr: 350000,
        costs: [
          CostLine(description: 'Visa', amountPkr: 80000),
          CostLine(description: 'Hotel', amountPkr: 150000),
          CostLine(description: 'Transport', amountPkr: 40000),
        ],
      );
      expect(file.totalCost, 270000);
      expect(file.profit, 80000);
    });
  });

  group('Permissions', () {
    test('admin can everything; sub-user only granted keys', () {
      const admin = FinanceUser(email: 'a@x.com', admin: true);
      expect(admin.can('costing'), isTrue);
      expect(admin.can('void'), isTrue);
      const sub = FinanceUser(
          email: 's@x.com',
          perms: {'view': true, 'post': true});
      expect(sub.can('post'), isTrue);
      expect(sub.can('approve'), isFalse);
      expect(sub.can('costing'), isFalse);
    });
  });
}
