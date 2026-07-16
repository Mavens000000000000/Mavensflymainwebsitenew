import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
