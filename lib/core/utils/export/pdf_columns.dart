/// The widths of a printed table: amounts, dates and codes on one line, the
/// words sharing the rest.
library;

import 'dart:math' as math;

import 'package:pdf/widgets.dart' as pw;

/// How wide a text prints in the paper's own letters, at size 1.
double Function(String text, {bool bold}) paperLetters(
    pw.Document doc, pw.ThemeData? theme) {
  final on = pw.Context(document: doc.document);
  final style = (theme ?? pw.ThemeData.base()).defaultTextStyle;
  return (text, {bold = false}) {
    final face = ((bold ? style.fontBold : style.fontNormal) ??
            pw.Font.helvetica())
        .getFont(on);
    return text.runes.fold<double>(
        0,
        (sum, letter) =>
            sum +
            (face.isRuneSupported(letter)
                ? face.glyphMetrics(letter).advanceWidth
                : .6));
  };
}

final _figure = RegExp(r'^[+\-(]?(?:(?:Rs|PKR|SAR|USD|AED) ?)?[\d,.]+%?\)?$');

/// Figures to look at and not to add up: a phone, an identity card.
final _number = RegExp(r'^\+?\d{9,}$|^0\d+$');
final _digit = RegExp(r'\d');
final _space = RegExp(r'\s+');

/// The columns of a table on paper: how wide each one is, which of them are
/// figures (they stand to the right) and which are words (they wrap), and
/// how much smaller the letters are.
typedef PdfColumns = ({
  List<double> widths,
  Set<int> figures,
  Set<int> words,
  double scale,
});

/// An amount, a date, a number or a code is never broken over two lines: its
/// column is as wide as its longest entry. The words share what is left by
/// their length and wrap between words, never inside one. A list with too
/// many columns for that prints in smaller letters, not in broken ones.
///
/// [page] is the width there is, [wide] the width of a text at size 1, and
/// [figure] the least width of a column of amounts after the first one.
PdfColumns pdfColumns(List<String> headers, List<List<String>> rows,
    {required double page,
    required double Function(String text, {bool bold}) wide,
    double figure = 0}) {
  const gap = 13.0; // the room left and right of a cell, and a hair
  const longWord = 150.0; // an e-mail address may break, a reference not
  final least = <double>[], whole = <double>[];
  final figures = <int>{}, words = <int>{};
  for (var i = 0; i < headers.length; i++) {
    final cells = [
      for (final r in rows)
        if (i < r.length && !const {'', '-', '—'}.contains(r[i].trim()))
          r[i].trim(),
    ];
    if (cells.isNotEmpty &&
        cells.every((c) => _figure.hasMatch(c) && !_number.hasMatch(c))) {
      figures.add(i);
    }
    // Amounts, dates and codes stay on one line; everything else is words.
    final oneLine = cells.every((c) => c.length <= 17 && c.contains(_digit));
    if (!oneLine) words.add(i);
    var narrow =
        i > 0 && figures.contains(i) ? math.max(0.0, figure - gap) : 0.0;
    for (final w in headers[i].split(_space)) {
      narrow = math.max(narrow, wide(w, bold: true) * 9);
    }
    var full = narrow;
    for (final line in cells.expand((c) => c.split('\n'))) {
      final all = wide(line) * 8.5;
      full = math.max(full, all);
      if (oneLine) {
        narrow = math.max(narrow, all);
      } else {
        for (final w in line.split(_space)) {
          narrow = math.max(narrow, math.min(longWord, wide(w) * 8.5));
        }
      }
    }
    least.add(narrow + gap);
    whole.add(math.max(narrow, full) + gap);
  }
  final need = least.fold<double>(0, (a, b) => a + b);
  final scale = need <= page ? 1.0 : math.max(page / need, .62);
  // What is left goes to the words: a short wish is met whole, a long
  // description takes the rest.
  var left = math.max(0.0, page / scale - need);
  double wish(int i) => whole[i] - least[i];
  double weight(int i) => math.min(wish(i), 240);
  final order = [
    for (var i = 0; i < least.length; i++)
      if (wish(i) > 0) i,
  ]..sort((a, b) => wish(a).compareTo(wish(b)));
  var weights = order.fold<double>(0, (a, i) => a + weight(i));
  for (final i in order) {
    final give = math.min(wish(i), left * weight(i) / weights);
    weights -= weight(i);
    left -= give;
    least[i] += give;
  }
  return (
    widths: [for (final w in least) w * scale],
    figures: figures,
    words: words,
    scale: scale,
  );
}
