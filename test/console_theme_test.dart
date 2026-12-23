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
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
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

  group('a switched-off button looks switched off', () {
    const off = {WidgetState.disabled};
    test('grey ground, quiet letters, a faint edge', () {
      final filled = console.filledButtonTheme.style!;
      expect(filled.backgroundColor!.resolve(off), AppColors.line);
      expect(filled.foregroundColor!.resolve(off), AppColors.textTertiary);
      final outlined = console.outlinedButtonTheme.style!;
      expect(outlined.foregroundColor!.resolve(off), AppColors.textTertiary);
      expect(outlined.side!.resolve(off)!.color, AppColors.line);
      expect(console.textButtonTheme.style!.foregroundColor!.resolve(off),
          AppColors.textTertiary);
    });

    test('one that works looks as before', () {
      final filled = console.filledButtonTheme.style!;
      expect(filled.backgroundColor!.resolve({}), AppColors.ink800);
      expect(filled.backgroundColor!.resolve({WidgetState.hovered}),
          AppColors.ink600);
      expect(filled.foregroundColor!.resolve({}), Colors.white);
      final outlined = console.outlinedButtonTheme.style!;
      expect(outlined.foregroundColor!.resolve({}), AppColors.ink800);
      expect(outlined.side!.resolve({})!.color, AppColors.lineStrong);
    });

    test('the public site keeps its own buttons', () {
      expect(site.filledButtonTheme.style!.backgroundColor!.resolve(off),
          AppColors.ink800);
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
    // Owner order of 8 Dec 2026 (a more premium console: mostly white
    // and neutral, quiet hairlines, #F7F9FC canvas). A panel is now
    // framed by a hairline plus the e1 shadow, so the frame no longer
    // needs the strong line to be seen; the strong line is kept for
    // what a person must be able to FIND: input and control outlines.
    test('panels and rules are drawn with the hairline, controls with '
        'the strong line', () {
      expect(
          (site.cardTheme.shape as RoundedRectangleBorder).side.color,
          AppColors.line);
      expect(
          (console.cardTheme.shape as RoundedRectangleBorder).side.color,
          AppColors.line);
      expect(console.dividerTheme.color, AppColors.line);
      final field =
          console.inputDecorationTheme.enabledBorder! as OutlineInputBorder;
      expect(field.borderSide.color, AppColors.lineStrong);
    });

    test('there are still two line tokens, and the strong one is a '
        'control boundary a person can see (3:1 on white and on the '
        'canvas)', () {
      expect(AppColors.line, const Color(0xFFDDE3EC));
      expect(AppColors.lineStrong, const Color(0xFF7C8CA3));
      expect(AppColors.lineStrong, isNot(AppColors.line));
      expect(site.dividerTheme.color, AppColors.line);
      double lum(Color c) {
        double ch(double v) => v <= 0.03928
            ? v / 12.92
            : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
        return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
      }

      double ratio(Color a, Color b) {
        final la = lum(a), lb = lum(b);
        return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
      }

      expect(ratio(AppColors.lineStrong, Colors.white),
          greaterThanOrEqualTo(3.0));
      expect(ratio(AppColors.lineStrong, AppColors.paper),
          greaterThanOrEqualTo(3.0));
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
      // 10.5 since 8 Dec 2026 (it was 9): the console's smallest label
      // is read on phones, and Inter at 10.5 semibold needs less
      // tracking than Montserrat needed at 9 bold.
      expect(AppType.labelSmall().fontSize, 10.5);
      expect(AppType.labelSmall().fontWeight, FontWeight.w600);
      expect(AppType.labelSmall().letterSpacing, greaterThan(0.3));
    });
  });

  group('the night has what the day says', () {
    test('the letters of a chip', () {
      final day = console.chipTheme.labelStyle!;
      final night = consoleTheme(ConsolePalette.night, console);
      expect(day.fontFamily, isNotNull);
      expect(night.chipTheme.labelStyle,
          day.copyWith(color: ConsolePalette.night.textPrimary),
          reason: 'it named no font at night, and the browser took its own');
    });

    testWidgets('the colour of a bar, also once a page scrolls under it',
        (t) async {
      for (final (theme, ground) in [
        (console, Colors.white),
        (consoleTheme(ConsolePalette.night, console),
            ConsolePalette.night.surface),
      ]) {
        await t.pumpWidget(MaterialApp(
            theme: theme,
            home: Scaffold(
                appBar: AppBar(),
                body: ListView(children: const [SizedBox(height: 5000)]))));
        await t.pumpAndSettle();
        (Color?, double) bar() {
          final m = t.widget<Material>(find.descendant(
              of: find.byType(AppBar), matching: find.byType(Material)).first);
          // Lifted, it is tinted in a violet that is none of the console's.
          return (m.color, m.elevation);
        }

        expect(bar(), (ground, 0));
        await t.drag(find.byType(ListView), const Offset(0, -300));
        await t.pumpAndSettle();
        expect(bar(), (ground, 0));
      }
    });
  });

  group('nothing brand-bearing moved', () {
    test('the logo colours are exactly as sampled', () {
      expect(AppColors.ink800, const Color(0xFF102748));
      expect(AppColors.ink950, const Color(0xFF05101F));
      expect(AppColors.ink500, const Color(0xFF004577));
      // The canvas the owner's brief names (8 Dec 2026); it was
      // #F2F6FC.
      expect(AppColors.paper, const Color(0xFFF7F9FC));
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
