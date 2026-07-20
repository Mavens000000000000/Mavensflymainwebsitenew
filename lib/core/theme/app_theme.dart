import 'package:flutter/material.dart';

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
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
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
