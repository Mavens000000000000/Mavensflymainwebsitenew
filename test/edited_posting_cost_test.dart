// A posted entry whose vendor cost is changed in the Posting Center gets
// a new bill numbered by its moment, `<invoice>-COST-E…`. "Costs and
// vendors" on the invoice counted only the numbered bills: it showed a
// cost of 144,000 where the ledger held 179,000, and offered that visa
// for a cost again. It did so once more for the bills that name their
// visa by its title alone (the owner's invoice of 22 December).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/uncosted_report.dart';

const _n = 'MF-INV-20261222-0001';
const _people = ['One', 'Two', 'Three', 'Four', 'Five'];

final _invoice = InvoiceDoc(
  id: _n,
  number: _n,
  customerName: 'Sample Agency',
  phone: '',
  dept: 'visas',
  partyType: 'b2b',
  items: [
    for (final p in _people)
      InvoiceItem(title: 'Umrah visa — Test Traveller $p', unitPkr: 45000),
  ],
);

FinTxn _bill(String suffix, String words, num pkr, {bool voided = false}) =>
    FinTxn(
      id: '$_n-COST-$suffix',
      voucher: VoucherType.bill,
      date: DateTime.utc(2026, 12, 22),
      debitAccountId: cosAccountFor('visas'),
      creditAccountId: kAccountsPayableId,
      amountPkr: pkr,
      partyId: 'V1',
      dept: 'visas',
      invoiceId: _n,
      refNo: '$_n-COST-$suffix',
      description: 'Cost of invoice $_n — $words — Sample Vendor — '
          'PKR $pkr per person × 1 person = PKR $pkr',
      approved: true,
      voided: voided,
    );

/// Five visas posted at 36,000 each; the third one changed to 35,000.
/// [line] is what the new bill says before its title.
List<FinTxn> _ledger(String line) => [
      // Newest first, as the console may hold them.
      _bill('Emxybs336', '${line}Umrah visa — Test Traveller Three', 35000),
      for (final (i, p) in _people.indexed)
        _bill('${i + 1}', 'Line ${i + 1}: Umrah visa — Test Traveller $p',
            36000, voided: i == 2),
    ];

void main() {
  test('a cost changed after posting is one of the invoice\'s costs', () {
    final lines = invoiceCostLines(_n, _ledger('Line 3: '));
    expect([for (final l in lines) l.bill.refNo.split('-').last],
        ['1', '2', '3', '4', '5', 'Emxybs336']);
    expect(InvoiceCostTotals(_invoice, lines).costPkr, 179000);
    // A cost entered next still takes the next plain number.
    expect(nextCostNumber(_n, _ledger('Line 3: ')), 6);
    expect(uncostedInvoices([_invoice], _ledger('Line 3: ')), isEmpty);
  });

  // The second text is what stands on the bills changed before the
  // server wrote the line number: the traveller is named in it, so it is
  // the cost of his visa and nobody is asked for it again.
  for (final (what, line) in [
    ('with its line number', 'Line 3: '),
    ('from before the line number', ''),
  ]) {
    testWidgets('Costs and vendors counts the changed cost, $what', (t) async {
      t.view.physicalSize = const Size(1280, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
              email: 'desk@example.test',
              name: 'ZZ Test Desk',
              department: Department.superAdmin,
              enabled: true,
              perms: {},
              permsConfigured: true))),
          finTxnsProvider.overrideWith((ref) => Stream.value(_ledger(line))),
          partiesProvider.overrideWith((ref) => Stream.value(
              const [Party(id: 'V1', name: 'Sample Vendor', type: 'vendor')])),
        ],
        child: MaterialApp(
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Scaffold(body: InvoiceCostsDialog(invoice: _invoice)),
        ),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      String said(String key) =>
          t.widget<Text>(find.byKey(ValueKey(key))).data ?? '';
      expect(said('cost-total'), 'PKR 179,000');
      expect(said('cost-progress'), '5 of 5');
      expect(find.text('Add cost'), findsNothing);
      expect(find.textContaining('$_n-COST-Emxybs336'), findsWidgets);
      expect(uncostedInvoices([_invoice], _ledger(line)), isEmpty);
    });
  }
}
