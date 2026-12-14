import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show entryBelongsToAnotherInvoice;
import 'package:mavensfly/features/admin/invoice_duplicates_dialog.dart';

Future<void> _open(WidgetTester t,
    Future<List<Map<String, dynamic>>> Function() load) async {
  t.view.physicalSize = const Size(1400, 1200);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (c) => TextButton(
                  onPressed: () => showInvoiceDuplicates(c, load: load),
                  child: const Text('go'))))));
  await t.tap(find.text('go'));
  await t.pumpAndSettle();
}

void main() {
  test('an entry stamped with another invoice is never re-synced', () {
    expect(entryBelongsToAnotherInvoice({'invoiceId': 'agent1'}, 'retail1'),
        isTrue);
    expect(entryBelongsToAnotherInvoice({'invoiceId': 'retail1'}, 'retail1'),
        isFalse);
    // Entries from before they were stamped, and vouchers that are not
    // an invoice's, behave as they did.
    expect(entryBelongsToAnotherInvoice({}, 'retail1'), isFalse);
    expect(entryBelongsToAnotherInvoice({'invoiceId': 'x'}, null), isFalse);
  });

  testWidgets('a shared number lists its invoices and its ledger entries, '
      'and offers nothing but Close', (t) async {
    await _open(
        t,
        () async => [
              {
                'number': 'MF-INV-20261210-0002',
                'invoices': [
                  {
                    'id': 'r1',
                    'partyType': 'b2c',
                    'customerName': 'Ahmed Raza',
                    'totalPkr': 300000,
                    'status': 'unpaid',
                    'createdAt': '2026-12-10T06:00:00Z',
                    'createdBy': 'sana@example.test',
                    'postingRef': '',
                    'hasSale': false
                  },
                  {
                    'id': 'MF-INV-20261210-0002',
                    'partyType': 'b2b',
                    'customerName': 'Al Noor Travels',
                    'totalPkr': 45000,
                    'status': 'unpaid',
                    'createdAt': '2026-12-10T07:00:00Z',
                    'createdBy': 'nida@example.test',
                    'postingRef': 'MF-PST-20261210-0001',
                    'hasSale': true
                  },
                ],
                'entries': [
                  {
                    'id': 'sale_MF-INV-20261210-0002',
                    'voucher': 'sale',
                    'refNo': 'MF-INV-20261210-0002',
                    'amountPkr': 45000,
                    'date': '2026-12-10T07:00:00Z',
                    'voided': false,
                    'description': 'Invoice — Al Noor Travels',
                    'invoiceId': 'MF-INV-20261210-0002'
                  },
                ],
              },
            ]);
    expect(find.textContaining('1 number is used by more than one invoice'),
        findsOneWidget);
    expect(find.text('MF-INV-20261210-0002 · 2 invoices'), findsOneWidget);
    expect(find.textContaining('Customer: Ahmed Raza'), findsOneWidget);
    expect(find.textContaining('NO sale entry in the ledger'), findsOneWidget);
    expect(find.textContaining('Agent: Al Noor Travels'), findsOneWidget);
    expect(find.textContaining('entry sale_MF-INV-20261210-0002'),
        findsOneWidget);
    // Read-only: one button, and it closes.
    expect(find.byType(TextButton), findsNWidgets(2)); // 'go' + Close
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('no shared numbers says so; a refusal is shown in words',
      (t) async {
    await _open(t, () async => []);
    expect(find.text('No two invoices share a number.'), findsOneWidget);
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    await _open(t, () async => throw StateError('Only Accounts can read this list.'));
    expect(find.text('Only Accounts can read this list.'), findsOneWidget);
  });
}
