/// The INTERNAL costing sheet — §16 of the document-engine brief.
///
/// This is the one document in the system that is ALLOWED to print the
/// things every customer document structurally excludes: supplier
/// names, supplier costs, MavensFly's margin, and the reasoning behind
/// the comparison. It exists so an authorised desk operator (the desk
/// itself is procurement-gated) can file, print or hand a manager the
/// full commercial picture of one request without screenshotting the
/// screen.
///
/// It says so on the paper: an INTERNAL — CONFIDENTIAL tag in the
/// header band and a red warning panel on page one, because the only
/// real defence against this PDF being forwarded to a customer is that
/// no page of it can be mistaken for a customer document.
///
/// The figures come from the same code paths the desk shows on screen:
/// [compareQuotes] for the live per-supplier costing (cost → margin →
/// selling under the configured margin policy), and the raw request
/// document for the figures stamped at approval (costPkr / marginPkr /
/// sellingPkr / marginSource) — so this sheet can never disagree with
/// the desk.
library;

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/models/fx.dart' show quoteCurrency;
import '../../../data/models/hotel_procurement.dart';
import '../../../features/procurement/quote_comparison.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

final _money = NumberFormat('#,##0', 'en_PK');
final _date = DateFormat('d MMM y');
final _dateTime = DateFormat('d MMM y, h:mm a');

const _warnRed = PdfColor.fromInt(0xFFB3261E);
const _warnBg = PdfColor.fromInt(0xFFFDECEA);
const _panel = PdfColor.fromInt(0xFFF2F6FA);

String _pkr(int n) => n > 0 ? 'PKR ${_money.format(n)}' : '—';

