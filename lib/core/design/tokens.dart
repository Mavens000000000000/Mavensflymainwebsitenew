import 'package:flutter/material.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// MavensFly Design Tokens
///
/// The single source of truth for color, space, radius, elevation and motion.
/// UI code must consume these tokens — never raw hex values or magic numbers.
/// ─────────────────────────────────────────────────────────────────────────

/// Color system: deep "ink" navy (authority, devotion), champagne gold
/// (luxury, warmth) and warm ivory neutrals (calm, editorial).
///
/// BRAND-LOCKED (owner directive, 2026-07-03): ink800 (#102748) and
/// ink500 (#004577) are sampled from the official logo and match the
/// original mavensflytravel.com gradient exactly. Do not change these —
/// or the fonts in typography.dart — without the owner's approval.
abstract final class AppColors {
  // Ink — primary brand scale (anchored on the logo's exact colors)
  static const ink950 = Color(0xFF05101F);
  static const ink900 = Color(0xFF0A1B33);
  static const ink800 = Color(0xFF102748); // logo navy — exact
  static const ink700 = Color(0xFF0C325B);
  static const ink600 = Color(0xFF063C69);
  static const ink500 = Color(0xFF004577); // logo gradient blue — exact
  static const ink400 = Color(0xFF2E6B9C);
  static const ink300 = Color(0xFF6D94BA);
  static const ink200 = Color(0xFFA8BFD8);
  static const ink100 = Color(0xFFD6E1EE);
  static const ink50 = Color(0xFFEEF3F9);

  // Accent scale — ICE BLUE (owner directive 2026-07-07: no yellow/gold
  // fonts; premium white + deep blue + navy). Token names kept as gold*
  // for compatibility across the codebase.
  static const gold700 = Color(0xFF00509B);
  static const gold600 = Color(0xFF0B63AE);
  static const gold500 = Color(0xFF1E78C8);
  static const gold400 = Color(0xFF4D9BE0);
  static const gold300 = Color(0xFF8FC1F0);
  static const gold200 = Color(0xFFC4DFF8);
  static const gold100 = Color(0xFFE8F2FC);

  // Cool light neutrals — matched to mavensflytravel.com's light sections
  // (#F2F6FC family) for brand continuity.
  static const paper = Color(0xFFF2F6FC); // page background — site-exact
  static const surface = Colors.white; // cards
  static const mist = Color(0xFFE7EDF6); // subtle fills
  static const line = Color(0xFFD9E2EE); // hairlines
  static const lineOnDark = Color(0x2EFFFFFF);

  // Text — tuned darker/brighter for stronger contrast. (Second pass,
  // owner feedback: light sections read "dim" — body and muted text
  // deepened again for crisp readability on every band.)
  static const textPrimary = Color(0xFF102748); // logo navy — exact
  static const textSecondary = Color(0xFF2E425C);
  static const textTertiary = Color(0xFF54708F);
  static const textOnDark = Colors.white;
  static const textOnDarkMuted = Color(0xE8FFFFFF);
  static const textOnDarkFaint = Color(0xBFFFFFFF);

  // Functional
  static const whatsapp = Color(0xFF1FAD53);
  static const success = Color(0xFF1E8E5A);
  static const error = Color(0xFFB3442E);

  /// Signature dark gradient — the logo's own navy→blue, exactly as on
  /// the original mavensflytravel.com (#102748 → #004577).
  static const inkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [ink950, ink800, ink500],
    stops: [0.0, 0.5, 1.0],
  );

  /// Bright-blue gradient for premium CTAs.
  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gold400, gold500, ink500],
  );
}

/// 4-pt spacing scale.
abstract final class AppSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
  static const section = 88.0; // vertical rhythm between page sections
  static const sectionMobile = 56.0;
}

abstract final class AppRadius {
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 28.0;
  static const pill = 999.0;
}

/// Layered soft shadows — never use Material elevation defaults.
abstract final class AppShadows {
  static const rest = [
    BoxShadow(color: Color(0x0A0B2545), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0F0B2545), blurRadius: 24, offset: Offset(0, 8)),
  ];

  static const hover = [
    BoxShadow(color: Color(0x140B2545), blurRadius: 6, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x290B2545), blurRadius: 44, offset: Offset(0, 18)),
  ];

  static const goldGlow = [
    BoxShadow(color: Color(0x331E78C8), blurRadius: 32, offset: Offset(0, 10)),
  ];
}

abstract final class AppMotion {
  static const fast = Duration(milliseconds: 160);
  static const base = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 420);
  static const easeOut = Curves.easeOutCubic;
}
