// §18/§19 — the console stops wearing the marketing site's clothes.
//
// The admin is not "basic" because it lacks features: thirty-five
// screens and a full double-entry ledger. It looked basic because it was
// rendering with AppTheme.light — a theme tuned for a landing page a
// visitor sees once. 57px-tall buttons, 62px-tall text fields, a 24px
// card radius and all animation compiled out by a decision taken about
// the HOMEPAGE.
//
// These are assertions rather than a comment because a fork is exactly
// the kind of thing that gets quietly un-forked.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/theme/app_theme.dart';

/// The vertical padding a button style resolves to.
double _vPad(ButtonStyle? s) {
  final p = s?.padding?.resolve({}) as EdgeInsets?;
  return p?.vertical ?? -1;
}

double _radiusOf(ShapeBorder? shape) {
  final r = (shape as RoundedRectangleBorder?)?.borderRadius as BorderRadius?;
  return r?.topLeft.x ?? -1;
}

void main() {
  // google_fonts reaches for fonts.gstatic.com when a face is not
  // bundled, and a test runner has no network. Building the themes at
  // top level therefore failed to LOAD the file, not to assert. The
  // fetch is switched off and the themes are built lazily; the metrics
  // under test — padding, radius, durations, sizes — do not depend on
  // whether a real Nunito was found.
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  final site = AppTheme.light;
  final console = AppTheme.console;

  group('the console is denser than the site', () {
    test('buttons lose half their height', () {
      // 28×19 gives a 57px control. On a toolbar of four actions that is
      // a band of chrome taller than the rows it acts on.
      expect(_vPad(site.filledButtonTheme.style), 38);
      expect(_vPad(console.filledButtonTheme.style), 20);
      expect(_vPad(console.outlinedButtonTheme.style), 20);
    });

    test('text fields lose a third of theirs', () {
      final siteField =
          site.inputDecorationTheme.contentPadding as EdgeInsets;
      final consoleField =
          console.inputDecorationTheme.contentPadding as EdgeInsets;
      expect(siteField.vertical, 36);
      expect(consoleField.vertical, 20);
      expect(console.inputDecorationTheme.isDense, isTrue);
    });

    test('a card and an AdminPanel stop being two different objects', () {
      // r24-no-shadow from the theme vs r16-with-shadow from the kit —
      // two card identities in one product.
      expect(_radiusOf(site.cardTheme.shape), AppRadius.lg);
      expect(_radiusOf(console.cardTheme.shape), AppRadius.md);
    });

    test('a page title is 24, not the site headline\'s 32', () {
      // The scale had NOTHING between h3 18 and h2 32, so fourteen
      // screens used 32, three hand-wrote 24 and four finance screens
      // used 18 — clicking Leads → Chart of Accounts shrank the page
      // title by fourteen pixels.
      expect(AppType.h2().fontSize, 32);
      expect(AppType.h3().fontSize, 18);
      expect(AppType.h2Page().fontSize, 24);
      expect(console.textTheme.headlineMedium?.fontSize, 24);
    });
  });

  group('the four surfaces Material was left to style by itself', () {
    // 95 dialogs, 4 TabBars, 239 snackbars and every list tile were
    // rendering at Material's defaults — grey, r28, Roboto.
    test('dialogs are themed', () {
      expect(site.dialogTheme.shape, isNull);
      expect(_radiusOf(console.dialogTheme.shape), AppRadius.md);
      expect(console.dialogTheme.titleTextStyle?.fontSize, 18);
    });

    test('tabs are themed', () {
      expect(console.tabBarTheme.indicatorColor, AppColors.gold600);
      expect(console.tabBarTheme.labelColor, AppColors.ink800);
    });

    test('snackbars have a shape and a brand ground', () {
      // Of 239 snackbars, 21 carried a colour — so success and failure
      // were visually identical in 91% of the console. This is the floor
      // they land on.
      expect(console.snackBarTheme.backgroundColor, AppColors.ink800);
      expect(console.snackBarTheme.behavior, SnackBarBehavior.floating);
    });

    test('list tiles are dense', () {
      expect(console.listTileTheme.dense, isTrue);
    });
  });

  group('the frame you can actually see', () {
    test('the console draws its borders with lineStrong, the site with '
        'line', () {
      expect(
          (site.cardTheme.shape as RoundedRectangleBorder).side.color,
          AppColors.line);
      expect(
          (console.cardTheme.shape as RoundedRectangleBorder).side.color,
          AppColors.lineStrong);
      expect(console.dividerTheme.color, AppColors.lineStrong);
    });

    test('and the site keeps the airy hairline it was designed with', () {
      // The fix is a SECOND token, not a change to the first: a hairline
      // on a marketing page is decoration that may whisper; on a table
      // of forty rows the border IS the structure.
      expect(AppColors.line, const Color(0xFFC9D7E9));
      expect(AppColors.lineStrong, isNot(AppColors.line));
      expect(site.dividerTheme.color, AppColors.line);
    });
  });

  group('motion: a landing-page decision stops governing the console', () {
    test('the site stays still, as the owner asked', () {
      expect(AppMotion.ambient, isFalse);
      expect(AppMotion.fast.inMilliseconds, 1);
      expect(AppMotion.base.inMilliseconds, 1);
    });

    test('but interface FEEDBACK comes back', () {
      // 120ms telling a person their click landed on the thing they
      // aimed at is not ambient motion.
      expect(AppMotion.ui, isTrue);
      expect(AppMotion.uiFast.inMilliseconds, greaterThan(1));
      expect(AppMotion.uiBase.inMilliseconds, greaterThan(1));
    });

    test('and it is shorter than the site\'s — an operator crosses this '
        'interface hundreds of times a day', () {
      expect(AppMotion.uiFast.inMilliseconds, lessThan(160));
      expect(AppMotion.uiBase.inMilliseconds, lessThan(240));
    });
  });

  group('the scale has the steps the console kept writing by hand', () {
    test('spacing', () {
      // `AppSpace.sm + 2` appearing throughout a codebase is the scale
      // telling you it has no step there. 74 raw EdgeInsets said the
      // same thing.
      expect(AppSpace.xxs, 2);
      expect(AppSpace.xs2, 6);
      expect(AppSpace.sm2, 10);
      expect(AppSpace.smd, 12);
    });

    test('radius', () {
      // Bottomed out at 12; the console reached past it for circular(8)
      // and circular(6).
      expect(AppRadius.xs, 8);
    });

    test('type', () {
      // 299 explicit fontSize overrides across 25 distinct values, from
      // a scale offering 10. A token-gap problem, not a discipline one.
      expect(AppType.bodyDense().fontSize, 11.5);
      expect(AppType.labelSmall().fontSize, 9);
      // …and the small one earns its legibility back with weight and
      // tracking, which is the only thing that works at 9px.
      expect(AppType.labelSmall().fontWeight, FontWeight.w700);
      expect(AppType.labelSmall().letterSpacing, greaterThan(0.5));
    });
  });

  group('nothing brand-bearing moved', () {
    test('the logo colours are exactly as sampled', () {
      expect(AppColors.ink800, const Color(0xFF102748));
      expect(AppColors.ink950, const Color(0xFF05101F));
      expect(AppColors.ink500, const Color(0xFF004577));
      expect(AppColors.paper, const Color(0xFFF2F6FC));
    });

    test('the accent scale is untouched', () {
      expect(AppColors.gold700, const Color(0xFF0052A6));
      expect(AppColors.gold600, const Color(0xFF0063BE));
      expect(AppColors.gold500, const Color(0xFF0E7BDA));
      expect(AppColors.gold400, const Color(0xFF3D99EC));
    });

    test('and the console inherits the site\'s type and colour scheme '
        'rather than redefining them', () {
      expect(console.colorScheme.primary, site.colorScheme.primary);
      expect(console.textTheme.bodyLarge?.fontFamily,
          site.textTheme.bodyLarge?.fontFamily);
      expect(console.scaffoldBackgroundColor, AppColors.paper);
    });
  });
}
