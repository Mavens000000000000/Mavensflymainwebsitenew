/// Quotation document localization: English | Urdu.
///
/// Shaping pipeline (PROVEN 2026-12-07 — see [_shapeUrdu]):
///   logical Urdu string -> [_shapeUrdu] (the words of each line put in
///   drawing order by [urduDrawOrder], each Urdu word reshaped to
///   presentation forms by the pdf package's own Arabic reshaper)
///   -> [pw.Text] with Noto Naskh Arabic font, drawn LTR as-is.
///
/// Hard rules for whoever touches this:
/// * NEVER set textDirection on shaped text — the pdf package's bidi
///   Normalization pass throws RangeError on presentation-form codepoints.
/// * NEVER pass letterSpacing to Urdu text — tracking disconnects joining.
/// * Western digits are kept (standard in Pakistani documents).
/// * A shaped string is ONE line in drawing order. Never glue two shaped
///   strings together by hand (use [DocStrings.seq]) and never let the
///   page wrap one (use [DocStrings.para]): either way the reader, who
///   starts from the right, gets the words in the wrong order.
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
// The pdf package's Arabic reshaper is not exported publicly; it is the
// same convert() the package applies internally for RTL text, and its
// tables cover the Urdu-specific letters. Version is locked by
// pubspec.lock (3.13.0) — a future pdf upgrade that moves this file
// fails loudly at compile, never silently.
// ignore: implementation_imports
import 'package:pdf/src/pdf/font/arabic.dart' as arabic;

import '../admin_quotation_models.dart';
import 'document_models.dart';
import 'document_pdf_fonts.dart';
import 'document_pdf_theme.dart' as th;
import 'quotation_summary.dart';

/// Urdu shaping (M5 fix, 2026-12-07): reshape logical-order Urdu into
/// presentation forms in visual order so the pdf package — which draws
/// glyphs LTR with no joining of its own — renders joined, correctly
/// ordered Urdu. Verified by codepoint inspection against the bundled
/// Noto Naskh faces (all emitted forms present in cmap). Every Urdu
/// call site already funnels through here (pick/rs/rsAuto).
///
/// The reshaper joins the letters of each word but leaves the WORDS in
/// typing order, and the page sets them down from the left — so a
/// sentence used to read backwards, word by word. [urduDrawOrder] now
/// puts the words in drawing order first; the reshaper only ever sees
/// one run of Urdu letters at a time. Lines keep their order.
String _shapeUrdu(String s) => s
    .split('\n')
    .map((line) => urduDrawOrder(line, shape: arabic.convert))
    .join('\n');

// ---------------------------------------------------------------------------
// Word order of one Urdu line
// ---------------------------------------------------------------------------
//
// Urdu is read from the right, the pdf package draws from the left. So
// the pieces of a line are handed to the page in reverse: the first word
// typed is drawn last and ends up at the right, where the reader starts.
// Two things do NOT reverse:
//   * Latin words. "MavensFLY Travel & Tours" inside an Urdu sentence is
//     one block that keeps its own left-to-right order; the block as a
//     whole takes its place in the right-to-left sequence. A number
//     next to Latin words belongs to their block ("SV 734", "5 Star").
//   * Numbers. "15,400", "0325-7359610", "+92 325 7359610", "10%" stay
//     as typed. Two numbers with something other than a space between
//     them ("16 جنوری 2027 - 23 جنوری 2027", "2 / 5") are separate
//     items and follow the Urdu order, which is how a date range reads.
// A line that is already shaped (it has Arabic presentation forms in it)
// is in drawing order already and comes back untouched.
// Brackets that end up reversed are swapped for their mirror image, so
// "(ریال میں)" still opens and closes the right way round.
//
// This is the Unicode bidirectional algorithm cut down to what a
// printed Pakistani document needs. test/urdu_document_order_test.dart
// compares it with a full implementation line by line and lists the few
// places where the printed form is chosen on purpose (phone numbers and
// dash-joined numbers stay whole; a number stays with its Latin unit).

/// A plain (not yet shaped) Arabic-script letter. The tatweel (0640)
/// is left out: it is only a stretch between letters. The one-glyph
/// words at FDF0-FDFF (ﷲ, ﷺ) are typed as they are, so they count.
bool _isUrduLetter(int c) =>
    (c >= 0x0620 && c <= 0x064A && c != 0x0640) ||
    (c >= 0xFDF0 && c <= 0xFDFF) ||
    (c >= 0x066E && c <= 0x06D3 && c != 0x0670) ||
    c == 0x06D5 ||
    (c >= 0x06EE && c <= 0x06EF) ||
    (c >= 0x06FA && c <= 0x06FC) ||
    c == 0x06FF ||
    (c >= 0x0750 && c <= 0x077F) ||
    (c >= 0x08A0 && c <= 0x08C9);

/// Vowel signs and the like, which ride on the letter before them; the
/// two invisible joiners count too when typed inside a word.
bool _isUrduMark(int c) =>
    (c >= 0x0610 && c <= 0x061A) ||
    (c >= 0x064B && c <= 0x065F) ||
    c == 0x0670 ||
    (c >= 0x06D6 && c <= 0x06DC) ||
    (c >= 0x06DF && c <= 0x06E8) ||
    (c >= 0x06EA && c <= 0x06ED) ||
    (c >= 0x08CA && c <= 0x08FF) ||
    c == 0x0640 ||
    c == 0x200C ||
    c == 0x200D;

/// A letter the reshaper has already turned into its drawn form. Nobody
/// types these, so one of them in a line means the line is shaped.
bool _isShapedLetter(int c) =>
    (c >= 0xFB50 && c <= 0xFDCF) || (c >= 0xFE70 && c <= 0xFEFC);

bool _isDigit(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x0660 && c <= 0x0669) ||
    (c >= 0x06F0 && c <= 0x06F9);

bool _isLatinLetter(int c) =>
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    (c >= 0xC0 && c <= 0x24F && c != 0xD7 && c != 0xF7) ||
    (c >= 0x0300 && c <= 0x052F);

bool _isSpace(int c) => c == 0x20 || c == 0x09 || c == 0xA0;

/// Part of a left-to-right word: a Latin letter or a digit.
bool _isLtrChar(int c) => _isLatinLetter(c) || _isDigit(c);

/// Punctuation that stays inside a left-to-right word when it has word
/// characters on both sides: 15,400 · 0325-7359610 · 16/01/2027 · 12:30
/// · MFLY-UMR-2026-0312 · www.site.com · 5-star.
const _ltrJoiners = ".,:/-_'@&+=#*~%\$’";

/// A sign or currency mark that leads a number: +92, -5, \$10. (The
/// rupee sign is written as an escape: the build's glyph check scans
/// source text for characters the bundled fonts lack.)
const _numberLeads = '+-−\$#£€\u20A8';

const _openers = '([{';
const _closers = ')]}';

