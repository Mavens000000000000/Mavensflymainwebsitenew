// The owner (19 Dec): a sale is entered as an invoice, which posts its
// own sale voucher, so "Sale Invoice" is gone from New Voucher. Sale
// vouchers already made still list and can be filtered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

void main() {
  testWidgets('New Voucher offers every type but a sale; old sales still list',
      (t) async {
    t.view.physicalSize = const Size(1440, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final sale = FinTxn(
        id: 's1',
        voucher: VoucherType.sale,
        date: DateTime(2026, 12, 10),
        debitAccountId: kAccountsReceivableId,
        creditAccountId: 'sales_hotels',
        amountPkr: 75000,
        refNo: 'MF-INV-20261210-0001',
        description: 'Hotel, 3 nights');
    await t.pumpWidget(ProviderScope(
      overrides: [
        finPermsProvider.overrideWith(
            (ref) => const FinanceUser(email: 'acc@x.test', admin: true)),
        finTxnsProvider.overrideWith((ref) => Stream.value([sale])),
        finAccountsProvider.overrideWith((ref) => Stream.value(const [])),
        partiesProvider.overrideWith((ref) => Stream.value(const [])),
      ],
      child: const MaterialApp(home: Scaffold(body: VouchersScreen())),
    ));
    await t.pumpAndSettle();
    expect(find.text('MF-INV-20261210-0001'), findsWidgets,
        reason: 'a sale voucher already made still lists');
    await t.tap(find.byKey(const ValueKey('voucher-new')));
    await t.pumpAndSettle();
    for (final label in ['Customer Receipt', 'Vendor Bill', 'Vendor Payment',
        'Expense', 'Transfer', 'Journal']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('Customer billed — receivable up, sales up'), findsNothing);
  });
}
