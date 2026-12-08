import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'console_palette.dart';
import 'script_font.dart';

/// Typography.
///
/// ── WHY THE COLOUR DEFAULTS RESOLVE AT CALL TIME ───────────────────────
///
/// They used to be compile-time constants — `{Color color =
/// AppColors.textPrimary}` — which is why the first dark console had a
/// navy page title on a navy ground. 399 console call sites take the
/// default rather than naming a colour, and no amount of swapping
/// `AppColors` for the palette at those call sites helps when the colour
/// is baked into the signature.
///
/// So the default is `null` and is resolved against [cc] in the body.
/// Outside the console `cc` is `ConsolePalette.light`, whose slots ARE
/// the `AppColors` constants these defaults used to name, so the public
/// site is unchanged — and the console's 399 unannotated calls follow
/// its brightness without one of them being edited.
///
/// BOTH FACES ARE THE ONES THE OWNER'S OWN SITE USES.
///
/// The display tier was moved to Fraunces on 2026-08-05, on my judgement,
/// on the argument that Montserrat reads as a template. The owner then
/// supplied mavensflytravel.com's builder export as the reference —
/// "CHECK THIS FOR REFERENCE FOR FONTS" — and its stylesheet is
/// unambiguous:
///
///     --font-primary   → Montserrat   (h1–h3, w600, line-height 1.3em)
///     --font-secondary → Nunito       (body, w400/w500, 16px)
///     h1 64px desktop / 32px mobile, letter-spacing 0
///
/// So the serif is out. A face the brand does not use is not a redesign,
/// it is a different brand — and the argument that Montserrat is common
/// is an argument about Montserrat, not about this company's identity.
/// What carries the redesign instead is everything the builder could not
/// do: the grade, the depth planes, the motion, the spacing, and setting
/// these two faces properly.
///
/// "Properly" is where this departs from the export. The builder ships
/// 1.3em leading at 64px, which is a body-copy ratio applied to a
/// headline — at display size it opens into three loosely stacked
/// sentences. Large type wants tighter leading and slightly negative
/// tracking; small type wants the opposite. That is optical correction,
/// not a change of typeface, and it is the difference between the right
/// font and the right typography.
///
/// ── 2026-12-08: ONE FACE, INTER (owner brief) ─────────────────────────
///
/// The owner's brief for the staff console names the type: Inter, on a
/// neutral ground with controlled blue. Two families made every screen
/// speak in two voices (a wide geometric headline over a rounded body),
/// which is a brochure's habit; a working application wants one neutral
/// face set at more than one weight. So every role below is Inter, and
/// the hierarchy is carried by size, weight and tracking alone.
///
/// The sizes moved with the face. Inter runs wider than Nunito and
/// narrower than Montserrat, so body copy comes down a step (16.5 › 15,
/// 14.5 › 14) and the smallest label comes UP (9 › 10.5) at about the
/// same set width: nothing on a console is 9 px any more. Weights step
/// down one (800 › 700, 700 › 600): Inter holds a line at a weight
/// where Montserrat needed bold to.
///
/// Montserrat and Nunito stay in the bundle: the PDF documents are set
/// in them and are not changed by this.
abstract final class AppType {
  /// Appends the Arabic-script fallback face to a brand style.
  ///
  /// APPEND, never replace: google_fonts already puts the plain
  /// family name in `fontFamilyFallback` (its variant families are
  /// named like `Nunito_w500`, and the plain `Nunito` entry is its
  /// own safety net while a variant loads). Replacing the list
  /// would silently drop that net. The script face goes LAST, so
  /// Latin text never touches it — the engine only consults a
  /// fallback for glyphs the earlier faces do not carry.
  ///
  /// The face itself is registered lazily by [ScriptFont] after the
  /// first frame; naming an unregistered family here is harmless —
  /// the engine skips it and uses its runtime fallback, exactly as
  /// before M13.
  ///
  /// The engine's base face ([ScriptFont.base]) goes in just ahead of
  /// it: a weight that google_fonts is still loading has no registered
  /// face of its own for a moment, and without a registered one named
  /// in the style the engine asks Google for a Noto face for every
  /// dash, dot and ellipsis it meets in that moment.
  static TextStyle _withScriptFallback(TextStyle style) {
    final existing = style.fontFamilyFallback ?? const <String>[];
    if (existing.contains(ScriptFont.family)) return style;
    return style.copyWith(fontFamilyFallback: [
      ...existing,
      if (!existing.contains(ScriptFont.base)) ScriptFont.base,
      ScriptFont.family,
    ]);
  }

  static TextStyle display({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
        fontSize: 60,
        fontWeight: FontWeight.w700,
        // The export's 1.3 at this size stacks three separate sentences.
        height: 1.05,
        // Large Inter wants clearly negative tracking.
        letterSpacing: -1.6,
        color: color ?? cc.textPrimary,
      ));

  static TextStyle displayMobile({Color? color}) =>
      display(color: color)
          .copyWith(fontSize: 34, height: 1.14, letterSpacing: -0.7);

  static TextStyle h1({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
        fontSize: 42,
        fontWeight: FontWeight.w700,
        height: 1.1,
        letterSpacing: -1.1,
        color: color ?? cc.textPrimary,
      ));