/// Marks that have a mirror image; one that lands in the reversed part
/// of a line is drawn as its mirror.
const _mirror = {
  '(': ')', ')': '(', '[': ']', ']': '[', '{': '}', '}': '{',
  '<': '>', '>': '<', '«': '»', '»': '«',
  '‹': '›', '›': '‹',
};

/// Urdu punctuation that is itself read right to left (full stop,
/// question mark, semicolon): it never sits inside a Latin block.
const _urduStops = '۔؟؛';

enum _Kind { urdu, ltr, number, mark, space }

/// One piece of a line: a run of Urdu letters, a left-to-right word, a
/// number, a single punctuation mark, or a single space.
class _Piece {
  _Piece(this.kind, this.text);
  final _Kind kind;
  final String text;

  /// A bracket around Latin words only: it belongs to their block.
  bool joined = false;

  /// A mark that must stay out of a Latin block: an Urdu stop, or a
  /// bracket with Urdu inside it (or with no partner).
  bool apart = false;
}

/// True when [s] is typed Urdu: it has at least one plain Arabic-script
/// letter and no shaped one, i.e. there is something here to put in
/// order and to shape. Latin names, numbers, codes and text that has
/// been shaped already all answer false.
///
/// One blind spot, by the nature of the reshaper: a letter that joins
/// nothing is left as the plain letter, so a shaped line made ONLY of
/// such letters (the single word "اور") looks typed. [DocStrings]
/// remembers what it has shaped for that reason.
bool isTypedUrdu(String s) {
  var letters = false;
  for (final c in s.runes) {
    if (_isShapedLetter(c)) return false;
    if (_isUrduLetter(c)) letters = true;
  }
  return letters;
}

/// Cuts a line into pieces, in typing order.
List<_Piece> _pieces(String line) {
  final cp = line.runes.toList();
  final out = <_Piece>[];
  String text(int from, int to) => String.fromCharCodes(cp, from, to);
  var i = 0;
  while (i < cp.length) {
    final c = cp[i];
    if (_isSpace(c)) {
      out.add(_Piece(_Kind.space, text(i, i + 1)));
      i++;
    } else if (c >= 0xFDF0 && c <= 0xFDFF) {
      // A whole word in one glyph: it moves on its own.
      out.add(_Piece(_Kind.urdu, text(i, i + 1)));
      i++;
    } else if (_isUrduLetter(c) || _isUrduMark(c)) {
      var j = i + 1;
      while (j < cp.length &&
          (_isUrduLetter(cp[j]) || _isUrduMark(cp[j])) &&
          cp[j] < 0xFDF0) {
        j++;
      }
      out.add(_Piece(_Kind.urdu, text(i, j)));
      i = j;
    } else if (_isLtrChar(c) ||
        (_numberLeads.contains(String.fromCharCode(c)) &&
            i + 1 < cp.length &&
            _isDigit(cp[i + 1]))) {
      var j = i + 1;
      while (j < cp.length) {
        if (_isLtrChar(cp[j])) {
          j++;
        } else if (j + 1 < cp.length &&
            _ltrJoiners.contains(String.fromCharCode(cp[j])) &&
            _isLtrChar(cp[j + 1])) {
          j += 2;
        } else if (cp[j] == 0x25 && _isDigit(cp[j - 1])) {
          j++; // 10%
        } else {
          break;
        }
      }
      var latin = false;
      for (var k = i; k < j; k++) {
        if (_isLatinLetter(cp[k])) latin = true;
      }
      out.add(_Piece(latin ? _Kind.ltr : _Kind.number, text(i, j)));
      i = j;
    } else {
      final mark = _Piece(_Kind.mark, text(i, i + 1));
      mark.apart = _urduStops.contains(mark.text);
      out.add(mark);
      i++;
    }
  }
  return out;
}

/// Pairs up brackets. A pair around Latin words only ("(PKR Amount)")
/// goes with those words; any other bracket stands apart and is
/// mirrored when the line is reversed.
void _pairBrackets(List<_Piece> pieces) {
  final open = <int>[];
  for (var i = 0; i < pieces.length; i++) {
    final p = pieces[i];
    if (p.kind != _Kind.mark) continue;
    if (_openers.contains(p.text)) {
      p.apart = true;
      open.add(i);
    } else if (_closers.contains(p.text)) {
      p.apart = true;
      final want = _openers[_closers.indexOf(p.text)];
      final at = open.lastIndexWhere((o) => pieces[o].text == want);
      if (at < 0) continue;
      final from = open[at];
      open.removeRange(at, open.length);
      final inside = pieces.sublist(from + 1, i);
      final latinOnly = inside.any((q) => q.kind == _Kind.ltr) &&
          !inside.any((q) => q.kind == _Kind.urdu || q.apart);
      if (latinOnly) {
        for (final q in [pieces[from], p]) {
          q.apart = false;
          q.joined = true;
        }
      }
    }
  }
}

/// Folds the pieces into the items that move as one: Latin blocks (with
/// the numbers, spaces and marks between their words) and phone-style
/// numbers ("+92 325 7359610"). Everything else stays a single piece.
List<_Piece> _items(List<_Piece> pieces) {
  bool member(_Piece p) =>
      p.kind == _Kind.ltr || p.kind == _Kind.number || p.joined;
  bool between(_Piece p) =>
      p.kind == _Kind.space || (p.kind == _Kind.mark && !p.apart);

  final out = <_Piece>[];
  var i = 0;
  while (i < pieces.length) {
    if (!member(pieces[i])) {
      out.add(pieces[i]);
      i++;
      continue;
    }
    // The longest stretch that starts and ends on a word or number.
    var last = i;
    var latin = false;
    for (var k = i; k < pieces.length; k++) {
      final p = pieces[k];
      if (member(p)) {
        last = k;
        if (p.kind != _Kind.number) latin = true;
      } else if (!between(p)) {
        break;
      }
    }
    final stretch = pieces.sublist(i, last + 1);
    if (latin) {
      out.add(_Piece(_Kind.ltr, stretch.map((p) => p.text).join()));
    } else {
      // Numbers only. Those with just one space between them are one
      // number to the reader (a phone number); the rest stay separate.
      for (var k = 0; k < stretch.length; k++) {
        final p = stretch[k];
        final gluesOn = p.kind == _Kind.number &&
            out.length >= 2 &&
            k >= 2 &&
            stretch[k - 1].kind == _Kind.space &&
            stretch[k - 2].kind == _Kind.number;
        if (gluesOn) {
          final space = out.removeLast();
          final number = out.removeLast();
          out.add(_Piece(_Kind.number, number.text + space.text + p.text));
        } else {
          out.add(p);
        }
      }
    }
    i = last + 1;
  }
  return out;
}

