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
  // The extension decides what a double-click opens, and several
  // callers passed a bare name — guaranteed here, once, instead of at
  // every call site.
  final name = filename.endsWith('.csv') ? filename : '$filename.csv';
  return downloadTextFile(name, content, 'text/csv');
}

/// Branded PDF table → opens the browser print/save dialog.
/// Every report carries the company logo, name, contact line, report
/// number and date; [note] adds a highlighted summary line and
/// [signature] appends an authorized-signature area (for statements).
Future<void> exportPdf(
    String title, List<String> headers, List<List<String>> rows,
    {String? note,
    bool signature = false,
    Map<String, dynamic>? docSettings}) async {
  docSettings ??= await mfDocSettings();
  final doc = pw.Document(theme: await mfDocTheme());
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
          mfDocHeader(
              docType: title,
              number: refNo,
              date: now.toString().substring(0, 16),
              logo: logo),
          pw.SizedBox(height: 8),
        ],
      ),
      build: (context) => [
        if (note != null) ...[
          pw.Text(note,
              style: pw.TextStyle(
                  fontSize: 9.5,
                  color: mfNavy,
                  fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
        ],
        // Light premium table: pale blue header band with navy text —
        // no heavy dark fills anywhere on the page.
        pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows,
          headerStyle: pw.TextStyle(
              color: mfNavy, fontSize: 9, fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFFE8F2FC),
            border: pw.Border(
                bottom: pw.BorderSide(color: mfAccent, width: 0.8)),
          ),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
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
      footer: (context) => pw.Column(
        children: [
          mfDocFooter(docSettings: docSettings),
          pw.SizedBox(height: 2),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 7, color: mfMuted)),
          ),
        ],
      ),
    ),
  );
  await Printing.layoutPdf(onLayout: (_) => doc.save(), name: title);
}
