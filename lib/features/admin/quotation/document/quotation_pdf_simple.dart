/// SIMPLE theme quotation renderer - mirrors the owner's real 1-page dense
/// sample (MFLY-UMR-2026-0287): top meta row (logo text, navy title bar,
/// 2×2 meta grid, contact strip), CUSTOMER & TRIP DETAILS grid, dense
/// HOTEL/VISA/TRANSPORT/FLIGHTS tables with subtotal rows + basis
/// footnotes, PRICE SUMMARY + PAYMENTS side-by-side, NET TOTAL navy band,
/// IMPORTANT NOTES & TERMS navy bar + bullets, footer.
///
/// Bilingual: every string goes through [DocStrings]; Urdu renders with
/// Noto Naskh Arabic (shaped) and mirrored RTL layout. Client-understanding
/// fixes: jargon relabelled (ROE -> Exchange rate, PAX -> travellers),
/// plain-language pay summary under the NET band.
///
/// Readable type throughout (owner 20 Dec) - flows over pages
/// rather than squeezing important information tiny.
/// Palette: #0F2547 navy bars / #C9A961 gold wash (Sheets system colours).
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'document_models.dart';
import 'document_pdf_theme.dart';
import 'document_strings.dart';

/// Builds the simple [pw.Document] (sync - lets tests count pages).
///
/// English fits the dense 1-page design. Urdu uses 2 pages (taller Naskh
/// metrics overflow a single A4 — the pdf package silently blanks on
/// overflow): page 1 = customer + tables, page 2 = price + payments + terms.
pw.Document buildSimpleQuotationDocument(QuotationDocument doc) {
  final L = DocStrings(doc.language);
  final pdf = pw.Document(
    title: 'Quotation ${doc.quotationNo}',
    author: doc.company.name,
  );
  final cross = L.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;

  pw.Widget page1Body() => pw.Column(
    crossAxisAlignment: cross,
    children: [
      sampleBanner(L, show: doc.isSample),
      pw.SizedBox(height: 4),
      _topMetaRow(doc, L),
      pw.SizedBox(height: 3),
      _contactStrip(doc.company, L),
      pw.SizedBox(height: 5),
      // Keep a section bar with its table: a bar orphaned at a page
      // foot reads as broken alignment (owner, 20 Dec). Tall sections
      // still flow row by row so nothing can overflow a page.
      pw.Inseparable(
        child: pw.Column(crossAxisAlignment: cross, children: [
          navyBar(L.customerTripDetails, L),
          _customerGrid(doc, L),
        ]),
      ),
      pw.SizedBox(height: 5),
      for (final s in doc.sections) ...[
        if (s.lines.length <= 6)
          pw.Inseparable(
            child: pw.Column(crossAxisAlignment: cross, children: [
              navyBar(L.rsAuto(s.title), L),
              serviceTable(
                s,
                L,
                dense: true,
                amountHeader: L.pick('TOTAL (SAR)', 'رقم (ریال)'),
              ),
            ]),
          )
        else ...[
          navyBar(L.rsAuto(s.title), L),
          serviceTable(
            s,
            L,
            dense: true,
            amountHeader: L.pick('TOTAL (SAR)', 'رقم (ریال)'),
          ),
        ],
        pw.SizedBox(height: 4),
      ],
    ],
  );

  pw.Widget page2Body() => pw.Column(
    crossAxisAlignment: cross,
    children: [
      sampleBanner(L, show: doc.isSample),
      pw.SizedBox(height: 4),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: rtl([
          pw.Expanded(child: _priceSummary(doc, L)),
          // A proposal has no payments: the panel is for a
          // quotation that already carries some.
          if (doc.pricing.payments.isNotEmpty) ...[
            pw.SizedBox(width: 8),
            pw.Expanded(child: _payments(doc, L)),
          ],
        ], L),
      ),
      pw.SizedBox(height: 5),
      _netTotalBand(doc, L),
      pw.SizedBox(height: 5),
      navyBar(L.importantNotes, L),
      _termsBullets(doc.terms, L),
      pw.Spacer(),
      _footer(doc, L),
    ],
  );

  if (!L.rtl) {
    // English: flowing pages (owner 20 Dec: important information
    // readable size, never squeezed tiny to force one page).
    pdf.addPage(
      pw.MultiPage(
        maxPages: 10000,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        crossAxisAlignment: cross,
        footer: (_) => _footer(doc, L),
        build: (_) => [
          page1Body(),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: _priceSummary(doc, L)),
              // A proposal has no payments: the panel is for a
              // quotation that already carries some.
              if (doc.pricing.payments.isNotEmpty) ...[
                pw.SizedBox(width: 8),
                pw.Expanded(child: _payments(doc, L)),
              ],
            ],
          ),
          pw.SizedBox(height: 5),
          _netTotalBand(doc, L),
          pw.SizedBox(height: 5),
          navyBar(L.importantNotes, L),
          _termsBullets(doc.terms, L),
        ],
      ),
    );
  } else {
    // Urdu: two pages for readability (taller script metrics).
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(14),
        build: (_) => page1Body(),
      ),
    );
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(14),
        build: (_) => page2Body(),
      ),
    );
  }

  return pdf;
}

