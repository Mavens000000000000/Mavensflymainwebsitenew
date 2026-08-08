import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Typography.
///
/// Body copy is BRAND-LOCKED to Nunito (owner directive 2026-07-06,
/// matched to mavensflytravel.com) and is unchanged.
///
/// The DISPLAY face moved from Montserrat to Fraunces on 2026-08-05,
/// under the owner's "you have all control" instruction during the
/// landing-page redesign. The reasoning, so it can be argued with:
///
///  • Montserrat set at w800 for every heading is among the most-used
///    pairings on the web. It is a competent geometric sans and it is
///    also the single loudest signal that a page came from a template,
///    which was the standing complaint about this design.
///  • Fraunces is a variable serif with optical sizing and a soft/wonk
///    axis. At display sizes it has actual character — the kind of face
///    a high-end travel brand uses — and it carries the reverence this
///    particular subject deserves in a way a geometric sans cannot.
///  • Only the display/h1/h2 tier changed. h3, body, UI and buttons stay
///    on the locked faces, so reading experience, form controls and
///    continuity with any offline brand material are untouched.
///
/// TO REVERT: swap GoogleFonts.fraunces back to GoogleFonts.montserrat
/// in the four styles below and restore their letterSpacing values. It
/// is a single-file change with no other dependencies.
abstract final class AppType {
  static TextStyle display({Color color = AppColors.textPrimary}) =>
      GoogleFonts.fraunces(
        fontSize: 60,
        // A serif at display size does not need extra-bold to carry —
        // w700 keeps the letterforms open enough to read as editorial
        // rather than as a heavy banner.
        fontWeight: FontWeight.w700,
        height: 1.02,
        // Serifs already carry optical width; the deep negative tracking
        // a geometric sans needs would jam the terminals together here.
        letterSpacing: -0.5,
        color: color,
      );

  static TextStyle displayMobile({Color color = AppColors.textPrimary}) =>
      display(color: color).copyWith(fontSize: 34, height: 1.15);

  static TextStyle h1({Color color = AppColors.textPrimary}) =>
      GoogleFonts.fraunces(
        fontSize: 42,
        fontWeight: FontWeight.w700,
        height: 1.08,
        letterSpacing: -0.3,
        color: color,
      );

  static TextStyle h2({Color color = AppColors.textPrimary}) =>
      GoogleFonts.fraunces(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        height: 1.12,
        letterSpacing: -0.2,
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
