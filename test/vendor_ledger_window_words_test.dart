// The Ledger window a tap on a vendor's row opens, with its Excel and PDF
// (headed "Statement of Account" and signed): these go to the vendor, so a
// cost bill reads there as on the vendor's own statement. Its raw note
// carried the traveller's passport and the rate we sell at. The window
// itself is read by our staff: while the bill's invoice is not loaded it
// shows the bill's own text, whole.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

const _desk = Party(id: 'VE-1', name: 'ZZ Test Desk', type: 'vendor');

final _invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-20261222-0001',
  customerName: 'ZZ Test Tours One',
  phone: '',
  dept: 'visas',
  items: const [
    InvoiceItem(
        title: 'Umrah visa · Test Traveller One · Passport ZZ1000001',
        unitPkr: 50050,
        details: [
          ItemDetail('Traveller', 'Test Traveller One'),
          ItemDetail('Passport no.', 'ZZ1000001'),
        ]),
    InvoiceItem(title: 'Visa: Umrah visa - Adult x 2 @ SAR 555', unitPkr: 85470),
  ],
);

FinTxn _bill(int line) => buildCostBill(
    invoice: _invoice,
    n: line + 1,
    vendorId: _desk.id,
    vendorName: _desk.name,
    service: 'visas',
    amountPkr: 36190,
    by: 'zz.accounts@example.test',
    approved: true,
    now: DateTime(2026, 12, 22),
    note: costLineTag(line, _invoice.items[line].title));

class _Papers extends FileHandOver {
  final files = <String, Uint8List>{};

  @override
  bool get needsFreshTap => false;

  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      files[name] = bytes;
}

void main() {
  for (final (what, loaded) in [
    ('the invoice is loaded', true),
    ('the invoice is older than the newest 250', false),
  ]) {
    testWidgets('no passport, customer or selling rate on the vendor\'s paper, '
        'when $what', (t) async {
      final papers = _Papers();
      fileHandOver = papers;
      addTearDown(() => fileHandOver = const FileHandOver());
      t.view.physicalSize = const Size(1500, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(
              const StaffMember(
                  email: 'zz.ceo@example.test',
                  name: 'ZZ CEO',
                  department: Department.superAdmin))),
          finPermsProvider.overrideWithValue(const FinanceUser(
              email: 'zz.ceo@example.test',
              admin: true,
              role: 'financeManager')),
          finTxnsProvider.overrideWith((ref) => Stream.value([
                _bill(0),
                _bill(1),
                // A payment keeps its own words.
                FinTxn(
                    voucher: VoucherType.payment,
                    date: DateTime(2026, 12, 23),
                    debitAccountId: 'payable_vendors',
                    creditAccountId: 'cash',
                    amountPkr: 20000,
                    partyId: _desk.id,
                    description: 'Bank transfer · Ref: ZZ-0001',
                    createdBy: 'zz.accounts@example.test'),
              ])),
          partiesProvider.overrideWith((ref) => Stream.value(const [_desk])),
          invoicesProvider
              .overrideWith((ref) => Stream.value([if (loaded) _invoice])),
          finAccountsProvider.overrideWith((ref) => Stream.value(const [])),
        ],
        child: const MaterialApp(
            home: Scaffold(body: FinPartiesScreen(type: 'vendor'))),
      ));
      await t.pumpAndSettle();
      await t.tap(find.text('ZZ Test Desk'));
      await t.pumpAndSettle();
      final window = find.byType(AlertDialog);
      final screen = [
        for (final e in find
            .descendant(of: window, matching: find.byType(Text))
            .evaluate())
          (e.widget as Text).data ?? '',
      ].join('\n');
      await t.runAsync(() async {
        await t.tap(find.descendant(of: window, matching: find.text('Excel')));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await t.pumpAndSettle();
      final sheet = [
        for (final row in readXlsxRows(papers.files.values.single))
          row.join(' | '),
      ].join('\n');
      for (final (where, said) in [('screen', screen), ('Excel', sheet)]) {
        final ownText = where == 'screen' && !loaded;
        for (final private in [
          'Passport',
          'ZZ1000001',
          'SAR 555',
          'ZZ Test Tours One',
        ]) {
          if (!ownText) {
            expect(said, isNot(contains(private)), reason: where);
          }
        }
        if (ownText) {
          expect(said, contains('Line 1: Umrah visa'), reason: where);
          continue;
        }
        // What the vendor needs is there: his bill, the invoice, the cost.
        expect(said, contains('Vendor bill MF-INV-20261222-0001-COST-1'),
            reason: where);
        expect(said, contains('Against invoice MF-INV-20261222-0001'),
            reason: where);
        expect(said, contains('Bank transfer · Ref: ZZ-0001'), reason: where);
        if (loaded) expect(said, contains('Test Traveller One'), reason: where);
      }
      // The figures are those of the entries.
      expect(screen, contains('Rs 52,380'));
      expect('+36,190'.allMatches(screen), hasLength(2));
    });
  }
}
