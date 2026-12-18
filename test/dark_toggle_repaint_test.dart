// Switching to dark mode repaints screens that are `const` and read
// the palette at build time (the Posting Center stayed half light).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';

class _Card extends StatelessWidget {
  const _Card();
  @override
  Widget build(BuildContext context) =>
      ColoredBox(key: const ValueKey('card'), color: cc.surface);
}

void main() {
  testWidgets('a const screen takes the night colours when dark is switched on',
      (t) async {
    addTearDown(() => setConsoleBrightness(false));
    await t.pumpWidget(const MaterialApp(home: _Card()));
    Color shown() =>
        t.widget<ColoredBox>(find.byKey(const ValueKey('card'))).color;
    expect(shown(), ConsolePalette.light.surface);
    setConsoleBrightness(true);
    await t.pump();
    expect(shown(), ConsolePalette.night.surface);
    setConsoleBrightness(false);
    await t.pump();
    expect(shown(), ConsolePalette.light.surface);
  });
}
