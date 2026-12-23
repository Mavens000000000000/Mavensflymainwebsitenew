// Owner, 2026-12-19: wherever a cost is added, choosing the vendor
// must be possible there, so the invoice detail hits that vendor's
// account and the cost lands as a ledger entry — no separate bill.
// The COST AND MARGIN box of the invoice service form had no vendor
// at all and stored nothing. Costing stays OPTIONAL: a user who
// does not know costing leaves vendor and cost empty, types the
// selling price, and saves — nothing may block that.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/traveller_lists.dart' show ListedTraveller;
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart'
    show InvoiceCostWriter, postServiceCostLinks;
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

import 'support/test_output.dart';

const _invoice = InvoiceDoc(
  id: 'inv-gill',
  number: 'MF-INV-261219-112439',
  customerName: 'Gill Travel',
  phone: '',
  dept: 'accounts',
  partyType: 'b2b',
  bookingNumber: 'MF-BKG-261219-112439',
  items: [
    InvoiceItem(
        title: 'Visa · Umrah Visa · Saudia · 15 Days',
        qty: 3,
        unitPkr: 37730),
  ],
);

const _link = (
  vendorId: 'VE-kashif',
  vendorName: 'kashif MTTL',
  service: 'visas',
  currency: 'SAR',
  fxAmount: 1410,
  fxRate: 77.0,
  amountPkr: 108570,
  persons: 3,
  perPersonFx: 470,
  perPersonPkr: 36190,
  perVehicle: false,
  working: '',
);

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

Widget _app(
        Future<void> Function(BuildContext) open,
        {List<VendorName> vendors = const [
          (
            id: 'VE-kashif',
            name: 'kashif MTTL',
            code: 'VN-8',
            city: '',
            services: ['visas']
          ),
        ]}) =>
    ProviderScope(
      overrides: [
        vendorNamesProvider.overrideWith((ref) async => vendors),
        vendorCanAddProvider.overrideWith((ref) async => true),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => FilledButton(
              onPressed: () => open(ctx),
              child: const Text('open'),
            ),
          ),
        ),
        ),
      ),
    );

