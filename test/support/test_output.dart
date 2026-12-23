// Where a test writes its pictures and sample files, and where it finds
// the Material icon font: the same on every computer.
//
// Release 1 (21 Dec, "checks green"): seventeen tests failed because
// they read the icon font from one developer's own Flutter folder
// ($HOME/workspace/.flutter-sdk/...) and wrote pictures into folders
// beside the checkout that only that computer had; two more passed here
// only because this machine happens to keep Flutter in ~/flutter-sdk,
// and would fail on GitHub's runner. Others wrote outside the checkout
// and left folders behind (../vendor-cost-fix-…, ../screenshots, …).
//
// Now every picture and sample goes under build/test-output/ (build/ is
// ignored by .gitignore, so nothing generated is ever committed), and
// the font comes from the Flutter SDK that is running the test — the
// lookup the golden tests already use (FLUTTER_ROOT, which the flutter
// tool exports here and on the runner), skipped when it is not there.
import 'dart:io';

import 'package:flutter/services.dart';

/// The folder for one test's output: build/test-output/[name], created
/// on first use. [name] may hold sub-folders ('statements/screenshots').
Directory testOutputDir(String name) =>
    Directory('build/test-output/$name')..createSync(recursive: true);

/// A file under build/test-output/, its folder created: write to it.
File testOutputFile(String path) {
  final file = File('build/test-output/$path');
  file.parent.createSync(recursive: true);
  return file;
}

/// The Material icon font of the SDK running this test, or null when it
/// cannot be found. FLUTTER_ROOT first; then the engine's own folder
/// (the test runs inside `sdk/bin/cache/artifacts/engine/host/`).
File? materialIconsFontFile() {
  const font = 'material_fonts/MaterialIcons-Regular.otf';
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final candidates = [
    if (root.isNotEmpty) '$root/bin/cache/artifacts/$font',
    '${File(Platform.resolvedExecutable).parent.parent.parent.path}/$font',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (file.existsSync()) return file;
  }
  return null;
}

/// Loads the Material icon font when the SDK has it. Without it a
/// picture shows empty boxes for icons; the test itself still runs.
Future<void> loadMaterialIconsFont() async {
  final file = materialIconsFontFile();
  if (file == null) return;
  final loader = FontLoader('MaterialIcons')
    ..addFont(file.readAsBytes().then((b) => ByteData.view(b.buffer)));
  await loader.load();
}

/// The console's own letters. A test draws every letter as a square
/// otherwise, so a text measures twice as wide as staff see it.
Future<void> loadConsoleFonts() async {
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
  await loadMaterialIconsFont();
}
