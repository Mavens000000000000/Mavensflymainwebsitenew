/// Mavens Live console — REBRAND design tokens (2026-10-30).
///
/// Admin-only. This file is the single source of truth for the backend
/// redesign's visual system. It MUST NOT be imported by public-site code,
/// and it does not modify the shared brand files
/// (`tokens.dart`, `typography.dart` — both byte-locked).
///
/// Owner decisions baked in:
/// - Palette: navy #102748 / blue #004577 (master prompt; NOT the Sheets
///   system's #0F2547/#C9A961 gold — that system is mirrored, not rebranded).
/// - Type: Montserrat (headings) + Nunito (body) — the brand faces.
/// - ~80% neutral surfaces / ~15% blue brand+interactive / ~5% accent.
/// - Navy→blue gradient used sparingly (brand mark, primary highlights).
library;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Brand + semantic colors for the console.
abstract final class AdminColors {
  // ── Brand ──────────────────────────────────────────────────────────
  static const Color navy = Color(0xFF102748);
  static const Color navyDeep = Color(0xFF0B1D36);
  static const Color blue = Color(0xFF004577);
  static const Color blueStrong = Color(0xFF00365E);
  static const Color blueSoft = Color(0xFFE3EEF7);

  /// Navy→blue. Use sparingly: brand mark, sidebar active pill, primary
  /// hero highlights. Never large dark-blue washes.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, blue],
  );

  // ── Surfaces ───────────────────────────────────────────────────────
  static const Color background = Color(0xFFF7F9FC);
  static const Color backgroundSecondary = Color(0xFFE9EEF5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFDEE5EE);
  static const Color borderStrong = Color(0xFFB7C2D4);

  // ── Text ───────────────────────────────────────────────────────────
  static const Color textPrimary = Color(0xFF102748);
  static const Color textSecondary = Color(0xFF6B778C);
  static const Color textTertiary = Color(0xFF98A2B6);
  static const Color textOnNavy = Color(0xFFFFFFFF);
  static const Color textOnNavyMuted = Color(0xFFB9C8DE);

  // ── Status (accessible on white) ───────────────────────────────────
  static const Color success = Color(0xFF157A46);
  static const Color successBg = Color(0xFFE3F3E9);
  static const Color warning = Color(0xFF9A6B12);
  static const Color warningBg = Color(0xFFFBF1DC);
  static const Color error = Color(0xFFB3261E);
  static const Color errorBg = Color(0xFFF9E4E2);
  static const Color info = blue;
  static const Color infoBg = blueSoft;

  /// Status → (foreground, background) for chips/badges.
  static (Color, Color) statusColors(String status) {
    switch (status.toLowerCase()) {
      case 'confirmed':
      case 'fully paid':
      case 'paid closed':
      case 'approved':
      case 'active':
        return (success, successBg);
      case 'sent':
      case 'follow-up':
      case 'partially paid':
      case 'pending':
        return (warning, warningBg);
      case 'cancelled':
      case 'expired':
      case 'rejected':
        return (error, errorBg);
      default:
        return (info, infoBg);
    }
  }
}

/// 4pt-based spacing scale.
abstract final class AdminSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;

  /// Page padding: 24 desktop, 16 mobile.
  static EdgeInsets page(bool compact) =>
      EdgeInsets.all(compact ? lg : xl);

  /// Gap between cards in grids.
  static const double cardGap = 16;
}

/// Corner radii — restrained, not bubbly.
abstract final class AdminRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
  static BorderRadius get card => BorderRadius.circular(md);
  static BorderRadius get field => BorderRadius.circular(sm);
}

/// Restrained elevation steps.
abstract final class AdminShadow {
  static const List<BoxShadow> e1 = [
    BoxShadow(color: Color(0x0F102748), blurRadius: 8, offset: Offset(0, 2)),
  ];
  static const List<BoxShadow> e2 = [
    BoxShadow(color: Color(0x14102748), blurRadius: 16, offset: Offset(0, 4)),
  ];
  static const List<BoxShadow> e3 = [
    BoxShadow(color: Color(0x1F102748), blurRadius: 28, offset: Offset(0, 10)),
  ];
}

/// Typography — Montserrat headings, Nunito body (brand faces).
///
/// Financial figures use tabular figures so columns of money align.
abstract final class AdminType {
  static TextStyle get h1 => GoogleFonts.montserrat(
        fontSize: 28, fontWeight: FontWeight.w700, height: 1.2,
        letterSpacing: -0.5, color: AdminColors.textPrimary,
      );
  static TextStyle get h2 => GoogleFonts.montserrat(
        fontSize: 20, fontWeight: FontWeight.w700, height: 1.25,
        letterSpacing: -0.25, color: AdminColors.textPrimary,
      );
  static TextStyle get h3 => GoogleFonts.montserrat(
        fontSize: 16, fontWeight: FontWeight.w600, height: 1.3,
        color: AdminColors.textPrimary,
      );
  static TextStyle get title => GoogleFonts.montserrat(
        fontSize: 14, fontWeight: FontWeight.w600, height: 1.35,
        color: AdminColors.textPrimary,
      );
  static TextStyle get body => GoogleFonts.nunito(
        fontSize: 14, fontWeight: FontWeight.w400, height: 1.5,
        color: AdminColors.textPrimary,
      );
  static TextStyle get bodySecondary => GoogleFonts.nunito(
        fontSize: 14, fontWeight: FontWeight.w400, height: 1.5,
        color: AdminColors.textSecondary,
      );
  static TextStyle get small => GoogleFonts.nunito(
        fontSize: 12, fontWeight: FontWeight.w400, height: 1.45,
        color: AdminColors.textSecondary,
      );
  static TextStyle get caption => GoogleFonts.nunito(
        fontSize: 11, fontWeight: FontWeight.w500, height: 1.4,
        letterSpacing: 0.4, color: AdminColors.textTertiary,
      );
  static TextStyle get label => GoogleFonts.nunito(
        fontSize: 13, fontWeight: FontWeight.w600, height: 1.4,
        color: AdminColors.textPrimary,
      );

  /// Money / KPI figures — semibold, tabular figures, navy.
  static TextStyle get money => GoogleFonts.nunito(
        fontSize: 22, fontWeight: FontWeight.w700, height: 1.2,
        color: AdminColors.navy,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
  static TextStyle get moneySmall => GoogleFonts.nunito(
        fontSize: 14, fontWeight: FontWeight.w700, height: 1.3,
        color: AdminColors.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// Sidebar / nav labels.
  static TextStyle get navItem => GoogleFonts.nunito(
        fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3,
      );
  static TextStyle get navSection => GoogleFonts.montserrat(
        fontSize: 11, fontWeight: FontWeight.w700, height: 1.4,
        letterSpacing: 1.0,
      );
}

/// Breakpoints for the responsive console.
abstract final class AdminBreakpoints {
  static const double mobile = 720;
  static const double tablet = 1100;
  static bool isMobile(double width) => width < mobile;
  static bool isTablet(double width) => width >= mobile && width < tablet;
}