void main() {
  test('the entered vendor cost posts as a linked vendor bill', () async {
    final w = _Writer();
    final refs = await postServiceCostLinks(
      writer: w,
      invoice: _invoice,
      invoiceId: 'inv-gill',
      costs: const [(link: _link, lineIndex: 0)],
      existingTxns: const [],
      by: 'owner@mavensflytravel.com',
      approved: true,
      now: DateTime.utc(2026, 12, 19),
    );
    expect(refs, ['MF-INV-261219-112439-COST-1']);
    final bill = w.posted.single;
    expect(bill.voucher, VoucherType.bill);
    expect(bill.partyId, 'VE-kashif');
    expect(bill.amountPkr, 108570);
    expect(bill.currency, 'SAR');
    expect(bill.amountFx, 1410);
    expect(bill.fxRate, 77);
    expect(bill.invoiceId, 'inv-gill');
    expect(bill.description, contains('Cost of invoice MF-INV-261219-112439'));
    expect(bill.description, contains('kashif MTTL'));
    expect(bill.description, contains('Line 1: Visa · Umrah Visa'));
    expect(bill.description, contains('Booking MF-BKG-261219-112439'));
    expect(bill.description, contains('Customer Gill Travel'));
    expect(
        bill.description,
        contains('SAR 470 per person × 3 persons = SAR 1,410 '
            'at 77 = PKR 108,570'));
  });

  test('saving again never posts the same cost twice', () async {
    final w = _Writer();
    await postServiceCostLinks(
      writer: w,
      invoice: _invoice,
      invoiceId: 'inv-gill',
      costs: const [(link: _link, lineIndex: 0)],
      existingTxns: const [],
      by: 'owner@mavensflytravel.com',
      approved: true,
      now: DateTime.utc(2026, 12, 19),
    );
    final again = await postServiceCostLinks(
      writer: w,
      invoice: _invoice,
      invoiceId: 'inv-gill',
      costs: const [(link: _link, lineIndex: 0)],
      existingTxns: w.posted,
      by: 'owner@mavensflytravel.com',
      approved: true,
      now: DateTime.utc(2026, 12, 19),
    );
    expect(again, isEmpty);
    expect(w.posted, hasLength(1));
  });

  testWidgets(
      'vendor chosen in the cost box comes back with the line',
      (t) async {
    t.view.physicalSize = const Size(1100, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    ({List<InvoiceItem> lines, ServiceCostLink? cost, List<ListedTraveller> travellers})? made;
    await t.pumpWidget(_app((ctx) async => made =
        await showInvoiceServiceFormWithCost(ctx, InvoiceService.visa,
            costing: true, vendorLink: true)));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('vendor-field')), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('svc-visaType')), 'Umrah Visa');
    await t.enterText(find.byKey(const ValueKey('svc-duration')), '15 Days');
    await t.enterText(find.byKey(const ValueKey('svc-travellers')), '3');
    await t.enterText(
        find.byKey(const ValueKey('vendor-field')), 'kashif MTTL');
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-pCost')), '470');
    await t.enterText(find.byKey(const ValueKey('svc-pRate')), '77');
    await t.enterText(find.byKey(const ValueKey('svc-pMargin')), '1540');
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('svc-pricing-apply')));
    await t.tap(find.byKey(const ValueKey('svc-pricing-apply')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(made!.lines.single.qty, 3);
    expect(made!.lines.single.unitPkr, 37730);
    expect(made!.lines.single.totalPkr, 113190);
    expect(made!.cost!.vendorId, 'VE-kashif');
    expect(made!.cost!.vendorName, 'kashif MTTL');
    expect(made!.cost!.service, 'visas');
    expect(made!.cost!.currency, 'SAR');
    expect(made!.cost!.fxAmount, 1410);
    expect(made!.cost!.fxRate, 77);
    expect(made!.cost!.amountPkr, 108570);
    expect(made!.cost!.persons, 3);
    expect(made!.cost!.perPersonFx, 470);
    expect(made!.cost!.perPersonPkr, 36190);
    expect(t.takeException(), isNull);
  });

  // A transport vendor nobody marked for transport in the Vendor Master:
  // the save was refused with "Choose the vendor from the list", a list
  // it was not in.
  testWidgets('a vendor not marked for the service can carry its cost',
      (t) async {
    t.view.physicalSize = const Size(1100, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    ({List<InvoiceItem> lines, ServiceCostLink? cost, List<ListedTraveller> travellers})? made;
    await t.pumpWidget(_app(
        (ctx) async => made = await showInvoiceServiceFormWithCost(
            ctx, InvoiceService.transport,
            costing: true, vendorLink: true),
        vendors: const [
          (
            id: 'VE-H',
            name: 'Sample Hotels',
            code: 'VN-1',
            city: '',
            services: ['hotels']
          ),
          (
            id: 'VE-T',
            name: 'Sample Coaches',
            code: 'VN-2',
            city: '',
            services: []
          ),
        ]));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-route')), 'Jeddah - Makkah');
    await t.enterText(find.byKey(const ValueKey('svc-vehicles')), '1');
    await t.enterText(
        find.byKey(const ValueKey('vendor-field')), 'Sample Coaches');
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-pCost')), '300');
    await t.enterText(find.byKey(const ValueKey('svc-pRate')), '77');
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('svc-pricing-apply')));
    await t.tap(find.byKey(const ValueKey('svc-pricing-apply')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(find.textContaining('Choose the vendor from the list'), findsNothing);
    expect(made?.cost?.vendorId, 'VE-T');
    expect(made?.cost?.amountPkr, 23100);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'costing is optional: vendor and cost empty, selling price only',
      (t) async {
    t.view.physicalSize = const Size(1100, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    ({List<InvoiceItem> lines, ServiceCostLink? cost, List<ListedTraveller> travellers})? made;
    await t.pumpWidget(_app((ctx) async => made =
        await showInvoiceServiceFormWithCost(ctx, InvoiceService.airTicket,
            costing: true, vendorLink: true)));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-from')), 'LHE Lahore');
    await t.enterText(find.byKey(const ValueKey('svc-to')), 'JED Jeddah');
    await t.enterText(
        find.byKey(const ValueKey('svc-passenger-0')), 'Test Traveller One');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('svc-fare-0')),
            matching: find.byType(TextField)),
        '115,115');
    await t.pumpAndSettle();
    // Screenshot of the aligned cost box + passenger fare row.
    final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = testOutputDir('vendor-cost-fix-2026-12-19');
      File('${dir.path}/add-air-ticket-after.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    await t.ensureVisible(find.byKey(const ValueKey('svc-add')));
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(made!.lines.single.unitPkr, 115115);
    expect(made!.cost, isNull);
    expect(t.takeException(), isNull);
  });
}
