import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../data/models/finance_models.dart';
import 'pdf_branding.dart';
import 'pdf_open_stub.dart'
    if (dart.library.js_interop) 'pdf_open_web.dart';

/// One line of a party account statement (already signed/aggregated by
/// the caller; this file only renders).
class StatementLine {
  const StatementLine({
    required this.date,
    required this.voucherLabel,
    required this.ref,
    required this.details,
    required this.debit,
    required this.credit,
    required this.balance,
  });

  final DateTime date;
  final String voucherLabel;
  final String ref;
  final String details;
  final int debit; // charges (owed to us / by us) — 0 when credit line
  final int credit; // receipts/payments — 0 when debit line
  final int balance; // running balance after this line
}

// Light premium palette — brand-locked ice blue, never dark fills.
const _navy = PdfColor.fromInt(0xFF102748);
const _blue = PdfColor.fromInt(0xFF004577);
const _accent = PdfColor.fromInt(0xFF1E78C8);
const _accentSoft = PdfColor.fromInt(0xFF8FC1F0);
const _band = PdfColor.fromInt(0xFFE8F2FC);
const _zebra = PdfColor.fromInt(0xFFF7FAFD);
const _paper = PdfColor.fromInt(0xFFF2F6FC);
const _grey = PdfColor.fromInt(0xFF69809D);

final _n = NumberFormat('#,##0', 'en_PK');
String _rs(int v) => v < 0 ? '(${_n.format(-v)})' : _n.format(v);
String _d(DateTime d) => DateFormat('dd MMM yyyy').format(d);

/// Renders and opens the browser print/save dialog for a professional
/// party account statement (agent or customer), typically scoped to
/// Visa services per the owner's directive.
Future<void> printPartyStatementPdf({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel,
  required int opening,
  required List<StatementLine> lines,
  required List<int> aging,
  Map<String, dynamic>? docSettings,
}) async {
  final bytes = await buildPartyStatementPdfBytes(
      party: party,
      from: from,
      to: to,
      scopeLabel: scopeLabel,
      opening: opening,
      lines: lines,
      aging: aging,
      docSettings: docSettings);
  await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'statement-${party.name.replaceAll(' ', '-')}.pdf');
}

/// Opens the statement in a SEPARATE browser tab (browser PDF viewer)
/// instead of the print dialog — owner-requested option.
Future<void> openPartyStatementPdfInTab({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel,
  required int opening,
  required List<StatementLine> lines,
  required List<int> aging,
  Map<String, dynamic>? docSettings,
}) async {
  final bytes = await buildPartyStatementPdfBytes(
      party: party,
      from: from,
      to: to,
      scopeLabel: scopeLabel,
      opening: opening,
      lines: lines,
      aging: aging,
      docSettings: docSettings);
  await openPdfInNewTab(
      bytes, 'statement-${party.name.replaceAll(' ', '-')}.pdf');
}

