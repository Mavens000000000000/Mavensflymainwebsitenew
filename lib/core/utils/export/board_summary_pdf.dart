/// The CEO's monthly board page: profit, top salespeople and unpaid
/// invoices on one A4 sheet.
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_branding.dart';
import 'pdf_deliver.dart';

Future<void> exportBoardSummaryPdf({
  required String month,
  required List<(String, String)> figures,
  required List<List<String>> people,
  required List<List<String>> unpaid,
  String unpaidMore = '',
}) async {
  final docSettings = await mfDocSettings();
  final doc = pw.Document(theme: await mfDocTheme());
  final logo = await mfLogoImage();
  final now = DateTime.now();
  pw.Widget heading(String t) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
    child: pw.Text(
      t.toUpperCase(),
      style: pw.TextStyle(
        fontSize: 9,
        letterSpacing: 1,
        color: mfAccent,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );
  pw.Widget table(
    List<String> headers,
    List<List<String>> rows,
    String empty,
  ) => rows.isEmpty
      ? pw.Text(empty, style: const pw.TextStyle(fontSize: 9.5, color: mfMuted))
      : pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows,
          headerStyle: pw.TextStyle(
            color: mfNavy,
            fontSize: 9,
            fontWeight: pw.FontWeight.bold,
          ),
          headerDecoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFFE8F2FC),
            border: pw.Border(
              bottom: pw.BorderSide(color: mfAccent, width: 0.8),
            ),
          ),
          cellStyle: const pw.TextStyle(fontSize: 9),
          oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
          border: null,
          cellAlignments: {
            for (var i = 0; i < headers.length; i++)
              i:
                  i == headers.length - 1 ||
                      (headers.length == 4 &&
                          headers[1] == 'Quotations' &&
                          i > 0)
                  ? pw.Alignment.centerRight
                  : pw.Alignment.centerLeft,
          },
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 4,
          ),
        );
  pw.Widget tile((String, String) f) => pw.Container(
    width: 124,
    padding: const pw.EdgeInsets.all(9),
    decoration: pw.BoxDecoration(
      color: mfPaper,
      border: pw.Border.all(color: mfLine, width: 0.7),
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          f.$1.toUpperCase(),
          style: const pw.TextStyle(
            fontSize: 7,
            letterSpacing: 0.6,
            color: mfMuted,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          f.$2,
          style: pw.TextStyle(
            fontSize: 12.5,
            color: mfNavy,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ],
    ),
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          mfDocHeader(
            docType: 'Board summary',
            number: month,
            date: now.toString().substring(0, 16),
            logo: logo,
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            'Confirmed quotations dated in $month: what was invoiced '
            'against the vendor bills Accounts has posted.',
            style: const pw.TextStyle(fontSize: 9.5, color: mfInk),
          ),
          heading('The month in figures'),
          pw.Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final f in figures) tile(f)],
          ),
          heading('Top salespeople by profit'),
          table(
            const ['Salesperson', 'Quotations', 'Invoiced', 'Profit'],
            people,
            'No confirmed quotation in $month.',
          ),
          heading('Unpaid invoices'),
          table(
            const ['Invoice', 'Customer', 'Salesperson', 'Still to pay'],
            unpaid,
            'No unpaid invoice on these quotations.',
          ),
          if (unpaidMore.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Text(
                unpaidMore,
                style: const pw.TextStyle(fontSize: 8.5, color: mfMuted),
              ),
            ),
          pw.Spacer(),
          mfDocFooter(docSettings: docSettings),
        ],
      ),
    ),
  );
  await deliverPdf(await doc.save(), 'Board summary $month');
}