/// Renders the simple quotation PDF bytes.
Future<Uint8List> buildQuotationPdfSimple(QuotationDocument doc) =>
    buildSimpleQuotationDocument(doc).save();

/// Top meta row: logo lockup | navy title bar | 2×2 meta grid.
pw.Widget _topMetaRow(QuotationDocument doc, DocStrings l) {
  pw.Widget metaCell(String label, String value) => pw.Column(
    crossAxisAlignment: l.rtl
        ? pw.CrossAxisAlignment.end
        : pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        l.urdu ? label : label.toUpperCase(),
        textAlign: blockAlign(l),
        style: l.s(7, DocPdfColors.muted, bold: true, ls: 0.8),
      ),
      pw.Text(
        value,
        textAlign: blockAlign(l),
        style: l.s(9, DocPdfColors.navy, bold: true),
      ),
    ],
  );

  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: rtl([
      // REAL navy logo image (extracted from the 0287 sample PDF).
      logoNavy(132),
      pw.SizedBox(width: 10),
      pw.Expanded(
        child: pw.Container(
          decoration: pw.BoxDecoration(
            gradient: DocPdfColors.navyGradientSimple(),
          ),
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: pw.Center(
            child: pw.Text(
              l.rs(doc.documentTitle),
              textAlign: pw.TextAlign.center,
              style: l.barT(11, PdfColors.white),
            ),
          ),
        ),
      ),
      pw.SizedBox(width: 10),
      pw.Column(
        crossAxisAlignment: l.rtl
            ? pw.CrossAxisAlignment.end
            : pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: rtl([
              pw.SizedBox(
                width: 88,
                child: metaCell(l.clientType, l.clientTypeLine(doc.clientType)),
              ),
              pw.SizedBox(
                width: 118,
                child: metaCell(l.quotationNo, _docNo(doc, l)),
              ),
            ], l),
          ),
          pw.SizedBox(height: 4),
          pw.Row(
            children: rtl([
              pw.SizedBox(
                width: 88,
                child: metaCell(l.date, l.dateFmt(doc.generatedDate)),
              ),
              pw.SizedBox(
                width: 118,
                child: metaCell(l.status, l.statusLabel(doc.status)),
              ),
            ], l),
          ),
        ],
      ),
    ], l),
  );
}

pw.Widget _contactStrip(DocumentCompany c, DocStrings l) => pw.Text(
  l.urdu
      ? l.seq([
          l.rsAuto(c.address),
          '/',
          l.contactLine(c.managerPhone, c.supportPhone),
          '/',
          c.email,
          '·',
          c.website,
        ])
      : '${c.address} / Umrah Manager ${c.managerPhone} · Umrah Support ${c.supportPhone} / ${c.email} · ${c.website}',
  textAlign: blockAlign(l),
  style: l.s(7.5, DocPdfColors.ink),
);

