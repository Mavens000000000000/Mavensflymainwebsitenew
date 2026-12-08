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

  /// The engine's base face, under the name pubspec.yaml registers it
  /// by: `Roboto` there IS `Inter-Regular.ttf`, and it is the one face
  /// loaded before the first frame.
  ///
  /// Why every style names it (2026-12-08): the real weights are loaded
  /// on demand by google_fonts, a moment AFTER a style is first used.
  /// In that moment the engine checks every character from U+00A0 up
  /// against the faces the style names, finds none of them registered
  /// yet, and asks Google for a Noto face that has it. The console's
  /// very first line ("Opening the MavensFly console…") fetched Noto
  /// Sans Symbols from fonts.gstatic.com for its ellipsis on every
  /// visit. The engine does not count its own last-resort face in that
  /// check; naming the same face in the style makes it count, so the
  /// request is never made. It changes nothing that is drawn: this is
  /// the face the engine already fell back to while a weight loads.
  static const base = 'Roboto';

  /// The fallback list carried by every text style in the app: the
  /// base face, then the script face LAST, so Latin text never
  /// touches it.
  static const fallback = <String>[base, family];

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