/// The words of one logical line in the order they must be DRAWN, left
/// to right, so that a reader starting from the right meets them in the
/// order they were typed. Returns the whole line as one string (split
/// it on spaces for the word list).
///
/// * A line that is not typed Urdu ([isTypedUrdu]) comes back
///   untouched: "Test Customer", a number, a code — and a line that has
///   been through here already (it has presentation forms by then), so
///   shaping twice does not turn the words back.
/// * [shape] turns one run of Urdu letters into its drawn form. Left
///   out, the letters are simply reversed, which is what a text editor
///   shows and what the tests compare with the reference.
/// * One line only: the caller splits on line breaks.
String urduDrawOrder(String line, {String Function(String word)? shape}) {
  if (!isTypedUrdu(line)) return line;
  final pieces = _pieces(line);
  _pairBrackets(pieces);
  final out = StringBuffer();
  for (final p in _items(pieces).reversed) {
    switch (p.kind) {
      case _Kind.urdu:
        out.write(shape != null
            ? shape(p.text)
            : String.fromCharCodes(p.text.runes.toList().reversed));
      case _Kind.mark:
        out.write(_mirror[p.text] ?? p.text);
      case _Kind.ltr:
      case _Kind.number:
      case _Kind.space:
        out.write(p.text);
    }
  }
  return out.toString();
}

/// Breaks an Urdu paragraph into lines the way the page would — word
/// by word, in typing order — and returns each line in drawing order.
///
/// The page itself breaks a string from its LEFT end. Handed a whole
/// paragraph in drawing order it would put the LAST words on the first
/// line. So the lines are decided here, while the words are still in
/// typing order, and each line is reversed on its own. [fits] says
/// whether a line, in the form it will be drawn, fits the width.
List<String> urduLines(
  String text,
  bool Function(String drawn) fits, {
  String Function(String word)? shape,
}) {
  bool isNumber(String word) {
    final pieces = _pieces(word);
    return pieces.length == 1 && pieces.single.kind == _Kind.number;
  }

  final out = <String>[];
  for (final paragraph in text.split('\n')) {
    // A phone number typed with spaces ("+92 325 7359610") is one word
    // for line breaking: it must not be cut in two.
    final words = <String>[];
    for (final word in paragraph.split(' ')) {
      if (words.isNotEmpty &&
          isNumber(word) &&
          isNumber(words.last.split(' ').last)) {
        words.last = '${words.last} $word';
      } else {
        words.add(word);
      }
    }
    var line = <String>[];
    for (final word in words) {
      final longer = [...line, word];
      if (line.isNotEmpty &&
          !fits(urduDrawOrder(longer.join(' '), shape: shape))) {
        out.add(urduDrawOrder(line.join(' '), shape: shape));
        line = [word];
      } else {
        line = longer;
      }
    }
    out.add(urduDrawOrder(line.join(' '), shape: shape));
  }
  return out;
}

/// Naskh renders visually smaller than Latin at the same point size.
const double _urduSizeBoost = 1.18;

/// Urdu display/body style (Noto Naskh Arabic). letterSpacing is forced off —
/// any tracking disconnects Arabic joining.
pw.TextStyle u(double size, PdfColor color,
        {bool bold = false, double? height, double boost = _urduSizeBoost}) =>
    pw.TextStyle(
      font: bold ? DocPdfFonts.urduBold : DocPdfFonts.urdu,
      fontSize: size * boost,
      color: color,
      height: height,
    );

/// All user-facing document strings in both languages.
///
/// [pick] returns the render-ready string: English passes through untouched,
/// Urdu comes back as ONE line in drawing order with its letters reshaped
/// to presentation forms (see [urduDrawOrder]).
class DocStrings {
  DocStrings(this.language);

  final DocumentLanguage language;

  bool get urdu => language == DocumentLanguage.urdu;
  bool get rtl => urdu;

  /// Every string this object has shaped. A string found here is never
  /// shaped a second time — even one whose letters all stand alone,
  /// which nothing else can tell from typed text (see [isTypedUrdu]).
  final Set<String> _shaped = {};

  String _shapeOnce(String s) {
    if (_shaped.contains(s)) return s;
    final out = _shapeUrdu(s);
    _shaped.add(out);
    return out;
  }

  /// Render-ready string for the active language.
  String pick(String en, String urLogical) =>
      urdu ?  _shapeOnce(urLogical) : en;

  /// Reshapes [s] when Urdu, passes through when English.
  String rs(String s) =>
      urdu ?  _shapeOnce(s) : s;

  /// Reshapes only when the string actually contains Arabic-script text.
  /// Safe for mixed data: Latin hotel names pass through untouched, Urdu
  /// terms get shaped. Use for data-driven strings (never for UI labels —
  /// those go through [pick]).
  String rsAuto(String s) {
    if (!urdu) return s;
    if (!RegExp(r'[\u0600-\u06FF]').hasMatch(s)) return s;
    return  _shapeOnce(s);
  }

  /// Sets render-ready parts side by side in reading order: left to
  /// right in English, right to left in Urdu. For a label next to a
  /// value, or values with a dot between them, where each part has been
  /// through [pick] / [rs] on its own (or is plain data: a number, a
  /// Latin name). In Urdu the FIRST part ends up at the right.
  String seq(List<String> parts, {String gap = ' '}) =>
      (urdu ? parts.reversed : parts).join(gap);

  /// A text that may run over more than one line. English: the same
  /// [pw.Text] as before. Urdu: [text] must be the TYPED string (not
  /// yet shaped); the lines are broken here, in typing order, and each
  /// is then put in drawing order — the page would otherwise fill the
  /// first line with the last words (see [urduLines]).
  pw.Widget para(String text,
      {required pw.TextStyle style, pw.TextAlign? textAlign}) {
    if (!urdu || !isTypedUrdu(text) || _shaped.contains(text)) {
      return pw.Text(text, textAlign: textAlign, style: style);
    }
    return pw.LayoutBuilder(builder: (context, constraints) {
      final width = constraints?.maxWidth ?? double.infinity;
      var drawn = _shapeOnce(text);
      final font = style.font;
      final size = style.fontSize;
      if (width.isFinite && font != null && size != null) {
        try {
          // The same sums the pdf package's own line breaker does, so
          // a line that fits here is never broken again on the page.
          final pdfFont = font.getFont(context);
          final space = pdfFont.stringMetrics(' ').advanceWidth * size;
          bool fits(String line) {
            var x = 0.0;
            for (final word in line.split(RegExp(r'\s'))) {
              if (word.isEmpty) {
                x += space;
                continue;
              }
              final m = pdfFont.stringMetrics(word) * size;
              if (x + m.width > width + 0.00001) return false;
              x += m.advanceWidth + space;
            }
            return true;
          }

          drawn = urduLines(text, fits, shape: arabic.convert).join('\n');
        } catch (_) {
          // A font that cannot measure Urdu (the built-in fallback in
          // unit tests): keep the single shaped string, as before.
        }
      }
      return pw.Text(drawn, textAlign: textAlign, style: style);
    });
  }

  // ------------------------------------------------------------------
  // Style shorthands mirroring document_pdf_theme.dart (h/t/s/barT).
  // ------------------------------------------------------------------
  pw.TextStyle h(double size, PdfColor color,
          {bool bold = false, double? ls, double? height}) =>
      urdu
          ? u(size, color, bold: bold, height: height)
          : th.h(size, color, bold: bold, ls: ls, height: height);

