import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'csv_download_stub.dart'
    if (dart.library.js_interop) 'csv_download_web.dart';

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
Future<void> exportPdf(String title, List<String> headers,
    List<List<String>> rows) async {
  final doc = pw.Document();
  const navy = PdfColor.fromInt(0xFF102748);
  const gold = PdfColor.fromInt(0xFF1E78C8); // brand accent (ice blue)
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      header: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('MavensFly Travel And Tours Pvt Ltd',
                  style: pw.TextStyle(
                      color: navy,
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold)),
              pw.Text(DateTime.now().toString().substring(0, 16),
                  style: const pw.TextStyle(fontSize: 9)),
            ],
          ),
          pw.SizedBox(height: 2),
          pw.Text(title,
              style: pw.TextStyle(
                  color: gold,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold)),
          pw.Divider(color: gold, thickness: 0.8),
        ],
      ),
      build: (context) => [
        pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows,
          headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 9,
              fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(color: navy),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          oddRowDecoration:
              const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F4F8)),
          cellPadding:
              const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        ),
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
