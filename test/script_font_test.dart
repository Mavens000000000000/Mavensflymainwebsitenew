// M13 — Urdu/Arabic-script names must not render as boxes.
//
// The brand faces are Latin-only, so every style the app hands out
// must carry the lazily registered Naskh face in its fallback list
// — appended AFTER google_fonts' own plain-family entry, never
// substituted for it — and the loader must register the bundled
// urdu.ttf. A style that loses the fallback silently reintroduces
// the tofu boxes this file exists to prevent.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/script_font.dart';
import 'package:mavensfly/core/design/typography.dart';
import 'package:mavensfly/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('every AppType style carries the script fallback', () {
    final styles = <String, TextStyle>{
      'display': AppType.display(),
      'displayMobile': AppType.displayMobile(),
      'h1': AppType.h1(),
      'h2': AppType.h2(),
      'h3': AppType.h3(),
      'h2Page': AppType.h2Page(),
      'body': AppType.body(),
      'bodySmall': AppType.bodySmall(),
      'bodyDense': AppType.bodyDense(),
      'labelSmall': AppType.labelSmall(),
      'eyebrow': AppType.eyebrow(),
      'button': AppType.button(),
      'price': AppType.price(),
    };
    styles.forEach((name, style) {
      test(name, () {
        final fb = style.fontFamilyFallback ?? const <String>[];
        expect(fb, contains(ScriptFont.family));
        // Appended last, not substituted: google_fonts' plain-family
        // safety net stays ahead of the script face.
        expect(fb.last, ScriptFont.family);
        expect(fb.length, greaterThan(1));
      });
      // The base face is the only one registered before the first
      // frame. A style that does not name it sends the engine to
      // fonts.gstatic.com for the first dash or ellipsis it draws
      // while its own weight is still loading.
      test('$name names the base face ahead of the script face', () {
        final fb = style.fontFamilyFallback ?? const <String>[];
        expect(fb, contains(ScriptFont.base));
        expect(fb.indexOf(ScriptFont.base),
            lessThan(fb.indexOf(ScriptFont.family)));
        expect(fb.where((f) => f == ScriptFont.base).length, 1);
      });
    });
  });

  group('text themes carry it in every slot', () {
    void checkTheme(String name, TextTheme t) {
      final slots = <String, TextStyle?>{
        'displayLarge': t.displayLarge,
        'displayMedium': t.displayMedium,
        'displaySmall': t.displaySmall,
        'headlineLarge': t.headlineLarge,
        'headlineMedium': t.headlineMedium,
        'headlineSmall': t.headlineSmall,
        'titleLarge': t.titleLarge,
        'titleMedium': t.titleMedium,
        'titleSmall': t.titleSmall,
        'bodyLarge': t.bodyLarge,
        'bodyMedium': t.bodyMedium,
        'bodySmall': t.bodySmall,
        'labelLarge': t.labelLarge,
        'labelMedium': t.labelMedium,
        'labelSmall': t.labelSmall,
      };
      slots.forEach((slot, style) {
        test('$name.$slot', () {
          expect(style, isNotNull);
          expect(style!.fontFamilyFallback, contains(ScriptFont.family));
          expect(style.fontFamilyFallback, contains(ScriptFont.base));
        });
      });
    }

    checkTheme('AppType.textTheme', AppType.textTheme());
    checkTheme('AppTheme.light', AppTheme.light.textTheme);
    checkTheme('AppTheme.console', AppTheme.console.textTheme);
  });

  group('the loader', () {
    test('registers the bundled face and is idempotent', () async {
      expect(await ScriptFont.ensureLoaded(), isTrue);
      expect(await ScriptFont.ensureLoaded(), isTrue);
    });
  });
}