  pw.TextStyle t(double size, PdfColor color,
          {bool bold = false, double? ls, double? height}) =>
      urdu
          ? u(size, color, bold: bold, height: height)
          : th.t(size, color, bold: bold, ls: ls, height: height);

  pw.TextStyle s(double size, PdfColor color,
          {bool bold = false, double? ls, double? height}) =>
      urdu
          ? u(size, color, bold: bold, height: height)
          : th.s(size, color, bold: bold, ls: ls, height: height);

  pw.TextStyle b(double size, PdfColor color,
          {bool bold = false, double? height}) =>
      urdu
          ? u(size, color, bold: bold, height: height)
          : th.b(size, color, bold: bold, height: height);

  pw.TextStyle barT(double size, PdfColor color) =>
      urdu ? u(size, color, bold: true) : th.barT(size, color);

  pw.TextStyle sI(double size, PdfColor color) =>
      urdu ? u(size, color) : th.sI(size, color);

  // ------------------------------------------------------------------
  // The Summary: what the quotation comes to, a bar to every figure
  // ------------------------------------------------------------------
  String get summary => pick('Summary', 'خلاصہ');

  /// The name of a bar as typed (not shaped), for [para]: a long one
  /// goes over two lines.
  String summaryLabelText(QuotationSummary s, SummaryFigure f) => !urdu
      ? s.label(f)
      : switch (f) {
          SummaryFigure.total => 'کل رقم',
          SummaryFigure.perPerson =>
            'فی شخص ${s.average ? 'اوسط ' : ''}رقم (${s.travellers} مسافر'
                '${s.infantsNotCounted ? '، شیر خوار شامل نہیں' : ''})',
          SummaryFigure.totalSar => 'کل رقم ریال میں',
          SummaryFigure.perPersonSar =>
            'فی شخص ${s.average ? 'اوسط ' : ''}رقم ریال میں',
        };

  /// The figure of a bar with its currency.
  String summaryAmount(QuotationSummary s, SummaryFigure f) => switch (f) {
        SummaryFigure.total ||
        SummaryFigure.perPerson =>
          moneyPkr(s.figures[f]!),
        SummaryFigure.totalSar ||
        SummaryFigure.perPersonSar =>
          moneySar0(s.figures[f]!),
      };

  /// The rate the riyals were turned at, for the line under the bars.
  String summaryRate(double roe) => pick('Exchange rate: ${sarRateText(roe)}',
      'ایکسچینج ریٹ: 1 ریال = ${roeText(roe)} روپے');

  // ------------------------------------------------------------------
  // Shared chrome
  // ------------------------------------------------------------------
  String get sampleWatermark =>
      pick('SAMPLE — NOT A REAL QUOTATION', 'نمونہ — یہ اصل کوٹیشن نہیں ہے');

  /// Band printed on a voucher that has not been issued yet (the
  /// builder's local preview) — it must never read as an issued
  /// voucher (Console UX Phase 1, item 17).
  String get previewBandText =>
      pick('PREVIEW — NOT ISSUED', 'پیش نظارہ — یہ واؤچر جاری نہیں ہوا');
  String get preparedBy => pick('PREPARED BY', 'تیار کردہ');
  String get pageContinued => pick('CONTINUED', 'جاری ہے');
  String continuedFooter(String no) => pick(
      'QUOTATION ${no.isEmpty ? '-' : no} · CONTINUED',
      'کوٹیشن ${no.isEmpty ? '-' : no} · جاری ہے');
  String get issuedOnSave =>
      pick('Issued by the MavensFLY system on save', 'تصدیق پر نمبر جاری ہوگا');
  String get subtotal => pick('SUBTOTAL', 'ذیلی مجموعہ');
  String get rate => pick('RATE', 'ریٹ');
  String get scanWhatsapp =>
      pick('SCAN TO CHAT ON WHATSAPP', 'واٹس ایپ پر بات کے لیے اسکین کریں');
  String get whatsappQr => pick('WhatsApp QR', 'واٹس ایپ کیو آر');
  String get labbayk => pick('Labbayk Allahumma Labbayk', 'لبیک اللھم لبیک');
  String get thankYou => pick(
      'Thank you for choosing MavensFLY for your sacred journey.',
      'اپنے مقدس سفر کے لیے میونز فلائی کو منتخب کرنے کا شکریہ۔');
  String get umrahDesk => pick('MavensFLY Umrah Desk', 'میونز فلائی عمرہ ڈیسک');
  String get headerKicker =>
      pick('UMRAH • VISAS • AIR TICKETING • HOTELS', 'عمرہ • ویزے • ہوائی ٹکٹ • ہوٹل');
  String get contactUmrahManager =>
      pick('Umrah Manager', 'عمرہ مینیجر');
  String get contactUmrahSupport =>
      pick('Umrah Support', 'عمرہ سپورٹ');

  /// "Umrah Manager, number · Umrah Support, number" as one line (the
  /// two labels above, each followed by its phone number).
  String contactLine(String managerPhone, String supportPhone) => pick(
      'Umrah Manager $managerPhone · Umrah Support $supportPhone',
      'عمرہ مینیجر $managerPhone · عمرہ سپورٹ $supportPhone');

  /// "Questions? Call or WhatsApp us:" help strip.
  String get helpStrip =>
      pick('Questions? Call or WhatsApp us:', 'کوئی سوال ہو؟ کال یا واٹس ایپ کریں:');

  // ------------------------------------------------------------------
  // Meta strip / customer block
  // ------------------------------------------------------------------
  String get quotationNo => pick('QUOTATION NO.', 'کوٹیشن نمبر');
  String get dateOfIssue => pick('DATE OF ISSUE', 'جاری ہونے کی تاریخ');
  String get validUntil => pick('VALID UNTIL', 'اس تاریخ تک کارآمد');
  String get preparedFor => pick('PREPARED FOR', 'کس کے لیے تیار کیا گیا');
  String get scope => pick('SCOPE', 'دائرہ');
  String get voucherNo => pick('VOUCHER NO.', 'واؤچر نمبر');

  String clientTypeLine(QuotationClientType type) => type == QuotationClientType.b2b
      ? pick('TRAVEL AGENCY', 'ٹریول ایجنسی')
      : pick('DIRECT CLIENT', 'براہِ راست کلائنٹ');

