/// Real brand fonts + logo images for the Phase 6 PDF renderers.
///
/// The owner's real sample PDFs (0312 premium, 0287 simple) were forensically
/// examined (pdffonts + pdfimages):
///
/// Premium sample fonts: CormorantGaramond-Light (serif display) +
///   Manrope-ExtraLight (sans body — the ONLY Manrope weight embedded).
/// Simple sample fonts: Arial/Arial-Bold/Arial-Italic (body) +
///   Montserrat-Bold (navy bars / titles).
///
/// QUALITY PASS (2026-10-30): the owner judged the ExtraLight (250) /
///   Light (300) weights too thin and washed-out ("fonts dark nahi hain").
///   Body and display were stepped up to properly dark weights while
///   staying inside the sample's own hierarchy (never heavier than the
///   sample's darkest reference):
///   - sans.ttf: Manrope ExtraLight 250 -> Manrope Regular 400 (body)
///   - sans-medium.ttf: NEW Manrope Medium 500 (premium "bold"/emphasis —
///     the old code mapped bold to the same ExtraLight, so even emphasized
///     text rendered at 250)
///   - serif.ttf: Cormorant Garamond Light 300 -> Regular 400 (display)
///   - serif-medium.ttf: NEW Cormorant Garamond Medium 500 (serif emphasis)
///   - serif-italic.ttf: Cormorant Garamond Light Italic 300 -> Italic 400
///     ("Quotation" word)
///   The superseded light files are kept in fonts/_legacy/ for the record.
///   Simple theme (Arimo 400/700, Montserrat 700) was already dark —
//    unchanged.
///
/// Embedded here (all SIL OFL 1.1 — free for document embedding):
/// - serif.ttf: Cormorant Garamond Regular — premium serif display
/// - serif-medium.ttf: Cormorant Garamond Medium — premium serif emphasis
/// - serif-italic.ttf: Cormorant Garamond Italic — premium "Quotation"
/// - sans.ttf: Manrope Regular — premium sans body
/// - sans-medium.ttf: Manrope Medium — premium sans emphasis
/// - simple.ttf / simple-bold.ttf / simple-italic.ttf: Arimo — simple body
///   (Arimo is metric-compatible with the sample's Arial)
/// - bar.ttf: Montserrat Bold — simple navy bars/titles
/// - images/logo-white.png: white logo lockup extracted from the 0312 PDF
///   (for navy bands)
/// - images/logo-navy.png: navy logo lockup extracted from the 0287 PDF
///   (for light backgrounds)
/// - fonts/urdu.ttf: Noto Naskh Arabic Regular 400 — Urdu text (both
///   themes). Static instance built from the upstream variable font with
///   fontTools (static weights are not published upstream).
/// - fonts/urdu-bold.ttf: Noto Naskh Arabic Bold 700 — Urdu emphasis.
///   Naskh is the correct style for documents (Nastaliq's deep diagonal
///   stack breaks table rows and dense layouts).
///
/// Loading is explicit and async: call [DocPdfFonts.init] once before
/// building any document, passing a loader for the asset bytes. In the
/// phase6-build sandbox the loader reads `assets/pdf/<name>` from disk; in
/// the Flutter app it will read the same paths from the asset bundle
/// (wiring step after owner approval — NOT done here).
///
/// If [init] was never called (e.g. unit tests), every accessor falls back
/// to the pdf package's built-in fonts and a styled-text logo so nothing
/// throws.
library;

import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

class DocPdfFonts {
  const DocPdfFonts._();

  static bool _ready = false;

  /// True after [init] completed successfully.
  static bool get ready => _ready;

  static Object? _initError;

  /// Why the last [init] failed, if it did. The accessors below fall
  /// back to built-in fonts either way — this exists so the failure
  /// can be surfaced to the operator instead of swallowed (M-9).
  static Object? get initError => _initError;

  static bool _fallbackWarned = false;