String _docNo(QuotationDocument doc, DocStrings l) =>
    doc.quotationNo.isEmpty ? l.issuedOnSave : doc.quotationNo;

/// Dense labeled grid of customer + trip fields.
pw.Widget _customerGrid(QuotationDocument doc, DocStrings l) {
  final cross = l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  pw.Widget cell(String label, String value, {int flex = 1}) => pw.Expanded(
    flex: flex,
    child: pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(6, 2.5, 6, 2.5),
      child: pw.Column(
        crossAxisAlignment: cross,
        children: [
          pw.Text(
            l.urdu ? label : label.toUpperCase(),
            textAlign: blockAlign(l),
            style: l.s(7, DocPdfColors.muted, bold: true, ls: 0.6),
          ),
          l.para(
            value.isEmpty ? '-' : value,
            textAlign: blockAlign(l),
            style: l.s(9, DocPdfColors.ink, bold: true),
          ),
        ],
      ),
    ),
  );

  pw.Widget row(List<pw.Widget> cells) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: rtl(cells, l),
  );

  return pw.Container(
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: DocPdfColors.hairline, width: 0.5),
    ),
    child: pw.Column(
      children: [
        row([
          cell(l.customer, doc.customer),
          cell(l.nationality, doc.nationality),
          cell(l.contact, doc.contact),
          cell(l.whatsapp, doc.whatsapp),
          cell(l.city, doc.city),
        ]),
        row([
          cell(
            l.pick('Adults / Children / Infants', 'بڑے / بچے / شیر خوار'),
            l.paxLineText(doc.adults, doc.children, doc.infants),
          ),
          cell(l.takeoff, l.dateFmt(doc.takeOff)),
          cell(l.ret, l.dateFmt(doc.returnDate)),
          cell(
            l.tripDays,
            doc.tripDays == null
                ? '-'
                : l.pick('${doc.tripDays} days', '${doc.tripDays} دن'),
          ),
          cell(l.preparedBy, doc.preparedBy),
        ]),
        row([
          cell(l.type, doc.quotationType.label),
          cell(l.validUntil, l.dateFmt(doc.validUntil)),
          cell(l.email, doc.email, flex: 2),
          cell(l.remarks, doc.remarks),
        ]),
      ],
    ),
  );
}

/// PRICE SUMMARY column: section subtotals -> gross SAR -> ROE -> PKR.
pw.Widget _priceSummary(QuotationDocument doc, DocStrings l) {
  final p = doc.pricing;
  // Same sample-faithful SAR/PKR split as the premium investment card.
  final pkrFaceSar = pkrPricedSar(doc);
  final sarInPkr = (p.grossTotalSar - pkrFaceSar) * p.roe;
  final pkrPriced = pkrFaceSar * p.roe + p.pkrItems;

  pw.Widget line(String label, String value, {bool strong = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.4),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: rtl([
            pw.Text(
              label,
              textAlign: blockAlign(l),
              style: l.s(9, DocPdfColors.ink, bold: true),
            ),
            pw.Text(
              value,
              textAlign: l.rtl ? pw.TextAlign.left : pw.TextAlign.right,
              style: l.s(8.5, DocPdfColors.ink, bold: strong),
            ),
          ], l),
        ),
      );

  final rows = <pw.Widget>[navyBar(l.priceSummary, l)];
  for (final s in doc.sections) {
    if (s.subtotalSar != null) {
      final label = s.subtotalLabel.isEmpty ? s.title : s.subtotalLabel;
      rows.add(line(l.rsAuto(label), l.moneySar(s.subtotalSar!)));
    }
  }
  rows.addAll([
    line(l.grossTotalSar, l.moneySar(p.grossTotalSar), strong: true),
    line(
      l.roe,
      l.pick(
        '1 SAR = PKR ${pdfMoney(p.roe)}',
        '1 ریال = ${pdfMoney(p.roe)} روپے',
      ),
    ),
    line(l.sarServicesInPkr, l.moneyPkr(sarInPkr)),
    line(l.pkrPricedItems, l.moneyPkr(pkrPriced)),
    line(l.grossTotalPkr, l.moneyPkr(p.grossTotalPkr), strong: true),
    line(
      l.discountLine(l.discountTypeLabel(p.discountType)),
      l.seq(['-', l.moneyPkr(p.discountPkr)]),
    ),
    if (p.adultRatePkr != null)
      line(
        l.adultPackageRate,
        l.seq([
          l.moneyPkr(p.adultRatePkr!),
          if (p.adultRateSar != null) ...['·', l.moneySar(p.adultRateSar!)],
        ]),
      ),
    if (p.childRatePkr != null)
      line(
        l.childPackageRate,
        l.seq([
          l.moneyPkr(p.childRatePkr!),
          if (p.childRateSar != null) ...['·', l.moneySar(p.childRateSar!)],
        ]),
      ),
  ]);

  return pw.Column(
    crossAxisAlignment: l.rtl
        ? pw.CrossAxisAlignment.end
        : pw.CrossAxisAlignment.start,
    children: rows,
  );
}