  // ------------------------------------------------------------------
  // Premium theme
  // ------------------------------------------------------------------
  String get journeyEyebrow =>
      pick('YOUR SACRED JOURNEY', 'آپ کا مقدس سفر');
  String get investmentTitle =>
      pick('YOUR TOTAL COST', 'آپ کی کل لاگت');
  String get investmentSummary =>
      pick('Cost breakdown', 'لاگت کی تفصیل');
  String get totalServicesSar =>
      pick('All services (in riyals)', 'تمام سروسز (ریال میں)');
  String roeLine(double roe) => pick(
      'Exchange rate: 1 riyal = PKR ${th.pdfMoney0(roe)}',
      'ایکسچینج ریٹ: 1 ریال = ${th.pdfMoney0(roe)} روپے');
  String get sarServicesInPkr =>
      pick('Riyal-priced services (in rupees)', 'ریال والی سروسز (روپوں میں)');
  String get pkrPricedItems =>
      pick('Rupee-priced items', 'روپے والی اشیاء');
  String get grossTotal => pick('Gross total', 'مجموعی رقم');
  /// [label] is render-ready (from [discountTypeLabel]), so in Urdu it
  /// is set beside the word, not shaped a second time.
  String discountLine(String label) =>
      urdu ? seq([discount, '($label)']) : 'Discount ($label)';
  String get netLockedNote => pick(
      'This price is locked when your booking is confirmed.',
      'بکنگ پکی ہونے پر یہی قیمت حتمی ہوگی۔');
  String get netInvestment =>
      pick('TOTAL YOU PAY', 'کل واجب الادا رقم');
  String get noHiddenCharges => pick(
      'Quoted at face value — no hidden charges.',
      'اس قیمت میں کوئی پوشیدہ چارجز نہیں ہیں۔');
  String get perTraveller =>
      pick('PER TRAVELLER', 'فی مسافر');

  /// Plain-language "what you pay" summary (client-understanding fix).
  /// The three amounts arrive render-ready (from [moneyPkr]), so in Urdu
  /// the sentence is set around them with [seq]: they are not shaped a
  /// second time.
  String whatYouPay(String net, String advance, String balance) => urdu
      ? seq([
          rs('آپ کو کل'),
          net,
          rs('دینے ہیں — بکنگ پکی کرنے کے لیے'),
          advance,
          rs('ابھی،'),
          balance,
          rs('بعد میں۔'),
        ])
      : 'You pay $net in total — $advance now to confirm, $balance later.';

  String get paymentSchedule =>
      pick('PAYMENT SCHEDULE', 'ادائیگی کا شیڈول');
  String get advancePayment =>
      pick('ADVANCE PAYMENT', 'ایڈوانس ادائیگی');
  String get payableToConfirm => pick(
      'pay now to confirm your booking', 'بکنگ پکی کرنے کے لیے ابھی دیں');
  String get balanceDue => pick('BALANCE DUE', 'باقی واجب الادا رقم');
  String get beforeTicketing => pick(
      'pay before ticketing & visa', 'ٹکٹ اور ویزا سے پہلے ادا کریں');
  String get paid => pick('PAID', 'ادا شدہ');
  String get pending => pick('PENDING', 'باقی');
  String get settled => pick('SETTLED', 'مکمل');
  String get due => pick('DUE', 'واجب الادا');

  String get howToPay => pick('HOW TO PAY — 3 SIMPLE STEPS', 'ادائیگی کیسے کریں — 3 آسان مراحل');
  List<String> get howToPaySteps => [
        pick('1. Pay the advance — your booking is confirmed.',
            '1۔ ایڈوانس دیں — آپ کی بکنگ پکی ہو جائے گی۔'),
        pick('2. Pay the balance before ticketing & visa.',
            '2۔ ٹکٹ اور ویزا سے پہلے باقی رقم ادا کریں۔'),
        pick('3. Receive your voucher and travel.',
            '3۔ اپنا واؤچر حاصل کریں اور سفر کریں۔'),
      ];

  String get whatsIncluded =>
      pick("WHAT'S INCLUDED", 'اس پیکج میں شامل ہے');
  String get notIncluded =>
      pick('NOT INCLUDED', 'اس میں شامل نہیں ہے');
  String get termsTitle =>
      pick('TERMS & CONDITIONS', 'شرائط و ضوابط');

  // ------------------------------------------------------------------
  // Simple theme
  // ------------------------------------------------------------------
  String get customerTripDetails =>
      pick('CUSTOMER & TRIP DETAILS', 'کسٹمر اور سفر کی تفصیل');
  String get clientType => pick('Client Type', 'کلائنٹ کی قسم');
  String get customer => pick('Customer', 'کسٹمر');
  String get nationality => pick('Nationality', 'قومیت');
  String get contact => pick('Contact', 'رابطہ نمبر');
  String get whatsapp => pick('WhatsApp', 'واٹس ایپ');
  String get city => pick('City', 'شہر');
  String get adults => pick('Adults', 'بڑے');
  String get children => pick('Children', 'بچے');
  String get infants => pick('Infants', 'شیر خوار');
  String get takeoff => pick('Take-off', 'روانگی کی تاریخ');
  String get ret => pick('Return', 'واپسی کی تاریخ');
  String get tripDays => pick('Trip Days', 'سفر کے دن');
  String get type => pick('Type', 'قسم');
  String get email => pick('Email', 'ای میل');
  String get remarks => pick('Remarks', 'نوٹ');
  String get status => pick('Status', 'حیثیت');
  String get date => pick('Date', 'تاریخ');

  String get priceSummary => pick('PRICE SUMMARY', 'قیمت کی تفصیل');
  String get grossTotalSar => pick('GROSS TOTAL (SAR)', 'مجموعی رقم (ریال)');
  String get grossTotalPkr => pick('GROSS TOTAL (PKR)', 'مجموعی رقم (روپے)');
  String get discount => pick('Discount', 'رعایت');
  String get adultPackageRate =>
      pick('Adult package rate', 'فی بڑا پیکج ریٹ');
  String get childPackageRate =>
      pick('Child package rate', 'فی بچہ پیکج ریٹ');
  String get payments => pick('PAYMENTS', 'ادائیگیاں');
  String get method => pick('Method', 'طریقہ');
  String get reference => pick('Reference', 'حوالہ');
  String get amountPkr => pick('Amount (PKR)', 'رقم (روپے)');
  String get totalReceived => pick('Total Received', 'موصول شدہ رقم');
  String get remainingBalance => pick('Remaining Balance', 'باقی رقم');
  String get importantNotes =>
      pick('IMPORTANT NOTES & TERMS', 'اہم ہدایات اور شرائط');
  String get computerGenerated => pick(
      'This is a computer-generated quotation.',
      'یہ کمپیوٹر سے تیار کردہ کوٹیشن ہے۔');

  // ------------------------------------------------------------------
  // Voucher
  // ------------------------------------------------------------------
  String get voucherPriceFreeNote => pick(
      'This is a price-free service voucher — no amounts are shown on it.',
      'یہ بغیر قیمت کا سروس واؤچر ہے — اس پر کوئی رقم درج نہیں۔');

  String voucherScopeLabel(VoucherScope scope) {
    const ur = {
      VoucherScope.full: 'مکمل',
      VoucherScope.hotel: 'ہوٹل',
      VoucherScope.transport: 'ٹرانسپورٹ',
      VoucherScope.ziyarat: 'زیارات',
      VoucherScope.visa: 'ویزا',
      VoucherScope.flight: 'پرواز',
      VoucherScope.tour: 'سیر',
    };
    return pick(scope.label, ur[scope]!);
  }

