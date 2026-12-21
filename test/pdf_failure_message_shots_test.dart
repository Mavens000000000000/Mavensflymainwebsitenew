// Owner decision D18 (21 Dec): "Approve all, pictures first". The plain
// PDF failure message is shown before and after, on a laptop and on a
// 390 px phone, before it goes live (review R1-PROC-01).
//
// Each picture puts the live console's words next to Release 1's for
// one cause: too many pages, the 30-minute job limit, a font that did
// not load, and two unknown errors (a fault in the program, and a
// printer's own plain words). The "after" screen is the real
// runPdfGuarded on the app's root messenger. The "before" screen shows
// the words the live runPdfGuarded builds (copied below from main
// 7af12b1c; the runner and showRootSnack are the same on main since)
// through the same message bar. The page behind is a plain stand-in.
//
// Pictures: build/test-output/pdf-failure-message-2026-12-21/.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/pdf_deliver.dart';
import 'package:pdf/pdf.dart';

import 'support/test_output.dart';

const _folder = 'pdf-failure-message-2026-12-21/screenshots';

/// The words the live console shows (main 7af12b1c,
/// lib/core/utils/export/pdf_deliver.dart, runPdfGuarded): the job
/// limit has its own sentence; anything else is the raw error after a
/// colon, cut at 180 characters.
String _liveWords(Object e, {String label = 'PDF'}) {
  if (e is TimeoutException) {
    return 'The $label is taking too long. You can press the button again.';
  }
  final why = e.toString().replaceAll(RegExp(r'\s+'), ' ');
  return 'Could not build the $label: '
      '${why.length > 180 ? '${why.substring(0, 180)}…' : why}';
}

/// What [fault] throws.
Object _thrown(Object? Function() fault) {
  try {
    fault();
  } catch (e) {
    return e;
  }
  throw StateError('nothing was thrown');
}

String? _none() => null;

final _cases = <(String, String, Object)>[
  (
    '01-too-many-pages',
    'Too many pages',
    const PdfTooBigPageException(
        'This widget created more than 10000 pages. This may be an issue '
        'in the widget or the document. See https://pub.dev/documentation/'
        'pdf/latest/widgets/MultiPage-class.html'),
  ),
  (
    '02-took-too-long',
    'The 30-minute job limit ran out',
    TimeoutException('Future not completed', pdfJobLimit),
  ),
  (
    '03-font-not-loaded',
    'A font did not load',
    FlutterError('Unable to load asset: '
        '"assets/google_fonts/Nunito-Regular.ttf".\n'
        'The asset does not exist or has empty data.'),
  ),
  (
    '04-unknown-program-fault',
    'Unknown error: a fault in the program (a null value)',
    _thrown(() => _none()!),
  ),
  (
    '05-unknown-printer-words',
    "Unknown error: the printer's own plain words",
    PlatformException(
        code: 'no-printer', message: 'Printing is not available'),
  ),
];

final _liveKey = GlobalKey<ScaffoldMessengerState>();

/// showRootSnack (lib/core/utils/app_messenger.dart), on the "before"
/// screen's messenger.
void _showLive(String message) => _liveKey.currentState!
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    content: Text(message),
    duration: const Duration(seconds: 6),
    persist: false,
    backgroundColor: const Color(0xFFC62828),
  ));

const _pad = 24.0;
const _label = 44.0;
const _title = 56.0;
const _ink = Color(0xFF14213D);

/// One screen of [size] with its own messenger: a plain page where a
/// PDF was asked for.
Widget _screen(Size size, GlobalKey<ScaffoldMessengerState> messenger) =>
    SizedBox.fromSize(
      size: size,
      child: MediaQuery(
        data: MediaQueryData(size: size),
        child: ScaffoldMessenger(
          key: messenger,
          child: Scaffold(
            appBar: AppBar(title: const Text('Party statement')),
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Test Agent · 1 Dec 2026 to 21 Dec 2026'),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () {},
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Download PDF'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

Widget _labelled(String label, Size size,
        GlobalKey<ScaffoldMessengerState> messenger, Key key) =>
    SizedBox(
      key: key,
      width: size.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _label,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600, color: _ink)),
            ),
          ),
          Container(
            foregroundDecoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF9AA5B8))),
            child: _screen(size, messenger),
          ),
        ],
      ),
    );

/// "Before" and "after" one above the other on a laptop, side by side
/// on a phone. Returns the picture's size with the widget.
(Widget, Size) _pair(String title, Size screen, {required bool sideBySide}) {
  final before = _labelled('Before: the live console today', screen,
      _liveKey, const ValueKey('before'));
  final after = _labelled(
      'After: Release 1', screen, rootMessengerKey, const ValueKey('after'));
  final size = sideBySide
      ? Size(_pad * 3 + screen.width * 2, _pad * 2 + _title + _label + screen.height)
      : Size(_pad * 2 + screen.width,
          _pad * 3 + _title + (_label + screen.height) * 2);
  final widget = SizedBox.fromSize(
    size: size,
    child: Material(
      color: const Color(0xFFF1F3F6),
      child: Padding(
        padding: const EdgeInsets.all(_pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: _title,
              child: Text('When a PDF fails: $title',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700, color: _ink)),
            ),
            if (sideBySide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [before, const SizedBox(width: _pad), after],
              )
            else ...[before, const SizedBox(height: _pad), after],
          ],
        ),
      ),
    ),
  );
  return (widget, size);
}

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

var _fontsLoaded = false;

void main() {
  const devices = [
    ('laptop', Size(1366, 768), false, 1.0),
    ('phone-390', Size(390, 844), true, 2.0),
  ];
  for (final (name, title, error) in _cases) {
    for (final (device, screen, sideBySide, ratio) in devices) {
      testWidgets('$name on a $device: the live words next to the new ones',
          (t) async {
        if (!_fontsLoaded) {
          await t.runAsync(_fonts);
          _fontsLoaded = true;
        }
        final (widget, size) = _pair(title, screen, sideBySide: sideBySide);
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: RepaintBoundary(key: const ValueKey('shot'), child: widget),
        ));

        // Before: the live console's words. After: the real runner.
        final live = _liveWords(error);
        _showLive(live);
        unawaited(runPdfGuarded(() async => throw error));
        await t.pumpAndSettle();

        Finder on(String side, Finder f) =>
            find.descendant(of: find.byKey(ValueKey(side)), matching: f);
        expect(on('before', find.text(live)), findsOneWidget);
        expect(on('after', find.text(pdfFailureMessage(error))),
            findsOneWidget);
        expect(on('after', find.textContaining('Preparing')), findsNothing);
        for (final raw in ['Exception', 'Error', '#0', 'http', 'null,']) {
          expect(on('after', find.textContaining(raw)), findsNothing,
              reason: raw);
        }

        final boundary = t.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('shot')));
        await t.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: ratio);
          final bytes =
              await image.toByteData(format: ui.ImageByteFormat.png);
          testOutputFile('$_folder/$name-$device.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });

        // Let both messages run out, so nothing is left ticking.
        await t.pump(const Duration(seconds: 30));
        await t.pumpAndSettle();
      });
    }
  }
}
