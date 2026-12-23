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
      // The rooms are said after the sum (owner, 22 Dec): a per-person
      // price still names the rooms.
      expect(
          l.details.firstWhere((d) => d.label == 'Calculation').value,
          'PKR 2,500 per person × 4 persons × 4 nights = PKR 40,000 (1 room)');
      expect(perPersonCalculation(l),
          'PKR 2,500 per person × 4 persons × 4 nights = PKR 40,000 (1 room)');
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
      // Both rows carry the same four words, so the sale row's button is
      // found under its own key.
      await t.tap(find.descendant(
          of: find.byKey(const ValueKey('svc-hotel-mode')),
          matching: find.text('Per person / night')));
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
      expect(
          hotelModeTotal(HotelRateMode.perPersonStay, 60000,
              persons: 60, rooms: 15, nights: 10),
          3600000);
    });

    // Owner, 22 Dec: the fourth basis, per person for the stay, and
    // how a bill written in any of them reads back.
    test('a bill says how its hotel cost was entered, in every way', () {
      FinTxn bill(String words) => buildCostBill(
          invoice: _invoice,
          n: 1,
          vendorId: 'VE-ZZ',
          vendorName: 'ZZ Test Hotel Desk',
          service: 'hotels',
          amountPkr: 1,
          by: 'accounts@example.test',
          approved: true,
          now: DateTime.utc(2026, 12, 22),
          note: 'Line 1: Hotel · ZZ Test Hotel — $words');
      const stay = 'PKR 60,000 per person for the stay × 60 persons = '
          'PKR 3,600,000 (15 rooms, 10 nights)';
      expect(hotelEntryOf(bill('PKR 9,000 × 15 rooms × 10 nights = PKR 1,350,000')),
          (mode: HotelRateMode.perRoomNight, rate: 9000));
      expect(
          hotelEntryOf(bill('PKR 2,500 per person × 60 persons × 10 nights '
              '= PKR 1,500,000 (15 rooms)')),
          (mode: HotelRateMode.perPerson, rate: 2500));
      expect(hotelEntryOf(bill(stay)),
          (mode: HotelRateMode.perPersonStay, rate: 60000));
      expect(
          hotelEntryOf(bill(
              'Total for the stay: PKR 300,000 (10 nights × 2 rooms, 4 persons)')),
          isNull);
      // An Enter-costs hotel bill from before 22 Dec, and every visa
      // bill: not a hotel way, so Edit opens it as a Total.
      expect(hotelEntryOf(bill('PKR 60,000 per person × 4 persons = PKR 240,000')),
          isNull);
      expect(costWorkingWords(bill(stay)), stay);
      expect(LineCosting(bill(stay), 'ZZ Test Hotel Desk', 60).summary,
          'ZZ Test Hotel Desk · $stay');
      expect(costStatementDetails(bill(stay), [_invoice]).last, 'Cost: $stay');
    });

    testWidgets('hotel form: four bases, the cost follows the sale, and '
        '60 guests in quads are offered 15 rooms', (t) async {
      t.view.physicalSize = const Size(1280, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          vendorNamesProvider.overrideWith((ref) async =>
              const <VendorName>[]),
          vendorCanAddProvider.overrideWith((ref) async => true),
        ],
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
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      Set<HotelRateMode> selected(String key) => t
          .widget<SegmentedButton<HotelRateMode>>(find.byKey(ValueKey(key)))
          .selected;
      int segments(String key) => t
          .widget<SegmentedButton<HotelRateMode>>(find.byKey(ValueKey(key)))
          .segments
          .length;
      Future<void> tapBasis(String key, String label) async {
        final f = find.descendant(
            of: find.byKey(ValueKey(key)), matching: find.text(label));
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      expect(segments('svc-hotel-mode'), 4);
      expect(segments('svc-hotel-cost-mode'), 4);
      // The cost follows the sale basis until a cost button is tapped.
      await tapBasis('svc-hotel-mode', 'Per person / stay');
      expect(selected('svc-hotel-cost-mode'), {HotelRateMode.perPersonStay});
      expect(find.textContaining('Price per person for the stay'),
          findsWidgets);
      // The box label says the unit short, so it stays whole; the
      // sentences around it say "per person for the stay" in full.
      expect(find.textContaining('Actual cost per person (stay)'),
          findsOneWidget);
      expect(find.textContaining('Other charges per person (stay) PKR'),
          findsOneWidget);
      expect(find.textContaining('actual cost per person for the stay'),
          findsOneWidget);
      await tapBasis('svc-hotel-cost-mode', 'Per room / night');
      expect(selected('svc-hotel-mode'), {HotelRateMode.perPersonStay});
      expect(find.textContaining('Actual cost per room per night'),
          findsOneWidget);
      expect(find.textContaining('Price per person for the stay'),
          findsWidgets);

      // 60 adults in quads: the form suggests 15 rooms, never writes it.
      await t.enterText(find.byKey(const ValueKey('svc-hotel')), 'ZZ Test Hotel');
      await t.enterText(find.byKey(const ValueKey('svc-city')), 'Makkah');
      await t.enterText(find.byKey(const ValueKey('svc-roomType')), 'Quad');
      await t.enterText(find.byKey(const ValueKey('svc-guests')), '60');
      await t.pumpAndSettle();
      expect(t.widget<Text>(find.byKey(const ValueKey('svc-rooms-needed'))).data,
          '60 guests in Quad rooms need 15 rooms');
      expect(find.widgetWithText(OutlinedButton, 'Use 15'), findsOneWidget);
      expect(
          t.widget<TextField>(find.byKey(const ValueKey('svc-rooms'))).controller!.text,
          '1');
      await t.tap(find.byKey(const ValueKey('svc-rooms-use')));
      await t.pumpAndSettle();
      expect(
          t.widget<TextField>(find.byKey(const ValueKey('svc-rooms'))).controller!.text,
          '15');
      expect(find.byKey(const ValueKey('svc-rooms-needed')), findsNothing);

      // 10 to 20 January 2027 through the date pickers.
      Future<void> pickDay(String key, int day) async {
        await t.ensureVisible(find.byKey(ValueKey(key)));
        await t.tap(find.byKey(ValueKey(key)));
        await t.pumpAndSettle();
        final now = DateTime.now();
        final months = (2027 - now.year) * 12 + (1 - now.month);
        for (var i = 0; i < months; i++) {
          await t.tap(find.byTooltip('Next month'));
          await t.pumpAndSettle();
        }
        await t.tap(find.descendant(
            of: find.byType(DatePickerDialog), matching: find.text('$day')));
        await t.pumpAndSettle();
        await t.tap(find.text('OK'));
        await t.pumpAndSettle();
      }

      await pickDay('svc-checkIn', 10);
      await pickDay('svc-checkOut', 20);
      String calc() =>
          t.widget<Text>(find.byKey(const ValueKey('svc-hotel-calculation'))).data!;
      Future<void> rate(String v) async {
        await t.enterText(
            find.descendant(
                of: find.byKey(const ValueKey('svc-rate')),
                matching: find.byType(TextField)),
            v);
        await t.pumpAndSettle();
      }

      await tapBasis('svc-hotel-mode', 'Per person / night');
      await rate('2500');
      expect(calc(),
          'PKR 2,500 per person × 60 persons × 10 nights = PKR 1,500,000 (15 rooms)');
      await tapBasis('svc-hotel-mode', 'Per room / night');
      await rate('9000');
      expect(calc(), 'PKR 9,000 × 15 rooms × 10 nights = PKR 1,350,000');
      await tapBasis('svc-hotel-mode', 'Per person / stay');
      await rate('60000');
      expect(
          calc(),
          'PKR 60,000 per person for the stay × 60 persons = PKR 3,600,000 '
          '(15 rooms, 10 nights)');
      await tapBasis('svc-hotel-mode', 'Total');
      await rate('1350000');
      expect(calc(),
          'Total for the stay: PKR 1,350,000 (10 nights × 15 rooms, 60 persons)');
      expect(t.takeException(), isNull);
    });

    testWidgets('hotel form on a phone: no overflow, all four bases in '
        'sight on both rows', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          vendorNamesProvider.overrideWith((ref) async =>
              const <VendorName>[]),
          vendorCanAddProvider.overrideWith((ref) async => true),
        ],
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
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      // On a phone the four bases are chips that wrap, on the selling
      // row and in the cost box alike: none sits off the right edge.
      for (final key in ['svc-hotel-mode', 'svc-hotel-cost-mode']) {
        final control = find.byKey(ValueKey(key));
        await t.ensureVisible(control);
        await t.pumpAndSettle();
        expect(
            find.descendant(of: control, matching: find.byType(ChoiceChip)),
            findsNWidgets(4),
            reason: key);
        for (final word in [
          'Per person / night',
          'Per person / stay',
          'Per room / night',
          'Total',
        ]) {
          final r = t.getRect(
              find.descendant(of: control, matching: find.text(word)));
          expect(r.right, lessThanOrEqualTo(390), reason: '$key $word');
        }
      }
      final room = find.descendant(
          of: find.byKey(const ValueKey('svc-hotel-mode')),
          matching: find.text('Per room / night'));
      await t.ensureVisible(room);
      await t.tap(room);
      await t.pumpAndSettle();
      expect(find.textContaining('Rate per room per night'), findsWidgets);
      expect(t.takeException(), isNull);
    });
  });
}
