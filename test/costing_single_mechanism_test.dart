// Owner, 20 Dec 04:51 (Punjabi): costing ka EK hi mechanism ho.
// Invoice, Booking CRM, posting — jahan bhi costing add ho jaye,
// har jagah "costing added" vendor + per-pax cost ke saath show ho;
// dobara add karne se duplicate vendor bill na bane, edit reflect
// ho. Vendor ledger mein sirf total nahi, per-pax working show ho.
// Hotel: per person (sharing) option wapas, per room per night aur
// total bhi — sharing per person × persons × nights, room rate ×
// rooms × nights.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';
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
      unitPkr: 37730,
      details: [
        ItemDetail('Travellers', '3'),
        ItemDetail('Traveller 1', 'Test Traveller One · Passport AB123'),
        ItemDetail('Traveller 2', 'Bilal Ahmed · Passport CD456'),
        ItemDetail('Traveller 3', 'Chen Wei · Passport EF789'),
      ],
    ),
  ],
);

ServiceCostLink _link({num perPerson = 470, String vendor = 'VE-kashif'}) => (
      vendorId: vendor,
      vendorName: vendor == 'VE-kashif' ? 'kashif MTTL' : 'Other Vendor',
      service: 'visas',
      currency: 'SAR',
      fxAmount: perPerson * 3,
      fxRate: 77.0,
      amountPkr: perPerson * 3 * 77,
      persons: 3,
      perPersonFx: perPerson,
      perPersonPkr: perPerson * 77,
      perVehicle: false,
      working: '',
    );

/// As the real writer: a corrected cost goes in with the entry that takes
/// the old one back.
class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.addAll([if (txn is CorrectedCost) txn.reversal, txn]);
}

Future<_Writer> _costed() async {
  final w = _Writer();
  await postServiceCostLinks(
    writer: w,
    invoice: _invoice,
    invoiceId: 'inv-gill',
    costs: [(link: _link(), lineIndex: 0)],
    existingTxns: const [],
    by: 'owner@mavensflytravel.com',
    approved: true,
    now: DateTime.utc(2026, 12, 20),
  );
  return w;
}

void main() {
  test('costed on the invoice, the same costing reads everywhere', () async {
    final w = await _costed();
    // Booking CRM / Costs and vendors / posting all read this state.
    final costing = costingForLine(_invoice, 0, w.posted,
        service: 'visas',
        vendorNameOf: (_) => 'kashif MTTL',
        personsOf: personsOnInvoiceLine);
    expect(costing, isNotNull);
    expect(costing!.summary,
        'kashif MTTL · SAR 470 per person × 3 persons = SAR 1,410 '
        'at 77 = PKR 108,570');
    expect(costing.perPersonPkr, 36190);
    expect(costing.persons, 3);
  });

  test('costing again at a new amount edits, never duplicates', () async {
    final w = await _costed();
    final refs = await postServiceCostLinks(
      writer: w,
      invoice: _invoice,
      invoiceId: 'inv-gill',
      costs: [(link: _link(perPerson: 500), lineIndex: 0)],
      existingTxns: List.of(w.posted),
      by: 'owner@mavensflytravel.com',
      approved: true,
      now: DateTime.utc(2026, 12, 20),
    );
    expect(refs, ['MF-INV-261219-112439-COST-2']);
    // Old bill reversed, new bill standing: one costing, PKR 115,500.
    final standing = standingCostBills(w.posted)['MF-INV-261219-112439']!;
    expect(standing, hasLength(1));
    expect(standing.single.amountPkr, 115500);
    expect(
        w.posted.where((t) => t.refNo.endsWith('-REV')), hasLength(1));
    final costing = costingForLine(_invoice, 0, w.posted,
        service: 'visas',
        vendorNameOf: (_) => 'kashif MTTL',
        personsOf: personsOnInvoiceLine);
    expect(costing!.summary, contains('SAR 500 per person × 3 persons'));
  });

  test('vendor ledger shows per-pax working and all 3 travellers',
      () async {
    final w = await _costed();
    final lines = costStatementDetails(w.posted.single, [_invoice]);
    final all = lines.join('\n');
    expect(all, contains('Test Traveller One'));
    expect(all, contains('Bilal Ahmed'));
    expect(all, contains('Chen Wei'));
    expect(
        all,
        contains('Cost: SAR 470 per person × 3 persons = SAR 1,410 '
            'at 77 = PKR 108,570'));
  });

  group('hotel modes, math by hand', () {
    final inD = DateTime(2026, 12, 25);
    final outD = DateTime(2026, 12, 29); // 4 nights
    InvoiceItem line(HotelRateMode mode, num rate) => hotelLine(
          hotel: 'Badar Al Maasa',
          city: 'Makkah',
          roomType: 'Quad sharing',
          checkIn: inD,
          checkOut: outD,
          rooms: 1,
          guests: 4,
          ratePerNightPkr: rate,
          mode: mode,
        );

    test('sharing: 2,500 per person × 4 persons × 4 nights = 40,000', () {
      final l = line(HotelRateMode.perPerson, 2500);
      expect(l.totalPkr, 40000);
      expect(l.qty, 16);
      expect(
          l.details.firstWhere((d) => d.label == 'Calculation').value,
          'PKR 2,500 per person × 4 persons × 4 nights = PKR 40,000');
      expect(perPersonCalculation(l),
          'PKR 2,500 per person × 4 persons × 4 nights = PKR 40,000');
      expect(unitIsPerPerson(l), isTrue);
    });

    test('room: 9,000 × 1 room × 4 nights = 36,000', () {
      final l = line(HotelRateMode.perRoomNight, 9000);
      expect(l.totalPkr, 36000);
      expect(l.qty, 4);
    });

    test('total stands as entered: 38,000', () {
      final l = line(HotelRateMode.total, 38000);
      expect(l.totalPkr, 38000);
      expect(l.qty, 1);
      expect(perPersonCalculation(l), contains('Total for the stay'));
    });

    testWidgets('hotel form: per person sharing is back, with modes',
        (t) async {
      t.view.physicalSize = const Size(1100, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          vendorNamesProvider.overrideWith((ref) async =>
              const <VendorName>[]),
          vendorCanAddProvider.overrideWith((ref) async => true),
        ],
        child: RepaintBoundary(
          key: const ValueKey('shot'),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showInvoiceServiceFormWithCost(
                      ctx, InvoiceService.hotel,
                      costing: true, vendorLink: true),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('svc-hotel-mode')), findsOneWidget);
      expect(find.byKey(const ValueKey('svc-hotel-cost-mode')),
          findsOneWidget);
      await t.tap(find.text('Per person (sharing)'));
      await t.pumpAndSettle();
      expect(find.textContaining('Price per person per night'),
          findsWidgets);
      final boundary = t.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('shot')));
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        testOutputFile('vendor-cost-fix-2026-12-19/hotel-per-person-modes-after.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    });

    test('hotel cost working words per mode', () {
      expect(
          hotelModeCalculation(HotelRateMode.perRoomNight, 'SAR', 300,
              persons: 4, rooms: 1, nights: 4),
          'SAR 300 × 1 room × 4 nights = SAR 1,200');
      expect(
          hotelModeTotal(HotelRateMode.perPerson, 100,
              persons: 3, rooms: 1, nights: 5),
          1500);
    });
  });
}
