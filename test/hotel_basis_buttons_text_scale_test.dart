// The four hotel rate bases stay in sight at large text (screens S1 of
// the review of 23 December, a major). The switch from one segmented
// control to chips that wrap was made at 580 px whatever the text size,
// so at 1366x650 with the text at 1.3 the invoice form drew the four
// segments 713 px wide in a box of about 620, and the fourth, "Total",
// lay beyond the right edge with no cue. The width the four words need
// grows with the text, so the threshold grows with it.
//
// Real fonts are loaded: the widths are the point. Every hotel, vendor
// and price is made up.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/widgets/hotel_basis_buttons.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

const _laptop = Size(1366, 650);

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(
        File(
          'assets/google_fonts/$file',
        ).readAsBytes().then((b) => ByteData.view(b.buffer)),
      );
    await loader.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
}

bool _inside(Rect r, Rect box) =>
    r.left >= box.left - 0.5 &&
    r.right <= box.right + 0.5 &&
    r.top >= box.top - 0.5 &&
    r.bottom <= box.bottom + 0.5;

void _screen(WidgetTester t, Size size, double text) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The four words of the control under [key] in sight the way the
/// review measured them: the control brought into view (never a word of
/// it, which would scroll a sideways control and hide the fault), then
/// every word inside the screen, inside its own scroll viewport and
/// touchable.
Future<void> _fourInSight(WidgetTester t, String key, Size screen) async {
  final control = find.byKey(ValueKey(key));
  expect(control, findsOneWidget);
  await t.ensureVisible(control);
  await t.pumpAndSettle();
  final vpF = find.ancestor(
    of: control,
    matching: find.byType(SingleChildScrollView),
  );
  final vp = vpF.evaluate().isEmpty
      ? (Offset.zero & screen)
      : t.getRect(vpF.first);
  for (final m in HotelRateMode.values) {
    final word = hotelBasisButtonWord(m);
    final f = find.descendant(of: control, matching: find.text(word));
    expect(f, findsOneWidget, reason: '$key: "$word"');
    final r = t.getRect(f);
    expect(
      _inside(r, Offset.zero & screen),
      isTrue,
      reason: '$key: "$word" off the screen at $r',
    );
    expect(
      _inside(r, vp),
      isTrue,
      reason: '$key: "$word" outside its viewport $vp at $r',
    );
    expect(
      f.hitTestable(),
      findsOneWidget,
      reason: '$key: "$word" cannot be touched',
    );
  }
}

Future<void> _pumpBare(WidgetTester t, double width, double text) async {
  _screen(t, const Size(1000, 600), text);
  await t.pumpWidget(
    MaterialApp(
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: HotelBasisButtons(
              controlKey: const ValueKey('bare'),
              selected: HotelRateMode.total,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

/// The invoice form's hotel service: 15 quad rooms for 60 guests.
Future<void> _openForm(WidgetTester t, Size size, double text) async {
  _screen(t, size, text);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        vendorNamesProvider.overrideWith(
          (ref) async => const <VendorName>[
            (
              id: 'VE-ZZ',
              name: 'Test Vendor One',
              code: 'VN-9',
              city: 'Makkah',
              services: ['hotels', 'hotel'],
            ),
          ],
        ),
        vendorCanAddProvider.overrideWith((ref) async => true),
      ],
      child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => FilledButton(
              onPressed: () => showInvoiceServiceFormWithCost(
                ctx,
                InvoiceService.hotel,
                costing: true,
                vendorLink: true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  for (final (key, v) in [
    ('svc-hotel', 'Sample Tower Makkah'),
    ('svc-roomType', 'Quad'),
    ('svc-rooms', '15'),
    ('svc-guests', '60'),
  ]) {
    final box = find.byKey(ValueKey(key));
    await t.ensureVisible(box);
    await t.enterText(box, v);
    await t.pumpAndSettle();
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets(
    'the control itself: 620 px holds the four segments at text 1.0 and '
    'chips at 1.3; 760 px holds the segments at 1.3',
    (t) async {
      await _pumpBare(t, 620, 1.0);
      expect(
        t.widget(find.byKey(const ValueKey('bare'))),
        isA<SegmentedButton<HotelRateMode>>(),
      );
      await _pumpBare(t, 620, 1.3);
      expect(t.widget(find.byKey(const ValueKey('bare'))), isA<Wrap>());
      expect(find.byType(ChoiceChip), findsNWidgets(4));
      await _pumpBare(t, 760, 1.3);
      expect(
        t.widget(find.byKey(const ValueKey('bare'))),
        isA<SegmentedButton<HotelRateMode>>(),
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('the invoice form on a laptop at text 1.3: the four bases of the '
      'vendor row and of the selling row are all in sight and touchable', (
    t,
  ) async {
    await _openForm(t, _laptop, 1.3);
    await _fourInSight(t, 'svc-hotel-cost-mode', _laptop);
    await _fourInSight(t, 'svc-hotel-mode', _laptop);
    // Pressed from there, the fourth basis is the choice; the empty
    // cost box follows it.
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('svc-hotel-mode')),
        matching: find.text('Total'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Actual cost per stay (total)'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'the same form at text 1.0 keeps the segmented control, the four in '
    'sight',
    (t) async {
      await _openForm(t, _laptop, 1.0);
      expect(
        t.widget(find.byKey(const ValueKey('svc-hotel-mode'))),
        isA<SegmentedButton<HotelRateMode>>(),
      );
      await _fourInSight(t, 'svc-hotel-cost-mode', _laptop);
      await _fourInSight(t, 'svc-hotel-mode', _laptop);
      expect(t.takeException(), isNull);
    },
  );
}
