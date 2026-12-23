// The services of an invoice in the two entry windows (a voucher, a line of
// a statement). On a phone the title stood beside the sum in a strip of 60
// to 96 px: "Hotel", "Sample", "Towers" … one word under the other. There it
// has the whole width and the sum stands under it; on a laptop both keep
// their places. Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showVoucherDetail;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/widgets/admin_responsive.dart'
    show consoleLook;

import 'support/shots.dart' show loadConsoleFonts;

const _agent =
    Party(id: 'a1', name: 'Sample Agency', type: 'agent', code: 'AG-0001');

const _title = 'Hotel · Sample Towers Makkah, Makkah · Quad · Breakfast · '
    '10 Jan 2027 to 15 Jan 2027 · 3 rooms · 120 persons × 5 nights '
    '(per person per night)';

final _invoice = InvoiceDoc(
  id: 'i1',
  number: 'MF-INV-B2B-0001',
  partyType: 'b2b',
  customerName: 'Sample Agency',
  phone: '',
  email: '',
  dept: 'hotels',
  agentId: 'a1',
  items: const [InvoiceItem(title: _title, qty: 600, unitPkr: 1500)],
  createdAt: DateTime(2026, 12, 20),
);

final _sale = FinTxn(
  id: 't1',
  voucher: VoucherType.sale,
  date: DateTime(2026, 12, 20),
  debitAccountId: kAccountsReceivableId,
  creditAccountId: 'sales_hotels',
  amountPkr: 900000,
  partyId: 'a1',
  refNo: 'MF-INV-B2B-0001',
  description: 'Invoice MF-INV-B2B-0001',
);

Future<void> _pump(WidgetTester t, Size size, double letters) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@example.test',
          name: 'Sample CEO',
          department: Department.superAdmin))),
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => Stream.value([_sale])),
      finAccountsProvider.overrideWith((ref) => Stream.value(const [])),
      partiesProvider.overrideWith((ref) => Stream.value(const [_agent])),
      invoicesProvider.overrideWith((ref) => Stream.value([_invoice])),
      docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(letters)),
          child: Theme(data: consoleLook(context), child: child!)),
      home: Scaffold(
        body: Column(children: [
          Builder(
              builder: (context) => TextButton(
                  onPressed: () => showVoucherDetail(context, _sale),
                  child: const Text('voucher'))),
          const Expanded(child: StatementBody(fixedParty: _agent)),
        ]),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(loadConsoleFonts);

  final doors = <String, Future<void> Function(WidgetTester)>{
    'voucher-detail-dialog': (t) => t.tap(find.text('voucher')),
    'statement-entry-dialog': (t) async {
      final row =
          find.byKey(const ValueKey('statement-open-MF-INV-B2B-0001'));
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(row);
    },
  };
  for (final MapEntry(key: window, value: open) in doors.entries) {
    for (final (size, letters) in const [
      (Size(390, 844), 1.0),
      (Size(360, 640), 1.0),
      (Size(390, 844), 1.3),
      (Size(1366, 900), 1.0),
    ]) {
      final phone = size.width < 600;
      testWidgets('$window at ${size.width.toInt()}, letters $letters',
          (t) async {
        await _pump(t, size, letters);
        await open(t);
        await t.pumpAndSettle();
        final box = find.byKey(ValueKey(window));
        expect(box, findsOneWidget);
        final title = find.descendant(of: box, matching: find.text(_title));
        final sum = find.descendant(
            of: box, matching: find.textContaining('600 × Rs 1,500'));
        await t.ensureVisible(title);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final a = t.getRect(title), b = t.getRect(sum);
        if (phone) {
          expect(b.top, greaterThanOrEqualTo(a.bottom - 0.5),
              reason: 'the sum stands under the title');
          expect(a.width, greaterThan(size.width * 0.7),
              reason: 'the title has the width of the window');
          expect(b.right, lessThanOrEqualTo(size.width));
        } else {
          expect(b.left, greaterThanOrEqualTo(a.right - 0.5),
              reason: 'on a laptop the sum stands beside the title');
        }
      });
    }
  }
}
