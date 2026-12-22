/// Pictures of the console, for the owner to look at: the console's real
/// fonts, at the sizes its staff work at, two pixels to every one.
///
/// The pictures go into a folder of the test's own, which is deleted
/// afterwards, so the suite writes nothing anywhere else on any computer.
/// To keep them, name a folder:
///
///     MF_SHOTS_DIR=/some/folder flutter test test/excess_amount_shots_test.dart
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _frame = ValueKey('shot-frame');

/// The folder of this run: the one `MF_SHOTS_DIR` names, else a temporary
/// one ([deleteOwnShots]).
Directory? _folder;
bool get _kept => (Platform.environment['MF_SHOTS_DIR'] ?? '').isNotEmpty;
Directory shotsFolder() => _folder ??= _kept
    ? (Directory(Platform.environment['MF_SHOTS_DIR']!)
      ..createSync(recursive: true))
    : Directory.systemTemp.createTempSync('mf_shots_');

/// For `tearDownAll`.
void deleteOwnShots() {
  if (!_kept) _folder?.deleteSync(recursive: true);
  _folder = null;
}

/// The fonts the console ships, under every name its styles ask for. A test
/// has none of them: without this each letter and icon is an empty box. For
/// `setUpAll`.
Future<void> loadConsoleFonts() async {
  Future<void> load(String family, List<File> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await loader.load();
  }

  File inter(String weight) => File('assets/google_fonts/Inter-$weight.ttf');
  const weights = {
    'regular': 'Regular',
    '500': 'Medium',
    '600': 'SemiBold',
    '700': 'Bold',
    '800': 'ExtraBold',
  };
  for (final e in weights.entries) {
    await load('Inter_${e.key}', [inter(e.value)]);
  }
  // Styles without a face of their own fall back to these two names.
  for (final family in ['Inter', 'Roboto']) {
    await load(family, [for (final w in weights.values) inter(w)]);
  }
  // Material's icons come with the Flutter that runs the test:
  // …/bin/cache/artifacts/engine/linux-x64/flutter_tester.
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  final icons =
      File('${artifacts.path}/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) await load('MaterialIcons', [icons]);
}

/// A widget test whose pictures show shadows as shadows. (A test paints
/// them as solid blocks otherwise.)
void testShots(String what, Future<void> Function(WidgetTester t) body) =>
    testWidgets(what, (t) async {
      debugDisableShadows = false;
      try {
        await body(t);
      } finally {
        debugDisableShadows = true;
      }
    });

/// Shows [app], a whole MaterialApp, in a window of [size].
Future<void> pumpForShots(WidgetTester t, Widget app, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(key: _frame, child: app));
  await t.pumpAndSettle();
}

/// Writes the window as it is now to `<name>.png`, at two pixels to one,
/// and answers the file.
Future<File> shoot(WidgetTester t, String name) async {
  expect(t.takeException(), isNull, reason: 'nothing runs over its edge');
  final frame = t.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
  final file = File('${shotsFolder().path}/$name.png');
  await t.runAsync(() async {
    final image = await frame.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    file.writeAsBytesSync(png!.buffer.asUint8List());
  });
  return file;
}
