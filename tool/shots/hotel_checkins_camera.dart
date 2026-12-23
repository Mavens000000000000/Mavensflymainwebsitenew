import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';

/// The camera of the Hotel check-ins pictures: the console's own letters,
/// the width a page really gets, and a height that ends where the page
/// ends, so that no card, week or line is cut in the middle.
///
/// 1280 and 1440 are the widths of the WINDOW: the side menu takes 248 of
/// them, so the page is drawn 1,032 and 1,192 px wide.
final _out = Platform.environment['OUT'] ?? 'build/shots';
final shotsAtNight = (Platform.environment['NIGHT'] ?? '').isNotEmpty;

const _menu = 248.0;
final _frame = GlobalKey();

/// Call once, in setUpAll.
Future<void> loadShotFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  const weights = {
    'Regular': 400,
    'Medium': 500,
    'SemiBold': 600,
    'Bold': 700,
    'ExtraBold': 800,
  };
  Future<void> load(String name, Uint8List bytes) => (FontLoader(name)
        ..addFont(Future.value(ByteData.view(bytes.buffer))))
      .load();
  for (final e in weights.entries) {
    final bytes =
        File('assets/google_fonts/Inter-${e.key}.ttf').readAsBytesSync();
    await load('Inter_${e.value}', bytes);
    await load('Inter', bytes);
    if (e.value == 400) await load('Roboto', bytes);
  }
  await load(
      'MaterialIcons',
      File('/root/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/'
              'MaterialIcons-Regular.otf')
          .readAsBytesSync());
}

Future<void> _size(WidgetTester t, Size size) async {
  t.view.physicalSize = size;
  await t.binding.setSurfaceSize(size);
  await t.pumpAndSettle();
}

/// Opens [page] in a window [window] wide. [scope] puts the made-up data
/// round the app.
Future<void> openShot(WidgetTester t, double window, double height,
    Widget page, Widget Function(Widget app) scope) async {
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  addTearDown(() => t.binding.setSurfaceSize(null));
  setConsoleBrightness(shotsAtNight);
  addTearDown(() => setConsoleBrightness(false));
  await _size(t, Size(window > 600 ? window - _menu : window, height));
  await t.pumpWidget(scope(RepaintBoundary(
    key: _frame,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(backgroundColor: cc.paper, body: page),
    ),
  )));
  await GoogleFonts.pendingFonts();
  await t.pumpAndSettle();
}

/// Makes the window as tall as everything on the page.
Future<void> fitPage(WidgetTester t) async {
  await _size(t, Size(t.view.physicalSize.width, 300));
  final page =
      t.state<ScrollableState>(find.byType(Scrollable).first).position;
  // The List builds its cards as they come into sight: its end is known
  // when it has been reached.
  while (page.pixels < page.maxScrollExtent) {
    page.jumpTo(page.maxScrollExtent);
    await t.pumpAndSettle();
  }
  final all = page.viewportDimension + page.maxScrollExtent;
  page.jumpTo(0);
  await _size(t, Size(t.view.physicalSize.width, all));
  expect(page.maxScrollExtent, 0, reason: 'the whole page is in sight');
}

ScrollPosition _dialog(WidgetTester t) => t
    .state<ScrollableState>(find
        .descendant(
            of: find.byType(AlertDialog), matching: find.byType(Scrollable))
        .first)
    .position;

/// Makes the window as tall as everything in the dialog that is open.
Future<void> fitDialog(WidgetTester t) async {
  await _size(
      t,
      Size(t.view.physicalSize.width,
          t.view.physicalSize.height + _dialog(t).maxScrollExtent));
  expect(_dialog(t).maxScrollExtent, 0, reason: 'the whole dialog is in sight');
}

/// Scrolls the open dialog, which [fitDialog] has fitted, to [heading] and
/// ends the window where the dialog ends.
Future<void> fitDialogFrom(WidgetTester t, Finder heading) async {
  final area = find
      .descendant(of: find.byType(AlertDialog), matching: find.byType(Scrollable))
      .first;
  final above = t.getTopLeft(heading).dy - t.getTopLeft(area).dy;
  await _size(
      t,
      Size(t.view.physicalSize.width,
          t.view.physicalSize.height - above.floorToDouble()));
  _dialog(t).jumpTo(_dialog(t).maxScrollExtent);
  await t.pumpAndSettle();
}

/// Writes `name.png` to `OUT`, else to build/shots.
Future<void> shoot(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  final b = _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name${shotsAtNight ? '-night' : ''}.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}