  static TextStyle h2({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.18,
        letterSpacing: -0.7,
        color: color ?? cc.textPrimary,
      ));

  static TextStyle h3({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.35,
        letterSpacing: -0.2,
        color: color ?? cc.textPrimary,
      ));

  /// The page title of a CONSOLE screen — the step that was missing.
  ///
  /// The scale ran h3 18 → h2 32 with nothing between, so every admin
  /// screen invented its own: 32px in SectionToolbar on fourteen screens,
  /// a hand-written 24 on three more, and plain h3 18 on the four finance
  /// screens. Clicking from Leads to Chart of Accounts SHRANK the page
  /// title by fourteen pixels.
  ///
  /// 32 is a marketing headline; on a dense screen with a toolbar and a
  /// table under it, it is a banner. 24 is a page title.
  static TextStyle h2Page({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.45,
        color: color ?? cc.textPrimary,
      ));

  // Running copy sat at w600 — semi-bold. That reads as emphasis rather
  // than as text: when every paragraph is bold, nothing in a paragraph
  // can be. The reference export sets body at Nunito w400/16px; w500 is
  // one step up from that, which keeps the extra weight this palette
  // needs on a light ground without the whole page shouting.
  static TextStyle body({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
          fontSize: 15, height: 1.6, letterSpacing: -0.1,
          color: color ?? cc.textSecondary,
          fontWeight: FontWeight.w400));

  static TextStyle bodySmall({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
          fontSize: 14, height: 1.5, letterSpacing: -0.1,
          color: color ?? cc.textSecondary,
          fontWeight: FontWeight.w400));

  /// The text size a dense table row is actually set at.
  ///
  /// `bodySmall` is 14.5 — right for a marketing paragraph, too big for a
  /// grid of twelve columns. The console wrote 11, 11.5 and 12 by hand
  /// **105 times** rather than use it. This is that size, named, with the
  /// tighter leading a row wants.
  static TextStyle bodyDense({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
          fontSize: 11.5, height: 1.4, letterSpacing: -0.05,
          color: color ?? cc.textSecondary,
          fontWeight: FontWeight.w500));

  /// A column header, a chip, a unit suffix — the smallest type in the
  /// product. Below `eyebrow`'s 12, which the console reached under 37
  /// times with 8, 8.5, 9 and 9.5.
  ///
  /// Weight and tracking do the work that size cannot: at 9px, w700 with
  /// open letter-spacing stays legible where a regular weight does not.
  static TextStyle labelSmall({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
        // 10.5, up from 9: Inter is narrower than Montserrat, so the
        // label is bigger at about the same set width.
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: 0.4,
        color: color ?? cc.textTertiary,
      ));

  /// Uppercase gold section label, e.g. "OUR SERVICES".
  static TextStyle eyebrow({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        // 1.2, down from 3.0: wide tracking on every label is the
        // loudest thing on a quiet page.
        letterSpacing: 1.2,
        color: color ?? cc.gold600,
      ));

  static TextStyle button() => _withScriptFallback(GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ));

  /// Prices and any figure that sits in a column or animates.
  ///
  /// Tabular figures are not a nicety here: proportional digits are
  /// different widths, so a price stack (285,000 / 425,000 / 695,000)
  /// never aligns on its decimal, and a counting-up number visibly
  /// jitters as each digit changes — the "1" is far narrower than the
  /// "8" beside it. Fixed-width digits hold the layout still.
  static TextStyle price({Color? color}) =>
      _withScriptFallback(GoogleFonts.inter(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: color ?? cc.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ));

  static TextTheme textTheme() {
    final inter = GoogleFonts.interTextTheme();
    final themed = inter.copyWith(
      displayLarge: display(),
      displayMedium: h1(),
      headlineMedium: h2(),
      titleLarge: h3(),
      bodyLarge: body(),
      bodyMedium: body(),
      bodySmall: bodySmall(),
      labelLarge: button(),
    );
    // The slots copyWith did not name (displaySmall, headlineLarge,
    // titleMedium, ...) still carry only google_fonts' own fallback.
    // A Text with a bare TextStyle inherits the ambient
    // DefaultTextStyle from these slots, so every slot gets the
    // script face appended — not just the eight above.
    TextStyle? fb(TextStyle? s) =>
        s == null ? null : _withScriptFallback(s);
    return TextTheme(
      displayLarge: fb(themed.displayLarge),
      displayMedium: fb(themed.displayMedium),
      displaySmall: fb(themed.displaySmall),
      headlineLarge: fb(themed.headlineLarge),
      headlineMedium: fb(themed.headlineMedium),
      headlineSmall: fb(themed.headlineSmall),
      titleLarge: fb(themed.titleLarge),
      titleMedium: fb(themed.titleMedium),
      titleSmall: fb(themed.titleSmall),
      bodyLarge: fb(themed.bodyLarge),
      bodyMedium: fb(themed.bodyMedium),
      bodySmall: fb(themed.bodySmall),
      labelLarge: fb(themed.labelLarge),
      labelMedium: fb(themed.labelMedium),
      labelSmall: fb(themed.labelSmall),
    );
  }
}
