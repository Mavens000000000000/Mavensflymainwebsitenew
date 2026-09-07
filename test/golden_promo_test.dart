/// The public campaign page, rendered so it can be LOOKED at.
///
/// Same intent as golden_console_test: written with `--update-goldens`
/// and read by a human, not compared pixel by pixel. The page this
/// captures is the one an ad click lands on, so the two sizes are the
/// two that matter — a phone, because that is where Meta traffic
/// overwhelmingly arrives, and a laptop.
///
/// ── SDK PROVENANCE ─────────────────────────────────────────────────────
///
/// These PNGs were last rendered with `--update-goldens` on
/// **Flutter 3.47.2 stable** (2026-09-07). A different stable will fail
/// them at a fraction of a percent on stroked edges alone — that is the
/// engine's anti-aliasing moving, not the layout. When the SDK moves:
/// run the suite, LOOK at test/failures/*_maskedDiff.png, confirm the
/// red is edges and not blocks, then regenerate and update this line.
@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/marketing_page.dart';
import 'package:mavensfly/features/marketing/campaign_screen.dart';

Future<void> _fonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  Future<void> load(String family, Map<int, String> byWeight) async {
    for (final e in byWeight.entries) {
      final loader = FontLoader('${family}_${e.key}');
      final bytes =
          await File('assets/google_fonts/${e.value}').readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }
  }

  await load('Montserrat', {
    400: 'Montserrat-Regular.ttf',
    500: 'Montserrat-Medium.ttf',
    600: 'Montserrat-SemiBold.ttf',
    700: 'Montserrat-Bold.ttf',
    800: 'Montserrat-ExtraBold.ttf',
  });
  await load('Nunito', {
    400: 'Nunito-Regular.ttf',
    500: 'Nunito-Medium.ttf',
    600: 'Nunito-SemiBold.ttf',
    700: 'Nunito-Bold.ttf',
    800: 'Nunito-ExtraBold.ttf',
  });
  for (final dir in [
    '${Platform.environment['FLUTTER_ROOT'] ?? ''}'
        '/bin/cache/artifacts/material_fonts',
    '${Platform.environment['HOME'] ?? ''}'
        '/flutter-sdk/bin/cache/artifacts/material_fonts',
  ]) {
    final f = File('$dir/MaterialIcons-Regular.otf');
    if (!f.existsSync()) continue;
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(await f.readAsBytes())));
    await loader.load();
    break;
  }
}

Widget _page() => ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light.copyWith(
          textTheme: AppTheme.light.textTheme.apply(fontFamily: 'Nunito_400'),
        ),
        home: CampaignPageView(
          slug: 'saudi-promo-tickets',
          content: saudiPromoSeed,
          campaign: saudiCampaignSeed,
          serviceKey: 'flight',
        ),
      ),
    );

void main() {
  setUpAll(_fonts);

  Future<void> size(WidgetTester t, Size s) async {
    // physicalSize AND devicePixelRatio, not setSurfaceSize alone.
    // MediaQuery is derived from the VIEW, and the page's whole layout
    // hangs off `MediaQuery.sizeOf(context).width < 700` — so with the
    // view left at its default the 390px render was taking the WIDE
    // branch and the two-column hero was being asked to fit a phone.
    t.view.physicalSize = s;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.binding.setSurfaceSize(s);
    addTearDown(() => t.binding.setSurfaceSize(null));
  }

  testWidgets('the promo page on a laptop', (t) async {
    await size(t, const Size(1440, 3200));
    await t.pumpWidget(_page());
    await t.pump(const Duration(seconds: 2));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/promo-desktop.png'));
  });

  testWidgets('and on the phone most of its traffic arrives on', (t) async {
    await size(t, const Size(390, 2600));
    await t.pumpWidget(_page());
    await t.pump(const Duration(seconds: 2));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/promo-mobile.png'));
  });
}
