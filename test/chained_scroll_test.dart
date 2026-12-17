import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/scroll/chained_scroll.dart';

Widget _page({ScrollBehavior? behavior, TargetPlatform? platform}) => MaterialApp(
      scrollBehavior: behavior,
      theme: ThemeData(platform: platform),
      home: Scaffold(
        body: ListView(key: const ValueKey('outer'), children: [
          const SizedBox(height: 200, child: Text('top')),
          SizedBox(
            height: 500,
            child: ListView(key: const ValueKey('inner'), children: [
              for (var i = 0; i < 20; i++)
                SizedBox(height: 60, child: Text('row $i')),
            ]),
          ),
          const SizedBox(height: 900, child: Text('below')),
        ]),
      ),
    );

double _px(WidgetTester t, String key) => t
    .state<ScrollableState>(find.descendant(
        of: find.byKey(ValueKey(key)), matching: find.byType(Scrollable)).first)
    .position
    .pixels;

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform: a drag past the end of an inner list moves the page',
        (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
          _page(behavior: const ChainedScrollBehavior(), platform: platform));
      // The inner list has 700 px to give; the finger asks for 1500.
      for (var i = 0; i < 5; i++) {
        await t.drag(find.byKey(const ValueKey('inner')), const Offset(0, -300),
            warnIfMissed: false);
        await t.pumpAndSettle();
      }
      expect(_px(t, 'outer'), greaterThan(300),
          reason: 'the page took what the list could not');
      // And back up again: the inner list first, then the page.
      for (var i = 0; i < 8; i++) {
        await t.dragFrom(const Offset(195, 300), const Offset(0, 300));
        await t.pumpAndSettle();
      }
      expect(_px(t, 'outer'), 0);
    });
  }

  testWidgets('without it the page stays where it was (the defect)', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_page(platform: TargetPlatform.android));
    for (var i = 0; i < 5; i++) {
      await t.drag(find.byKey(const ValueKey('inner')), const Offset(0, -300),
          warnIfMissed: false);
      await t.pumpAndSettle();
    }
    expect(_px(t, 'outer'), 0);
    expect(_px(t, 'inner'), 700);
  });
}
