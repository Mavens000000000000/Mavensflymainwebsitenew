import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/widgets/gold_button.dart';

/// The primary CTA must survive being hovered.
///
/// `Magnetic` — the lean-toward-the-cursor effect on GoldButton — sized
/// its pull from the constraints handed down by a LayoutBuilder. Every
/// enquiry form on the site puts its submit button in a Column, and a
/// Column offers its children a maxHeight of `double.infinity`, so the
/// pull worked out to `(localY - infinity / 2) * 0.28` = negative
/// infinity. Transform.translate carried the button infinitely far up
/// the screen and the GestureDetector went with it: on desktop, "Send
/// Inquiry" vanished the instant the cursor touched it and could not be
/// clicked at all. Twenty-six screens use GoldButton.
///
/// A browser probe caught it (rest 10,805 CTA-blue pixels, hovered 0),
/// but that needs a release build, a server and a real Chromium. This is
/// the same invariant in a form that runs in a second: hover the button
/// where it is worst — an unbounded Column, a mouse, no reduced-motion
/// request — and require that it stays put and stays clickable.
void main() {
  /// The widest the CTA is ever allowed to travel. Magnetic clamps to
  /// 14; the slack is for the elastic overshoot on release.
  const maxTravel = 24.0;

  Widget harness(VoidCallback onPressed) => MediaQuery(
        // 1400 logical px: wide enough that `context.isMobile` is false,
        // which is what gates the effect on. disableAnimations false is
        // the other gate — under prefers-reduced-motion Magnetic returns
        // its child untouched and this test would pass vacuously.
        data: const MediaQueryData(
          size: Size(1400, 900),
          disableAnimations: false,
        ),
        child: MaterialApp(
          home: Scaffold(
            // Deliberately a Column, deliberately not wrapped in anything
            // that bounds it. This is the shape of every enquiry form on
            // the site, and it is the shape that broke.
            body: Column(
              children: [
                GoldButton(label: 'Send Inquiry', onPressed: onPressed),
              ],
            ),
          ),
        ),
      );

  testWidgets('stays on screen and stays clickable while hovered',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(harness(() => taps++));
    await tester.pumpAndSettle();

    final button = find.byType(GoldButton);
    final rest = tester.getCenter(button);

    // A real pointer arrives off-centre and low — the corner is where the
    // arithmetic was furthest wrong.
    final size = tester.getSize(button);
    final approach = rest + Offset(size.width * 0.25, size.height * 0.25);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(approach);
    await tester.pumpAndSettle();

    final hovered = tester.getCenter(button);
    final travel = hovered - rest;
    expect(travel.dx.abs(), lessThan(maxTravel),
        reason: 'the CTA slid $travel horizontally when hovered');
    expect(travel.dy.abs(), lessThan(maxTravel),
        reason: 'the CTA slid $travel vertically when hovered');
    expect(hovered.dy.isFinite && hovered.dx.isFinite, isTrue,
        reason: 'the CTA left the coordinate system entirely');

    // The point of the button. Tap where the cursor actually rests,
    // not where the button started — a click that only lands on the
    // pre-hover position is a click no visitor can make.
    await tester.tapAt(approach);
    await tester.pump();
    expect(taps, 1, reason: 'hovering the CTA made it impossible to press');
  });

  testWidgets('is left completely alone under reduced motion',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(
        size: Size(1400, 900),
        disableAnimations: true,
      ),
      child: MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              GoldButton(label: 'Send Inquiry', onPressed: () => taps++),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final button = find.byType(GoldButton);
    final rest = tester.getCenter(button);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(rest + const Offset(20, 8));
    await tester.pumpAndSettle();

    expect(tester.getCenter(button), rest);
    await tester.tapAt(rest);
    await tester.pump();
    expect(taps, 1);
  });
}