/// PAYMENTS column: Date/Method/Reference/Amount rows + totals + note.
pw.Widget _payments(QuotationDocument doc, DocStrings l) {
  final p = doc.pricing;
  const fs = 8.5;

  final headerCells = [l.date, l.method, l.reference, l.amountPkr]
      .map(
        (t) => pw.Padding(
          padding: const pw.EdgeInsets.all(2.5),
          child: pw.Text(
            l.urdu ? t : t.toUpperCase(),
            textAlign: pw.TextAlign.center,
            style: l.s(7.5, DocPdfColors.navy, bold: true, ls: 0.4),
          ),
        ),
      )
      .toList();

  final widths = <int, pw.TableColumnWidth>{
    0: const pw.FlexColumnWidth(1.1),
    1: const pw.FlexColumnWidth(1),
    2: const pw.FlexColumnWidth(1.3),
    3: const pw.FlexColumnWidth(1.2),
  };
  final effWidths = <int, pw.TableColumnWidth>{};
  widths.forEach((k, v) => effWidths[l.rtl ? 3 - k : k] = v);

  final bodyRows = <pw.TableRow>[
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: DocPdfColors.paper),
      children: rtl(headerCells, l),
    ),
    for (final pay in p.payments)
      pw.TableRow(
        children: rtl([
          _payCell(l.dateFmt(pay.date), fs, l),
          _payCell(l.rsAuto(pay.method), fs, l),
          _payCell(pay.reference, fs, l),
          _payCell(l.moneyPkr(pay.amountPkr), fs, l, amount: true),
        ], l),
      ),
  ];

  pw.Widget totalLine(String label, String value, {bool strong = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.4),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: rtl([
            pw.Text(
              label,
              textAlign: blockAlign(l),
              style: l.s(fs, DocPdfColors.ink, bold: strong),
            ),
            pw.Text(
              value,
              textAlign: l.rtl ? pw.TextAlign.left : pw.TextAlign.right,
              style: l.s(fs, DocPdfColors.ink, bold: strong),
            ),
          ], l),
        ),
      );

  return pw.Column(
    crossAxisAlignment: l.rtl
        ? pw.CrossAxisAlignment.end
        : pw.CrossAxisAlignment.start,
    children: [
      navyBar(l.payments, l),
      pw.Table(
        border: pw.TableBorder.all(color: DocPdfColors.hairline, width: 0.5),
        columnWidths: effWidths,
        children: bodyRows,
      ),
      pw.SizedBox(height: 3),
      totalLine(l.totalReceived, l.moneyPkr(p.totalReceivedPkr)),
      totalLine(l.remainingBalance, l.moneyPkr(p.remainingPkr), strong: true),
      pw.SizedBox(height: 3),
      l.para(
        doc.company.paymentNote,
        textAlign: blockAlign(l),
        style: l.s(7, DocPdfColors.muted, height: 1.3),
      ),
    ],
  );
}

