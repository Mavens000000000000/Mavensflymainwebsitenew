/// The words a paper draws, read back from its own drawing commands: where
/// each one stands, in which letter, how large, in what colour. Needs no
/// outside tool, so what it proves is proven on GitHub's runner too, which
/// has no pdftotext.
///
/// The paper must have its real fonts ([DocPdfFonts.init]): a word is drawn
/// as places in a font's list of characters, and is read back through that
/// list.
library;

import 'dart:convert';

import 'package:pdf/pdf.dart';
// ignore: implementation_imports
import 'package:pdf/src/pdf/obj/object_stream.dart';
import 'package:pdf/widgets.dart' as pw;

class PaperWord {
  const PaperWord(
    this.text, {
    required this.page,
    required this.left,
    required this.right,
    required this.y,
    required this.font,
    required this.weight,
    required this.size,
    required this.colour,
  });
  final String text;
  final int page;

  /// Points from the left edge of the page; [y] from its foot.
  final double left, right, y;
  final String font;

  /// 400 for regular, 700 for bold: the number the font file itself has.
  /// Its name does not tell (Montserrat-Bold.ttf calls itself "Thin").
  final int weight;
  final double size;

  /// Red, green and blue as the paper names them, "1 1 1" for white.
  final String colour;

  @override
  String toString() =>
      '"$text" p$page ${left.toStringAsFixed(1)}–'
      '${right.toStringAsFixed(1)} y${y.toStringAsFixed(1)} $font $weight $size '
      '[$colour]';
}

/// What a paper draws: its words, and the colour of every filled shape.
typedef Paper = ({List<PaperWord> words, List<String> fills});

String colourOf(PdfColor c) =>
    _colour([c.red, c.green, c.blue].map((v) => v.toStringAsFixed(5)));
String _colour(Iterable<String> parts) =>
    [for (final p in parts) double.parse(p).toStringAsFixed(2)].join(' ');

Future<Paper> readPaper(pw.Document doc) async {
  await doc.save();
  final fonts = {
    for (final f in doc.document.fonts)
      if (f is PdfTtfFont) f.name: f,
  };
  // In stream order: save (q), restore (Q), a transform (cm), a fill
  // colour (rg), a filled shape (f), or one drawn word (BT ... ET).
  final op = RegExp(
    r'(?<=^|\s)(q|Q|f\*?)(?=\s)|((?:\S+ ){6})cm(?=\s)|'
    r'((?:\S+ ){3})rg(?=\s)|BT (.*?) ET',
    dotAll: true,
  );
  final face = RegExp(r'(/F\d+) (\S+) Tf');
  final word = RegExp(r'(\S+) (\S+) Td \[<([0-9A-Fa-f]*)>\]TJ');
  final words = <PaperWord>[];
  final fills = <String>[];
  final pages = doc.document.pdfPageList.pages;
  for (var p = 0; p < pages.length; p++) {
    for (final content in pages[p].contents) {
      if (content is! PdfObjectStream) continue;
      var ctm = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0];
      var colour = '';
      final saved = <(List<double>, String)>[];
      for (final m in op.allMatches(latin1.decode(content.buf.output()))) {
        final simple = m.group(1);
        if (simple == 'q') {
          saved.add((ctm, colour));
        } else if (simple == 'Q') {
          (ctm, colour) = saved.removeLast();
        } else if (simple != null) {
          fills.add(colour);
        } else if (m.group(2) != null) {
          final n = m.group(2)!.trim().split(' ').map(double.parse).toList();
          // The new transform applies first, then the current one.
          ctm = [
            n[0] * ctm[0] + n[1] * ctm[2],
            n[0] * ctm[1] + n[1] * ctm[3],
            n[2] * ctm[0] + n[3] * ctm[2],
            n[2] * ctm[1] + n[3] * ctm[3],
            n[4] * ctm[0] + n[5] * ctm[2] + ctm[4],
            n[4] * ctm[1] + n[5] * ctm[3] + ctm[5],
          ];
        } else if (m.group(3) != null) {
          colour = _colour(m.group(3)!.trim().split(' '));
        } else {
          final f = face.firstMatch(m.group(4)!);
          final w = word.firstMatch(m.group(4)!);
          final font = f == null ? null : fonts[f.group(1)];
          if (w == null || font == null) continue;
          final list = font.unicodeCMap.cmap;
          final hex = w.group(3)!;
          final text = String.fromCharCodes([
            for (var i = 0; i + 4 <= hex.length; i += 4)
              list[int.parse(hex.substring(i, i + 4), radix: 16)],
          ]);
          final size = double.parse(f!.group(2)!);
          final x = double.parse(w.group(1)!);
          final y = double.parse(w.group(2)!);
          final left = x * ctm[0] + y * ctm[2] + ctm[4];
          words.add(
            PaperWord(
              text,
              page: p,
              left: left,
              right: left + font.stringMetrics(text).advanceWidth * size,
              y: x * ctm[1] + y * ctm[3] + ctm[5],
              font: font.fontName,
              weight: font.font.bytes.getUint16(
                font.font.tableOffsets['OS/2']! + 4,
              ),
              size: size,
              colour: colour,
            ),
          );
        }
      }
    }
  }
  return (words: words, fills: fills);
}