  /// Whether the operator has already been told, this session, that
  /// documents are rendering with fallback fonts. Warn once, not on
  /// every save.
  static bool get fallbackWarned => _fallbackWarned;
  static void markFallbackWarned() => _fallbackWarned = true;

  static pw.Font? _serif;
  static pw.Font? _serifItalic;
  static pw.Font? _serifMedium;
  static pw.Font? _sans;
  static pw.Font? _sansMedium;
  static pw.Font? _simple;
  static pw.Font? _simpleBold;
  static pw.Font? _simpleItalic;
  static pw.Font? _bar;
  static pw.Font? _urdu;
  static pw.Font? _urduBold;
  static pw.MemoryImage? _logoWhite;
  static pw.MemoryImage? _logoNavy;

  /// Loads every font + logo. [load] maps an asset file name
  /// (e.g. `serif.ttf`, `images/logo-white.png`) to its bytes.
  static Future<void> init(
      Future<Uint8List> Function(String name) load) async {
    pw.Font ttf(Uint8List b) => pw.Font.ttf(ByteData.sublistView(b));
    try {
      _serif = ttf(await load('fonts/serif.ttf'));
      _serifItalic = ttf(await load('fonts/serif-italic.ttf'));
      _serifMedium = ttf(await load('fonts/serif-medium.ttf'));
      _sans = ttf(await load('fonts/sans.ttf'));
      _sansMedium = ttf(await load('fonts/sans-medium.ttf'));
      _simple = ttf(await load('fonts/simple.ttf'));
      _simpleBold = ttf(await load('fonts/simple-bold.ttf'));
      _simpleItalic = ttf(await load('fonts/simple-italic.ttf'));
      _bar = ttf(await load('fonts/bar.ttf'));
      _urdu = ttf(await load('fonts/urdu.ttf'));
      _urduBold = ttf(await load('fonts/urdu-bold.ttf'));
      _logoWhite = pw.MemoryImage(await load('images/logo-white.png'));
      _logoNavy = pw.MemoryImage(await load('images/logo-navy.png'));
    } catch (e) {
      // Recorded, then rethrown: callers keep their never-fail-a-save
      // fallback, but the reason is no longer lost.
      _initError = e;
      rethrow;
    }
    _initError = null;
    _ready = true;
  }

  // -- Accessors with built-in fallbacks -----------------------------------

  static pw.Font get serif => _serif ?? pw.Font.times();
  static pw.Font get serifItalic => _serifItalic ?? pw.Font.timesItalic();
  static pw.Font get serifBold => _serifMedium ?? pw.Font.timesBold();

  /// Premium sans (Manrope Regular). Quality pass: ExtraLight 250 was too
  /// thin — body is now Regular 400.
  static pw.Font get sans => _sans ?? pw.Font.helvetica();

  /// Premium sans emphasis (Manrope Medium 500). The old build mapped bold
  /// to the same ExtraLight face, so emphasized text rendered at 250.
  static pw.Font get sansBold => _sansMedium ?? pw.Font.helveticaBold();
  static pw.Font get sansItalic => _sans ?? pw.Font.helveticaOblique();

  static pw.Font get simple => _simple ?? pw.Font.helvetica();
  static pw.Font get simpleBold => _simpleBold ?? pw.Font.helveticaBold();
  static pw.Font get simpleItalic =>
      _simpleItalic ?? pw.Font.helveticaOblique();
  static pw.Font get bar => _bar ?? pw.Font.helveticaBold();

  /// Urdu body (Noto Naskh Arabic Regular 400). Fallback is Helvetica —
  /// unshaped Latin only, so Urdu text degrades visibly (never silently
  /// correct-looking); production must wire the font asset.
  static pw.Font get urdu => _urdu ?? pw.Font.helvetica();

  /// Urdu emphasis (Noto Naskh Arabic Bold 700).
  static pw.Font get urduBold => _urduBold ?? pw.Font.helveticaBold();

  static pw.MemoryImage? get logoWhite => _logoWhite;
  static pw.MemoryImage? get logoNavy => _logoNavy;
}
