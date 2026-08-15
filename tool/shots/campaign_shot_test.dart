import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/data/models/marketing_page.dart';
import 'package:mavensfly/features/marketing/campaign_screen.dart';

/// Renders the campaign page to PNG so a human can LOOK at it.
///
/// Not an assertion rig — it writes `build/shots/*.png` and passes
/// whatever the page looks like. It lives OUTSIDE test/ so the default
/// `flutter test` never picks it up (a 5200px surface is slow and it
/// asserts nothing); run it explicitly:
///
///     flutter test tool/shots/campaign_shot_test.dart
///
/// ── The font trap ──────────────────────────────────────────────────
///
/// flutter_test lays text out in Ahem — solid blocks — unless the real
/// faces are registered, and a screenshot in Ahem shows the skeleton of
/// a design while saying nothing about it. The brand faces ARE bundled
/// (assets/google_fonts/), and google_fonts finds them there, but it
/// registers them ASYNCHRONOUSLY: without awaiting `pendingFonts()` the
/// first frames paint before the faces land and the capture is blocks.
/// An earlier version of this file shipped exactly that and had to be
/// deleted. Hence the two lines in [_shoot] that look redundant and
/// are not.
/// Register the bundled faces under the names google_fonts asks for.
///
/// `GoogleFonts.montserrat(fontWeight: w800)` does not resolve to the
/// family "Montserrat" — it resolves to **`Montserrat_800`**, a name
/// google_fonts mints per weight and registers itself at runtime. In a
/// test VM that registration never lands (no network, and its asset
/// path resolves too late to catch the first frames), so every one of
/// those families is unknown and Flutter falls back to Ahem: solid
/// blocks. Awaiting `pendingFonts()` does not help, because the problem
/// is not timing — the names are simply not there.
///
/// So the same TTFs that ship in the app are registered here under the
/// exact per-weight names, and the page renders in its real type.
Future<void> _registerBrandFaces() async {
  const weights = {
    'Regular': 400,
    'Medium': 500,
    'SemiBold': 600,
    'Bold': 700,
    'ExtraBold': 800,
  };
  for (final family in ['Montserrat', 'Nunito']) {
    for (final entry in weights.entries) {
      final file = File('assets/google_fonts/$family-${entry.key}.ttf');
      if (!file.existsSync()) continue;
      final bytes = file.readAsBytesSync();
      // Both spellings: the per-weight name google_fonts resolves to,
      // and the bare family for anything styled directly.
      for (final name in ['${family}_${entry.value}', family]) {
        final loader = FontLoader(name)
          ..addFont(Future.value(ByteData.view(bytes.buffer)));
        await loader.load();
      }
    }
  }
  // The engine's fallback family really is Nunito — see pubspec.
  final fallback = File('assets/google_fonts/Nunito-Regular.ttf');
  if (fallback.existsSync()) {
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(
          ByteData.view(fallback.readAsBytesSync().buffer)));
    await loader.load();
  }
}

void main() {
  setUpAll(() async {
    // No network in a test; without this google_fonts spends its retry
    // budget on a CDN it cannot reach before falling back.
    GoogleFonts.config.allowRuntimeFetching = false;
    await _registerBrandFaces();
  });

  /// The campaign as actually saved in production on 15 Aug 2026, with
  /// the booking dates pushed out so the page renders its pre-open
  /// state rather than "closed".
  const live = CampaignConfig(
    heroTitle: 'Saudi Airlines Promo 2026',
    heroSubtitle:
        'A MavensFly campaign for Saudi Airlines promotional fares — '
        'Lahore to Jeddah and Madinah for Umrah season. Submit your '
        'request now so your booking is prepared before the window opens.',
    badgeLine: 'MavensFly Campaign · Saudi Airlines Promotional Fares',
    countdownAtIso: '2036-08-18T12:00:00+05:00',
    bookingEndsAtIso: '2036-08-31T23:59:00+05:00',
    fareFrom: '115,000',
    fareTo: '140,000',
    fareCurrency: 'PKR',
    fareLabel: 'Promotional fares',
    fareDisclaimer:
        '*Indicative range only, released by the airline and subject to '
        'availability, date and fare class. Your final fare is the one '
        'we confirm in writing through the quotation process.',
    b2bTiers: [
      CampaignTier(tickets: 20, benefit: '1 Umrah visa free'),
      CampaignTier(tickets: 30, benefit: '2 Umrah visas free'),
    ],
    passportNote:
        'Send your passport details before the booking window opens and '
        'our team prepares your file in advance — names, documents and '
        'segments ready, so your request is first in line.',
    ctaPrimary: 'Reserve My Seats',
    ctaSecondary: 'See Campaign Details',
  );

  Future<void> shoot(WidgetTester tester, String name, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: CampaignPageView(
            slug: 'saudi-promo-tickets',
            content: saudiPromoSeed,
            campaign: live,
            live: true,
            utm: const {}),
      ),
    ));
    // The two lines that matter — see the header.
    await GoogleFonts.pendingFonts();
    await tester.pump();

    // Real image decoding needs real async.
    //
    // flutter_test drives a fake clock, and `Image.asset` resolves
    // through an actual async decode that never completes under it —
    // so the hero photograph is simply absent from the capture and the
    // band screenshots as the flat colour underneath. The asset is in
    // the bundle either way (asserted separately); this is the harness
    // lying, not the page. `runAsync` lets the decode actually run.
    await tester.runAsync(() async {
      await precacheImage(
          const AssetImage('assets/campaign/hero-sky.webp'),
          tester.element(find.byType(CampaignPageView)));
    });
    await tester.pump();

    // Entrance animations settle; pumpAndSettle would hang on anything
    // that repeats, and this page has a continuous aircraft drift.
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }

    final root = tester.binding.rootElement!.findRenderObject()!;
    RenderRepaintBoundary? found;
    void hunt(RenderObject o) {
      if (found != null) return;
      if (o is RenderRepaintBoundary) {
        found = o;
        return;
      }
      o.visitChildren(hunt);
    }

    hunt(root);
    if (found == null) return;
    final image = await found!.toImage(pixelRatio: 2.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/shots').createSync(recursive: true);
    File('build/shots/$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  }

  // Tall surfaces: the page is one long Column, so a tall viewport lays
  // the whole thing out and captures it in a single frame — no
  // scroll-and-stitch, and no risk of catching a section mid-reveal.
  testWidgets('desktop hero', (t) async =>
      shoot(t, 'desktop-hero', const Size(1440, 950)));
  testWidgets('desktop full', (t) async =>
      shoot(t, 'desktop-full', const Size(1440, 5200)));
  testWidgets('mobile hero', (t) async =>
      shoot(t, 'mobile-hero', const Size(390, 844)));
  testWidgets('mobile full', (t) async =>
      shoot(t, 'mobile-full', const Size(390, 6400)));
}
