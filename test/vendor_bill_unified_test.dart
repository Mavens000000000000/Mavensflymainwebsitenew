// One Vendor bill door (owner, 26 Dec): service cards on the advance
// layout, service popup with every invoice field, agent/customer and
// margin optional — the bill alone saves, or invoice + bill together.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/data/service_entry_types.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/service_entry_dialog.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart';

import 'support/shots.dart';

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

const _ceo = StaffMember(
  email: 'ceo@example.test',
  name: 'CEO',
  department: Department.superAdmin,
  enabled: true,
  perms: {},
  permsConfigured: true,
);

const _parties = [
  Party(id: 'V1', name: 'ZZ Hotel Co', type: 'vendor', services: ['hotels']),
  Party(id: 'A1', name: 'ZZ Test Agency', type: 'agent'),
];

Widget _app(Widget home, _Writer writer) => ProviderScope(
  overrides: [
    entryTypeBookProvider.overrideWith(
      (ref) => Stream.value(const EntryTypeBook()),
    ),
    partiesProvider.overrideWith((ref) => Stream.value(_parties)),
    staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
    invoicesProvider.overrideWith(
      (ref) => Stream.value(const <InvoiceDoc>[]),
    ),
    rateTableProvider.overrideWith((ref) => Stream.value(RateTable.empty)),
    finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
    finAccountsProvider.overrideWith(
      (ref) => Stream.value(const <FinAccount>[]),
    ),
    finPermsProvider.overrideWith(
      (ref) => const FinanceUser(email: 'ceo@example.test', admin: true),
    ),
    invoiceCostWriterProvider.overrideWithValue(writer),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: consoleTheme(cc, AppTheme.console),
    home: Scaffold(body: home),
  ),
);

Future<void> _fillHotel(WidgetTester t) async {
  await t.enterText(find.byKey(const ValueKey('entry-name')), 'ZZ Guest');
  await t.enterText(find.byKey(const ValueKey('entry-hotel')), 'ZZ Hotel');
  await t.enterText(find.byKey(const ValueKey('entry-city')), 'Makkah');
  await t.tap(find.byKey(const ValueKey('entry-checkIn')));
  await t.pumpAndSettle();
  await t.tap(find.text('28').last);
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('entry-checkOut')));
  await t.pumpAndSettle();
  await t.tap(find.byIcon(Icons.chevron_right).last);
  await t.pumpAndSettle();
  await t.tap(find.text('1').last);
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(loadConsoleFonts);
  tearDownAll(deleteOwnShots);

  testShots('vendor bill: service cards on the advance layout', (t) async {
    await pumpForShots(
      t,
      _app(const VendorPaymentDialog(vendorId: 'V1'), _Writer()),
      const Size(1300, 1000),
    );
    expect(find.text('Vendor bill'), findsWidgets);
    for (final id in [
      'advance',
      'ticket',
      'visa',
      'hotel',
      'transport',
      'umrah',
      'tour',
    ]) {
      expect(find.byKey(ValueKey('vpay-service-$id')), findsOneWidget);
    }
    await shoot(t, '01-vendor-bill-service-cards');
  });

  testShots('hotel bill alone saves, margin fills sale automatic', (t) async {
    final writer = _Writer();
    await pumpForShots(
      t,
      _app(
        const ServiceEntryDialog(
          initialService: 'hotel',
          vendorId: 'V1',
          vendorBill: true,
          airports: [],
        ),
        writer,
      ),
      const Size(1300, 1100),
    );
    expect(find.text('Vendor bill'), findsWidgets);
    expect(find.byKey(const ValueKey('entry-margin')), findsOneWidget);
    await _fillHotel(t);
    // Nights auto from check-in/check-out.
    expect(find.textContaining('Nights:'), findsOneWidget);
    // Cost SAR 2,600 at ROE 77 = PKR 200,200; PKR typed fills SAR back.
    await t.ensureVisible(find.byKey(const ValueKey('entry-currency')));
    await t.tap(find.byKey(const ValueKey('entry-currency')));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR  ·  Saudi riyal').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('entry-cost')));
    await t.enterText(find.byKey(const ValueKey('entry-cost')), '2600');
    await t.enterText(find.byKey(const ValueKey('entry-rate')), '77');
    await t.pumpAndSettle();
    final pkrBox = t.widget<TextField>(
      find.byKey(const ValueKey('entry-cost-pkr-box')),
    );
    expect(pkrBox.controller!.text.replaceAll(',', ''), '200200');
    // Margin 21,560 -> sale 221,760 automatic.
    await t.ensureVisible(find.byKey(const ValueKey('entry-margin')));
    await t.enterText(find.byKey(const ValueKey('entry-margin')), '21560');
    await t.pumpAndSettle();
    final sale = t.widget<TextField>(
      find.byKey(const ValueKey('entry-amount')),
    );
    expect(sale.controller!.text.replaceAll(',', ''), '221760');
    await shoot(t, '02-hotel-vendor-bill-margin');
    // No agent/customer: bill alone saves with every entered detail.
    await t.tap(find.byKey(const ValueKey('entry-save')));
    await t.pumpAndSettle();
    expect(writer.posted, hasLength(1));
    final bill = writer.posted.single;
    expect(bill.voucher, VoucherType.bill);
    expect(bill.amountPkr, 200200);
    expect(bill.currency, 'SAR');
    expect(bill.amountFx, 2600);
    expect(bill.partyId, 'V1');
    expect(bill.details.map((d) => d.l), contains('Check-in'));
    expect(bill.details.map((d) => d.l), contains('Check-out'));
    expect(bill.refNo, startsWith('MF-VB'));
  });

  testWidgets('ticket popup has passenger, sectors and dates', (t) async {
    t.view.physicalSize = const Size(1300, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      _app(
        const ServiceEntryDialog(
          initialService: 'ticket',
          vendorBill: true,
          airports: [],
        ),
        _Writer(),
      ),
    );
    await t.pumpAndSettle();
    for (final k in ['name', 'from', 'to', 'travelDate', 'returnDate']) {
      expect(find.byKey(ValueKey('entry-$k')), findsOneWidget, reason: k);
    }
    expect(t.takeException(), isNull);
  });
}