  /// "FULL VOUCHER" / "مکمل واؤچر" — band title (single reshape, no double).
  String voucherTitle(VoucherScope scope) {
    const ur = {
      VoucherScope.full: 'مکمل واؤچر',
      VoucherScope.hotel: 'ہوٹل واؤچر',
      VoucherScope.transport: 'ٹرانسپورٹ واؤچر',
      VoucherScope.ziyarat: 'زیارات واؤچر',
      VoucherScope.visa: 'ویزا واؤچر',
      VoucherScope.flight: 'پرواز واؤچر',
      VoucherScope.tour: 'سیر واؤچر',
    };
    return pick('${scope.label} VOUCHER', ur[scope]!);
  }

  String get voucherWord => pick('Voucher', 'واؤچر');

  // ------------------------------------------------------------------
  // Section kickers (known values localized; unknown pass through)
  // ------------------------------------------------------------------
  String kicker(String kicker) {
    const map = {
      'ACCOMMODATION': 'رہائش',
      'VISA': 'ویزا',
      'GROUND TRANSPORT': 'زمینی سفر',
      'AIR TRAVEL': 'ہوائی سفر',
      'HOTEL': 'ہوٹل',
      'TRANSPORT': 'ٹرانسپورٹ',
      'FLIGHTS': 'پروازیں',
      'GROUP TICKETS': 'گروپ ٹکٹ',
      'TOURS': 'سیاحتی دورے',
      'HAJJ PACKAGE': 'حج پیکج',
      'SERVICES': 'خدمات',
      'CHECK-IN': 'آمد',
      'CHECK-OUT': 'روانگی',
      'NIGHTS': 'راتیں',
      'ROOM': 'کمرہ',
      'DEPARTURE': 'روانگی',
      'CLASS': 'کلاس',
      'SEATS': 'نشستیں',
      'FARE / SEAT': 'فی نشست کرایہ',
      'START DATE': 'آغاز',
      'TRAVELLERS': 'مسافر',
      'PRICE': 'قیمت',
      'BASIS': 'بنیاد',
      'ROOMS': 'کمرے',
      'QTY': 'تعداد',
      'TYPE': 'قسم',
      'TRAVELLER TYPE': 'مسافر کی قسم',
      'FLIGHT': 'پرواز',
      'SERVICE': 'سروس',
      'TOUR': 'دورہ',
      'HCN': 'ہوٹل کنفرمیشن نمبر',
      'MEALS': 'کھانا',
      'GUESTS': 'مہمان',
    };
    final ur = map[kicker.toUpperCase()];
    return ur == null ? kicker : pick(kicker, ur);
  }

  // ------------------------------------------------------------------
  // Data-driven labels
  // ------------------------------------------------------------------
  // Each of these is put together as ONE typed line and shaped once:
  // parts shaped one by one and then glued left to right would read
  // last part first in Urdu.
  String paxBadge(int adults, int children, int infants) {
    final en = <String>[];
    final ur = <String>[];
    if (adults > 0) {
      en.add('$adults ADULTS');
      ur.add('$adults بڑے');
    }
    if (children > 0) {
      en.add('$children CHILD');
      ur.add('$children بچہ');
    }
    if (infants > 0) {
      en.add('$infants INFANT');
      ur.add('$infants شیر خوار');
    }
    return pick(en.join(' · '), ur.join(' · '));
  }

  String paxLine(int adults, int children, int infants) =>
      rs(paxLineText(adults, children, infants));

  /// [paxLine] as typed (not shaped), for [para]: the line can wrap in
  /// a narrow cell.
  String paxLineText(int adults, int children, int infants) {
    final total = adults + children + infants;
    return urdu
        ? '$adults بڑے / $children بچے / $infants شیر خوار ($total مسافر)'
        : '$adults A / $children C / $infants I ($total travellers)';
  }

  String statusLabel(QuotationStatus s) {
    switch (s) {
      case QuotationStatus.draft:
        return pick('Draft', 'مسودہ');
      case QuotationStatus.sent:
        return pick('Sent', 'بھیجا گیا');
      case QuotationStatus.followUp:
        return pick('Follow-up', 'پیروی جاری');
      case QuotationStatus.confirmed:
        return pick('Confirmed', 'پکی');
      case QuotationStatus.partiallyPaid:
        return pick('Partially Paid', 'جزوی ادا شدہ');
      case QuotationStatus.fullyPaid:
        return pick('Fully Paid', 'مکمل ادا شدہ');
      case QuotationStatus.paidClosed:
        return pick('Paid Closed', 'ادائیگی مکمل');
      case QuotationStatus.underDiscussion:
        return pick('Under Discussion', 'زیر غور');
      case QuotationStatus.revised:
        return pick('Revised', 'ترمیم شدہ');
      case QuotationStatus.rejected:
        return pick('Rejected', 'مسترد');
      case QuotationStatus.cancelled:
        return pick('Cancelled', 'منسوخ');
      case QuotationStatus.expired:
        return pick('Expired', 'میعاد ختم');
    }
  }

  String discountTypeLabel(DiscountType t) {
    switch (t) {
      case DiscountType.none:
        return pick('None', 'کوئی نہیں');
      case DiscountType.percentage:
        return pick('Percentage', 'فیصد');
      case DiscountType.sarAmount:
        return pick('SAR Amount', 'ریال میں رقم');
      case DiscountType.pkrAmount:
        return pick('PKR Amount', 'روپے میں رقم');
      case DiscountType.roundToTotal:
        return pick('Round To Total', 'مکمل رقم طے');
    }
  }

  // ------------------------------------------------------------------
  // Money & dates (bidi-safe single strings — proven by render proof)
  // ------------------------------------------------------------------
  String moneySar(double v) => rs(moneySarText(v));

  /// [moneySar] as typed (not shaped), for [para]: in a narrow amount
  /// column the unit drops to a second line.
  String moneySarText(double v) =>
      urdu ? '${th.pdfMoney(v)} ریال' : 'SAR ${th.pdfMoney(v)}';
  String moneySar0(double v) =>
      pick('SAR ${th.pdfMoney0(v)}', '${th.pdfMoney0(v)} ریال');
  String moneyPkr(double v) =>
      pick('PKR ${th.pdfMoney0(v)}', '${th.pdfMoney0(v)} روپے');
  String moneyPkr2(double v) =>
      pick('PKR ${th.pdfMoney(v)}', '${th.pdfMoney(v)} روپے');

  static const _urduMonths = [
    'جنوری',
    'فروری',
    'مارچ',
    'اپریل',
    'مئی',
    'جون',
    'جولائی',
    'اگست',
    'ستمبر',
    'اکتوبر',
    'نومبر',
    'دسمبر'
  ];

  /// "16 جنوری 2027" as typed (not shaped).
  String _urduDate(DateTime d) =>
      '${d.day} ${_urduMonths[d.month - 1]} ${d.year}';

  String dateFmt(DateTime? d) {
    if (d == null) return '—';
    if (!urdu) return th.pdfDate(d);
    return pick('', _urduDate(d));
  }

