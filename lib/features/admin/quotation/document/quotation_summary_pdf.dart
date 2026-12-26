/// The Summary on the customer's paper: every figure in a bar of its own,
/// in the company's blue, white and bold, all of one size, one under the
/// other; the rate once under them. Both formats and both languages draw
/// this one block; what the figures are is decided in
/// quotation_summary.dart.
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'document_pdf_theme.dart';
import 'document_strings.dart';
import 'quotation_summary.dart';

/// The paper [build] makes; with less air between its blocks where that
/// saves a page. The last page of a quotation a few lines too long would
/// hold little more than the way to reach the desk. Letters, words and the
/// order of the blocks are the same in both. A long paper keeps its air:
/// there a page more or less says nothing, and laying it out twice takes
/// time.
pw.Document inFewerPages(pw.Document Function(bool tight) build) {
  int pagesOf(pw.Document d) => d.document.pdfPageList.pages.length;
  final airy = build(false);
  if (pagesOf(airy) < 2 || pagesOf(airy) > 4) return airy;
  final tight = build(true);
  return pagesOf(tight) < pagesOf(airy) ? tight : airy;
}

/// The size of every letter in the bars, the name of a figure and the
/// figure alike: none is larger than another, none is small.
const double _size = 12.5;

/// [tight]: the same bars with less air, where that saves the customer a
/// second page.
pw.Widget summaryBars(QuotationSummary s, DocStrings l, {bool tight = false}) =>
    pw.Column(
      crossAxisAlignment: l.rtl
          ? pw.CrossAxisAlignment.end
          : pw.CrossAxisAlignment.start,
      children: [
        for (final f in s.figures.keys)
          pw.Container(
            width: double.infinity,
            margin: pw.EdgeInsets.only(bottom: tight ? 2 : 3),
            padding: pw.EdgeInsets.symmetric(
              horizontal: 14,
              vertical: tight ? 3.5 : 6.5,
            ),
            decoration: pw.BoxDecoration(
              color: DocPdfColors.brandNavy,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Row(
              children: rtl([
                // A long name goes over two lines; the figure never does.
                pw.Expanded(
                  child: l.para(
                    l.summaryLabelText(s, f),
                    textAlign: blockAlign(l),
                    style: l.barT(_size, PdfColors.white),
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Text(
                  l.summaryAmount(s, f),
                  style: l.barT(_size, PdfColors.white),
                ),
              ], l),
            ),
          ),
        if (s.rate != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text(
              l.summaryRate(s.rate!),
              textAlign: blockAlign(l),
              style: l.b(9.5, DocPdfColors.ink, bold: true),
            ),
          ),
      ],
    );