/// Renders and opens the print/save dialog for the internal sheet.
///
/// [insights] is the desk's own comparison ([compareQuotes] output) for
/// this request's quotes; [raw] is the raw `hotelRequests` document —
/// the approval-time costing fields live there and are deliberately not
/// on the [HotelRequest] model, which customer-facing code shares.
Future<void> printInternalCostingPdf({
  required HotelRequest request,
  required List<QuoteInsight> insights,
  required Map<String, dynamic> raw,
  Map<String, dynamic>? docSettings,
}) async {
  final logo = await mfLogoImage();
  docSettings ??= await mfDocSettings();
  final r = request;

  int rawInt(String key) => (raw[key] as num?)?.toInt() ?? 0;
  final approvedCost = rawInt('costPkr');
  final approvedMargin = rawInt('marginPkr');
  final approvedSelling = rawInt('sellingPkr') > 0
      ? rawInt('sellingPkr')
      : rawInt('confirmedRatePkr') > 0
          ? rawInt('confirmedRatePkr')
          : rawInt('tentativeRatePkr');
  final marginSource = (raw['marginSource'] as String?)?.trim() ?? '';

  final selected = insights
      .where((i) => i.quote.id == r.selectedQuoteId)
      .toList(growable: false);

  pw.Widget label(String s) => pw.Text(s.toUpperCase(),
      style: pw.TextStyle(
          fontSize: 6.5,
          color: mfMuted,
          letterSpacing: 1.2,
          fontWeight: pw.FontWeight.bold));

  pw.Widget kv(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(width: 108, child: label(k)),
              pw.Expanded(
                  child: pw.Text(v,
                      style: const pw.TextStyle(
                          fontSize: 9, color: mfInk))),
            ]),
      );

  pw.Widget sectionTitle(String s) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(s.toUpperCase(),
                  style: pw.TextStyle(
                      fontSize: 8,
                      color: mfAccent,
                      letterSpacing: 1.6,
                      fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 3),
              pw.Container(height: 0.6, color: mfLine),
            ]),
      );

  pw.Widget cell(String s,
          {bool bold = false,
          PdfColor color = mfInk,
          pw.TextAlign align = pw.TextAlign.left}) =>
      pw.Padding(
          padding:
              const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: pw.Text(s,
              textAlign: align,
              style: pw.TextStyle(
                  fontSize: 8,
                  color: color,
                  fontWeight:
                      bold ? pw.FontWeight.bold : pw.FontWeight.normal)));

  // ── Supplier comparison rows ─────────────────────────────────────
  final quoteRows = <pw.TableRow>[
    pw.TableRow(
        decoration: const pw.BoxDecoration(color: mfNavy),
        children: [
          for (final h in [
            'Supplier',
            'Cost',
            'Margin',
            'Selling',
            'Validity',
            'Review',
            ''
          ])
            cell(h, bold: true, color: PdfColors.white),
        ]),
    for (final (i, ins) in insights.indexed)
      pw.TableRow(
          decoration: pw.BoxDecoration(
              color: ins.quote.id == r.selectedQuoteId
                  ? const PdfColor.fromInt(0xFFE8F2FC)
                  : (i.isOdd ? _panel : PdfColors.white)),
          children: () {
            final q = ins.quote;
            // The quote's effective currency (decision 8): a blank one
            // is not rupees, so it is neither priced nor shown as PKR.
            final code = quoteCurrency(q);
            final blank = code.isEmpty;
            final foreign = !blank && code != 'PKR';
            final priced = q.available && q.rate > 0 && !foreign && !blank;
            return [
              cell(q.vendorName, bold: true, color: mfNavy),
              cell(!q.available
                  ? 'not available'
                  : q.rate <= 0
                      ? 'no rate'
                      : blank
                          ? '${_money.format(q.rate)} (currency not given)'
                          : foreign
                              ? '$code ${_money.format(q.rate)}'
                              : _pkr(q.rate)),
              cell(priced ? _pkr(ins.quotation.marginPkr) : '—'),
              cell(priced ? _pkr(ins.quotation.sellingPkr) : '—',
                  bold: priced),
              cell(q.validity.trim().isEmpty ? '—' : q.validity.trim()),
              cell(q.status),
              cell(
                  [
                    if (q.id == r.selectedQuoteId) 'SELECTED',
                    if (ins.isBestValue) 'best value',
                    if (ins.isCheapest) 'cheapest',
                  ].join(' · '),
                  bold: q.id == r.selectedQuoteId,
                  color: q.id == r.selectedQuoteId ? mfBlue : mfMuted),
            ];
          }()),
  ];

  final cautions = [
    for (final ins in insights)
      for (final f in ins.flags) '${ins.quote.vendorName} — $f',
  ];
  final reasons = [
    for (final ins in insights)
      if (ins.reason.trim().isNotEmpty)
        '${ins.quote.vendorName}: ${ins.reason}',
  ];

  final doc = pw.Document(
      title: 'Internal costing — ${r.number}',
      author: 'MavensFly Travel And Tours Pvt Ltd',
      theme: await mfDocTheme());

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(32, 30, 32, 34),
    header: (ctx) => pw.Column(children: [
      mfDocHeader(
          docType: 'Costing Sheet',
          number: r.number,
          date: _date.format(DateTime.now()),
          tag: 'INTERNAL — CONFIDENTIAL',
          status: r.status.id.replaceAll('_', ' '),
          logo: logo),
      pw.SizedBox(height: 10),
    ]),
    footer: (ctx) => pw.Column(children: [
      mfDocFooter(
          note: 'Internal costing sheet — supplier and margin data. '
              'Never share outside MavensFly.',
          docSettings: docSettings),
      pw.SizedBox(height: 2),
      pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 7, color: mfMuted))),
    ]),
    build: (ctx) => [
      // The unmistakable "this is not a customer document" panel.
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(
            horizontal: 12, vertical: 8),
        decoration: pw.BoxDecoration(
            color: _warnBg,
            border: pw.Border.all(color: _warnRed, width: 0.8),
            borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Text(
            'INTERNAL DOCUMENT — supplier identities, supplier costs '
            'and MavensFly margins appear below. Never send this file '
            'to a customer or a supplier; the customer receives the '
            'quotation PDF only.',
            style: pw.TextStyle(
                fontSize: 8.5,
                color: _warnRed,
                fontWeight: pw.FontWeight.bold)),
      ),

      sectionTitle('Request'),
      kv('Reference', r.number),
      kv('Customer', r.customerName),
      if (r.phone.trim().isNotEmpty) kv('Phone', r.phone),
      if (r.email.trim().isNotEmpty) kv('Email', r.email),
      kv('Service', r.service),
      kv('Details',
          [r.city, r.hotelName].where((s) => s.trim().isNotEmpty).join(' · ')),
      kv('Dates',
          '${_date.format(r.checkIn)} – ${_date.format(r.checkOut)}'),
      kv('Party',
          '${r.adults} adult${r.adults == 1 ? '' : 's'}'
          '${r.children > 0 ? ' · ${r.children} child'
              '${r.children == 1 ? '' : 'ren'}' : ''}'
          '${r.rooms > 0 ? ' · ${r.rooms} room'
              '${r.rooms == 1 ? '' : 's'}' : ''}'),
      if (r.budgetPkr > 0) kv('Customer budget', _pkr(r.budgetPkr)),
      kv('Status', r.status.label),
      if (r.createdAt != null)
        kv('Received', _dateTime.format(r.createdAt!)),

      sectionTitle(
          'Supplier quotations (${insights.length}) — cost / margin / '
          'selling'),
      if (insights.isEmpty)
        pw.Text('No supplier quotations received yet.',
            style: const pw.TextStyle(fontSize: 9, color: mfMuted))
      else
        pw.Table(
            border: pw.TableBorder.all(color: mfLine, width: 0.4),
            columnWidths: const {
              0: pw.FlexColumnWidth(2.2),
              1: pw.FlexColumnWidth(1.5),
              2: pw.FlexColumnWidth(1.3),
              3: pw.FlexColumnWidth(1.5),
              4: pw.FlexColumnWidth(1.3),
              5: pw.FlexColumnWidth(1.2),
              6: pw.FlexColumnWidth(1.6),
            },
            children: quoteRows),
      if (reasons.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        for (final s in reasons)
          pw.Text(s,
              style: const pw.TextStyle(fontSize: 8, color: mfBlue)),
      ],
      if (cautions.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        label('Review cautions'),
        pw.SizedBox(height: 3),
        for (final c in cautions)
          pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2),
              child: pw.Text('· $c',
                  style:
                      const pw.TextStyle(fontSize: 8, color: mfMuted))),
      ],

      sectionTitle('Approved costing'),
      if (approvedCost <= 0 && approvedSelling <= 0)
        pw.Text(
            'Not approved yet — the figures above are the live '
            'comparison under the configured margin policy.',
            style: const pw.TextStyle(fontSize: 9, color: mfMuted))
      else
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
              color: _panel,
              border: pw.Border.all(color: mfAccentSoft, width: 0.6),
              borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (selected.isNotEmpty)
                  kv('Selected supplier', selected.first.quote.vendorName),
                kv('Supplier cost', _pkr(approvedCost)),
                kv('MavensFly margin',
                    '${_pkr(approvedMargin)}'
                    '${approvedCost > 0 && approvedMargin > 0 ? '  '
                        '(${(approvedMargin * 100 / approvedCost)
                            .toStringAsFixed(1)}%)' : ''}'),
                if (marginSource.trim().isNotEmpty)
                  kv('Margin rule', marginSource),
                kv('Customer price', _pkr(approvedSelling)),
              ]),
        ),

      if (r.timeline.isNotEmpty) ...[
        sectionTitle('History'),
        for (final e in r.timeline)
          pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(
                        width: 108,
                        child: pw.Text(_dateTime.format(e.at),
                            style: const pw.TextStyle(
                                fontSize: 7.5, color: mfMuted))),
                    pw.SizedBox(
                        width: 88,
                        child: pw.Text(e.status,
                            style: pw.TextStyle(
                                fontSize: 8,
                                color: mfNavy,
                                fontWeight: pw.FontWeight.bold))),
                    pw.Expanded(
                        child: pw.Text(e.note,
                            style: const pw.TextStyle(
                                fontSize: 8, color: mfInk))),
                  ])),
      ],

      if (r.internalNotes.trim().isNotEmpty) ...[
        sectionTitle('Internal notes'),
        pw.Text(r.internalNotes,
            style: const pw.TextStyle(fontSize: 9, color: mfInk)),
      ],
    ],
  ));

  await deliverPdf(
      await doc.save(), 'MavensFly-internal-costing-${r.number}');
}
