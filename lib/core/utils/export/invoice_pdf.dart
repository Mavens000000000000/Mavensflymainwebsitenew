import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../data/models/cms_models.dart';
import 'pdf_branding.dart';

final _money = NumberFormat('#,##0', 'en_PK');
final _date = DateFormat('d MMMM y');

/// Branded A4 invoice/receipt → browser print & save-as-PDF dialog.
/// [docSettings] (settings/docs) carries the admin-controlled terms and
/// footers: terms, invoiceFooter, receiptFooter, signatureLabel.
Future<void> printInvoicePdf(InvoiceDoc doc,
    {Map<String, dynamic>? bankDetails,
    Map<String, dynamic>? docSettings}) async {
  const navy = PdfColor.fromInt(0xFF102748);
  const blue = PdfColor.fromInt(0xFF004577);
  const gold = PdfColor.fromInt(0xFF1E78C8); // brand accent (ice blue)
  const paper = PdfColor.fromInt(0xFFF2F6FC);

  final isReceipt = doc.kind == 'receipt';
  final logo = await mfLogoImage();
  String setting(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  final terms = setting('terms', kDefaultTerms);
  final footerLine = setting(
      isReceipt ? 'receiptFooter' : 'invoiceFooter',
      isReceipt
          ? 'JazakAllah for your payment.'
          : 'This invoice is valid for 7 days.');
  final signatureLabel =
      setting('signatureLabel', 'Authorized Signature');
  final pdf = pw.Document();

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          // Header — light premium: white ground, color logo, navy type,
          // single ice-blue rule. No dark fills.
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              if (logo != null)
                pw.Image(logo, height: 46)
              else
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('MAVENS FLY',
                        style: pw.TextStyle(
                            color: navy,
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 2)),
                    pw.Text('TRAVEL AND TOURS PVT LTD',
                        style: const pw.TextStyle(
                            color: blue, fontSize: 8, letterSpacing: 3)),
                  ],
                ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(isReceipt ? 'PAYMENT RECEIPT' : 'INVOICE',
                      style: pw.TextStyle(
                          color: navy,
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 2)),
                  pw.SizedBox(height: 2),
                  pw.Text(doc.number,
                      style: const pw.TextStyle(
                          color: blue, fontSize: 10)),
                  pw.Text(
                      'WhatsApp +92 325 7359610 · mavensflytravel.com',
                      style: const pw.TextStyle(
                          fontSize: 7.5, color: PdfColors.grey700)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
              height: 2,
              decoration: const pw.BoxDecoration(
                  gradient: pw.LinearGradient(
                      colors: [gold, PdfColor.fromInt(0xFF8FC1F0)]))),
          pw.SizedBox(height: 18),
          // Meta row
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(isReceipt ? 'RECEIVED FROM' : 'BILLED TO',
                      style: pw.TextStyle(
                          color: gold,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.5)),
                  pw.SizedBox(height: 3),
                  pw.Text(doc.customerName,
                      style: pw.TextStyle(
                          fontSize: 13, fontWeight: pw.FontWeight.bold,
                          color: navy)),
                  pw.Text(doc.phone,
                      style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                      'Date: ${_date.format(doc.createdAt ?? DateTime.now())}',
                      style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('Department: ${Department.byId(doc.dept).label}',
                      style: const pw.TextStyle(fontSize: 10)),
                  if (isReceipt && doc.relatedNumber != null)
                    pw.Text('Against invoice: ${doc.relatedNumber}',
                        style: const pw.TextStyle(fontSize: 10)),
                  if (isReceipt && doc.paymentMethod != null)
                    pw.Text('Method: ${doc.paymentMethod}',
                        style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          // Items table
          pw.TableHelper.fromTextArray(
            headers: ['#', 'Description', 'Qty', 'Unit (PKR)', 'Total (PKR)'],
            data: [
              for (final (i, item) in doc.items.indexed)
                [
                  '${i + 1}',
                  item.title,
                  '${item.qty}',
                  _money.format(item.unitPkr),
                  _money.format(item.totalPkr),
                ],
            ],
            headerStyle: pw.TextStyle(
                color: navy, fontSize: 9, fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFE8F2FC),
              border: pw.Border(
                  bottom: pw.BorderSide(color: gold, width: 0.8)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            oddRowDecoration: const pw.BoxDecoration(color: paper),
            border: null,
            cellAlignments: {
              0: pw.Alignment.center,
              2: pw.Alignment.center,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
            },
            columnWidths: {
              0: const pw.FixedColumnWidth(24),
              1: const pw.FlexColumnWidth(4),
              2: const pw.FixedColumnWidth(34),
              3: const pw.FlexColumnWidth(1.4),
              4: const pw.FlexColumnWidth(1.4),
            },
            cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8, vertical: 6),
          ),
          pw.SizedBox(height: 10),
          // Total
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                  horizontal: 16, vertical: 8),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFE8F2FC),
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: gold, width: 0.8),
              ),
              child: pw.Text(
                '${isReceipt ? 'AMOUNT RECEIVED' : 'TOTAL DUE'}:  '
                'PKR ${_money.format(doc.totalPkr)}',
                style: pw.TextStyle(
                    color: navy,
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold),
              ),
            ),
          ),
          if (doc.notes.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Notes: ${doc.notes}',
                style: const pw.TextStyle(fontSize: 9)),
          ],
          pw.Spacer(),
          // Bank + footer
          if (!isReceipt && bankDetails != null) ...[
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: paper,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: gold, width: 0.6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('PAYMENT — BANK TRANSFER',
                      style: pw.TextStyle(
                          color: navy,
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.2)),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Bank: ${bankDetails['bankName'] ?? '-'}   ·   '
                    'Title: ${bankDetails['accountTitle'] ?? '-'}   ·   '
                    'IBAN: ${bankDetails['iban'] ?? '-'}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 8),
          ],
          // Terms & signature
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: .5),
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('TERMS & CONDITIONS',
                    style: pw.TextStyle(
                        color: navy,
                        fontSize: 7.5,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.2)),
                pw.SizedBox(height: 2),
                pw.Text(terms,
                    style: const pw.TextStyle(
                        fontSize: 7.5, color: PdfColors.grey800)),
              ],
            ),
          ),
          pw.SizedBox(height: 22),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pw.Column(children: [
                pw.Container(
                    width: 160,
                    decoration: const pw.BoxDecoration(
                        border: pw.Border(
                            top: pw.BorderSide(width: 0.7)))),
                pw.SizedBox(height: 3),
                pw.Text(signatureLabel,
                    style: const pw.TextStyle(
                        fontSize: 8.5, color: PdfColors.grey700)),
              ]),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Divider(color: gold, thickness: 0.6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('mavensflytravel.com  ·  WhatsApp +92 325 7359610',
                  style: const pw.TextStyle(fontSize: 8)),
              pw.Text(footerLine,
                  style: const pw.TextStyle(
                      fontSize: 8, color: PdfColors.grey700)),
            ],
          ),
        ],
      ),
    ),
  );

  await Printing.layoutPdf(
      onLayout: (_) => pdf.save(),
      name: '${doc.number}-${doc.customerName}');
}
