// Owner, 20 Dec: Gill Travel Quick view showed CONFIRMED with ten
// AIR TICKET chips although the services were mixed. Every chip must
// name its own service — the entered line wins over a stamped kind.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';

BookingComponent _c(String id, String kind, String title) => BookingComponent(
      id: id,
      kind: kind,
      sellPkr: 100000,
      fields: {'title': title},
    );

// As stored on the owner's booking: every leg stamped 'flight' by the
// invoice department, the entered titles mixed.
final _booking = ConfirmedBooking(
  number: 'MF-BKG-261219-112439',
  customerName: 'Gill Travel',
  phone: '0300 1234567',
  components: [
    _c('1', 'flight', 'Umrah Visa · Saudia · 15 Days'),
    _c('2', 'flight', 'Hotel · Badar Al Maasa, Makkah · Double'),
    _c('3', 'flight', 'Hotel · Swissotel, Madinah · Triple'),
    _c('4', 'flight', 'Air ticket · Adeeba Shahzad · Airblue (PA)'),
    _c('5', 'flight', 'Transport · Makkah to Madinah · Coaster'),
    _c('6', 'hotel', ''),
  ],
);

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await loader.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  final icons = FontLoader('MaterialIcons')
    ..addFont(File(
            '${Platform.environment['HOME']}/workspace/.flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .readAsBytes()
        .then((b) => ByteData.view(b.buffer)));
  await icons.load();
}

void main() {
  test('each chip names its own service, not the department stamp', () {
    expect(
      [for (final c in _booking.components) componentServiceLabel(c)],
      ['Visa', 'Hotel', 'Hotel', 'Air ticket', 'Transport', 'Hotel'],
    );
  });

  testWidgets('Quick view chips are mixed, screenshot', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(900, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: bookingCrmPeek(
                _booking, DateTime(2026, 12, 20), const []),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('AIR TICKET'), findsOneWidget);
    expect(find.text('VISA'), findsOneWidget);
    expect(find.text('HOTEL'), findsNWidgets(3));
    expect(find.text('TRANSPORT'), findsOneWidget);
    final boundary =
        t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('../statements-agents-2026-12-20/screenshots/'
              '07-quick-view-mixed-services.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
