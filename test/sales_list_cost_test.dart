// Posting Center › Sales and payments lists sales. Since 22 Dec a
// vendor's cost bill carries its service (the Vendor bills sheet reads
// it), and the list took every ledger row with a service for a sale: a
// cost of PKR 60,000 stood in it as "Posted, no invoice", with the
// vendor in the Customer column, and was added to the total.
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
import 'package:mavensfly/features/admin/service_entry_dialog.dart';

final _invoice = InvoiceDoc(
  id: 'i1',
  number: 'MF-INV-T-1',
  kind: 'invoice',
  dept: 'visas',
  customerName: 'Test Traveller One',
  phone: '',
  items: const [InvoiceItem(title: 'Umrah Visa', qty: 1, unitPkr: 100000)],
  createdAt: DateTime(2026, 12, 22),
);

FinTxn _bill(int n, num pkr) => FinTxn.fromMap(
    'b$n',
    buildCostBill(
      invoice: _invoice,
      n: n,
      vendorId: 'v1',
      vendorName: 'ZZ Test Vendor',
      service: 'visas',
      amountPkr: pkr,
      by: 'ceo@example.test',
      approved: true,
      now: DateTime(2026, 12, 22),
      note: 'Line 1: Umrah Visa',
    ).toMap());

Future<String?> _total(WidgetTester t, List<FinTxn> rows) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      finPermsProvider.overrideWithValue(
          const FinanceUser(email: 'ceo@example.test', admin: true)),
      staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
          email: 'ceo@example.test',
          name: 'Sample CEO',
          department: Department.superAdmin))),
      finTxnsProvider.overrideWith((ref) => Stream.value(rows)),
      invoicesProvider.overrideWith((ref) => Stream.value([_invoice])),
      partiesProvider.overrideWith((ref) => Stream.value(const [
            Party(id: 'v1', name: 'ZZ Test Vendor', type: 'vendor'),
            Party(id: 'c1', name: 'Test Traveller Two', type: 'client'),
          ])),
    ],
    child: MaterialApp(
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home:
          const Scaffold(body: SingleChildScrollView(child: ServiceEntryList())),
    ),
  ));
  await t.pumpAndSettle();
  return t.widget<Text>(find.byKey(const ValueKey('entries-total'))).data;
}

void main() {
  testWidgets('a vendor cost bill is not a sale of the list', (t) async {
    expect(_bill(1, 60000).service, 'visas');
    expect(await _total(t, [_bill(1, 60000)]), contains('100,000'));
    expect(find.text('ZZ Test Vendor'), findsNothing);
    expect(find.text('Posted, no invoice'), findsNothing);
  });

  testWidgets('nor is a cost that was corrected', (t) async {
    final old = _bill(1, 60000);
    final back = buildCostReversal(old,
        by: 'ceo@example.test',
        approved: true,
        now: DateTime(2026, 12, 22));
    final total = await _total(
        t, [old, FinTxn.fromMap('b1r', back.toMap()), _bill(2, 65000)]);
    expect(total, contains('100,000'));
  });

  testWidgets('a sale entered before entries had invoices stays', (t) async {
    final sale = FinTxn(
      voucher: VoucherType.sale,
      date: DateTime(2026, 12, 10),
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales-visas',
      amountPkr: 25000,
      partyId: 'c1',
      dept: 'visas',
      service: 'visas',
      serviceLabel: 'Visa',
      refNo: 'SE-1',
      createdBy: 'ceo@example.test',
      approved: true,
    );
    expect(await _total(t, [sale]), contains('125,000'));
    expect(find.text('Posted, no invoice'), findsOneWidget);
  });
}
