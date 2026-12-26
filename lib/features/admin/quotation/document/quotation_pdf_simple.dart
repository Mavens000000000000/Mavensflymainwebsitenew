/// SIMPLE theme quotation renderer - mirrors the owner's real 1-page dense
/// sample (MFLY-UMR-2026-0287): top meta row (logo text, navy title bar,
/// 2×2 meta grid, contact strip), CUSTOMER & TRIP DETAILS grid, dense
/// HOTEL/VISA/TRANSPORT/FLIGHTS tables with subtotal rows + basis
/// footnotes, PRICE SUMMARY + PAYMENTS side-by-side, the Summary's navy
/// bars (one to every figure, the rate once), IMPORTANT NOTES & TERMS navy bar + bullets, footer.
///
/// Bilingual: every string goes through [DocStrings]; Urdu renders with
/// Noto Naskh Arabic (shaped) and mirrored RTL layout. Client-understanding
/// fixes: jargon relabelled (ROE -> Exchange rate, PAX -> travellers).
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
import 'quotation_summary.dart';
import 'quotation_summary_pdf.dart';

/// Builds the simple [pw.Document] (sync - lets tests count pages).
///
/// The pages flow, so whatever a quotation holds is printed. One that is a
/// few lines too long is set with less air where that saves a page
/// ([inFewerPages]).
pw.Document buildSimpleQuotationDocument(QuotationDocument doc) =>
    inFewerPages((tight) => _build(doc, tight: tight));

pw.Document _build(QuotationDocument doc, {required bool tight}) {
  final L = DocStrings(doc.language);
  final pdf = pw.Document(
    title: 'Quotation ${doc.quotationNo}',
    author: doc.company.name,
  );
  final cross = L.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;

  const format = PdfPageFormat.a4;
  final margin = L.rtl ? 14.0 : 20.0;
  pw.Widget air(double height) =>
      pw.SizedBox(height: tight ? height * .5 : height);

  // Flowing pages (owner 20 Dec: important information readable size, never
  // squeezed tiny to force one page). In both languages: Urdu had two fixed
  // pages, and a service that found no room on the first was not printed at
  // all, although its price was in the total.
  pdf.addPage(
    pw.MultiPage(
      maxPages: 10000,
      pageFormat: format,
      margin: pw.EdgeInsets.all(margin),
      crossAxisAlignment: cross,
      // The second Urdu page of a sample says that it is one, as before.
      header: (page) => sampleBanner(
        L,
        show: doc.isSample && L.rtl && page.pageNumber > 1,
      ),
      footer: (_) => _footer(doc, L),
      build: (page) {
        double height(pw.Widget w) => pw.Widget.measure(
          w,
          context: page,
          constraints: pw.BoxConstraints(maxWidth: format.width - 2 * margin),
        ).y;
        // What a page holds beside its footer, a point to spare.
        final room =
            format.height -
            2 * margin -
            height(sampleBanner(L, show: doc.isSample)) -
            height(_footer(doc, L)) -
            1;
        pw.Widget column(List<pw.Widget> pieces) =>
            pw.Column(crossAxisAlignment: cross, children: pieces);

        // What belongs together stands on one page: a bar orphaned at a page
        // foot reads as broken alignment (owner, 20 Dec). What no page can
        // hold is given to the pages piece by piece: a block that may not be
        // broken, or a table inside a column, would never be finished.
        List<pw.Widget> together(
          List<pw.Widget> Function() pieces, {
          bool short = true,
          List<pw.Widget> Function()? long,
        }) => short && height(column(pieces())) <= room
            ? [pw.Inseparable(child: column(pieces()))]
            : (long ?? pieces)();

        List<pw.Widget> section(DocumentSection s) {
          List<pw.Widget> pieces() => [
            navyBar(L.rsAuto(s.title), L),
            ...serviceTableParts(
              s,
              L,
              dense: true,
              amountHeader: L.pick('TOTAL (SAR)', 'رقم (ریال)'),
            ),
          ];
          return together(
            pieces,
            // Urdu letters are taller: fewer lines make a section long.
            short: s.lines.length <= (L.rtl ? 3 : 6),
            // Row by row, and begun only where its first rows find room.
            long: () => [pw.NewPage(freeSpace: L.rtl ? 200 : 120), ...pieces()],
          );
        }

        return [
          sampleBanner(L, show: doc.isSample),
          air(4),
          _topMetaRow(doc, L),
          air(3),
          _contactStrip(doc.company, L),
          air(5),
          ...together(
            () => [
              navyBar(L.customerTripDetails, L),
              _customerGrid(doc, L, tight: tight),
            ],
          ),
          air(5),
          for (final s in doc.sections) ...[...section(s), air(4)],
          // The whole calculation, never cut in two; only a long list of
          // payments goes over the pages, under the prices.
          ...together(
            () => [
              _calculationHead(doc, L, tight: tight),
              air(5),
              summaryBars(QuotationSummary.ofDocument(doc), L, tight: tight),
            ],
            long: () => [
              _priceSummary(doc, L, tight: tight),
              air(5),
              ..._payments(doc, L),
              air(5),
              pw.Inseparable(
                child: summaryBars(
                  QuotationSummary.ofDocument(doc),
                  L,
                  tight: tight,
                ),
              ),
            ],
          ),
          air(5),
          ...together(
            () => [
              navyBar(L.importantNotes, L),
              _termsBullets(doc.terms, L),
            ],
            long: () => [
              navyBar(L.importantNotes, L),
              for (final term in doc.terms) _termBullet(term, L),
            ],
          ),
        ];
      },
    ),
  );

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
///
/// [tight]: the travellers' cell gets the width its words need, so that the
/// row is not four lines high.
pw.Widget _customerGrid(
  QuotationDocument doc,
  DocStrings l, {
  bool tight = false,
}) {
  final cross = l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  pw.Widget cell(String label, String value, {int flex = 2}) => pw.Expanded(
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
            flex: tight ? 3 : 2,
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
          cell(l.email, doc.email, flex: 4),
          cell(l.remarks, doc.remarks),
        ]),
      ],
    ),
  );
}

