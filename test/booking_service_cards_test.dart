// Owner, 25 Dec 2026: Booking CRM opens service-wise — a card for
// every service (Hotels, Visas, Transport, Air tickets, Packages and
// the rest), a card click opens only that service's bookings, and
// "All bookings" brings everything back. Consistency, colour grading
// and the premium layout stay the console's own navy system.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';

import 'support/console_look.dart';
import 'support/test_output.dart';

ConfirmedBooking _booking(String number, String customer,
        List<BookingComponent> components) =>
    ConfirmedBooking(
      number: number,
      customerName: customer,
      createdAt: DateTime.utc(2026, 12, 20),
      travelStartAt: DateTime.utc(2027, 1, 14),
      assignedTo: 'areeba@example.test',
      components: components,
    );

BookingComponent _c(String id, String kind, String title) =>
    BookingComponent(id: id, kind: kind, fields: {'title': title});

final _rows = [
  _booking('MF-BKG-1', 'Hotel Guest', [_c('a', 'hotel', 'Hotel · Test Makkah')]),
  _booking('MF-BKG-2', 'Visa Guest', [_c('b', 'visa', 'Umrah Visa')]),
  _booking('MF-BKG-3', 'Mixed Guest', [
    _c('c', 'flight', 'Hotel · Test Madinah'),
    _c('d', 'flight', 'Umrah Visa'),
    _c('e', 'transport', 'Transport · Jeddah to Makkah'),
  ]),
  _booking('MF-BKG-4', 'Ticket Guest',
      [_c('f', 'flight', 'Air ticket · Test Air')]),
  _booking('MF-BKG-5', 'Package Guest',
      [_c('g', 'umrah', 'Umrah package · 15 days')]),
  _booking('MF-BKG-6', 'Other Guest', [_c('h', 'other', 'Other service')]),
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
  setUpAll(_fonts);
  group('service cards', () {
    test('every service has a card, All bookings first', () {
      expect(kBookingServiceCards.map((c) => c.label), [
        'All bookings',
        'Hotels',
        'Visas',
        'Air tickets',
        'Transport',
        'Packages',
        'Tours',
        'Other services',
      ]);
    });

    test('counts follow the entered service, mixed booking in each', () {
      expect(bookingServiceCardCount(_rows, 'all'), 6);
      expect(bookingServiceCardCount(_rows, 'hotel'), 2);
      expect(bookingServiceCardCount(_rows, 'visa'), 2);
      expect(bookingServiceCardCount(_rows, 'flight'), 1);
      expect(bookingServiceCardCount(_rows, 'transport'), 1);
      expect(bookingServiceCardCount(_rows, 'package'), 1);
      expect(bookingServiceCardCount(_rows, 'tour'), 0);
      expect(bookingServiceCardCount(_rows, 'other'), 1);
    });

    testWidgets('cards show, hotel click shows only hotels, '
        'All brings everything back', (tester) async {
      tester.view.physicalSize = const Size(1500, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            confirmedBookingsProvider.overrideWith((ref) => Stream.value(_rows)),
            myBookingsProvider.overrideWithValue(_rows),
            invoicesProvider.overrideWith((ref) => Stream.value(const [])),
            staffListProvider.overrideWith((ref) => Stream.value(const [])),
            staffSelfProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp(
            theme: consoleTheme(cc, AppTheme.console),
            builder: consoleLookBuilder,
            home: Scaffold(
              body: RepaintBoundary(
                key: key,
                child: const AdminBookingCrmSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      for (final id in [
        'all', 'hotel', 'visa', 'flight', 'transport', 'package', 'other'
      ]) {
        expect(find.byKey(ValueKey('crm-service-card-$id')), findsOneWidget,
            reason: id);
      }
      expect(find.text('Hotels'), findsWidgets);

      Future<void> shot(String name) async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1.4);
          final bytes =
              await image.toByteData(format: ui.ImageByteFormat.png);
          testOutputFile(name)
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      await shot('booking-service-cards/01-service-cards.png');

      await tester.tap(find.byKey(const ValueKey('crm-service-card-hotel')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Hotel Guest'), findsWidgets);
      expect(find.textContaining('Visa Guest'), findsNothing);
      expect(find.textContaining('Ticket Guest'), findsNothing);
      await shot('booking-service-cards/02-hotels-only.png');

      await tester.tap(find.byKey(const ValueKey('crm-service-card-visa')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Visa Guest'), findsWidgets);
      expect(find.textContaining('Hotel Guest'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('crm-service-card-all')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Hotel Guest'), findsWidgets);
      expect(find.textContaining('Visa Guest'), findsWidgets);
    });
  });
}
