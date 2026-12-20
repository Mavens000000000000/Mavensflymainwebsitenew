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

  /// Asset names that failed to load in the one [init] attempt, in
  /// load order — empty when every font and logo arrived. Each
  /// missing font falls back on its own (see the accessors), so this
  /// list is what "degraded" precisely means for this session.
  static final List<String> _failedAssets = [];

  /// The assets [init] could not load (unmodifiable view).
  static List<String> get failedAssets =>
      List.unmodifiable(_failedAssets);

  static final Set<String> _warnedAssets = {};

  /// Whether the operator has already been told about this one
  /// missing asset. The warn-once rule, per font: a session that
  /// loses only the Urdu face warns about Urdu, not about fonts in
  /// general, and never twice.
  static bool assetWarned(String name) => _warnedAssets.contains(name);
  static void markAssetWarned(String name) => _warnedAssets.add(name);

  /// The one [init] run, memoised as a future. The outcome — loaded
  /// fonts, failed list, [initError] — is remembered here, in one
  /// place, so the builder and the adapter can no longer disagree
  /// about whether to retry (audit N-10: the builder latched after
  /// one failure, the adapter re-ran the whole load on every save).
  /// Memoising the future (not a bool) means a caller that arrives
  /// mid-load still waits for the fonts instead of rendering with
  /// fallbacks.
  static Future<void>? _initFuture;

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
  static pw.Font? _brand;
  static pw.Font? _brandBold;
  static pw.Font? _websiteBody;
  static pw.Font? _websiteBodyBold;
  static pw.Font? _websiteHead;
  static pw.Font? _websiteHeadBold;
  static pw.MemoryImage? _logoWhite;
  static pw.MemoryImage? _logoNavy;

  /// Loads every font + logo. [load] maps an asset file name
  /// (e.g. `serif.ttf`, `images/logo-white.png`) to its bytes.
  ///
  /// Each asset loads on its own (audit M-9): one missing file no
  /// longer aborts the rest, and a font that arrived is never
  /// silently mixed with a fallback nobody recorded — the failures
  /// are named in [failedAssets] and [initError]. Runs once per
  /// session; later calls return the remembered outcome without
  /// reloading. When anything failed, the first call still throws
  /// (callers keep their never-fail-a-save fallback and their
  /// warn-once message), but every font that could load has loaded.
  static Future<void> init(Future<Uint8List> Function(String name) load) =>
      _initFuture ??= _loadAll(load);

  static Future<void> _loadAll(
      Future<Uint8List> Function(String name) load) async {
    pw.Font ttf(Uint8List b) => pw.Font.ttf(ByteData.sublistView(b));

    Future<pw.Font?> font(String name) async {
      try {
        return ttf(await load(name));
      } catch (_) {
        _failedAssets.add(name);
        return null;
      }
    }

    Future<pw.MemoryImage?> image(String name) async {
      try {
        return pw.MemoryImage(await load(name));
      } catch (_) {
        _failedAssets.add(name);
        return null;
      }
    }

    // All at once, not one after another: thirteen files fetched in a
    // row was most of the wait before the first PDF of a session.
    final fonts = await Future.wait([
      for (final n in const [
        'serif', 'serif-italic', 'serif-medium', 'sans', 'sans-medium', //
        'simple', 'simple-bold', 'simple-italic', 'bar', 'urdu', 'urdu-bold',
        'brand', 'brand-bold',
      ])
        font('fonts/$n.ttf'),
    ]);
    final logos = await Future.wait(
        [image('images/logo-white.png'), image('images/logo-navy.png')]);
    _serif = fonts[0];
    _serifItalic = fonts[1];
    _serifMedium = fonts[2];
    _sans = fonts[3];
    _sansMedium = fonts[4];
    _simple = fonts[5];
    _simpleBold = fonts[6];
    _simpleItalic = fonts[7];
    _bar = fonts[8];
    _urdu = fonts[9];
    _urduBold = fonts[10];
    _brand = fonts[11];
    _brandBold = fonts[12];
    _logoWhite = logos[0];
    _logoNavy = logos[1];

    // Website primary faces (Nunito body / Montserrat headings, owner
    // 20 Dec): already bundled under assets/google_fonts/, loaded via the
    // 'google:' prefix the callers resolve. Optional — a loader that does
    // not know the prefix (older tests) falls back to the faces above
    // instead of failing the whole document.
    Future<pw.Font?> websiteFont(String name) async {
      try {
        return ttf(await load('google:$name'));
      } catch (_) {
        return null;
      }
    }

    final website = await Future.wait([
      websiteFont('Nunito-Regular.ttf'),
      websiteFont('Nunito-Bold.ttf'),
      websiteFont('Montserrat-SemiBold.ttf'),
      websiteFont('Montserrat-Bold.ttf'),
    ]);
    _websiteBody = website[0];
    _websiteBodyBold = website[1];
    _websiteHead = website[2];
    _websiteHeadBold = website[3];

    if (_failedAssets.isNotEmpty) {
      // Recorded, then thrown: callers keep their never-fail-a-save
      // fallback, but the reason names every missing asset instead
      // of whichever one happened to fail first.
      _initError = StateError(
          'Brand font assets failed to load: ${_failedAssets.join(', ')}');
      throw _initError!;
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

  /// The website's own face (Inter), for the quotation.
  static pw.Font get brand => _brand ?? pw.Font.helvetica();
  static pw.Font get brandBold => _brandBold ?? pw.Font.helveticaBold();

  /// Website body face (Nunito), falling back to the simple face.
  static pw.Font get websiteBody => _websiteBody ?? simple;
  static pw.Font get websiteBodyBold => _websiteBodyBold ?? simpleBold;

  /// Website heading face (Montserrat), falling back to the bar face.
  static pw.Font get websiteHead => _websiteHead ?? bar;
  static pw.Font get websiteHeadBold => _websiteHeadBold ?? bar;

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
