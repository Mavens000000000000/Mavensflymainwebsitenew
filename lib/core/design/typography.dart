import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Editorial type pairing: Playfair Display (luxury serif) for display and
/// headlines, Inter for UI and body copy.
abstract final class AppType {
  static TextStyle display({Color color = AppColors.textPrimary}) =>
      GoogleFonts.playfairDisplay(
        fontSize: 58,
        fontWeight: FontWeight.w700,
        height: 1.08,
        letterSpacing: -0.5,
        color: color,
      );

  static TextStyle displayMobile({Color color = AppColors.textPrimary}) =>
      display(color: color).copyWith(fontSize: 36, height: 1.15);

  static TextStyle h1({Color color = AppColors.textPrimary}) =>
      GoogleFonts.playfairDisplay(
        fontSize: 40,
        fontWeight: FontWeight.w700,
        height: 1.15,
        color: color,
      );

  static TextStyle h2({Color color = AppColors.textPrimary}) =>
      GoogleFonts.playfairDisplay(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: color,
      );

  static TextStyle h3({Color color = AppColors.textPrimary}) =>
      GoogleFonts.inter(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: -0.2,
        color: color,
      );

  static TextStyle body({Color color = AppColors.textSecondary}) =>
      GoogleFonts.inter(fontSize: 15.5, height: 1.7, color: color);

  static TextStyle bodySmall({Color color = AppColors.textSecondary}) =>
      GoogleFonts.inter(fontSize: 13.5, height: 1.6, color: color);

  /// Uppercase gold section label, e.g. "OUR SERVICES".
  static TextStyle eyebrow({Color color = AppColors.gold600}) =>
      GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 3.2,
        color: color,
      );

  static TextStyle button() => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      );

  static TextStyle price({Color color = AppColors.textPrimary}) =>
      GoogleFonts.playfairDisplay(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        color: color,
      );

  static TextTheme textTheme() {
    final inter = GoogleFonts.interTextTheme();
    return inter.copyWith(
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
