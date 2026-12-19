// Bank reconciliation: the figures an accountant agrees a statement on.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/admin_reconcile.dart';

FinTxn _t(String id, VoucherType v, String dr, String cr, int pkr,
        {bool reconciled = false, bool voided = false, bool approved = true}) =>
    FinTxn(
        id: id,
        voucher: v,
        date: DateTime.utc(2026, 12, 1 + int.parse(id)),
        debitAccountId: dr,
        creditAccountId: cr,
        amountPkr: pkr,
        refNo: 'REF-$id',
        description: 'entry $id',
        reconciled: reconciled,
        voided: voided,
        approved: approved);

Future<void> _pump(WidgetTester t, Department dept) async {
  t.view.physicalSize = const Size(1400, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(StaffMember(
          email: 'a@x.com', name: 'A', department: dept, enabled: true))),
      finAccountsProvider.overrideWith((ref) => Stream.value(const [
            FinAccount(
                id: 'bank_mzn',
                name: 'Meezan Bank',
                type: AccountType.asset,
                isCash: true,
                openingPkr: 100000),
            FinAccount(
                id: 'cash', name: 'Cash in hand', type: AccountType.asset, isCash: true),
            FinAccount(id: 'sales', name: 'Sales', type: AccountType.income),
          ])),
      finTxnsProvider.overrideWith((ref) => Stream.value([
            _t('1', VoucherType.receipt, 'bank_mzn', 'ar', 50000, reconciled: true),
            _t('2', VoucherType.payment, 'ap', 'bank_mzn', 20000, reconciled: true),
            _t('3', VoucherType.receipt, 'bank_mzn', 'ar', 7000),
            _t('4', VoucherType.receipt, 'bank_mzn', 'ar', 900000, voided: true),
            _t('5', VoucherType.receipt, 'bank_mzn', 'ar', 800000, approved: false),
            _t('6', VoucherType.receipt, 'cash', 'ar', 3000, reconciled: true),
          ])),
    ],
    child: const MaterialApp(home: Scaffold(body: BankReconcileScreen())),
  ));
  await t.pumpAndSettle();
}

Future<void> _pick(WidgetTester t) async {
  await t.tap(find.text('Cash / bank account'));
  await t.pumpAndSettle();
  expect(find.text('Sales'), findsNothing,
      reason: 'only cash and bank accounts reconcile');
  await t.tap(find.text('Meezan Bank').last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('book, cleared and difference; reconciled at zero', (t) async {
    await _pump(t, Department.superAdmin);
    expect(find.text('Pick a cash or bank account'), findsOneWidget);
    await _pick(t);
    // Opening 100,000 + 50,000 − 20,000 + 7,000; voided and unapproved out.
    expect(find.text('PKR 137,000'), findsOneWidget);
    expect(find.text('entry 4'), findsNothing);
    expect(find.text('entry 5'), findsNothing);
    expect(find.text('entry 6'), findsNothing, reason: 'another account');
    expect(find.byType(CheckboxListTile), findsNWidgets(3));
    expect(find.text('RECONCILED'), findsNothing);

    final field =
        find.widgetWithText(TextField, 'Statement closing balance (PKR)');
    await t.enterText(field, '137,000');
    await t.pumpAndSettle();
    // Cleared is 130,000: entry 3 is not ticked yet.
    expect(find.text('PKR 130,000'), findsOneWidget);
    expect(find.text('PKR 7,000'), findsWidgets);
    expect(find.text('RECONCILED'), findsNothing);

    await t.enterText(field, '130,000');
    await t.pumpAndSettle();
    expect(find.text('RECONCILED'), findsOneWidget);

    await t.enterText(field, '130,000.505');
    await t.pumpAndSettle();
    expect(find.textContaining('as an amount'), findsOneWidget);
    expect(find.text('RECONCILED'), findsNothing);
  });

  testWidgets('ticked entries with paisa reconcile when the difference is '
      'zero to the paisa', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    FinTxn r(String id, num pkr) => FinTxn(
        id: id,
        voucher: VoucherType.receipt,
        date: DateTime.utc(2026, 12, 1 + int.parse(id)),
        debitAccountId: 'bank_ubl',
        creditAccountId: 'ar',
        amountPkr: pkr,
        refNo: 'RV-$id',
        description: 'receipt $id',
        reconciled: true);
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
            email: 'a@x.com', name: 'A', department: Department.superAdmin,
            enabled: true))),
        finAccountsProvider.overrideWith((ref) => Stream.value(const [
              FinAccount(
                  id: 'bank_ubl',
                  name: 'UBL Current',
                  type: AccountType.asset,
                  isCash: true,
                  openingPkr: 180000),
            ])),
        // Their sum as doubles is 391,741.32999999996.
        finTxnsProvider.overrideWith((ref) => Stream.value([
              r('1', 26571.75),
              r('2', 149685.12),
              r('3', 35484.46),
            ])),
      ],
      child: const MaterialApp(home: Scaffold(body: BankReconcileScreen())),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Cash / bank account'));
    await t.pumpAndSettle();
    await t.tap(find.text('UBL Current').last);
    await t.pumpAndSettle();
    await t.enterText(
        find.widgetWithText(TextField, 'Statement closing balance (PKR)'),
        '391,741.33');
    await t.pumpAndSettle();
    expect(find.text('PKR 391,741.33'), findsWidgets);
    expect(find.text('RECONCILED'), findsOneWidget);
  });

  testWidgets('a desk outside Accounts reads it and cannot tick', (t) async {
    await _pump(t, Department.sales);
    await _pick(t);
    expect(find.textContaining('View only'), findsOneWidget);
    final box = t.widget<CheckboxListTile>(find.byType(CheckboxListTile).first);
    expect(box.onChanged, isNull);
  });
}
