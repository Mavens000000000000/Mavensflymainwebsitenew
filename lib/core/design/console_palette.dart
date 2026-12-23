/// Which brightness the CONSOLE is painting at, and the colours for it.
///
/// ── WHY THIS EXISTS RATHER THAN A ThemeData ────────────────────────────
///
/// Because `ThemeData.dark()` would have done almost nothing here. This
/// application paints from 2,021 compile-time `AppColors.*` constants
/// and calls `Theme.of(context)` six times in total — so swapping the
/// ThemeData darkens Material's own chrome (a dialog's default
/// background, a switch's track) and leaves every screen the console
/// actually shows exactly as light as it was. A half-dark console is
/// worse than none: it reads as a rendering fault rather than a setting.
///
/// So the console resolves its colours through here instead.
///
/// ── WHY IT IS A STATIC AND NOT AN InheritedWidget ──────────────────────
///
/// An InheritedWidget is the textbook answer and it would have cost a
/// `BuildContext` at every one of ~1,000 call sites — including the ones
/// inside helper methods, static builders and `const` constructors that
/// have no context to give. That is a refactor with a large blast radius
/// and no safety net, on a console that works.
///
/// This is a static the root listens to. Reading it needs nothing;
/// changing it notifies, and the console's root rebuilds. The cost is
/// that it is global state, which is acceptable for exactly one reason:
/// **brightness genuinely is global.** There is no correct UI in which
/// two halves of one window disagree about whether it is dark.
///
/// ── WHY THE PUBLIC SITE IS NOT INVOLVED ────────────────────────────────
///
/// It keeps `AppColors` directly, unchanged and brand-locked. A dark
/// marketing page is a brand decision nobody has taken, and the campaign
/// pages are photographed hero images over a fixed palette — darkening
/// them would not be a setting, it would be a redesign. Only widgets
/// under the console read this.
library;

import 'package:flutter/material.dart';

import '../storage/local_store_stub.dart'
    if (dart.library.js_interop) '../storage/local_store_web.dart';
import 'tokens.dart';
import 'typography.dart';

/// The semantic slots the console paints with.
///
/// The names are `AppColors`' OWN names, on purpose. A palette that
/// renamed `ink800` to `heading` while it was being swapped in at 865
/// call sites would be two changes at once — a colour system and a
/// vocabulary — and only one of them could be verified by the compiler.
/// Keeping the names means `ConsolePalette.light` is a compile-time
/// alias of the tokens the console already used, so the light console
/// is provably byte-identical after the sweep, and the only thing that
/// is actually new is the dark column.
///
/// `accent` and `accentStrong` are the two exceptions — they are the
/// job names for `gold600`/`gold700`, which are not gold and have not
/// been since the owner's 2026-07-07 directive. Both spellings resolve
/// to the same colour.
@immutable
class ConsolePalette {
  const ConsolePalette({
    required this.dark,
    required this.paper,
    required this.surface,
    required this.mist,
    required this.line,
    required this.lineStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.success,
    required this.error,
    required this.warning,
    required this.info,
    required this.ink950,
    required this.ink900,
    required this.ink800,
    required this.ink700,
    required this.ink600,
    required this.ink500,
    required this.ink400,
    required this.ink300,
    required this.ink200,
    required this.ink100,
    required this.ink50,
    required this.gold700,
    required this.gold600,
    required this.gold500,
    required this.gold400,
    required this.gold300,
    required this.gold200,
    required this.gold100,
  });

  final bool dark;
  final Color paper;
  final Color surface;
  final Color mist;
  final Color line;
  final Color lineStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color success;
  final Color error;
  final Color warning;
  final Color info;
  final Color ink950;
  final Color ink900;
  final Color ink800;
  final Color ink700;
  final Color ink600;
  final Color ink500;
  final Color ink400;
  final Color ink300;
  final Color ink200;
  final Color ink100;
  final Color ink50;
  final Color gold700;
  final Color gold600;
  final Color gold500;
  final Color gold400;
  final Color gold300;
  final Color gold200;
  final Color gold100;

  /// The interactive accent, under the name that says what it does.
  Color get accent => gold600;
  Color get accentStrong => gold700;

