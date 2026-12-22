// Owner, 22 Dec: Invoices & Receipts mein har invoice ke saath
// chhota din tag — total stay days / visa days, taake costing add
// karte waqt pata chale visa/tour kitne din ka tha. Din sirf
// entered data se; dates/duration na hon to jhoota tag nahi.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/invoice_days.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/invoice_days_tag.dart';

import 'support/test_output.dart';

InvoiceDoc _doc(String number, List<InvoiceItem> items,
        {String customer = 'Gill Travel',
        String kind = 'invoice',
        Map<String, dynamic> travel = const {}}) =>
    InvoiceDoc(
      id: number,
      number: number,
      kind: kind,
      partyType: 'b2b',
      customerName: customer,
      phone: '',
      dept: 'umrah',
      items: items,
      status: 'unpaid',
      createdAt: DateTime(2026, 12, 22),
      travel: travel,
    );

List<String> _labels(InvoiceDoc d) =>
    [for (final t in invoiceDaysTags(d)) t.label];

void main() {
  group('days come only from what was entered', () {
    test('visa duration alone: 30-day visa', () {
      final d = _doc('A', [
        visaLine(
            visaType: 'Visit visa',
            country: 'Dubai UAE',
            duration: '30 days',
            travellers: 3,
            feePkr: 20000),
      ]);
      expect(_labels(d), ['30-day visa']);
    });

    test('hotel dates: check-in to check-out inclusive', () {
      // 5 Jan to 19 Jan = 14 nights, 15 days by hand.
      final d = _doc('B', [
        hotelLine(
            hotel: 'Badar Al Maasa',
            city: 'Makkah',
            checkIn: DateTime(2027, 1, 5),
            checkOut: DateTime(2027, 1, 19),
            ratePerNightPkr: 9000),
      ]);
      expect(_labels(d), ['15-day stay']);
      expect(invoiceDaysTags(d).single.detail, contains('5 Jan 2027'));
      expect(invoiceDaysTags(d).single.detail, contains('19 Jan 2027'));
    });

    test('package nights: 14 nights is a 15-day stay', () {
      final d = _doc('C', [
        packageLine(title: 'Umrah 14 nights', nights: 14,
            pricePerPersonPkr: 250000),
      ]);
      expect(_labels(d), ['15-day stay']);
    });

    test('stay and a longer visa both show, each its own days', () {
      final d = _doc('D', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '30 days', feePkr: 40000),
        hotelLine(
            hotel: 'Badar Al Maasa',
            city: 'Makkah',
            checkIn: DateTime(2027, 1, 5),
            checkOut: DateTime(2027, 1, 12),
            ratePerNightPkr: 9000),
        hotelLine(
            hotel: 'Al Ansar',
            city: 'Madinah',
            checkIn: DateTime(2027, 1, 12),
            checkOut: DateTime(2027, 1, 19),
            ratePerNightPkr: 8000),
      ]);
      // 5 Jan to 19 Jan = 15 days; the visa itself is 30.
      expect(_labels(d), ['15-day stay', '30-day visa']);
    });

    test('stay equal to the visa is said once', () {
      final d = _doc('E', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '15 days', feePkr: 40000),
        packageLine(title: 'Umrah', nights: 14,
            pricePerPersonPkr: 250000),
      ]);
      expect(_labels(d), ['15 days']);
    });

    test('travel details on the invoice count too', () {
      final d = _doc('F', [
        const InvoiceItem(title: 'Umrah package', unitPkr: 250000),
      ], travel: {
        'flights': [
          {'departOn': '2027-02-01', 'returnOn': '2027-02-15'},
        ],
      });
      expect(_labels(d), ['15-day stay']);
    });

    test('no dates and no duration: no tag, nothing invented', () {
      final d = _doc('G', [
        const InvoiceItem(title: 'Visa · Umrah', unitPkr: 40000),
        const InvoiceItem(title: 'Transport · Jeddah to Makkah',
            unitPkr: 20000),
      ]);
      expect(invoiceDaysTags(d), isEmpty);
    });

    test('a receipt never carries the tag', () {
      final d = _doc('H', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '30 days', feePkr: 40000),
      ], kind: 'receipt');
      expect(invoiceDaysTags(d), isEmpty);
    });

    test('different visa durations on one invoice each show', () {
      final d = _doc('I', [
        visaLine(visaType: 'Visit visa', country: 'Dubai UAE',
            duration: '30 days', travellers: 2, feePkr: 20000),
        visaLine(visaType: 'Visit visa', country: 'Dubai UAE',
            duration: '60 days', feePkr: 30000),
      ]);
      expect(_labels(d), ['30-day visa', '60-day visa']);
    });
  });

  testWidgets('tag stands beside the invoice row and on open',
      (t) async {
    await t.runAsync(() async {
      Future<void> load(String family, String file) async {
        final l = FontLoader(family)
          ..addFont(File('assets/google_fonts/$file')
              .readAsBytes()
              .then((b) => ByteData.view(b.buffer)));
        await l.load();
      }

      await load('Inter', 'Inter-Regular.ttf');
      await load('Roboto', 'Inter-Regular.ttf');
      await load('Inter_w400', 'Inter-Regular.ttf');
      await load('Inter_w500', 'Inter-Medium.ttf');
      await load('Inter_w600', 'Inter-SemiBold.ttf');
      await load('Inter_w700', 'Inter-Bold.ttf');
      await loadMaterialIconsFont();
    });
    t.view.physicalSize = const Size(1500, 520);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final rows = [
      _doc('MF-INV-20261222-0001', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '30 days', travellers: 3, feePkr: 40000),
        hotelLine(
            hotel: 'Badar Al Maasa',
            city: 'Makkah',
            checkIn: DateTime(2027, 1, 5),
            checkOut: DateTime(2027, 1, 12),
            ratePerNightPkr: 9000),
        hotelLine(
            hotel: 'Al Ansar',
            city: 'Madinah',
            checkIn: DateTime(2027, 1, 12),
            checkOut: DateTime(2027, 1, 19),
            ratePerNightPkr: 8000),
      ]),
      _doc('MF-INV-20261222-0002', [
        visaLine(visaType: 'Visit visa', country: 'Dubai UAE',
            duration: '30 days', travellers: 2, feePkr: 20000),
      ], customer: 'Al Noor Travels'),
      _doc('MF-INV-20261222-0003', [
        packageLine(title: 'Ramadan Umrah', nights: 20,
            pricePerPersonPkr: 350000),
      ], customer: 'Skyline Travel'),
      _doc('MF-INV-20261222-0004', [
        const InvoiceItem(title: 'Transport · Jeddah to Makkah',
            unitPkr: 20000),
      ], customer: 'City Tours'),
    ];
    await t.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Invoices & Receipts',
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                const Text(
                    'Har invoice ke saath din ka tag — stay aur visa, '
                    'jo entered hai wahi.'),
                const SizedBox(height: 14),
                Expanded(
                  child: AppTable<InvoiceDoc>(
                    stateKey: 'invoice-days-shot',
                    rows: rows,
                    rowId: (d) => d.id,
                    columns: invoiceColumns(),
                    showSearch: false,
                  ),
                ),
                const Divider(),
                const Text('Invoice khulne par / Costs and vendors par:',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                InvoiceDaysTags(rows.first),
              ],
            ),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('15-DAY STAY'), findsWidgets);
    expect(find.text('30-DAY VISA'), findsWidgets);
    expect(find.text('21-DAY STAY'), findsOneWidget);
    // The transport-only invoice earned no tag.
    expect(
        find.byKey(const ValueKey(
            'invoice-days-MF-INV-20261222-0004-1-day stay')),
        findsNothing);
    final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('invoice-days-tag/01-invoice-days-tag.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
