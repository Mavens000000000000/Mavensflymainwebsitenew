// General Ledger: the figures come from the posted entries and balance.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';

FinTxn _t(String id, int day, VoucherType v, String dr, String cr, int pkr,
        {bool voided = false, bool approved = true, String ref = ''}) =>
    FinTxn(
        id: id,
        voucher: v,
        date: DateTime.utc(2026, 12, day),
        debitAccountId: dr,
        creditAccountId: cr,
        amountPkr: pkr,
        refNo: ref.isEmpty ? 'REF-$id' : ref,
        description: 'entry $id',
        voided: voided,
        approved: approved);

void main() {
  const accounts = {
    'bank': FinAccount(
        id: 'bank', name: 'Meezan Bank', type: AccountType.asset, isCash: true, openingPkr: 100000),
    'ar': FinAccount(id: 'ar', name: 'Accounts Receivable', type: AccountType.asset),
    'ap': FinAccount(id: 'ap', name: 'Accounts Payable', type: AccountType.liability),
    'sales_visas': FinAccount(id: 'sales_visas', name: 'Visa Revenue', type: AccountType.income),
    'cos_visas': FinAccount(id: 'cos_visas', name: 'Visa Costs', type: AccountType.expense),
  };
  final txns = [
    _t('1', 1, VoucherType.sale, 'ar', 'sales_visas', 90000, ref: 'MF-INV-1'),
    _t('2', 2, VoucherType.bill, 'cos_visas', 'ap', 70000),
    _t('3', 5, VoucherType.receipt, 'bank', 'ar', 50000),
    _t('4', 6, VoucherType.payment, 'ap', 'bank', 30000),
    _t('5', 7, VoucherType.receipt, 'bank', 'ar', 999999, voided: true),
    _t('6', 8, VoucherType.receipt, 'bank', 'ar', 888888, approved: false),
  ];

  test('all accounts: one row per entry, however many sides it has', () {
    final r = buildLedger(txns: txns, accounts: accounts);
    final e = ledgerEntries(r.lines);
    expect(e.map((t) => t.id), ['1', '2', '3', '4']);
    expect(e.fold<num>(0, (s, t) => s + t.amountPkr), r.debit);
  });

  test('an invoice folds its sale, receipts and vendor costs together', () {
    final e = [
      _t('a', 1, VoucherType.sale, 'ar', 'sales_visas', 1, ref: 'MF-INV-20261214-0007'),
      _t('b', 2, VoucherType.journal, 'bank', 'ar', 1, ref: 'JV-1'),
      _t('c', 3, VoucherType.receipt, 'bank', 'ar', 1, ref: 'MF-RCP-20261214-0007-P500'),
      _t('d', 4, VoucherType.bill, 'cos_visas', 'ap', 1, ref: 'MF-INV-20261214-0007-COST-1'),
      _t('e', 5, VoucherType.sale, 'ar', 'sales_visas', 1, ref: 'MF-INV-B2B-20261214-0008'),
      _t('f', 6, VoucherType.sale, 'ar', 'sales_visas', 1, ref: 'MF-INV-261214-723921'),
    ];
    expect([
      for (final g in ledgerGroups(e)) '${g.invoice}=${g.entries.map((t) => t.id).join()}'
    ], [
      'MF-INV-20261214-0007=acd', '=b', 'MF-INV-B2B-20261214-0008=e',
      'MF-INV-261214-723921=f',
    ]);
  });

  test('the chart puts every sub-head under its head, named once', () {
    const head = FinAccount(
        id: 'ar', name: 'Accounts Receivable (Customers)', type: AccountType.asset);
    final tree = accountTree(const [
      FinAccount(id: 'cash', name: 'Cash in Hand', type: AccountType.asset),
      head,
      FinAccount(id: 'ap', name: 'Accounts Payable (Vendors)', type: AccountType.liability),
      FinAccount(id: 'ar_agents', name: 'Receivable - Travel Agents', type: AccountType.asset, parentId: 'ar'),
      FinAccount(id: 'ar_customers', name: 'Receivable - Customers', type: AccountType.asset, parentId: 'ar'),
      FinAccount(id: 'orphan', name: 'Old sub-head', type: AccountType.asset, parentId: 'gone'),
    ]);
    expect([for (final n in tree) '${n.account.id}:${n.depth}:${n.kids}'], [
      'cash:0:0', 'ar:0:2', 'ar_agents:1:0', 'ar_customers:1:0', 'orphan:0:0', 'ap:0:0',
    ]);
    expect(accountHeadName(head, 2), 'Accounts Receivable');
    expect(accountHeadName(head, 0), 'Accounts Receivable (Customers)');
  });

  test('all accounts: a line per side, and debits equal credits', () {
    final r = buildLedger(txns: txns, accounts: accounts);
    expect(r.lines, hasLength(8));
    expect(r.debit, 240000);
    expect(r.credit, r.debit);
    expect(r.closing, isNull);
  });

  test('one account: opening, running and closing balance', () {
    final r = buildLedger(txns: txns, accounts: accounts, accountId: 'bank');
    expect(r.opening, 100000);
    expect([for (final l in r.lines) l.balance], [150000, 120000]);
    expect(r.closing, 120000);
    final ap = buildLedger(txns: txns, accounts: accounts, accountId: 'ap');
    // A liability grows on its credit side.
    expect([for (final l in ap.lines) l.balance], [70000, 40000]);
  });

  test('a date range brings the earlier entries forward as the opening', () {
    final r = buildLedger(
        txns: txns,
        accounts: accounts,
        accountId: 'bank',
        from: DateTime.utc(2026, 12, 6),
        to: DateTime.utc(2026, 12, 31));
    expect(r.opening, 150000);
    expect(r.lines.single.credit, 30000);
    expect(r.closing, 120000);
  });

  test('voided and unapproved entries are listed on request and never move '
      'a balance', () {
    final v = buildLedger(
        txns: txns, accounts: accounts, accountId: 'bank', status: 'Voided');
    expect(v.lines.single.txn.id, '5');
    expect(v.closing, 120000);
    final all =
        buildLedger(txns: txns, accounts: accounts, accountId: 'bank', status: 'All');
    expect(all.lines, hasLength(4));
    expect(all.debit, 50000);
  });

  test('search and ledger-type filters', () {
    expect(
        buildLedger(txns: txns, accounts: accounts, query: 'mf-inv-1').lines,
        hasLength(2));
    final income =
        buildLedger(txns: txns, accounts: accounts, type: AccountType.income);
    expect(income.lines.single.credit, 90000);
    expect(
        buildLedger(txns: txns, accounts: accounts, voucher: VoucherType.bill)
            .lines,
        hasLength(2));
  });

  // Release 3 (P12): two entries of one day keep one order everywhere —
  // the moment of posting, a sale before its receipt, then the id; an
  // entry with no posting moment comes last — whatever order the rows
  // arrived in, so a running balance never flips between two reads.
  test('entries of one day are ordered by the moment of posting, the sale '
      'before its receipt, and the running balance follows', () {
    FinTxn at(String id, VoucherType v, String dr, String cr, int pkr,
            {DateTime? created}) =>
        FinTxn(
            id: id,
            voucher: v,
            date: DateTime.utc(2026, 12, 9),
            debitAccountId: dr,
            creditAccountId: cr,
            amountPkr: pkr,
            refNo: 'REF-$id',
            description: 'entry $id',
            createdAt: created);
    final later = DateTime.utc(2026, 12, 9, 10, 0, 5);
    final earlier = DateTime.utc(2026, 12, 9, 10, 0, 4);
    final day = [
      at('r', VoucherType.receipt, 'bank', 'ar', 20000, created: later),
      at('s', VoucherType.sale, 'ar', 'sales_visas', 50000, created: later),
      at('p', VoucherType.payment, 'ap', 'bank', 5000, created: earlier),
      at('n', VoucherType.bill, 'cos_visas', 'ap', 7000),
    ];
    const order = ['p', 's', 'r', 'n'];
    // All accounts: a line per side, so each entry's id comes twice.
    List<String> ids(List<FinTxn> txns) =>
        [for (final l in buildLedger(txns: txns, accounts: accounts).lines) l.txn.id]
            .toSet()
            .toList();
    expect(ids(day), order);
    expect(ids(day.reversed.toList()), order,
        reason: 'the order the rows arrived in does not matter');
    final bank = buildLedger(txns: day, accounts: accounts, accountId: 'bank');
    expect(bank.lines.map((l) => l.txn.id), ['p', 'r']);
    expect(bank.lines.map((l) => l.balance), [95000, 115000]);
  });
}