  /// The light palette IS the existing brand tokens, referenced rather
  /// than restated. If somebody changes `AppColors.surface`, the light
  /// console changes with it and this file does not need editing —
  /// which is the only way two palettes stay one design.
  static const light = ConsolePalette(
    dark: false,
    paper: AppColors.paper,
    surface: AppColors.surface,
    mist: AppColors.mist,
    line: AppColors.line,
    lineStrong: AppColors.lineStrong,
    textPrimary: AppColors.textPrimary,
    textSecondary: AppColors.textSecondary,
    textTertiary: AppColors.textTertiary,
    success: AppColors.success,
    error: AppColors.error,
    warning: AppColors.warning,
    info: AppColors.info,
    ink950: AppColors.ink950,
    ink900: AppColors.ink900,
    ink800: AppColors.ink800,
    ink700: AppColors.ink700,
    ink600: AppColors.ink600,
    ink500: AppColors.ink500,
    ink400: AppColors.ink400,
    ink300: AppColors.ink300,
    ink200: AppColors.ink200,
    ink100: AppColors.ink100,
    ink50: AppColors.ink50,
    gold700: AppColors.gold700,
    gold600: AppColors.gold600,
    gold500: AppColors.gold500,
    gold400: AppColors.gold400,
    gold300: AppColors.gold300,
    gold200: AppColors.gold200,
    gold100: AppColors.gold100,
  );

  static const night = ConsolePalette(
    dark: true,
    paper: ConsoleDark.paper,
    surface: ConsoleDark.surface,
    mist: ConsoleDark.mist,
    line: ConsoleDark.line,
    lineStrong: ConsoleDark.lineStrong,
    textPrimary: ConsoleDark.textPrimary,
    textSecondary: ConsoleDark.textSecondary,
    textTertiary: ConsoleDark.textTertiary,
    success: ConsoleDark.success,
    error: ConsoleDark.error,
    warning: ConsoleDark.warning,
    info: ConsoleDark.info,
    ink950: ConsoleDark.ink950,
    ink900: ConsoleDark.ink900,
    ink800: ConsoleDark.ink800,
    ink700: ConsoleDark.ink700,
    ink600: ConsoleDark.ink600,
    ink500: ConsoleDark.ink500,
    ink400: ConsoleDark.ink400,
    ink300: ConsoleDark.ink300,
    ink200: ConsoleDark.ink200,
    ink100: ConsoleDark.ink100,
    ink50: ConsoleDark.ink50,
    gold700: ConsoleDark.gold700,
    gold600: ConsoleDark.gold600,
    gold500: ConsoleDark.gold500,
    gold400: ConsoleDark.gold400,
    gold300: ConsoleDark.gold300,
    gold200: ConsoleDark.gold200,
    gold100: ConsoleDark.gold100,
  );

  /// A colour that reads on top of [accent] — a filled button's label,
  /// a selected chip. Not a token, because it is always one of two and
  /// stating it twice is how they drift.
  Color get onAccent => dark ? ConsoleDark.paper : Colors.white;

  /// The letters on a red or green message bar ([error], [success]). By
  /// day those grounds are deep and white reads on them; at night they are
  /// light (FF9483, 5FD39B), and the near-white body text read on them at
  /// 1.85 and 1.61 to 1. The page ground gives 8.7 and 10.0 to 1.
  Color get onAlert => dark ? ConsoleDark.paper : Colors.white;
}

/// The console's current brightness.
///
/// A [ValueNotifier] rather than a bare static so the console root can
/// listen: setting this rebuilds the console and nothing else.
final consoleBrightness = ValueNotifier<bool>(false);

const _brightnessKey = 'mf.console.dark';

/// Reads the saved brightness. Called once, by the console root, before
/// its first paint — reading it lazily on the first `cc` would mean the
/// console renders light for one frame and then flips, which reads as a
/// fault rather than a preference.
void loadConsoleBrightness() {
  try {
    consoleBrightness.value = readLocal(_brightnessKey) == '1';
  } catch (_) {
    // A private window or blocked site data. Light is the default and
    // the console is perfectly usable without the preference.
  }
}