  String dateRange(DateTime? a, DateTime? b) {
    if (a == null || b == null) return '—';
    if (!urdu) return '${dateFmt(a)} – ${dateFmt(b)}';
    return rs('${_urduDate(a)} – ${_urduDate(b)}');
  }

  // ------------------------------------------------------------------
  // Export renderers (core/utils/export/): invoice, statement, package,
  // group ticket, old quotation. Customer-facing documents get full
  // Urdu; internal ones (costing, guidebooks, generic report tables)
  // are English-only — see the dialog's disabled reasons.
  // ------------------------------------------------------------------

  // -- Print-language dialog ------------------------------------------
  String get printLanguageTitle =>
      pick('Print language', 'پرنٹ کی زبان');
  String get printLanguageHint =>
      pick('Choose the language for this document.',
          'اس دستاویز کے لیے زبان منتخب کریں۔');
  String get printLanguageEnglish => 'English';
  String get printLanguageUrdu => pick('Urdu', 'اردو');
  String get dialogCancel => pick('Cancel', 'منسوخ کریں');
  String get englishOnlyInternal => pick(
      'Internal document — English only.',
      'اندرونی دستاویز — صرف انگریزی میں۔');
  String get englishOnlyReport => pick(
      'Report data is English-only.',
      'رپورٹ کا ڈیٹا صرف انگریزی میں ہے۔');
  String get englishOnlyManual => pick(
      'Operational manual — English only.',
      'آپریشنل ہدایات — صرف انگریزی میں۔');

  // -- Invoice / receipt ----------------------------------------------
  String get invoiceTitle => pick('INVOICE', 'انوائس');
  String get receiptTitle => pick('OFFICIAL RECEIPT', 'رسمی رسید');
  String get receivedFrom => pick('RECEIVED FROM', 'موصول از');
  String get billedTo => pick('BILLED TO', 'بل برائے');
  String get agentLabel => pick('AGENT', 'ایجنٹ');
  String get b2bTag => pick('B2B — TRAVEL TRADE', 'بی ٹو بی — ٹریول ٹریڈ');
  String get invDate => pick('Date', 'تاریخ');
  String get invDepartment => pick('Department', 'شعبہ');
  String get invService => pick('Service', 'سروس');
  String get invAgainstInvoice =>
      pick('Against invoice', 'انوائس کے مقابل');
  String get invMethod => pick('Method', 'طریقہ');
  String get invDescription => pick('Description', 'تفصیل');
  String get invQty => pick('Qty', 'تعداد');
  String get invPricePkr => pick('Price (PKR)', 'قیمت (روپے)');
  String get invTotalPkr => pick('Total (PKR)', 'کل (روپے)');
  String get invNotes => pick('Notes', 'نوٹ');
  String get invSubtotal => pick('Subtotal', 'ذیلی مجموعہ');
  String get invDiscount => pick('Discount', 'رعایت');
  String get invServiceCharges => pick('Service charges', 'سروس چارجز');
  String get invTaxFees => pick('Tax & fees', 'ٹیکس و فیس');
  String get invTotal => pick('Total', 'کل رقم');
  String get invAmountReceived =>
      pick('Amount received', 'موصول شدہ رقم');
  String get invPaid => pick('Paid', 'ادا شدہ');
  String get invBalanceDue =>
      pick('Balance due', 'باقی واجب الادا');
  String get invPayBankTransfer =>
      pick('PAYMENT — BANK TRANSFER', 'ادائیگی — بینک ٹرانسفر');
  String get invBank => pick('Bank', 'بینک');
  String get invAccountTitle => pick('Title', 'اکاؤنٹ ٹائٹل');
  String get invIban => pick('IBAN', 'آئی بان');
  String get invTermsTitle =>
      pick('TERMS & CONDITIONS', 'شرائط و ضوابط');
  String get invSignature =>
      pick('Authorized Signature', 'مجاز دستخط');
  String get invReceiptFooter =>
      pick('JazakAllah for your payment.', 'آپ کی ادائیگی کا شکریہ — جزاک اللہ۔');
  String get invInvoiceFooter =>
      pick('This invoice is valid for 7 days.', 'یہ انوائس 7 دن کے لیے کارآمد ہے۔');

  // -- Statement -------------------------------------------------------
  String get agentStatementTitle =>
      pick('AGENT ACCOUNT STATEMENT', 'ایجنٹ اکاؤنٹ اسٹیٹمنٹ');
  String get customerStatementTitle =>
      pick('CUSTOMER ACCOUNT STATEMENT', 'کسٹمر اکاؤنٹ اسٹیٹمنٹ');
  String printedLabel(DateTime d) => pick(
      'printed ${th.pdfDate(d)}',
      'پرنٹ کی تاریخ: ${_urduDate(d)}');
  String get stmtFor => pick('STATEMENT FOR', 'اسٹیٹمنٹ برائے');
  String get stmtPeriod => pick('PERIOD', 'مدت');
  String get stmtOpeningBalance =>
      pick('Opening balance', 'ابتدائی بیلنس');
  String get stmtInvoiced => pick('Invoiced', 'بل کی گئی رقم');
  String get stmtBilled => pick('Billed', 'بل کی گئی رقم');
  String get stmtReceived => pick('Received', 'موصول شدہ');
  String get stmtPaid => pick('Paid', 'ادا شدہ');
  String get stmtClosingBalance =>
      pick('Closing balance', 'اختتامی بیلنس');
  String get stmtVoucher => pick('Voucher', 'واؤچر');
  String get stmtRef => pick('Ref', 'حوالہ');
  String get stmtDetails => pick('Details', 'تفصیل');
  String get stmtDebit => pick('Debit (Rs)', 'ڈیبٹ (روپے)');
  String get stmtCredit => pick('Credit (Rs)', 'کریڈٹ (روپے)');
  String get stmtBalance => pick('Balance (Rs)', 'بیلنس (روپے)');
  String get stmtOpening => pick('Opening', 'ابتدائی');
  String get stmtBroughtForward =>
      pick('Balance brought forward', 'پچھلا بیلنس آگے لایا گیا');
  String stmtTotalsForPeriod(int n) => pick(
      'Totals for period ($n vouchers)',
      'اس مدت کا مجموعہ ($n واؤچر)');
  String get stmtOutstandingByAge =>
      pick('OUTSTANDING BY AGE', 'واجب الادا رقم (مدت کے حساب سے)');
  String get stmtAge030 => pick('0–30 days', '0 تا 30 دن');
  String get stmtAge3160 => pick('31–60 days', '31 تا 60 دن');
  String get stmtAge6190 => pick('61–90 days', '61 تا 90 دن');
  String get stmtAge90p => pick('90+ days', '90 سے زائد دن');
  String get stmtTerms => pick('TERMS', 'شرائط');
  String pageXofY(int p, int n) =>
      pick('Page $p of $n', 'صفحہ $p از $n');

