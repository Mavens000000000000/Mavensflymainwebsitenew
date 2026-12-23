import 'package:flutter/material.dart';

import '../design/script_font.dart';
import '../design/tokens.dart';
import '../design/typography.dart';

export '../design/tokens.dart';
export '../design/typography.dart';

/// Compatibility facade over [AppColors] — prefer AppColors in new code.
abstract final class BrandColors {
  static const navy = AppColors.ink800;
  static const navyDark = AppColors.ink950;
  static const gold = AppColors.gold500;
  static const surface = AppColors.paper;
  static const textDark = AppColors.textPrimary;
  static const textMuted = AppColors.textSecondary;
  static const whatsappGreen = AppColors.whatsapp;
}

abstract final class AppTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.ink800,
      primary: AppColors.ink800,
      secondary: AppColors.gold500,
      surface: AppColors.surface,
      error: AppColors.error,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // M13: the Arabic-script fallback face. AppType.textTheme()
      // appends it to every slot of the main text theme; naming it
      // here covers the themes ThemeData derives itself (the
      // primary text theme) from the same lazy registration — see
      // ScriptFont. Naming an unregistered family is harmless.
      fontFamilyFallback: ScriptFont.fallback,
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.paper,
      // Routes cross-fade with a whisper of lift instead of the default
      // platform slide — navigation reads as one continuous surface.
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: _FadeRiseTransitions(),
        TargetPlatform.iOS: _FadeRiseTransitions(),
        TargetPlatform.macOS: _FadeRiseTransitions(),
        TargetPlatform.windows: _FadeRiseTransitions(),
        TargetPlatform.linux: _FadeRiseTransitions(),
        TargetPlatform.fuchsia: _FadeRiseTransitions(),
      }),
      textTheme: AppType.textTheme(),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.ink800,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        shape: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered)
                ? AppColors.ink600
                : AppColors.ink800,
          ),
          foregroundColor: const WidgetStatePropertyAll(Colors.white),
          textStyle: WidgetStatePropertyAll(AppType.button()),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 28, vertical: 19),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
          ),
          elevation: const WidgetStatePropertyAll(0),
          animationDuration: AppMotion.fast,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor:
              const WidgetStatePropertyAll(AppColors.ink800),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.hovered)
                  ? AppColors.gold500
                  : AppColors.ink200,
              width: 1.4,
            ),
          ),
          textStyle: WidgetStatePropertyAll(AppType.button()),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 28, vertical: 19),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
          ),
          animationDuration: AppMotion.fast,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor:
              const WidgetStatePropertyAll(AppColors.ink800),
          textStyle: WidgetStatePropertyAll(AppType.button()),
          overlayColor:
              WidgetStatePropertyAll(AppColors.gold500.withValues(alpha: .06)),
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: const BorderSide(color: AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: AppColors.mist,
        side: BorderSide.none,
        labelStyle: AppType.bodySmall(color: AppColors.textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        // A helper line wraps; it is never cut off with dots.
        helperMaxLines: 3,
        errorMaxLines: 3,
        filled: true,
        fillColor: Colors.white,
        hintStyle: AppType.body(color: AppColors.textTertiary),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.gold500, width: 1.6),
        ),
      ),
    );
  }

  /// The ADMIN CONSOLE's theme.
  ///
  /// ── WHY THE CONSOLE NEEDED ITS OWN ──────────────────────────────────
  ///
  /// It has thirty-five screens and a full double-entry ledger, and it
  /// still looked basic — because it was wearing the MARKETING SITE'S
  /// theme. [light] is tuned for a landing page a visitor sees once:
  /// 57px-tall buttons, 62px-tall text fields, 24px card radius, generous
  /// everything. Every one of those is correct there and wrong on a
  /// screen an operator crosses four hundred times a day, where the same
  /// generosity means two rows of a table fit where six should.
  ///
  /// So: a fork, not a rewrite. Everything brand-bearing is inherited
  /// unchanged — the navy, the blue scale, Montserrat and Nunito, the
  /// shadows, the focus ring. What changes is DENSITY, the frame you can
  /// actually see, and the four surfaces Material was left to style by
  /// itself (dialogs, tabs, snackbars, list tiles), which is where a
  /// product stops looking designed.
  static ThemeData get console {
    final base = light;
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.paper,

      // Half the vertical padding. 28×19 gives a 57px-tall button, which
      // on a toolbar of four actions is a band of chrome taller than the
      // rows it acts on.
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style!.copyWith(
          backgroundColor: _whenOff(
              AppColors.line, base.filledButtonTheme.style!.backgroundColor),
          foregroundColor: _whenOff(AppColors.textTertiary,
              base.filledButtonTheme.style!.foregroundColor),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 10),
          ),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xs),
          )),
          // ── WHERE THE KEYBOARD IS ─────────────────────────────────
          //
          // Every button in the console took Material's default focus
          // treatment, which on a filled button is a barely-visible
          // overlay tint. Tabbing through a dialog of six controls, you
          // could not tell which one Enter would press.
          //
          // A 2px ring in the accent, drawn OUTSIDE the button, so it
          // reads at a glance and does not reflow the row by changing
          // the button's own size.
          side: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.focused)
                  ? const BorderSide(color: AppColors.ink800, width: 2)
                  : BorderSide.none),
          animationDuration: AppMotion.uiFast,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: base.outlinedButtonTheme.style!.copyWith(
          foregroundColor: _whenOff(AppColors.textTertiary,
              base.outlinedButtonTheme.style!.foregroundColor),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 10),
          ),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xs),
          )),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              // Focus outranks hover: a pointer resting on one button
              // while the keyboard is on another must not hide where
              // Enter goes.
              color: states.contains(WidgetState.disabled)
                  ? AppColors.line
                  : states.contains(WidgetState.focused)
                      ? AppColors.ink800
                      : states.contains(WidgetState.hovered)
                          ? AppColors.gold600
                          : AppColors.lineStrong,
              width: states.contains(WidgetState.focused) ? 2 : 1.2,
            ),
          ),
          animationDuration: AppMotion.uiFast,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: base.textButtonTheme.style!.copyWith(
          foregroundColor: _whenOff(AppColors.textTertiary,
              base.textButtonTheme.style!.foregroundColor),
        ),
      ),

      // A card and an AdminPanel were two different objects in one
      // product: r24 with no shadow from the theme, r16 with a shadow
      // from the kit. One identity now, and it is the kit's — because
      // that is the one written for data.
      cardTheme: base.cardTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),

      // 62px-tall fields, in dialogs that stack six of them.
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.smd, vertical: 10),
        hintStyle: AppType.bodySmall(color: AppColors.textTertiary),
        labelStyle: AppType.bodySmall(color: AppColors.textSecondary),
        isDense: true,
        border: _consoleField(AppColors.lineStrong),
        enabledBorder: _consoleField(AppColors.lineStrong),
        focusedBorder: _consoleField(AppColors.gold600, width: 1.5),
        errorBorder: _consoleField(AppColors.error),
        focusedErrorBorder: _consoleField(AppColors.error, width: 1.5),
      ),

      // ── The four Material left to itself ──────────────────────────────
      //
      // Ninety-five dialogs, four TabBars, two hundred and thirty-nine
      // snackbars and every list tile in the console were rendering at
      // Material's defaults — grey, rounded to 28, in Roboto. Styling
      // them here fixes all of them at once and costs no call site.
      // ── A DIALOG WITH NO SHADOW IS A RECTANGLE ────────────────────
      //
      // `elevation: 0` with a transparent tint was set to escape
      // Material 3's surface-tint wash, which was the right call — but
      // it also removed the only thing separating a dialog from the
      // page behind it, leaving a white box with a hairline on a
      // near-white page. Ninety-five dialogs in this console.
      //
      // The tint stays off; the elevation comes back as a real shadow
      // through `shadowColor`, so it is the ink penumbra of AppShadows
      // .e3 rather than Material's neutral grey.
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shadowColor: const Color(0x33004577),
        elevation: 18,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.lineStrong, width: 0.8),
        ),
        titleTextStyle: AppType.h3(),
        contentTextStyle: AppType.bodySmall(),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.ink800,
        unselectedLabelColor: AppColors.textTertiary,
        labelStyle: AppType.bodySmall(color: AppColors.ink800)
            .copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: AppType.bodySmall(),
        indicatorColor: AppColors.gold600,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: AppColors.lineStrong,
        overlayColor:
            WidgetStatePropertyAll(AppColors.gold600.withValues(alpha: .05)),
      ),
      // Success and failure were visually identical in 91% of the
      // console: of 239 snackbars, 21 carried a colour. The rest — "Saved",
      // "Failed:", raw exception dumps — all rendered as the same grey
      // bar. This is the floor they land on; `runGuarded` colours the two
      // outcomes on top of it.
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.ink800,
        contentTextStyle: AppType.bodySmall(color: Colors.white),
        actionTextColor: AppColors.gold300,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
      ),
      listTileTheme: ListTileThemeData(
        dense: true,
        visualDensity: VisualDensity.compact,
        horizontalTitleGap: AppSpace.smd,
        titleTextStyle: AppType.bodySmall(color: AppColors.textPrimary),
        subtitleTextStyle: AppType.bodyDense(),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        labelStyle: AppType.bodyDense(color: AppColors.textPrimary),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm, vertical: AppSpace.xxs),
        side: const BorderSide(color: AppColors.lineStrong, width: 0.8),
        // ── A SELECTED CHIP MUST LOOK SELECTED ────────────────────────
        //
        // No selectedColor was set, so every selected ChoiceChip /
        // FilterChip in the console fell back to Material's muted
        // grey container (visual-fixes R2-4: the desk chips read as
        // grey next to the ice ConsoleTabBar pills).
        //
        // gold200, not the solid gold600 the tab bar uses: a chip's
        // label colour comes from labelStyle above in BOTH states
        // (ChipThemeData has no selected-label style), and navy on
        // gold600 measures 2.51:1 — unreadable. Navy on gold200 is
        // 10.78:1, and the tint is one clear step deeper than the
        // unselected mist ground, so selection reads at a glance.
        // Call sites that restate their label in white (the hotel
        // desk) keep their stronger solid-ice override untouched.
        selectedColor: AppColors.gold200,
        checkmarkColor: AppColors.gold700,
      ),
      // A console screen title is 24, not the site's 32 — see AppType.h2Page.
      textTheme: base.textTheme.copyWith(headlineMedium: AppType.h2Page()),
    );
  }

  /// ── A SWITCHED-OFF BUTTON MUST LOOK SWITCHED OFF ────────────────
  ///
  /// The site's button styles answer to 'hovered' only, so a button that
  /// could not be used stood there in full navy: pressed, nothing
  /// happened and nothing was said. [off] is its colour then; [on] stays
  /// the answer in every other state.
  static WidgetStateProperty<Color?> _whenOff(
          Color off, WidgetStateProperty<Color?>? on) =>
      WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.disabled) ? off : on?.resolve(states));

  static OutlineInputBorder _consoleField(Color c, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        borderSide: BorderSide(color: c, width: width),
      );
}

/// Fade-rise route transition: the incoming page fades in while lifting
/// ~12px — transform+opacity only, honoring the web-perf rules.
class _FadeRiseTransitions extends PageTransitionsBuilder {
  const _FadeRiseTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved =
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
                begin: const Offset(0, 0.012), end: Offset.zero)
            .animate(curved),
        child: child,
      ),
    );
  }
}