pw.Widget _payCell(
  String value,
  double fs,
  DocStrings l, {
  bool amount = false,
}) => pw.Padding(
  padding: const pw.EdgeInsets.all(2.5),
  child: pw.Text(
    value.isEmpty ? '-' : value,
    textAlign: amount
        ? (l.rtl ? pw.TextAlign.left : pw.TextAlign.right)
        : pw.TextAlign.center,
    style: l.s(fs, DocPdfColors.ink),
  ),
);

/// Full-width navy NET TOTAL band + plain-language pay summary.
pw.Widget _netTotalBand(QuotationDocument doc, DocStrings l) {
  final p = doc.pricing;
  return pw.Column(
    crossAxisAlignment: l.rtl
        ? pw.CrossAxisAlignment.end
        : pw.CrossAxisAlignment.start,
    children: [
      pw.Container(
        width: double.infinity,
        decoration: pw.BoxDecoration(
          gradient: DocPdfColors.navyGradientSimple(),
        ),
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: rtl([
            pw.Text(
              l.netTotalPkr,
              textAlign: blockAlign(l),
              style: l.barT(9, PdfColors.white),
            ),
            pw.Text(
              l.moneyPkr(p.netTotalPkr),
              style: l.s(11, DocPdfColors.gold, bold: true),
            ),
            pw.Text(
              l.sarEquivalent(pdfMoney(netSarDisplay(p))),
              style: l.s(8.5, PdfColors.white),
            ),
          ], l),
        ),
      ),
      // Plain-language one-liner, once money has been received.
      if (p.payments.isNotEmpty)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 3),
          child: pw.Text(
            l.simplePaySummary(
              l.moneyPkr(p.netTotalPkr),
              l.moneyPkr(p.totalReceivedPkr),
              l.moneyPkr(p.remainingPkr),
            ),
            textAlign: blockAlign(l),
            style: l.s(8.5, DocPdfColors.navy, bold: true, height: 1.35),
          ),
        ),
    ],
  );
}

/// Two-column bullet terms.
pw.Widget _termsBullets(List<String> terms, DocStrings l) {
  if (terms.isEmpty) return pw.SizedBox();
  final mid = (terms.length / 2).ceil();
  pw.Widget col(List<String> slice) => pw.Expanded(
    child: pw.Column(
      crossAxisAlignment: l.rtl
          ? pw.CrossAxisAlignment.end
          : pw.CrossAxisAlignment.start,
      children: [
        for (final term in slice)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: rtl([
                dotBullet(DocPdfColors.navy, size: 3.5),
                pw.Expanded(
                  child: l.para(
                    term,
                    textAlign: blockAlign(l),
                    style: l.s(8, DocPdfColors.ink, height: 1.3),
                  ),
                ),
              ], l),
            ),
          ),
      ],
    ),
  );
  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 4),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: rtl([
        col(terms.sublist(0, mid)),
        pw.SizedBox(width: 12),
        col(terms.sublist(mid)),
      ], l),
    ),
  );
}

pw.Widget _footer(QuotationDocument doc, DocStrings l) {
  final c = doc.company;
  return pw.Center(
    child: pw.Column(
      children: [
        pw.Text(
          l.pick('${c.name} · ${c.address}', '${c.name} · ${c.address}'),
          textAlign: pw.TextAlign.center,
          style: l.s(7.5, DocPdfColors.ink),
        ),
        pw.Text(
          l.pick(
            '${c.managerPhone} / ${c.supportPhone}',
            '${c.managerPhone} / ${c.supportPhone}',
          ),
          textAlign: pw.TextAlign.center,
          style: l.s(7.5, DocPdfColors.ink),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          l.urdu
              ? l.seq([
                  l.preparedBy,
                  l.rsAuto(doc.preparedBy),
                  '·',
                  l.quotationNo,
                  _docNo(doc, l),
                  '·',
                  l.dateFmt(doc.generatedDate),
                  '·',
                  l.computerGenerated,
                ])
              : 'Prepared by ${doc.preparedBy} · Quotation ${_docNo(doc, l)} · ${l.dateFmt(doc.generatedDate)} · ${l.computerGenerated}',
          textAlign: pw.TextAlign.center,
          style: l.s(7.5, DocPdfColors.ink),
        ),
      ],
    ),
  );
}