Future<Uint8List> buildPartyStatementPdfBytes({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel, // e.g. 'Visa services' / 'All departments'
  required int opening,
  required List<StatementLine> lines,
  required List<int> aging, // 0-30 / 31-60 / 61-90 / 90+
  Map<String, dynamic>? docSettings,
}) async {
  final logo = await mfLogoImage();
  final doc = pw.Document(
      title: 'Account Statement — ${party.name}',
      author: 'MavensFly Travel And Tours Pvt Ltd');

  final totalDebit =
      lines.fold<int>(0, (acc, l) => acc + l.debit);
  final totalCredit =
      lines.fold<int>(0, (acc, l) => acc + l.credit);
  final closing = lines.isEmpty ? opening : lines.last.balance;
  final isAgent = party.isAgent;
  final stmtNo =
      'MF-STM-${DateFormat('yyMMdd').format(DateTime.now())}-'
      '${DateTime.now().millisecondsSinceEpoch % 10000}';
  String setting(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  pw.Widget money(String s,
          {bool bold = false, PdfColor color = _navy}) =>
      pw.Text(s,
          textAlign: pw.TextAlign.right,
          style: pw.TextStyle(
              fontSize: 8.5,
              color: color,
              fontWeight:
                  bold ? pw.FontWeight.bold : pw.FontWeight.normal));

  pw.Widget summaryBox(String label, String value,
      {bool highlight = false}) {
    return pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.only(right: 8),
        padding:
            const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: pw.BoxDecoration(
          color: highlight ? _band : _paper,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(
              color: highlight ? _accent : _accentSoft,
              width: highlight ? 1 : 0.5),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label.toUpperCase(),
                style: pw.TextStyle(
                    fontSize: 6.5,
                    color: _grey,
                    letterSpacing: 1.2,
                    fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pw.Text(value,
                style: pw.TextStyle(
                    fontSize: highlight ? 12 : 10.5,
                    color: highlight ? _blue : _navy,
                    fontWeight: pw.FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(32, 30, 32, 34),
    header: (ctx) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (logo != null)
              pw.Image(logo, height: 40)
            else
              pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('MAVENS FLY',
                        style: pw.TextStyle(
                            fontSize: 18,
                            color: _navy,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 2)),
                    pw.Text('TRAVEL AND TOURS PVT LTD',
                        style: pw.TextStyle(
                            fontSize: 7,
                            color: _blue,
                            letterSpacing: 3)),
                  ]),
            pw.Spacer(),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                    isAgent
                        ? 'AGENT ACCOUNT STATEMENT'
                        : 'CUSTOMER ACCOUNT STATEMENT',
                    style: pw.TextStyle(
                        fontSize: 13,
                        color: _navy,
                        fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 2),
                pw.Text(scopeLabel.toUpperCase(),
                    style: pw.TextStyle(
                        fontSize: 8,
                        color: _accent,
                        letterSpacing: 1.6,
                        fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 2),
                pw.Text('$stmtNo  ·  printed ${_d(DateTime.now())}',
                    style:
                        pw.TextStyle(fontSize: 7.5, color: _grey)),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          height: 2,
          decoration: const pw.BoxDecoration(
            gradient: pw.LinearGradient(
                colors: [_accent, _accentSoft]),
          ),
        ),
        pw.SizedBox(height: 10),
      ],
    ),
    footer: (ctx) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Divider(color: _accentSoft, thickness: 0.5),
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                  'MavensFly Travel And Tours Pvt Ltd · WhatsApp '
                  '+92 325 7359610 · mavensflytravel.com',
                  style: pw.TextStyle(fontSize: 7, color: _grey)),
            ),
            pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: pw.TextStyle(fontSize: 7, color: _grey)),
          ],
        ),
      ],
    ),
    build: (ctx) => [
      // Statement-for + period band.
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            flex: 3,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('STATEMENT FOR',
                    style: pw.TextStyle(
                        fontSize: 7,
                        color: _accent,
                        letterSpacing: 1.5,
                        fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text(party.name,
                    style: pw.TextStyle(
                        fontSize: 13,
                        color: _navy,
                        fontWeight: pw.FontWeight.bold)),
                pw.Text(
                    '${Party.labelFor(party.type)}'
                    '${party.phone.isEmpty ? '' : ' · ${party.phone}'}'
                    '${party.email.isEmpty ? '' : ' · ${party.email}'}',
                    style: pw.TextStyle(fontSize: 8, color: _grey)),
              ],
            ),
          ),
          pw.Expanded(
            flex: 2,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('PERIOD',
                    style: pw.TextStyle(
                        fontSize: 7,
                        color: _accent,
                        letterSpacing: 1.5,
                        fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text('${_d(from)}  —  ${_d(to)}',
                    style: pw.TextStyle(
                        fontSize: 10,
                        color: _navy,
                        fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 12),
      // Summary chips.
      pw.Row(children: [
        summaryBox('Opening balance', 'Rs ${_rs(opening)}'),
        summaryBox(
            isAgent || party.isCustomer ? 'Invoiced' : 'Billed',
            'Rs ${_rs(totalDebit)}'),
        summaryBox(party.isReceivable ? 'Received' : 'Paid',
            'Rs ${_rs(totalCredit)}'),
        summaryBox('Closing balance', 'Rs ${_rs(closing)}',
            highlight: true),
      ]),
      pw.SizedBox(height: 14),
      // Lines table.
      pw.TableHelper.fromTextArray(
        headers: [
          '#',
          'Date',
          'Voucher',
          'Ref',
          'Details',
          'Debit (Rs)',
          'Credit (Rs)',
          'Balance (Rs)',
        ],
        data: [
          [
            '',
            _d(from),
            'Opening',
            '',
            'Balance brought forward',
            '',
            '',
            _rs(opening),
          ],
          for (final (i, l) in lines.indexed)
            [
              '${i + 1}',
              _d(l.date),
              l.voucherLabel,
              l.ref,
              l.details,
              l.debit == 0 ? '' : _rs(l.debit),
              l.credit == 0 ? '' : _rs(l.credit),
              _rs(l.balance),
            ],
        ],
        headerStyle: pw.TextStyle(
            color: _navy,
            fontSize: 8,
            fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(
          color: _band,
          border: pw.Border(
              bottom: pw.BorderSide(color: _accent, width: 0.8)),
        ),
        cellStyle: pw.TextStyle(fontSize: 8, color: _navy),
        oddRowDecoration: const pw.BoxDecoration(color: _zebra),
        border: null,
        cellPadding:
            const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        columnWidths: {
          0: const pw.FixedColumnWidth(16),
          1: const pw.FixedColumnWidth(56),
          2: const pw.FixedColumnWidth(62),
          3: const pw.FixedColumnWidth(44),
          4: const pw.FlexColumnWidth(),
          5: const pw.FixedColumnWidth(52),
          6: const pw.FixedColumnWidth(52),
          7: const pw.FixedColumnWidth(58),
        },
        cellAlignments: {
          5: pw.Alignment.centerRight,
          6: pw.Alignment.centerRight,
          7: pw.Alignment.centerRight,
        },
      ),
      // Totals strip.
      pw.Container(
        padding:
            const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
              top: pw.BorderSide(color: _accent, width: 0.8)),
        ),
        child: pw.Row(children: [
          pw.Expanded(
              child: pw.Text(
                  'Totals for period (${lines.length} vouchers)',
                  style: pw.TextStyle(
                      fontSize: 8.5,
                      color: _navy,
                      fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(
              width: 52,
              child: money(_rs(totalDebit), bold: true)),
          pw.SizedBox(
              width: 52,
              child: money(_rs(totalCredit), bold: true)),
          pw.SizedBox(
              width: 58,
              child:
                  money(_rs(closing), bold: true, color: _blue)),
        ]),
      ),
      pw.SizedBox(height: 14),
      // Aging strip (receivables view of the closing balance).
      pw.Text('OUTSTANDING BY AGE',
          style: pw.TextStyle(
              fontSize: 7,
              color: _accent,
              letterSpacing: 1.5,
              fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 5),
      pw.Row(children: [
        for (final (label, v) in [
          ('0–30 days', aging[0]),
          ('31–60 days', aging[1]),
          ('61–90 days', aging[2]),
          ('90+ days', aging[3]),
        ])
          pw.Expanded(
            child: pw.Container(
              margin: const pw.EdgeInsets.only(right: 8),
              padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8, vertical: 6),
              decoration: pw.BoxDecoration(
                color: _paper,
                borderRadius: pw.BorderRadius.circular(5),
                border: pw.Border.all(color: _accentSoft, width: 0.5),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(label,
                      style:
                          pw.TextStyle(fontSize: 6.5, color: _grey)),
                  pw.SizedBox(height: 2),
                  pw.Text('Rs ${_rs(v)}',
                      style: pw.TextStyle(
                          fontSize: 9.5,
                          color: _navy,
                          fontWeight: pw.FontWeight.bold)),
                ],
              ),
            ),
          ),
      ]),
      pw.SizedBox(height: 16),
      // Terms + signature.
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('TERMS',
                    style: pw.TextStyle(
                        fontSize: 7,
                        color: _accent,
                        letterSpacing: 1.5,
                        fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text(setting('terms', kDefaultTerms),
                    style: pw.TextStyle(
                        fontSize: 7, color: _grey, lineSpacing: 2)),
              ],
            ),
          ),
          pw.SizedBox(width: 24),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Container(width: 130, height: 0.8, color: _navy),
              pw.SizedBox(height: 3),
              pw.Text(
                  setting('signatureLabel', 'Authorized Signature'),
                  style: pw.TextStyle(fontSize: 7.5, color: _grey)),
            ],
          ),
        ],
      ),
    ],
  ));

  return doc.save();
}
