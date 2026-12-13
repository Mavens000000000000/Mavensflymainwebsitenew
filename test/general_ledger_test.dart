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
}
