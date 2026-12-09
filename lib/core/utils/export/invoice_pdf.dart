import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/models/cms_models.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

final _money = NumberFormat('#,##0', 'en_PK');
final _date = DateFormat('d MMMM y');

const _band = PdfColor.fromInt(0xFFE8F2FC);

/// Branded A4 invoice/receipt → browser print & save-as-PDF dialog.
///
/// Light premium layout: color logo left, a clean document heading
/// right (Invoice / Official Receipt — never repeating the company name
/// beside the logo), one accent rule, airy tables, full B2B/B2C and
/// discount/margin/tax/paid/balance support.
Future<void> printInvoicePdf(InvoiceDoc doc,
    {Map<String, dynamic>? bankDetails,
    Map<String, dynamic>? docSettings}) async {
  await deliverPdf(
      await buildInvoicePdfBytes(doc,
          bankDetails: bankDetails, docSettings: docSettings),
      invoicePdfTitle(doc));
}

/// The file title of an invoice or receipt PDF.
String invoicePdfTitle(InvoiceDoc doc) => '${doc.number}-${doc.customerName}';

/// The same document as bytes, for Print and for Send email.
Future<Uint8List> buildInvoicePdfBytes(InvoiceDoc doc,
    {Map<String, dynamic>? bankDetails,
    Map<String, dynamic>? docSettings}) async {
  final isReceipt = doc.kind == 'receipt';
  final isB2b = doc.isB2b;
  final logo = await mfLogoImage();
  docSettings ??= await mfDocSettings();
  String setting(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  final terms = doc.terms.isNotEmpty
      ? doc.terms
      : setting('terms', kDefaultTerms);
  final footerLine = setting(
      isReceipt ? 'receiptFooter' : 'invoiceFooter',
      isReceipt
          ? 'JazakAllah for your payment.'
          : 'This invoice is valid for 7 days.');
  final signatureLabel =
      setting('signatureLabel', 'Authorized Signature');
  final heading = isReceipt ? 'OFFICIAL RECEIPT' : 'INVOICE';

  pw.Widget totalLine(String label, int amount,
      {bool bold = false, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
              style: pw.TextStyle(
                  fontSize: bold ? 10 : 9,
                  color: color ?? (bold ? mfNavy : PdfColors.grey800),
                  fontWeight:
                      bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text('PKR ${_money.format(amount)}',
              style: pw.TextStyle(
                  fontSize: bold ? 10.5 : 9,
                  color: color ?? (bold ? mfNavy : PdfColors.grey800),
                  fontWeight:
                      bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        ],
      ),
    );
  }

  final pdf = pw.Document(theme: await mfDocTheme());
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          // Shared premium header band: logo + identity left, document
          // heading + number (and B2B marker) right.
          mfDocHeader(
              docType: heading,
              number: doc.number,
              tag: isB2b ? 'B2B — TRAVEL TRADE' : '',
              // Receipts are proof of payment — PAID by nature; the
              // invoice carries its live payment status.
              status: isReceipt ? 'PAID' : doc.status,
              logo: logo),
          pw.SizedBox(height: 18),
          // Party + meta row
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                      isReceipt
                          ? 'RECEIVED FROM'
                          : (isB2b ? 'AGENT' : 'BILLED TO'),
                      style: pw.TextStyle(
                          color: mfAccent,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.5)),
                  pw.SizedBox(height: 3),
                  pw.Text(doc.customerName,
                      style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: mfNavy)),
                  if (doc.agencyName.isNotEmpty)
                    pw.Text(doc.agencyName,
                        style: const pw.TextStyle(
                            fontSize: 10, color: mfBlue)),
                  if (doc.phone.isNotEmpty)
                    pw.Text(doc.phone,
                        style: const pw.TextStyle(fontSize: 9.5)),
                  if (doc.email.isNotEmpty)
                    pw.Text(doc.email,
                        style: const pw.TextStyle(fontSize: 9.5)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                      'Date: ${_date.format(doc.createdAt ?? DateTime.now())}',
                      style: const pw.TextStyle(fontSize: 9.5)),
                  pw.Text(
                      'Department: ${Department.byId(doc.dept).label}',
                      style: const pw.TextStyle(fontSize: 9.5)),
                  if (doc.serviceCategory.isNotEmpty)
                    pw.Text('Service: ${doc.serviceCategory}',
                        style: const pw.TextStyle(fontSize: 9.5)),
                  if (isReceipt && doc.relatedNumber != null)
                    pw.Text('Against invoice: ${doc.relatedNumber}',
                        style: const pw.TextStyle(fontSize: 9.5)),
                  if (doc.paymentMethod != null)
                    pw.Text('Method: ${doc.paymentMethod}',
                        style: const pw.TextStyle(fontSize: 9.5)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          // Items table
          pw.TableHelper.fromTextArray(
            headers: [
              '#', 'Description', 'Qty', 'Price (PKR)', 'Total (PKR)'
            ],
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
                color: mfNavy, fontSize: 9, fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(
              color: _band,
              border: pw.Border(
                  bottom: pw.BorderSide(color: mfAccent, width: 0.8)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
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
          pw.SizedBox(height: 12),
          // Totals block
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: doc.notes.isEmpty
                    ? pw.SizedBox()
                    : pw.Padding(
                        padding: const pw.EdgeInsets.only(right: 16),
                        child: pw.Text('Notes: ${doc.notes}',
                            style: const pw.TextStyle(fontSize: 8.5)),
                      ),
              ),
              pw.Container(
                width: 220,
                padding: const pw.EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: pw.BoxDecoration(
                  color: mfPaper,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: mfAccentSoft, width: 0.8),
                ),
                child: pw.Column(children: [
                  totalLine('Subtotal', doc.subtotalPkr),
                  if (doc.discountTotalPkr > 0)
                    totalLine(
                        'Discount'
                        '${doc.discountPct > 0 ? ' (${doc.discountPct.toStringAsFixed(doc.discountPct.truncateToDouble() == doc.discountPct ? 0 : 1)}%)' : ''}',
                        -doc.discountTotalPkr),
                  if (doc.marginPkr > 0)
                    totalLine('Service charges', doc.marginPkr),
                  if (doc.taxPkr > 0)
                    totalLine('Tax & fees', doc.taxPkr),
                  pw.Divider(color: mfAccentSoft, thickness: .6),
                  totalLine(
                      isReceipt ? 'Amount received' : 'Total',
                      doc.totalPkr,
                      bold: true),
                  if (!isReceipt && doc.paidPkr > 0) ...[
                    totalLine('Paid', doc.paidPkr),
                    totalLine('Balance due', doc.balancePkr,
                        bold: true,
                        color: doc.balancePkr > 0
                            ? const PdfColor.fromInt(0xFFB3442E)
                            : const PdfColor.fromInt(0xFF1E8E5A)),
                  ],
                ]),
              ),
            ],
          ),
          pw.Spacer(),
          // Bank + footer
          if (!isReceipt && bankDetails != null) ...[
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: mfPaper,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: mfAccentSoft, width: 0.6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('PAYMENT — BANK TRANSFER',
                      style: pw.TextStyle(
                          color: mfNavy,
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
                        color: mfNavy,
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
          mfDocFooter(note: footerLine, docSettings: docSettings),
        ],
      ),
    ),
  );

  return pdf.save();
}
