import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'csv_download_stub.dart'
    if (dart.library.js_interop) 'csv_download_web.dart';
import 'pdf_branding.dart';

/// Excel-compatible CSV download.
Future<void> exportCsv(
    String filename, List<String> headers, List<List<String>> rows) {
  String cell(String v) => '"${v.replaceAll('"', '""')}"';
  final content = [
    headers.map(cell).join(','),
    for (final row in rows) row.map(cell).join(','),
  ].join('\r\n');
  return downloadTextFile(filename, content, 'text/csv');
}

/// Branded PDF table → opens the browser print/save dialog.
/// Every report carries the company logo, name, contact line, report
/// number and date; [note] adds a highlighted summary line and
/// [signature] appends an authorized-signature area (for statements).
Future<void> exportPdf(
    String title, List<String> headers, List<List<String>> rows,
    {String? note, bool signature = false}) async {
  final doc = pw.Document();
  const navy = PdfColor.fromInt(0xFF102748);
  const gold = PdfColor.fromInt(0xFF1E78C8); // brand accent (ice blue)
  final logo = await mfLogoImage();
  final now = DateTime.now();
  final refNo = 'MF-RPT-${now.year % 100}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}-'
      '${(now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0')}';
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      header: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (logo != null) pw.Image(logo, height: 30),
              if (logo != null) pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('MavensFly Travel And Tours Pvt Ltd',
                        style: pw.TextStyle(
                            color: navy,
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold)),
                    pw.Text(
                        'WhatsApp +92 325 7359610 · '
                        'mavensflytravel.com',
                        style: const pw.TextStyle(
                            fontSize: 8, color: PdfColors.grey700)),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(refNo,
                      style: const pw.TextStyle(fontSize: 8.5)),
                  pw.Text(now.toString().substring(0, 16),
                      style: const pw.TextStyle(
                          fontSize: 8.5, color: PdfColors.grey700)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text(title,
              style: pw.TextStyle(
                  color: gold,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold)),
          pw.Divider(color: gold, thickness: 0.8),
        ],
      ),
      build: (context) => [
        if (note != null) ...[
          pw.Text(note,
              style: pw.TextStyle(
                  fontSize: 9.5,
                  color: navy,
                  fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
        ],
        // Light premium table: pale blue header band with navy text —
        // no heavy dark fills anywhere on the page.
        pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows,
          headerStyle: pw.TextStyle(
              color: navy, fontSize: 9, fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFFE8F2FC),
            border: pw.Border(
                bottom: pw.BorderSide(color: gold, width: 0.8)),
          ),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          oddRowDecoration:
              const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF7FAFD)),
          border: null,
          cellPadding:
              const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        ),
        if (signature) ...[
          pw.SizedBox(height: 34),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pw.Column(children: [
                pw.Container(
                    width: 170,
                    decoration: const pw.BoxDecoration(
                        border: pw.Border(
                            top: pw.BorderSide(width: 0.7)))),
                pw.SizedBox(height: 3),
                pw.Text('Authorized Signature',
                    style: const pw.TextStyle(
                        fontSize: 8.5, color: PdfColors.grey700)),
              ]),
            ],
          ),
        ],
      ],
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount} · '
            'wa.me/923257359610',
            style: const pw.TextStyle(fontSize: 8)),
      ),
    ),
  );
  await Printing.layoutPdf(onLayout: (_) => doc.save(), name: title);
}
