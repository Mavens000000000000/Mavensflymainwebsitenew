import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Arabic-script fallback face, loaded lazily.
///
/// ── WHY THIS EXISTS (M13, 2026-12-07) ────────────────────────────────
///
/// The two brand faces are Latin-only subsets: Nunito carries 672
/// glyphs and none of them Arabic. A lead whose name is written in
/// Urdu script therefore had NO bundled face to draw it, and
/// CanvasKit fell back to downloading a Noto face from
/// fonts.gstatic.com at runtime. On a fast connection that download
/// is invisible; on a slow or filtered one the name renders as tofu
/// boxes — and the console's whole job is names.
///
/// The fix costs no new bytes. `assets/pdf/fonts/urdu.ttf` (Noto
/// Naskh Arabic Regular, 200 KB) is ALREADY in the served bundle for
/// the PDF renderers, which load it through rootBundle. Registering
/// that same asset with the engine as a UI fallback family makes
/// the browser fetch it once, from our own origin, and share the
/// cache entry with the PDF path.
///
/// ── WHY LAZY, NOT A pubspec `fonts:` FAMILY ──────────────────────────
///
/// Every family declared under `fonts:` in pubspec.yaml is
/// downloaded and awaited BEFORE the first frame (see the Roboto
/// note there — that behaviour once cost 14 seconds of white
/// canvas). Declaring Naskh there would put 200 KB on the blocking
/// path of every visit, including the English-only majority who
/// never see an Arabic glyph. [ensureLoaded] is called after the
/// first frame instead: first paint is unchanged, and the face
/// arrives a moment later, before the operator has read the first
/// screen. A name already on screen at that instant re-lays-out
/// when the app rebuilds on load completion (main.dart).
///
/// Bold: only the Regular face is registered. An Urdu name set in a
/// w700 style draws in Regular — legible, one weight lighter than
/// its Latin neighbours. Registering urdu-bold.ttf as well would
/// double the lazy payload to 401 KB for that one cosmetic step;
/// the PDF path keeps both faces, where weight carries meaning.
abstract final class ScriptFont {
  /// The family name [FontLoader] registers and every
  /// `fontFamilyFallback` in the theme names. Must match exactly.
  static const family = 'NotoNaskhArabic';

  /// The fallback list carried by every text style in the app.
  static const fallback = <String>[family];

  static const _asset = 'assets/pdf/fonts/urdu.ttf';

  static Future<bool>? _loading;

  /// Loads and registers the face. Idempotent: concurrent and later
  /// callers share the one in-flight (or completed) load. Returns
  /// false — and clears the slot so a later call may retry — if the
  /// asset could not be loaded; the engine's runtime fallback then
  /// behaves exactly as it did before this existed.
  static Future<bool> ensureLoaded() => _loading ??= _load();

  static Future<bool> _load() async {
    try {
      final loader = FontLoader(family)..addFont(rootBundle.load(_asset));
      await loader.load();
      return true;
    } catch (e) {
      _loading = null;
      debugPrint('MF-ALERT: Arabic-script fallback font failed to '
          'load ($_asset): $e');
      return false;
    }
  }
}
