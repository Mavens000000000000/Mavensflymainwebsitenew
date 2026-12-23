// Agent Statements: the whole posted history, whatever the balance.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';

final _now = DateTime.now();

FinTxn _sale(String id, DateTime on, int pkr,
        {bool approved = true, bool voided = false}) =>
    FinTxn(
        id: id,
        voucher: VoucherType.sale,
        date: on,
        debitAccountId: 'ar_agents',
        creditAccountId: 'sales_visas',
        amountPkr: pkr,
        partyId: 'a1',
        dept: 'visas',
        refNo: id,
        description: 'sale $id',
        approved: approved,
        voided: voided);

FinTxn _receipt(String id, DateTime on, int pkr, {bool voided = false}) =>
    FinTxn(
        id: id,
        voucher: VoucherType.receipt,
        date: on,
        debitAccountId: kCashId,
        creditAccountId: 'ar_agents',
        amountPkr: pkr,
        partyId: 'a1',
        refNo: id,
        description: 'receipt $id',
        voided: voided);

const _agent = Party(id: 'a1', name: 'Zero Travels', type: 'agent');
const _new = Party(id: 'a2', name: 'New Travels', type: 'agent');

Future<void> _pump(WidgetTester t, List<FinTxn> txns,
    {Size size = const Size(1500, 1000)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@x.com', name: 'CEO', department: Department.superAdmin))),
      finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      partiesProvider.overrideWith((ref) => Stream.value(const [_agent, _new])),
      invoicesProvider.overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: const MaterialApp(
        home: Scaffold(body: PartyStatementsScreen(type: 'agent'))),
  ));
  await t.pumpAndSettle();
}

Future<void> _choose(WidgetTester t, String preset) async {
  await t.tap(find.byKey(const ValueKey('statement-preset-all')).hitTestable());
  await t.pumpAndSettle();
  await t.tap(find.text(kStatementPresets[preset]!).last);
  await t.pumpAndSettle();
}

Future<void> _pick(WidgetTester t, String name) async {
  await t.tap(find.byKey(const ValueKey('statement-party')));
  await t.pumpAndSettle();
  await t.tap(find.text(name).last);
  await t.pumpAndSettle();
}

void main() {
  final lastYear = DateTime(_now.year - 1, 3, 10);
  final txns = [
    _sale('INV-OLD', lastYear, 60000),
    _receipt('RV-OLD', lastYear.add(const Duration(days: 20)), 60000),
    _sale('INV-DRAFT', lastYear, 999, approved: false),
    _sale('INV-VOID', lastYear, 888, voided: true),
    // A receipt voided after Release 3: the statement reads the ledger's
    // voided lines already and leaves it out, balance untouched (P15).
    _receipt('RV-VOID', lastYear.add(const Duration(days: 25)), 777,
        voided: true),
  ];

  test('the presets are whole calendar periods', () {
    final n = DateTime(2026, 12, 18);
    expect(statementPresetRange('all', n), isNull);
    expect(statementPresetRange('custom', n), isNull);
    expect(statementPresetRange('lastMonth', n),
        DateTimeRange(start: DateTime(2026, 11), end: DateTime(2026, 11, 30)));
    expect(statementPresetRange('lastYear', n),
        DateTimeRange(start: DateTime(2025), end: DateTime(2025, 12, 31)));
    expect(statementPresetRange('m3', n)!.start, DateTime(2026, 10));
    expect(statementPresetRange('year', n)!.start, DateTime(2026));
    // January: the previous month is December of the year before.
    expect(statementPresetRange('lastMonth', DateTime(2026, 1, 5)),
        DateTimeRange(start: DateTime(2025, 12), end: DateTime(2025, 12, 31)));
  });

  testWidgets('a nil balance still shows every posted entry, and only those',
      (t) async {
    await _pump(t, txns);
    await _pick(t, 'Zero Travels');
    expect(find.text('INV-OLD'), findsWidgets);
    expect(find.text('RV-OLD'), findsWidgets);
    expect(find.text('INV-DRAFT'), findsNothing);
    expect(find.text('INV-VOID'), findsNothing);
    expect(find.text('RV-VOID'), findsNothing);
    expect(find.textContaining('(all time)'), findsOneWidget);
  });

  testWidgets('a period with nothing in it says so, with the balance '
      'brought forward', (t) async {
    await _pump(t, [txns.first]);
    await _pick(t, 'Zero Travels');
    await _choose(t, 'month');
    expect(find.text('INV-OLD'), findsNothing);
    expect(find.text('No transactions in this period'), findsOneWidget);
    // Opening and closing both carry last year's unpaid sale.
    expect(find.text('Rs 60,000'), findsNWidgets(2));
    await t.tap(find.byKey(const ValueKey('statement-reset')));
    await t.pumpAndSettle();
    expect(find.text('INV-OLD'), findsWidgets);
  });

  testWidgets('an agent with no entries is told so', (t) async {
    await _pump(t, txns);
    await _pick(t, 'New Travels');
    expect(find.text('No transactions yet'), findsOneWidget);
  });

  testWidgets('fits a phone', (t) async {
    await _pump(t, txns, size: const Size(390, 844));
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('statement-apply')), findsOneWidget);
  });
}
