// A booking service's estimate posted to its vendor (calculation audit,
// costing stream): the bill is posted against the service's own invoice
// line, so it is counted once, as that line's cost (COST-01), and its
// SAR figure only while it still gives the rupees the booking shows
// (COST-08). Made-up customers, vendors and amounts.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_costing.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';

const _vendor = Party(id: 'VE1', name: 'Al Safwa Hotels (test)', type: 'vendor');

final _makkah = BookingComponent(
  id: 'c1',
  kind: 'hotel',
  status: ComponentStatus.confirmed,
  supplierId: 'VE1',
  supplierName: 'Al Safwa Hotels (test)',
  startAt: DateTime.utc(2027, 1, 10, 12),
  endAt: DateTime.utc(2027, 1, 15, 12),
  costPkr: 100000,
  sellPkr: 120000,
  fields: const {'hotelName': 'Makkah Grand (test)', 'city': 'Makkah'},
);
final _madinah = BookingComponent(
  id: 'c2',
  kind: 'hotel',
  status: ComponentStatus.confirmed,
  supplierId: 'VE1',
  supplierName: 'Al Safwa Hotels (test)',
  startAt: DateTime.utc(2027, 1, 15, 12),
  endAt: DateTime.utc(2027, 1, 19, 12),
  costPkr: 80000,
  sellPkr: 90000,
  fields: const {'hotelName': 'Madinah Inn (test)', 'city': 'Madinah'},
);

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

class _Fx extends FxApi {
  const _Fx();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, rate: '77', source: 'daily');
}

const _ceo = StaffMember(
    email: 'ceo.desk@example.test',
    name: 'Made-up CEO',
    department: Department.superAdmin,
    enabled: true,
    permsConfigured: true);

void main() {
  test('COST-01: the invoice line of a booking service', () {
    final b = ConfirmedBooking(
        number: 'BK-T7',
        invoiceNumber: 'MF-INV-T7',
        components: [_makkah, _madinah]);
    // An invoice raised from the booking: one line per service, in the
    // booking's own words. Two hotel lines both say "Hotel".
    final lines = bookingInvoiceLines(b);
    final inv = InvoiceDoc(
        number: 'MF-INV-T7',
        customerName: 'Bilal Ahmed (test)',
        phone: '',
        dept: 'umrah',
        items: lines);
    expect(lines.length, 2);
    expect(costChoicesForLine(lines[0].title, fallback: 'umrah').services,
        ['hotels']);
    expect(costChoicesForLine(lines[1].title, fallback: 'umrah').services,
        ['hotels']);
    expect(invoiceLineOfService(inv, b, _makkah), 0);
    expect(invoiceLineOfService(inv, b, _madinah), 1);
    // A booking made from its invoice names its services after the lines.
    final made = ConfirmedBooking(number: 'BK-T8', components: [
      BookingComponent(id: 'inv1', kind: 'hotel'),
      BookingComponent(id: 'inv2', kind: 'hotel'),
    ]);
    expect(invoiceLineOfService(inv, made, made.components[1]), 1);
    // A line edited by hand that reads as neither: no line is guessed.
    final edited = InvoiceDoc(
        number: 'MF-INV-T9',
        customerName: 'x',
        phone: '',
        dept: 'hotels',
        items: const [
          InvoiceItem(title: 'Hotel stay', unitPkr: 1),
          InvoiceItem(title: 'Hotel stay', unitPkr: 1),
        ]);
    expect(invoiceLineOfService(edited, b, _makkah), isNull);
  });

  testWidgets('COST-01: "Post to" from the booking posts the bill against the '
      "service's own line", (t) async {
    t.view.physicalSize = const Size(1280, 1800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final b = ConfirmedBooking(
        number: 'BK-T7',
        invoiceNumber: 'MF-INV-T7',
        components: [_makkah, _madinah]);
    final inv = InvoiceDoc(
        id: 'i7',
        number: 'MF-INV-T7',
        customerName: 'Bilal Ahmed (test)',
        phone: '',
        dept: 'umrah',
        items: bookingInvoiceLines(b));
    final writer = _Writer();
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
        partiesProvider.overrideWith((ref) => Stream.value(const [_vendor])),
        rateTableProvider
            .overrideWith((ref) => Stream.value(RateTable.fromMap(null))),
        invoiceCostWriterProvider.overrideWithValue(writer),
        fxApiProvider.overrideWithValue(const _Fx()),
      ],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
            body: InvoiceCostsDialog(
                invoice: inv,
                prefill: vendorBillPrefill(b, _madinah),
                line: invoiceLineOfService(inv, b, _madinah))),
      ),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(
        (t.widget(find.byKey(const ValueKey('cost-for'))) as Text).data,
        'For: ${inv.items[1].title}');
    await t.tap(find.byKey(const ValueKey('cost-post')));
    await t.pumpAndSettle();
    await t.tap(find.text('Post cost').last);
    await t.pumpAndSettle();
    final bill = writer.posted.single;
    expect(bill.amountPkr, 80000);
    expect(costLineIndexOf(bill.description), 1);
    expect(bill.description, contains(' — Line 2: '));
  });

  test('COST-08: the vendor bill takes the SAR figure only while it gives '
      'the rupees the booking shows', () {
    const b = ConfirmedBooking(number: 'BK-T8');
    BookingComponent with_(num pkr) => BookingComponent(
        id: 'c1',
        kind: 'hotel',
        supplierId: 'VE1',
        costPkr: pkr,
        fields: const {
          'costCurrency': 'SAR',
          'costFx': '1000',
          'costRate': '77'
        });
    final inStep = vendorBillPrefill(b, with_(77000));
    expect([inStep.currency, inStep.amount, inStep.rate], ['SAR', 1000, 77]);
    // The rupees were typed over to 70,000: the bill is 70,000, not the
    // 77,000 of the old conversion.
    final typedOver = vendorBillPrefill(b, with_(70000));
    expect([typedOver.currency, typedOver.amount, typedOver.rate],
        ['PKR', 70000, 0]);
    expect(fxGivesPkr(92488.74, 1234.5, 74.92), isTrue);
    expect(fxGivesPkr(70000, 1000, 77), isFalse);
  });

  test('COST-19: the rupee helpers say they work to the paisa', () {
    final src = File('lib/data/invoice_costs.dart').readAsStringSync();
    expect(src, isNot(contains('to the whole rupee')));
    expect(src, isNot(contains('whole\n/// rupees that add up')));
    expect(src, contains('to the paisa (two decimal\n/// places)'));
    expect(pkrFor(1234.56, 280.35), 346108.9);
    expect(splitCostTotal(100000, [1, 1, 1]), [33333.34, 33333.33, 33333.33]);
  });
}
