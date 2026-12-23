// The general ledger on a phone, grouped by invoice: a row with a sale, a
// receipt and a cost has five sums. Beside the number they ran up to 321 px
// off the screen, and the number and the customer had no room at all. They
// stand under them there; on a laptop everything is on one line as before.
// Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';

import 'support/console_look.dart';

const _number = 'MF-INV-B2B-20261220-0001';

FinTxn _t(String id, VoucherType v, String dr, String cr, num pkr, String ref,
        {String party = 'a1'}) =>
    FinTxn(
        id: id,
        voucher: v,
        date: DateTime(2026, 12, 20),
        debitAccountId: dr,
        creditAccountId: cr,
        amountPkr: pkr,
        partyId: party,
        refNo: ref,
        description: 'entry $id');

final _txns = [
  _t('1', VoucherType.sale, 'ar_agents', 'sales_hotels', 20041900, _number),
  _t('2', VoucherType.receipt, 'bank', 'ar_agents', 5000000,
      'MF-RCP-B2B-20261220-0001'),
  _t('3', VoucherType.bill, 'cos_hotels', 'ap', 17500000, '$_number-COST-1',
      party: 'v1'),
];

/// What was drawn wrong while [body] ran. The phone rows of the ungrouped
/// view are list tiles on a coloured box: a debug build says that their
/// press shows no ripple, which is not what is looked for here.
Future<List<String>> _faults(Future<void> Function() body) async {
  final faults = <String>[];
  final before = FlutterError.onError;
  FlutterError.onError = (d) {
    final words = '${d.exception}';
    if (!words.startsWith('ListTile background color')) faults.add(words);
  };
  try {
    await body();
  } finally {
    FlutterError.onError = before;
  }
  return faults;
}

Future<void> _grouped(WidgetTester t, Size size, double letters) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = letters;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@example.test',
          name: 'Sample CEO',
          department: Department.superAdmin))),
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => Stream.value(_txns)),
      finAccountsProvider.overrideWith((ref) => Stream.value(const [])),
      invoicesProvider.overrideWith((ref) => Stream.value(const [])),
      partiesProvider.overrideWith((ref) => Stream.value(const [
            Party(id: 'a1', name: 'Sample Agency', type: 'agent'),
            Party(id: 'v1', name: 'Sample Hotel Desk', type: 'vendor'),
          ])),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: MaterialApp(
      theme: AppTheme.console,
      builder: consoleLookBuilder,
      home: const Scaffold(body: GeneralLedgerScreen()),
    ),
  ));
  await t.pumpAndSettle();
  final view = find.byKey(const ValueKey('gl-view-grouped'));
  if (view.evaluate().isNotEmpty) {
    await t.ensureVisible(view);
    await t.pumpAndSettle();
    await t.tap(view);
    await t.pumpAndSettle();
  }
}

void main() {
  for (final (size, letters) in const [
    (Size(390, 844), 1.0),
    (Size(360, 640), 1.0),
    (Size(390, 844), 1.3),
    (Size(360, 640), 1.3),
    (Size(1366, 900), 1.0),
  ]) {
    final phone = size.width < 600;
    testWidgets(
        'a grouped row at ${size.width.toInt()}, letters $letters',
        (t) async {
      final row = find.byKey(const ValueKey('gl-group-$_number'));
      final faults = await _faults(() async {
        await _grouped(t, size, letters);
        await t.scrollUntilVisible(row, 200,
            scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
      });
      expect(faults, isEmpty);
      Finder on(Finder f) => find.descendant(of: row, matching: f);
      final number = on(find.text(_number));
      final top = t.getRect(number);
      final p = t.renderObject<RenderParagraph>(
          find.descendant(of: number, matching: find.byType(RichText)));
      expect(p.didExceedMaxLines, isFalse, reason: 'the number is whole');
      expect(on(find.textContaining('Sample Agency · 3 entries')),
          findsOneWidget);
      for (final (label, sum) in const [
        ('SALE', '20,041,900'),
        ('RECEIVED', '5,000,000'),
        ('BALANCE', '15,041,900'),
        ('VENDOR COST', '17,500,000'),
        ('PROFIT', '2,541,900'),
      ]) {
        final a = t.getRect(on(find.text(label)));
        final b = t.getRect(on(find.textContaining(sum)));
        expect(a.left >= 0 && b.left >= 0, isTrue, reason: label);
        expect(a.right <= size.width && b.right <= size.width, isTrue,
            reason: '$label ends at ${b.right} of ${size.width}');
        expect(a.top, phone ? greaterThan(top.bottom) : lessThan(top.bottom),
            reason: label);
      }
    });
  }
}
