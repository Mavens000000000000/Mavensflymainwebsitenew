import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/script_font.dart';
import 'package:mavensfly/core/routing/app_router.dart';
import 'package:mavensfly/main.dart';

/// Reproduces the production "gray veil" class of bug: any exception
/// thrown while building/animating a storefront route surfaces here with
/// a full Dart stack trace (release web only shows minified frames and
/// paints the crashed subtree as a gray ErrorWidget rectangle).
///
/// Sweeps every public route, including the ones an external audit saw
/// render blank (/destinations, /about, /package/baku-tour).
void main() {
  const routes = <String>[
    '/',
    '/umrah-packages',
    '/umrah-visa-assistance',
    '/tours',
    '/package/baku-tour',
    '/book/baku-tour',
    '/destinations',
    '/visas',
    '/hotels',
    '/flights',
    '/transport',
    '/services',
    '/news',
    '/guides',
    '/travel-assistant',
    '/about',
    '/contact',
    '/faqs',
    '/reviews',
    '/info/privacy-policy',
    '/visas/uae',
    '/apply-visa/uae',
    // Unknown detail slugs must show a graceful fallback, never crash.
    '/destinations/unknown-place',
    '/guides/unknown-guide',
    '/visas/unknown-country',
    '/apply-visa/unknown-country',
  ];

  testWidgets('all storefront routes build and animate without exceptions',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    // Since 7 Dec 2026 the app registers its Arabic-script fallback face
    // after the first frame (ScriptFont, called from main.dart). The
    // engine finishes that on the real event loop, which this test's
    // fake clock never turns, so it landed after the last route: the
    // "fonts changed" message then queued a relayout nobody pumped, and
    // the run failed with "an animation is still running" although no
    // route had thrown anything.
    //
    // So the face is registered first, in real time. That is the state
    // a visitor is in a moment after first paint, and the app's own call
    // now finds the face loaded and does its one whole-tree rebuild on
    // the first frames of the sweep below, where an exception from it is
    // still caught. If the face cannot be loaded at all, say so here
    // rather than fail later for a reason that reads like something else.
    final faceLoaded = await tester.runAsync(ScriptFont.ensureLoaded);
    expect(faceLoaded, isTrue,
        reason: 'the Arabic-script fallback face did not load from the '
            'bundle');
    await tester.pumpWidget(const ProviderScope(child: MavensFlyApp()));

    final errors = <String>[];
    for (final route in routes) {
      appRouter.go(route);
      // Pump through route transition + entrance animations (Reveal,
      // KenBurns start, counters) — crashes historically appear here.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        final e = tester.takeException();
        if (e == null) continue;
        // While the fade-through route transition runs (both pages
        // mounted), incoming pages transiently report huge bottom
        // overflows that never exist at steady state — and release
        // builds don't run these assertions at all. Tolerate ONLY
        // that shape; right-overflows and every other exception are
        // real bugs at any frame.
        final transientTransitionOverflow = i < 10 &&
            e.toString().contains('overflowed') &&
            e.toString().contains('on the bottom');
        if (transientTransitionOverflow) continue;
        errors.add('$route frame $i: $e');
        // Keep pumping to collect repeated per-frame crashes.
      }
    }

    // Network images/fonts legitimately fail inside flutter_test —
    // ignore those; anything else is a production bug.
    final real = errors
        .where((e) =>
            !e.contains('HTTP request failed') &&
            !e.contains('NetworkImage') &&
            !e.contains('SocketException') &&
            !e.contains('Failed host lookup') &&
            !e.contains('google_fonts'))
        .toList();
    expect(real, isEmpty, reason: real.join('\n---\n'));
  });
}