/// Sets it and remembers it. The write is best-effort for the same
/// reason the read is: failing to persist a colour scheme must not take
/// the console down with it.
void setConsoleBrightness(bool dark) {
  consoleBrightness.value = dark;
  // `cc` is read at build time and is no InheritedWidget: a const
  // screen would keep the colours it was built with (white cards and
  // dark text on the night ground). Every widget is rebuilt once.
  void repaint(Element e) {
    e.markNeedsBuild();
    e.visitChildren(repaint);
  }

  try {
    WidgetsBinding.instance.rootElement?.visitChildren(repaint);
  } catch (_) {
    // No app on screen yet: there is nothing to repaint.
  }
  try {
    writeLocal(_brightnessKey, dark ? '1' : '0');
  } catch (_) {}
}

/// Material's own chrome, in the console's brightness.
///
/// The file header explains why `ThemeData` is not how the console gets
/// its colours — but it is still how a DIALOG gets its background, how
/// a dropdown menu gets its sheet, how a text field gets its cursor and
/// how a snackbar gets its ground. Those widgets are Material's to
/// paint and they read `Theme.of(context)` whatever this codebase does,
/// so the console root wraps its subtree in this. Without it the tables
/// go dark and every dialog opened over them stays white.
///
/// [base] is returned UNTOUCHED at the light brightness, and that is the
/// point of the parameter rather than a shortcut. The light console had
/// no `Theme` of its own before this — it inherited the application's —
/// so building one for it, even a faithful one, would be a change to a
/// screen that was not supposed to change. Only dark is constructed.
ThemeData consoleTheme(ConsolePalette p, ThemeData base) {
  if (!p.dark) return base;
  final dark = ThemeData.dark();
  // ── Type at night ───────────────────────────────────────────────────
  // ThemeData.dark() sets everything Material draws by itself (button
  // labels, dialog text, tabs, list rows) in Material's default family,
  // which this app maps to a fallback face — so at night those words
  // were in a different face from everything around them. The console's
  // own type lives on [base] (AppTheme.console); these carry it across,
  // in the night colours. Taking the styles from [base] rather than
  // AppType also keeps this file free of typography.dart, which imports
  // it. And the same styles at both brightnesses means the switch
  // animates between like and like.
  // Shape and padding come across with the label style: all three are
  // colour-free in AppTheme.console, so nothing light leaks into the
  // night, and a button is the same rectangle by day and by night.
  // `side` stays behind: its focus ring is the day's navy.
  ButtonStyle labels(ButtonStyle? from) => ButtonStyle(
        textStyle: from?.textStyle,
        shape: from?.shape,
        padding: from?.padding,
      );
  final scheme = dark.colorScheme.copyWith(
    primary: p.accent,
    onPrimary: p.onAccent,
    surface: p.surface,
    onSurface: p.textPrimary,
    // What a tonal button is made of. Material's own dark default is a
    // desaturated mauve that belongs to a different product; the
    // console's secondary action is its own accent, quietened.
    //
    // `gold200` and not `gold100`, which was the first answer and was
    // wrong: the bulk-action bar these buttons sit in is itself a
    // `gold100` band, so a `gold100` button vanished into it and read
    // as a bare label. A tonal button has to be one step above whatever
    // it is standing on.
    secondaryContainer: p.gold200,
    onSecondaryContainer: p.accentStrong,
    error: p.error,
    onError: p.onAccent,
    outline: p.lineStrong,
  );
  return dark.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: p.paper,
    canvasColor: p.surface,
    dividerColor: p.line,
    cardColor: p.surface,
    filledButtonTheme:
        FilledButtonThemeData(style: labels(base.filledButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: labels(base.outlinedButtonTheme.style)),
    textButtonTheme:
        TextButtonThemeData(style: labels(base.textButtonTheme.style)),
    elevatedButtonTheme: ElevatedButtonThemeData(
        style: labels(base.elevatedButtonTheme.style)),
    listTileTheme: base.listTileTheme.copyWith(
      titleTextStyle:
          base.listTileTheme.titleTextStyle?.copyWith(color: p.textPrimary),
      subtitleTextStyle: base.listTileTheme.subtitleTextStyle
          ?.copyWith(color: p.textSecondary),
      iconColor: p.textSecondary,
    ),
    // As by day: no other colour once a page scrolls under it.
    appBarTheme: dark.appBarTheme
        .copyWith(backgroundColor: p.surface, scrolledUnderElevation: 0),
    dialogTheme: dark.dialogTheme.copyWith(
      titleTextStyle:
          base.dialogTheme.titleTextStyle?.copyWith(color: p.textPrimary),
      contentTextStyle: base.dialogTheme.contentTextStyle
          ?.copyWith(color: p.textSecondary),
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      // e3 — dialogs sit OVER the page (layout restructure S-1).
      // The light console gets elevation 18 + the ink shadow from
      // AppTheme.console's dialogTheme; this dark copy stated
      // neither, so dark dialogs fell back to Material's default
      // elevation and sat flatter than every sticky bar beneath
      // them. Same elevation, same ink shadow, both brightnesses.
      shadowColor: const Color(0x33004577),
      elevation: 18,
    ),
    // Selected chips in the dark console: the same ice-tint
    // selection the light chipTheme now carries (gold200 under a
    // textPrimary label — 7.75:1 here), instead of ThemeData.dark's
    // neutral container. Unselected chips sit on mist, like the
    // light console's. The label is the day's: without a font of its
    // own the browser wrote it in another one.
    chipTheme: dark.chipTheme.copyWith(
      backgroundColor: p.mist,
      selectedColor: p.gold200,
      checkmarkColor: p.gold700,
      labelStyle: base.chipTheme.labelStyle?.copyWith(color: p.textPrimary),
      side: BorderSide(color: p.lineStrong, width: 0.8),
    ),
    // Console field chrome in dark (premium close-out): the dark
    // branch built from ThemeData.dark() without the light
    // console's inputDecorationTheme, so dark dialog fields fell
    // back to Material's underline style. Mirrors
    // AppTheme.console's dense outlined field (smd/10 padding,
    // xs radius, lineStrong frame, gold600 focus) on the dark
    // palette. No font is named: a field's label and hint take the
    // text theme's.
    inputDecorationTheme: InputDecorationTheme(
      helperMaxLines: 3,
      errorMaxLines: 3,
      filled: true,
      fillColor: p.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.smd, vertical: 10),
      hintStyle: TextStyle(color: p.textTertiary, fontSize: 13),
      labelStyle: TextStyle(color: p.textSecondary, fontSize: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        borderSide: BorderSide(color: p.lineStrong),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        borderSide: BorderSide(color: p.lineStrong),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        borderSide: BorderSide(color: p.gold600, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        borderSide: BorderSide(color: p.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        borderSide: BorderSide(color: p.error, width: 1.5),
      ),
    ),
    popupMenuTheme: dark.popupMenuTheme.copyWith(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    tooltipTheme: dark.tooltipTheme.copyWith(
      decoration: BoxDecoration(
        color: p.mist,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    ),
    // The console's text theme (see "Type at night" above), not
    // ThemeData.dark()'s.
    textTheme: base.textTheme.apply(
      bodyColor: p.textPrimary,
      displayColor: p.textPrimary,
    ),
    iconTheme: IconThemeData(color: p.textSecondary),
    // The bars' letters in the console's own type at night as by day
    // (Material's dark theme names no font, so the letters fell back to
    // the platform's).
    snackBarTheme: dark.snackBarTheme.copyWith(
      backgroundColor: p.mist,
      contentTextStyle: AppType.bodySmall(color: p.textPrimary),
      // The button of a bar ("Print receipt") was Material's own purple,
      // 2.3 to 1 on this ground.
      actionTextColor: p.gold600,
    ),
    // The cursor and the marked text were the day's navy, 1.1 to 1 on the
    // ground of a box: nobody could see where he was typing.
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.gold600,
      selectionColor: p.gold600.withValues(alpha: .35),
      selectionHandleColor: p.gold600,
    ),
  );
}

ConsolePalette get cc =>
    consoleBrightness.value ? ConsolePalette.night : ConsolePalette.light;