  // -- Package / booking -----------------------------------------------
  String get bookingSummaryTitle =>
      pick('BOOKING SUMMARY', 'بکنگ کی تفصیل');
  String get pkgBookingRef =>
      pick('Booking reference', 'بکنگ حوالہ نمبر');
  String get pkgPackage => pick('Package', 'پیکج');
  String get pkgDuration => pick('Duration', 'مدت');
  String get pkgTravelers => pick('Travelers', 'مسافر');
  String get pkgTravelWindow => pick('Travel window', 'سفر کی مدت');
  String get pkgPaymentMethod =>
      pick('Payment method', 'ادائیگی کا طریقہ');
  String get pkgTotalPayable =>
      pick('Total payable', 'کل واجب الادا رقم');
  String get pkgIndicative => pick('indicative', 'اندازاً');
  String get pkgIncluded =>
      pick('INCLUDED IN THIS PACKAGE', 'اس پیکج میں شامل ہے');
  String get pkgNotIncluded => pick('NOT INCLUDED', 'شامل نہیں ہے');
  String get pkgItinerary => pick('ITINERARY', 'سفر کا پروگرام');
  String get pkgRequiredDocs =>
      pick('REQUIRED DOCUMENTS', 'درکار دستاویزات');
  String get pkgFaq =>
      pick('FREQUENTLY ASKED QUESTIONS', 'اکثر پوچھے گئے سوالات');
  String get pkgMakkahHotel => pick('Makkah hotel', 'مکہ ہوٹل');
  String get pkgMadinahHotel => pick('Madinah hotel', 'مدینہ ہوٹل');
  String get pkgDestination => pick('Destination', 'منزل');
  String get pkgPricePerPerson =>
      pick('Price per person', 'فی شخص قیمت');
  String get pkgVerifyNote => pick(
      'Our team verifies your payment and documents, then confirms on '
      'WhatsApp. Keep this reference for all communication.',
      'ہماری ٹیم آپ کی ادائیگی اور دستاویزات کی تصدیق کر کے واٹس ایپ پر '
      'پکی کرے گی۔ تمام رابطے کے لیے یہ حوالہ نمبر سنبھال کر رکھیں۔');
  String get pkgDefaultTerms => pick(
      'Prices are indicative and confirmed by our team based on travel '
      'dates, hotel availability and group size. Book on our website or '
      'WhatsApp +92 325 7359610.',
      'قیمتیں اندازاً ہیں — ہماری ٹیم سفر کی تاریخوں، ہوٹل کی دستیابی اور '
      'گروپ کے سائز کے حساب سے حتمی کرے گی۔ ہماری ویب سائٹ یا واٹس ایپ '
      '+92 325 7359610 پر بک کریں۔');

  // -- Group ticket ------------------------------------------------------
  String get gtTitle => pick('GROUP FARE', 'گروپ کرایہ');
  String get gtAirline => pick('Airline', 'ایئر لائن');
  String get gtFlight => pick('Flight', 'پرواز');
  String get gtFrom => pick('From', 'روانگی');
  String get gtTo => pick('To', 'آمد');
  String get gtDeparts => pick('Departs', 'روانگی کا وقت');
  String get gtArrives => pick('Arrives', 'آمد کا وقت');
  String get gtBaggage => pick('Baggage', 'سامان');
  String get gtSeatsAvailable =>
      pick('Seats available', 'دستیاب نشستیں');
  String seatsOf(int a, int t) =>
      pick('$a of $t', '$a از $t');
  String get gtStatus => pick('Status', 'حیثیت');
  String get gtPerSeat => pick('PER SEAT', 'فی سیٹ');
  String get gtSeatsNote =>
      pick('Seats are subject to availability.', 'نشستیں دستیابی سے مشروط ہیں۔');

  // -- Old (procurement) quotation -----------------------------------------
  String get oqTitle => pick('QUOTATION', 'کوٹیشن');
  String get oqFlightItinerary =>
      pick('FLIGHT ITINERARY', 'پرواز کا پروگرام');
  String get oqDirect => pick('Direct', 'براہِ راست');
  String oqStops(int n) =>
      pick('$n stop${n == 1 ? '' : 's'}', '$n قیام');
  String get oqDetail => pick('Detail', 'تفصیل');
  String get oqDescription => pick('Description', 'وضاحت');
  String oqTotal(String service) =>
      pick('TOTAL — ${service.toUpperCase()}', 'کل رقم — $service');
  String get oqRequestNo => pick('Request No', 'درخواست نمبر');
  String get oqHotel => pick('Hotel', 'ہوٹل');
  String get oqCheckIn => pick('Check-in', 'آمد کی تاریخ');
  String get oqCheckOut => pick('Check-out', 'روانگی کی تاریخ');
  String get oqNights => pick('Nights', 'راتیں');
  String get oqRooms => pick('Rooms', 'کمرے');
  String get oqGuests => pick('Guests', 'مہمان');
  String get oqRoomType => pick('Room type', 'کمرے کی قسم');
  String get oqMealPlan => pick('Meal plan', 'کھانے کا انتظام');
  String get oqCategory => pick('Category', 'درجہ');
  String oqStars(int n) => pick('$n-star', '$n اسٹار');
  String get oqDistance => pick('Distance', 'فاصلہ');
  String get oqTravelDate => pick('Travel date', 'سفر کی تاریخ');
  String get oqTravellers => pick('Travellers', 'مسافر');
  String oqAdults(int n) =>
      pick('$n adult${n == 1 ? '' : 's'}', '$n بڑے');
  String oqChildren(int n) =>
      pick('$n child${n == 1 ? '' : 'ren'}', '$n بچے');
  String get oqValid => pick('Valid', 'کارآمد');
  String get oqServiceTransport => pick('Transport', 'ٹرانسپورٹ');
  String get oqServiceFlight => pick('Air Tickets', 'ہوائی ٹکٹ');
  String get oqServiceGroupTicket => pick('Group Tickets', 'گروپ ٹکٹ');
  String get oqServiceHotel => pick('Hotel Reservation', 'ہوٹل بکنگ');
  String get oqStatusQuoted => pick('QUOTED', 'کوٹیشن جاری');
  String get oqStatusConfirmed => pick('CONFIRMED', 'پکی');
  String get oqStatusPending => pick('PENDING', 'زیر التواء');
  String get oqStatusCancelled => pick('CANCELLED', 'منسوخ');
  String get oqDefaultTerms => pick(
      'This quotation is indicative until confirmed in writing and is '
      'subject to availability at the time of booking. No payment is due '
      'until MavensFly confirms your booking in writing.',
      'یہ کوٹیشن تحریری تصدیق تک اندازاً ہے اور بکنگ کے وقت دستیابی سے '
      'مشروط ہے۔ میونز فلائی کی تحریری تصدیق سے پہلے کوئی ادائیگی واجب نہیں۔');
  String get oqFooter => pick(
      'Reply on WhatsApp to confirm — we hold nothing without your word.',
      'تصدیق کے لیے واٹس ایپ پر جواب دیں — آپ کی ہاں کے بغیر کچھ پکا نہیں ہوتا۔');
}
