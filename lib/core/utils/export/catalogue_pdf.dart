import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/service_catalogue.dart';
import 'pdf_branding.dart';

pw.Widget _title(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Text(text,
          style: pw.TextStyle(
              fontSize: 10,
              color: mfAccent,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1)),
    );

pw.Widget _bullet(String text, {PdfColor color = mfAccent}) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Container(
            width: 4,
            height: 4,
            margin: const pw.EdgeInsets.only(right: 6, top: 4),
            decoration:
                pw.BoxDecoration(color: color, shape: pw.BoxShape.circle)),
        pw.Expanded(
            child: pw.Text(text, style: const pw.TextStyle(fontSize: 9.5))),
      ]),
    );

/// The customer brochure of a published service: name, description,
/// rates, validity, what is included and the terms. Selling
/// instructions are for staff and are left out.
Future<Uint8List> buildCatalogueBrochureBytes(CatalogueItem item,
    {Map<String, dynamic>? docSettings}) async {
  final c = item.content;
  final logo = await mfLogoImage();
  final ds = docSettings ?? await mfDocSettings();
  final doc = pw.Document(theme: await mfDocTheme());
  doc.addPage(pw.MultiPage(
    maxPages: 10000, // owner: unlimited — a long statement/ledger must never die at page 20
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    footer: (_) => mfDocFooter(
        note: DateFormat('d MMMM y').format(DateTime.now()), docSettings: ds),
    build: (context) => [
      mfDocHeader(docType: rateCategoryLabel(c.category), logo: logo),
      pw.SizedBox(height: 16),
      pw.Text(c.name,
          style: pw.TextStyle(
              fontSize: 20, color: mfNavy, fontWeight: pw.FontWeight.bold)),
      if (c.destination.isNotEmpty) ...[
        pw.SizedBox(height: 4),
        pw.Text(c.destination,
            style: const pw.TextStyle(fontSize: 10.5, color: PdfColors.grey800)),
      ],
      if (c.description.isNotEmpty) ...[
        pw.SizedBox(height: 8),
        pw.Text(c.description,
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey800)),
      ],
      if (c.rates.isNotEmpty) ...[
        _title('RATES'),
        pw.Table(
          border: pw.TableBorder.all(color: mfLine, width: .6),
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(2),
          },
          children: [
            for (final r in c.rates)
              pw.TableRow(children: [
                pw.Padding(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Text(r.label,
                        style: const pw.TextStyle(fontSize: 9.5))),
                pw.Padding(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Text(r.words,
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                            fontSize: 9.5,
                            color: mfNavy,
                            fontWeight: pw.FontWeight.bold))),
              ]),
          ],
        ),
      ],
      pw.SizedBox(height: 8),
      pw.Text('Validity: ${c.validity}',
          style: pw.TextStyle(
              fontSize: 9.5, color: mfBlue, fontWeight: pw.FontWeight.bold)),
      if (c.sellingDetails.isNotEmpty) ...[
        _title('DETAILS'),
        pw.Text(c.sellingDetails, style: const pw.TextStyle(fontSize: 9.5)),
      ],
      if (c.inclusions.isNotEmpty) ...[
        _title('INCLUDED'),
        for (final i in c.inclusions) _bullet(i),
      ],
      if (c.exclusions.isNotEmpty) ...[
        _title('NOT INCLUDED'),
        for (final e in c.exclusions) _bullet(e, color: PdfColors.grey500),
      ],
      if (c.terms.isNotEmpty) ...[
        _title('TERMS AND CONDITIONS'),
        pw.Text(c.terms,
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
      ],
    ],
  ));
  return doc.save();
}