/// What every service comes to, and beside it the payments. The bars of the
/// Summary stand under it.
pw.Widget _calculationHead(
  QuotationDocument doc,
  DocStrings l, {
  bool tight = false,
}) => pw.Row(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: rtl([
    pw.Expanded(child: _priceSummary(doc, l, tight: tight)),
    // A proposal has no payments: the panel is for a
    // quotation that already carries some.
    if (doc.pricing.payments.isNotEmpty) ...[
      pw.SizedBox(width: 8),
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: l.rtl
              ? pw.CrossAxisAlignment.end
              : pw.CrossAxisAlignment.start,
          children: _payments(doc, l),
        ),
      ),
    ],
  ], l),
);

/// PRICE SUMMARY column: what every service comes to in riyals, then only
/// what the bars below do not say: the riyal and the rupee part of a
/// quotation that has both, and the price before a discount.
pw.Widget _priceSummary(
  QuotationDocument doc,
  DocStrings l, {
  bool tight = false,
}) {
  final p = doc.pricing;
  // Same sample-faithful SAR/PKR split as the premium Summary.
  final pkrFaceSar = pkrPricedSar(doc);
  final sarInPkr = (p.grossTotalSar - pkrFaceSar) * p.roe;
  final pkrPriced = pkrFaceSar * p.roe + p.pkrItems;

  pw.Widget line(String label, String value, {bool strong = false}) =>
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(vertical: tight ? .7 : 1.4),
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
    if (sarInPkr > 0.5 && pkrPriced > 0.5) ...[
      line(l.sarServicesInPkr, l.moneyPkr(sarInPkr)),
      line(l.pkrPricedItems, l.moneyPkr(pkrPriced)),
    ],
    if (p.discountPkr > 0) ...[
      line(l.grossTotalSar, l.moneySar(p.grossTotalSar), strong: true),
      line(l.grossTotalPkr, l.moneyPkr(p.grossTotalPkr), strong: true),
      line(
        l.discountLine(l.discountTypeLabel(p.discountType)),
        l.seq(['-', l.moneyPkr(p.discountPkr)]),
      ),
    ],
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
List<pw.Widget> _payments(QuotationDocument doc, DocStrings l) {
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

  return [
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
  ];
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

/// One line of the terms.
pw.Widget _termBullet(String term, DocStrings l) => pw.Padding(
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
);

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
        for (final term in slice) _termBullet(term, l),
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
