import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// BRAND-LOCKED typography — matched to mavensflytravel.com (owner
/// directive 2026-07-06): Montserrat for display/headings/UI, Nunito for
/// body copy. Do not change without the owner's approval.
abstract final class AppType {
  static TextStyle display({Color color = AppColors.textPrimary}) =>
      GoogleFonts.montserrat(
        fontSize: 56,
        fontWeight: FontWeight.w800,
        height: 1.08,
        letterSpacing: -1.0,
        color: color,
      );

  static TextStyle displayMobile({Color color = AppColors.textPrimary}) =>
      display(color: color).copyWith(fontSize: 34, height: 1.15);

  static TextStyle h1({Color color = AppColors.textPrimary}) =>
      GoogleFonts.montserrat(
        fontSize: 38,
        fontWeight: FontWeight.w800,
        height: 1.15,
        letterSpacing: -0.5,
        color: color,
      );

  static TextStyle h2({Color color = AppColors.textPrimary}) =>
      GoogleFonts.montserrat(
        fontSize: 29,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.3,
        color: color,
      );

  static TextStyle h3({Color color = AppColors.textPrimary}) =>
      GoogleFonts.montserrat(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: -0.1,
        color: color,
      );

  static TextStyle body({Color color = AppColors.textSecondary}) =>
      GoogleFonts.nunito(
          fontSize: 16, height: 1.65, color: color,
          fontWeight: FontWeight.w600);

  static TextStyle bodySmall({Color color = AppColors.textSecondary}) =>
      GoogleFonts.nunito(
          fontSize: 14, height: 1.55, color: color,
          fontWeight: FontWeight.w600);

  /// Uppercase gold section label, e.g. "OUR SERVICES".
  static TextStyle eyebrow({Color color = AppColors.gold600}) =>
      GoogleFonts.montserrat(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 3.0,
        color: color,
      );

  static TextStyle button() => GoogleFonts.montserrat(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
      );

  /// Prices and any figure that sits in a column or animates.
  ///
  /// Tabular figures are not a nicety here: proportional digits are
  /// different widths, so a price stack (285,000 / 425,000 / 695,000)
  /// never aligns on its decimal, and a counting-up number visibly
  /// jitters as each digit changes — the "1" is far narrower than the
  /// "8" beside it. Fixed-width digits hold the layout still.
  static TextStyle price({Color color = AppColors.textPrimary}) =>
      GoogleFonts.montserrat(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextTheme textTheme() {
    final nunito = GoogleFonts.nunitoTextTheme();
    return nunito.copyWith(
      displayLarge: display(),
      displayMedium: h1(),
      headlineMedium: h2(),
      titleLarge: h3(),
      bodyLarge: body(),
      bodyMedium: body(),
      bodySmall: bodySmall(),
      labelLarge: button(),
    );
  }
}
