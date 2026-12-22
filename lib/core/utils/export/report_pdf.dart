/// A financial statement on paper: branded header, the facts it was
/// run with, summary boxes, a table with group and total rows.
library;

import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_branding.dart';
import 'pdf_columns.dart';

enum ReportRowKind { normal, group, total }

class ReportPdfRow {
  const ReportPdfRow(this.cells, [this.kind = ReportRowKind.normal]);
  final List<String> cells;
  final ReportRowKind kind;
}

const _band = PdfColor.fromInt(0xFFE8F2FC);
const _panel = PdfColor.fromInt(0xFFF2F6FC);
const _grey = PdfColor.fromInt(0xFF69809D);
const _zebra = PdfColor.fromInt(0xFFF8FAFD);

final _num = RegExp(r'^\(?-?[\d,]+(\.\d+)?\)?%?$');

/// Rows as plain lists: a first cell that starts with TOTAL is a total.
List<ReportPdfRow> reportRowsOf(List<List<String>> rows) => [
      for (final r in rows)
        ReportPdfRow(
            r,
            r.isNotEmpty && r.first.toUpperCase().startsWith('TOTAL')
                ? ReportRowKind.total
                : ReportRowKind.normal),
    ];

Future<Uint8List> buildReportPdfBytes({
  required String title,
  String subtitle = '',

  /// Small labelled facts beside the title: period, basis, count.
  List<(String, String)> facts = const [],

  /// Summary boxes above the table; the last one is emphasised.
  List<(String, String)> summary = const [],
  required List<String> headers,
  required List<ReportPdfRow> rows,
  String note = '',
  String printedBy = '',
  bool landscape = false,
  Map<String, dynamic>? docSettings,
}) async {
  final logo = await mfLogoImage();
  docSettings ??= await mfDocSettings();
  final theme = await mfDocTheme();
  final doc = pw.Document(
      title: title,
      author: 'MavensFly Travel And Tours Pvt Ltd',
      theme: theme);
  final now = DateTime.now();
  final printed = DateFormat('dd MMM yyyy').format(now);

  // A column is money when every filled cell in it is a number.
  final numeric = [
    for (var c = 0; c < headers.length; c++)
      c > 0 &&
          rows.any((r) =>
              r.kind != ReportRowKind.group &&
              c < r.cells.length &&
              r.cells[c].isNotEmpty) &&
          rows.every((r) =>
              r.kind == ReportRowKind.group ||
              c >= r.cells.length ||
              r.cells[c].isEmpty ||
              _num.hasMatch(r.cells[c])),
  ];

  // Amounts keep their place, a day and a code stay on one line, and the
  // words share the rest by their length: nothing is cut. A total's own
  // label does not count, it stands over the column of days too.
  final page =
      landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
  PdfColumns fit(double figure) => pdfColumns(
      [for (final h in headers) h.toUpperCase()],
      [
        for (final r in rows)
          if (r.kind != ReportRowKind.group && r.cells.isNotEmpty)
            [
              r.kind == ReportRowKind.total ? '' : r.cells.first,
              ...r.cells.skip(1),
            ],
      ],
      page: page.width - 60,
      wide: paperLetters(doc, theme),
      figure: figure);
  var columns = fit(92);
  if (columns.scale < 1) columns = fit(0);

  pw.Widget label(String s) => pw.Text(s.toUpperCase(),
      style: pw.TextStyle(
          fontSize: 6.5,
          color: _grey,
          letterSpacing: 1.1,
          fontWeight: pw.FontWeight.bold));

  pw.Widget cell(String s, int c,
          {bool bold = false, PdfColor color = mfInk, double size = 8.5}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: pw.Text(s,
            textAlign: numeric[c] ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(
                fontSize: size * columns.scale,
                color: color,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );

  var stripe = 0;
  final table = pw.Table(
    columnWidths: {
      for (var c = 0; c < headers.length; c++)
        c: columns.words.contains(c)
            ? pw.FlexColumnWidth(columns.widths[c])
            : pw.FixedColumnWidth(columns.widths[c]),
    },
    border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: mfLine, width: 0.4),
        bottom: pw.BorderSide(color: mfLine, width: 0.4)),
    children: [
      // reduced-motion-exempt: a table header repeated on each printed
      // page, not an animation.
      pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: mfNavy),
          children: [
            for (final (c, h) in headers.indexed)
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: pw.Text(h.toUpperCase(),
                    textAlign:
                        numeric[c] ? pw.TextAlign.right : pw.TextAlign.left,
                    style: pw.TextStyle(
                        fontSize: 7 * columns.scale,
                        color: PdfColors.white,
                        letterSpacing: 0.8 * columns.scale,
                        fontWeight: pw.FontWeight.bold)),
              ),
          ]),
      for (final r in rows)
        pw.TableRow(
            decoration: pw.BoxDecoration(
                color: switch (r.kind) {
              ReportRowKind.total => _band,
              ReportRowKind.group => _panel,
              _ => (stripe++).isOdd ? _zebra : null,
            }),
            children: [
              for (var c = 0; c < headers.length; c++)
                cell(c < r.cells.length ? r.cells[c] : '', c,
                    bold: r.kind != ReportRowKind.normal,
                    color: r.kind == ReportRowKind.normal ? mfInk : mfNavy,
                    size: r.kind == ReportRowKind.group ? 7.5 : 8.5),
            ]),
    ],
  );

  doc.addPage(pw.MultiPage(
    maxPages: 10000, // owner: unlimited — a long statement/ledger must never die at page 20
    pageFormat: page,
    margin: const pw.EdgeInsets.fromLTRB(30, 28, 30, 32),
    header: (ctx) => pw.Column(children: [
      mfDocHeader(
          docType: title.toUpperCase(),
          number: subtitle,
          date: 'printed $printed',
          logo: logo),
      pw.SizedBox(height: 12),
    ]),
    footer: (ctx) => pw.Column(children: [
      mfDocFooter(docSettings: docSettings),
      pw.SizedBox(height: 2),
      pw.Row(children: [
        pw.Expanded(
          child: pw.Text(
              'Printed ${DateFormat('dd MMM yyyy, HH:mm').format(now)}'
              '${printedBy.isEmpty ? '' : ' by $printedBy'}. '
              'Figures are from the posted ledger.',
              style: const pw.TextStyle(fontSize: 6.5, color: mfMuted)),
        ),
        pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 7, color: mfMuted)),
      ]),
    ]),
    build: (ctx) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(title,
                    style: pw.TextStyle(
                        fontSize: 15,
                        color: mfNavy,
                        fontWeight: pw.FontWeight.bold)),
                if (subtitle.isNotEmpty)
                  pw.Text(subtitle,
                      style: const pw.TextStyle(fontSize: 8.5, color: _grey)),
              ]),
        ),
        for (final (l, v) in facts)
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 20),
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  label(l),
                  pw.SizedBox(height: 2),
                  pw.Text(v,
                      style: pw.TextStyle(
                          fontSize: 8.5,
                          color: mfInk,
                          fontWeight: pw.FontWeight.bold)),
                ]),
          ),
      ]),
      pw.SizedBox(height: 10),
      if (summary.isNotEmpty) ...[
        pw.Row(children: [
          for (final (i, s) in summary.indexed)
            pw.Expanded(
              child: pw.Container(
                margin: pw.EdgeInsets.only(
                    right: i == summary.length - 1 ? 0 : 8),
                padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10, vertical: 7),
                decoration: pw.BoxDecoration(
                  color: i == summary.length - 1 ? _band : _panel,
                  borderRadius: pw.BorderRadius.circular(5),
                  border: pw.Border.all(
                      color:
                          i == summary.length - 1 ? mfAccent : mfAccentSoft,
                      width: i == summary.length - 1 ? 1 : 0.5),
                ),
                child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      label(s.$1),
                      pw.SizedBox(height: 3),
                      pw.Text(s.$2,
                          style: pw.TextStyle(
                              fontSize: 11,
                              color:
                                  i == summary.length - 1 ? mfBlue : mfNavy,
                              fontWeight: pw.FontWeight.bold)),
                    ]),
              ),
            ),
        ]),
        pw.SizedBox(height: 10),
      ],
      if (rows.isEmpty)
        pw.Text('Nothing to show for this statement.',
            style: const pw.TextStyle(fontSize: 9, color: mfMuted))
      else
        table,
      pw.SizedBox(height: 14),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
          child: pw.Text(note,
              style: pw.TextStyle(
                  fontSize: 8, color: mfNavy, fontWeight: pw.FontWeight.bold)),
        ),
        for (final who in const ['Prepared by', 'Checked by'])
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 24),
            child: pw.Column(children: [
              pw.Container(width: 120, height: 0.6, color: mfMuted),
              pw.SizedBox(height: 3),
              pw.Text(who,
                  style: const pw.TextStyle(fontSize: 7, color: mfMuted)),
            ]),
          ),
      ]),
    ],
  ));
  return doc.save();
}
