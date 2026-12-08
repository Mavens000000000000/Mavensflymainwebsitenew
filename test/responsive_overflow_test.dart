import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/script_font.dart';
import 'package:mavensfly/core/routing/app_router.dart';
import 'package:mavensfly/core/widgets/gold_button.dart';
import 'package:mavensfly/main.dart';

/// No control may collapse at a phone or tablet width.
///
/// home_smoke_test.dart sweeps every route but only at 1440x900, and
/// tool/audit/viewports.mjs drives a real browser at 360/320 — where
/// Flutter's layout assertions do not run at all, because release builds
/// do not carry them. The widths in between had nothing behind them.
///
/// As it turns out they are fine: at a true 390px the primary CTAs
/// measure 288–354px. This exists so that stays true, and so the next
/// person to go looking has a harness that does not lie to them.
///
/// ── THE TRAP THIS FILE EXISTS TO DOCUMENT ───────────────────────────
///
/// `tester.binding.setSurfaceSize(Size(390, 900))` DOES NOT make the app
/// think it is on a 390px phone. It resizes the render surface, but the
/// FlutterView that MediaQuery reads is untouched, so the widget tree
/// carries on building for the default 800x600. Verified directly: with
/// setSurfaceSize(Size(390, 900)) in force, `MediaQuery.sizeOf()` inside
/// /contact's form returned **800.0**.
///
/// The result is worse than a wrong number, because it is not merely
/// inaccurate — it is a state that cannot exist. The app chooses its
/// DESKTOP layout (800 >= the 700 mobile breakpoint) and then paints it
/// into a 390px surface. Everything overflows, and all of it is fiction.
/// An investigation run through it produced thirteen "horizontal
/// overflows across nine widgets", including a claim that the Umrah
/// estimator's card was 72px wide on a phone and its CTA had twelve
/// pixels to lay out in. Measured properly, that button is 290px and
/// there are no horizontal overflows at 390, 800 or 1024 at all.
///
/// Use `tester.view.physicalSize` with an explicit `devicePixelRatio`,
/// as below. It moves the view MediaQuery actually reads.
///
/// ── WHY WIDTHS AND NOT OVERFLOWS ────────────────────────────────────
///
/// Asserting "no RenderFlex reports an overflow" was tried first and does
/// not work, for two reasons worth keeping:
///
/// 1. RenderFlex reports an overflow while PAINTING, not while laying
///    out. Any section sitting at Opacity(0) — which every homepage
///    section did while its Reveal entrance was pending — is never
///    painted, so its overflow is never reported.
/// 2. What survived that was all first-layout transients: two pages
///    mounted at once mid-transition, the incoming one laid out before
///    its responsive branches resolve. No visitor sees those frames, and
///    the only way to make them pass is to over-constrain layouts that
///    were never wrong.
///
/// A collapsed control, by contrast, is a steady state and a number.
/// Raise `minCta` to 400 and this test fails on five real buttons, so it
/// is measuring something.
void main() {
  // 390: iPhone 12/13/14. 768: iPad portrait and the tablet breakpoint.
  // 1024: iPad landscape and small laptops, where the desktop layout
  // engages at its most cramped.
  const widths = <double>[390, 768, 1024];

  const routes = <String>[
    '/',
    '/umrah-packages',
    '/flights',
    '/hotels',
    '/contact',
    '/visas',
  ];

  for (final width in widths) {
    testWidgets('no control is squeezed at ${width.toInt()}px',
        (tester) async {
      // tester.view, NOT binding.setSurfaceSize — see the note above.
      // A tall view so long pages lay out in one pass.
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      // The app registers its Arabic-script fallback face after the
      // first frame (ScriptFont, 7 Dec 2026). The engine finishes that
      // on the real event loop, so whichever of these three ran FIRST
      // ended with the "fonts changed" relayout still queued and failed
      // with "an animation is still running" — at 390px only because 390
      // is first in the list; 768px run on its own failed the same way.
      // No control had collapsed. Registering the face first, in real
      // time, gives all three widths the same starting state: the one a
      // visitor has a moment after first paint. See home_smoke_test.dart.
      final faceLoaded = await tester.runAsync(ScriptFont.ensureLoaded);
      expect(faceLoaded, isTrue,
          reason: 'the Arabic-script fallback face did not load from '
              'the bundle');
      await tester.pumpWidget(const ProviderScope(child: MavensFlyApp()));

      // A primary CTA narrower than this cannot be showing its label.
      // Deliberately far below any real button — what is being caught is
      // a control collapsing to a stub, not a tight fit. The narrowest
      // real one at 390px is "Open Agents Portal" at 288px.
      const minCta = 140.0;

      final squeezed = <String>[];
      for (final route in routes) {
        appRouter.go(route);
        for (var i = 0; i < 25; i++) {
          await tester.pump(const Duration(milliseconds: 80));
          tester.takeException();
        }
        for (final e in find.byType(GoldButton).evaluate()) {
          final box = e.renderObject as RenderBox?;
          if (box == null || !box.hasSize || box.size.isEmpty) continue;
          if (box.size.width >= minCta) continue;
          squeezed.add('$route @ ${width.toInt()}px: '
              '"${(e.widget as GoldButton).label}" is only '
              '${box.size.width.toStringAsFixed(0)}px wide');
        }
      }

      expect(squeezed, isEmpty,
          reason: 'Controls collapsed:\n${squeezed.join("\n")}');
    });
  }
}
