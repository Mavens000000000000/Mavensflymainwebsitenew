import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';

void main() {
  testWidgets('vendor bill: the vendor is searched by name and picked',
      (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        finAccountsProvider
            .overrideWith((ref) => Stream.value(const <FinAccount>[])),
        partiesProvider.overrideWith((ref) => Stream.value(const [
              Party(id: 'v1', name: 'Saudia', type: 'vendor'),
              Party(id: 'v2', name: 'Hilton Makkah', type: 'vendor'),
              Party(id: 'c1', name: 'Saud Customer', type: 'customer'),
            ])),
      ],
      child: MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () =>
                          showVoucherDialog(c, VoucherType.bill),
                      child: const Text('open'))))),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final vendor = find.widgetWithText(TextField, 'Vendor *');
    expect(vendor, findsOneWidget);
    expect(find.widgetWithText(TextField, 'Vendor bill or invoice number'),
        findsOneWidget);

    // No vendor yet: the save names the vendor, after the amount.
    await t.enterText(find.widgetWithText(TextField, 'Amount (PKR) *'), '3333');
    await t.tap(find.textContaining(RegExp('Save entry|Save invoice')));
    await t.pumpAndSettle();
    expect(find.text('Select the vendor.'), findsOneWidget);

    await t.tap(vendor);
    await t.pumpAndSettle();
    await t.enterText(vendor, 'sau');
    await t.pumpAndSettle();
    expect(find.text('Saudia'), findsOneWidget);
    expect(find.text('Hilton Makkah'), findsNothing);
    expect(find.text('Saud Customer'), findsNothing,
        reason: 'a customer is never offered as a vendor');
    await t.tap(find.text('Saudia'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Saudia'), findsOneWidget);

    // Picked: the save moves past the vendor check to the read-back.
    await t.tap(find.textContaining(RegExp('Save entry|Save invoice')));
    await t.pumpAndSettle();
    expect(find.text('Select the vendor.'), findsNothing);
    expect(find.textContaining('Saudia'), findsWidgets);
    expect(find.text('Post voucher'), findsOneWidget);
  });
}
