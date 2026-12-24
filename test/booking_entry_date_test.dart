// Owner, 24 Dec 2026: "Booking CRM mein add ki hui entries ki entry
// date show nahi ho rahi."
//
// The date was stored on every booking (`createdAt`, stamped by every
// creation path) but the board's column for it was labelled "Booked"
// and hidden by default, so every fresh load hid it; the peek and the
// booking detail never showed it at all. The column is now "Entry
// date", visible by default, and the peek and detail carry it too.
// An older entry with no `createdAt` reads its `confirmedAt` (for a
// booking made from an invoice, the invoice's own creation moment);
// neither stored, no date — nothing is invented, and `updatedAt`
// never stands in, because it moves on every edit.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

import 'support/test_output.dart';

final _now = DateTime.utc(2026, 12, 24, 16);

ConfirmedBooking _booking({
  required String number,
  required String customer,
  DateTime? createdAt,
  DateTime? confirmedAt,
  DateTime? updatedAt,
  DateTime? travelStartAt,
  String createdBy = '',
}) =>
    ConfirmedBooking(
      number: number,
      customerName: customer,
      createdAt: createdAt,
      confirmedAt: confirmedAt,
      updatedAt: updatedAt,
      travelStartAt: travelStartAt,
      createdBy: createdBy,
      assignedTo: 'areeba@mavensflytravel.com',
      components: const [
        BookingComponent(id: 'c1', kind: 'visa', fields: {'title': 'Umrah Visa'}),
      ],
    );

final _rows = [
  _booking(
    number: 'MF-BKG-261219-0001',
    customer: 'Gill Travel',
    createdAt: DateTime.utc(2026, 12, 19, 7),
    travelStartAt: DateTime.utc(2026, 12, 31, 19),
    createdBy: 'mavensflytravelandtours@gmail.com',
  ),
  // An older entry with no createdAt stamp: its confirmedAt is the
  // entry date it shows.
  _booking(
    number: 'MF-BKG-261220-0002',
    customer: 'Tripspot Travels',
    confirmedAt: DateTime.utc(2026, 12, 20, 5),
    updatedAt: DateTime.utc(2026, 12, 24, 10),
    travelStartAt: DateTime.utc(2027, 1, 13, 19),
  ),
  // Neither stored: no date, never an invented one.
  _booking(
    number: 'MF-BKG-261221-0003',
    customer: 'No Date Travels',
    updatedAt: DateTime.utc(2026, 12, 24, 10),
  ),
];

Future<void> _fonts() async {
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
}

void main() {
  group('entry date on the Booking CRM board', () {
    test('the column is named Entry date and visible by default', () {
      final col = bookingCrmColumns(_now, const [])
          .firstWhere((c) => c.id == 'booked');
      expect(col.label, 'Entry date');
      expect(col.hiddenByDefault, isFalse);
    });

    test('a stamped entry shows its created date', () {
      final col = bookingCrmColumns(_now, const [])
          .firstWhere((c) => c.id == 'booked');
      expect(col.text(_rows[0]), contains('19 Dec'));
    });

    test('an older entry without createdAt shows its confirmed date, '
        'never its updated date', () {
      final col = bookingCrmColumns(_now, const [])
          .firstWhere((c) => c.id == 'booked');
      expect(col.text(_rows[1]), contains('20 Dec'));
      expect(_rows[1].entryAt, DateTime.utc(2026, 12, 20, 5));
    });

    test('no stored date stays blank, nothing invented', () {
      final col = bookingCrmColumns(_now, const [])
          .firstWhere((c) => c.id == 'booked');
      expect(col.text(_rows[2]), '—');
      expect(_rows[2].entryAt, isNull);
    });
  });

  testWidgets('the board shows Entry date beside every entry', (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1700, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Booking CRM',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Expanded(
                  child: AppTable<ConfirmedBooking>(
                    stateKey: 'booking-entry-date-shot',
                    rows: _rows,
                    rowId: (b) => b.number,
                    columns: bookingCrmColumns(_now, const []),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('Entry date'), findsOneWidget);
    expect(find.textContaining('19 Dec'), findsWidgets);
    expect(find.textContaining('20 Dec'), findsWidgets);
    final boundary =
        t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('booking-entry-date/01-booking-crm-entry-date.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });

  testWidgets('the peek carries the entry date too', (t) async {
    await t.runAsync(_fonts);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: bookingCrmPeek(_rows[0], _now, const []),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('Entry date'), findsOneWidget);
    expect(find.textContaining('19 Dec'), findsWidgets);
  });
}
