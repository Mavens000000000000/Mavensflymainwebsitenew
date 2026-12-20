/// PREMIUM theme quotation renderer: one plain, flowing document.
///
/// Who it is for, what they get line by line, the total in large type,
/// how to book, what is and is not included, the terms. One readable
/// sans face throughout (Inter, the website's face; Noto Naskh for Urdu), no payment status:
/// a quotation is a proposal. Pages break by themselves, so nothing is
/// ever cut off or left on a near-empty page.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../admin_quotation_models.dart' show QuotationClientType;
import 'document_models.dart';
import 'document_pdf_theme.dart';
import 'document_strings.dart';

const double _side = 30;

/// Builds the premium [pw.Document] (sync - lets tests count pages).
pw.Document buildPremiumQuotationDocument(QuotationDocument doc) {
  final L = DocStrings(doc.language);
  final pdf = pw.Document(
    title: 'Quotation ${doc.quotationNo}',
    author: doc.company.name,
  );
  final cross = L.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  final roe = doc.pricing.roe;
  pw.Widget pad(pw.Widget child, {double top = 0}) => pw.Padding(
    padding: pw.EdgeInsets.fromLTRB(_side, top, _side, 0),
    child: child,
  );

  pdf.addPage(
    pw.MultiPage(
      maxPages:
          10000, // owner: unlimited — a long statement/ledger must never die at page 20
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.only(bottom: 14),
      crossAxisAlignment: cross,
      header: (ctx) => pw.Column(
        children: [
          sampleBanner(L, show: doc.isSample),
          if (ctx.pageNumber > 1) pw.SizedBox(height: 22),
        ],
      ),
      footer: (ctx) => _footer(doc, L, ctx.pageNumber, ctx.pagesCount),
      build: (_) => [
        _band(doc, L),
        pw.Container(height: 2, color: DocPdfColors.gold),
        pad(_whoAndWhen(doc, L), top: 12),
        for (final s in doc.sections) ...[
          pw.Inseparable(
            child: pw.Column(
              crossAxisAlignment: cross,
              children: [
                pad(_sectionHead(s, L), top: 11),
                if (s.lines.isNotEmpty) pad(_lineRow(s, s.lines.first, L, roe)),
              ],
            ),
          ),
          for (final ln in s.lines.skip(1))
            pw.Inseparable(child: pad(_lineRow(s, ln, L, roe))),
          if (s.subtotalSar != null && s.lines.length > 1)
            pad(_subtotal(s, L, roe)),
          for (final f in s.footnotes)
            pad(
              L.para(
                f,
                textAlign: blockAlign(L),
                style: L.b(9, DocPdfColors.ink, height: 1.35),
              ),
              top: 3,
            ),
        ],
        pw.Inseparable(child: pad(_totalCard(doc, L), top: 12)),
        pw.Inseparable(child: pad(_steps(L), top: 10)),
        if (doc.included.isNotEmpty || doc.excluded.isNotEmpty)
          pad(
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: rtl([
                pw.Expanded(
                  child: _list(
                    _label(L.whatsIncluded, L, keep: true),
                    doc.included,
                    DocPdfColors.gold,
                    L,
                  ),
                ),
                pw.SizedBox(width: 20),
                pw.Expanded(
                  child: _list(
                    _label(L.notIncluded, L, keep: true),
                    doc.excluded,
                    DocPdfColors.muted,
                    L,
                  ),
                ),
              ], L),
            ),
            top: 11,
          ),
        if (doc.terms.isNotEmpty) ...[
          pad(_heading(_label(L.termsTitle, L, keep: true), L), top: 10),
          for (var i = 0; i < doc.terms.length; i++)
            pad(_numbered(i + 1, doc.terms[i], L), top: 3),
        ],
        pw.Inseparable(child: pad(_help(doc, L), top: 10)),
      ],
    ),
  );
  return pdf;
}

/// Renders the premium quotation PDF bytes.
Future<Uint8List> buildQuotationPdfPremium(QuotationDocument doc) =>
    buildPremiumQuotationDocument(doc).save();

String _docNo(QuotationDocument doc, DocStrings l) =>
    doc.quotationNo.isEmpty ? l.issuedOnSave : doc.quotationNo;

/// "CHECK-IN" reads as "Check-in"; Urdu takes its own word.
String _label(String raw, DocStrings l, {bool keep = false}) {
  if (l.urdu) return keep ? raw : l.kicker(raw);
  final t = raw.trim();
  if (t == 'HCN') return 'Hotel confirmation no.';
  return t.isEmpty ? t : '${t[0].toUpperCase()}${t.substring(1).toLowerCase()}';
}

pw.Widget _heading(String text, DocStrings l) => pw.Column(
  crossAxisAlignment: l.rtl
      ? pw.CrossAxisAlignment.end
      : pw.CrossAxisAlignment.start,
  children: [
    pw.Text(
      text,
      textAlign: blockAlign(l),
      style: l.b(11.5, DocPdfColors.navy, bold: true),
    ),
    pw.SizedBox(height: 3),
    pw.Container(width: 34, height: 2, color: DocPdfColors.gold),
    pw.SizedBox(height: 5),
  ],
);

/// White header: the logo large, the word Quotation, what it is a quotation for.
pw.Widget _band(QuotationDocument doc, DocStrings l) {
  final title = splitDocTitle(doc.documentTitle, l);
  return pw.Container(
    width: double.infinity,
    color: PdfColors.white,
    padding: const pw.EdgeInsets.fromLTRB(_side, 18, _side, 12),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: rtl([
        logoNavy(190),
        pw.Column(
          crossAxisAlignment: l.rtl
              ? pw.CrossAxisAlignment.start
              : pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              l.pick('QUOTATION', 'کوٹیشن'),
              style: l.b(21, DocPdfColors.navy, bold: true),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              l.rs(title[0]),
              style: l.b(10.5, DocPdfColors.gold, bold: true),
            ),
          ],
        ),
      ], l),
    ),
  );
}

/// Left: who it is for. Right: number, dates, travellers.
pw.Widget _whoAndWhen(QuotationDocument doc, DocStrings l) {
  final cross = l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  final b2b =
      doc.clientType == QuotationClientType.b2b &&
      doc.agentOrAgency.trim().isNotEmpty;
  final reach = [
    doc.contact,
    doc.city,
  ].where((x) => x.trim().isNotEmpty).join(' · ');

  pw.Widget pair(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3.5),
    child: pw.Row(
      children: rtl([
        pw.SizedBox(
          width: 78,
          child: pw.Text(
            label,
            textAlign: blockAlign(l),
            style: l.b(9.5, DocPdfColors.muted),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            textAlign: blockAlign(l),
            style: l.b(10.5, DocPdfColors.ink, bold: true),
          ),
        ),
      ], l),
    ),
  );

  return pw.Container(
    decoration: pw.BoxDecoration(
      color: DocPdfColors.paper,
      border: pw.Border.all(color: DocPdfColors.hairline, width: 0.8),
      borderRadius: pw.BorderRadius.circular(6),
    ),
    padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 7),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: rtl([
        pw.Expanded(
          flex: 10,
          child: pw.Column(
            crossAxisAlignment: cross,
            children: [
              pw.Text(
                l.pick('Prepared for', 'کس کے لیے'),
                textAlign: blockAlign(l),
                style: l.b(9, DocPdfColors.muted),
              ),
              pw.SizedBox(height: 3),
              l.para(
                doc.customer,
                textAlign: blockAlign(l),
                style: l.b(16, DocPdfColors.navy, bold: true),
              ),
              if (b2b)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: l.para(
                    doc.agentOrAgency,
                    textAlign: blockAlign(l),
                    style: l.b(10.5, DocPdfColors.ink),
                  ),
                ),
              if (reach.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 3),
                  child: pw.Text(
                    l.rsAuto(reach),
                    textAlign: blockAlign(l),
                    style: l.b(10.5, DocPdfColors.ink),
                  ),
                ),
              pw.SizedBox(height: 6),
              pw.Text(
                l.rsAuto(l.paxBadge(doc.adults, doc.children, doc.infants)),
                textAlign: blockAlign(l),
                style: l.b(11, DocPdfColors.navy, bold: true),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 16),
        pw.Expanded(
          flex: 11,
          child: pw.Column(
            crossAxisAlignment: cross,
            children: [
              pair(l.pick('Quotation no.', 'کوٹیشن نمبر'), _docNo(doc, l)),
              pair(l.pick('Date', 'تاریخ'), l.dateFmt(doc.generatedDate)),
              pair(l.pick('Valid until', 'کارآمد'), l.dateFmt(doc.validUntil)),
              if (doc.takeOff != null)
                pair(l.pick('Travel date', 'سفر'), l.dateFmt(doc.takeOff)),
              if (doc.returnDate != null)
                pair(l.pick('Return date', 'واپسی'), l.dateFmt(doc.returnDate)),
              if (doc.preparedBy.trim().isNotEmpty)
                pair(
                  l.pick('Prepared by', 'تیار کردہ'),
                  l.rsAuto(doc.preparedBy),
                ),
            ],
          ),
        ),
      ], l),
    ),
  );
}

pw.Widget _sectionHead(DocumentSection s, DocStrings l) => pw.Row(
  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
  crossAxisAlignment: pw.CrossAxisAlignment.end,
  children: rtl([
    _heading(l.urdu ? l.kicker(s.kicker) : s.title, l),
    if (s.highlights.isNotEmpty)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Text(
          s.highlights.map((h) => l.urdu ? l.rsAuto(h) : h).join('   '),
          style: l.b(10.5, DocPdfColors.navy, bold: true),
        ),
      ),
  ], l),
);

/// The facts of a line, labelled: its own, or the section's columns.
List<(String, String)> _facts(DocumentSection s, DocumentLine ln) {
  if (ln.facts.isNotEmpty) return ln.facts;
  return [
    for (var i = 0; i < ln.columns.length && i + 1 < s.columns.length; i++)
      if (ln.columns[i].trim().isNotEmpty) (s.columns[i + 1], ln.columns[i]),
  ];
}

/// One service: its name, where and when, its facts, its price.
/// A line priced in rupees is shown in rupees, not as riyals at a rate.
bool _inPkr(DocumentLine ln) =>
    ln.rateLabel.trim().toUpperCase().startsWith('PKR');

pw.Widget _lineRow(
  DocumentSection s,
  DocumentLine ln,
  DocStrings l,
  double roe,
) {
  final cross = l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  final flight = s.layout == 'flightCards' && ln.subtitle.isNotEmpty;
  final head = flight ? ln.subtitle : ln.title;
  final under =
      ln.cardNote ??
      [
        flight ? ln.title : ln.subtitle,
        ln.detail,
      ].where((x) => x.isNotEmpty).join(' · ');
  final facts = _facts(s, ln);

  pw.Widget fact((String, String) f) => pw.Column(
    crossAxisAlignment: cross,
    children: [
      pw.Text(_label(f.$1, l), style: l.b(8.5, DocPdfColors.muted, bold: true)),
      pw.SizedBox(height: 1.5),
      pw.Text(
        f.$2.isEmpty ? '-' : l.rsAuto(f.$2),
        style: l.b(10.5, DocPdfColors.ink, bold: true),
      ),
    ],
  );

  return pw.Container(
    decoration: const pw.BoxDecoration(
      border: pw.Border(
        bottom: pw.BorderSide(color: DocPdfColors.hairline, width: 0.8),
      ),
    ),
    padding: const pw.EdgeInsets.symmetric(vertical: 5.5),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: rtl([
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: cross,
            children: [
              l.para(
                head,
                textAlign: blockAlign(l),
                style: l.b(12, DocPdfColors.navy, bold: true),
              ),
              if (under.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: l.para(
                    under,
                    textAlign: blockAlign(l),
                    style: l.b(10, DocPdfColors.ink, height: 1.3),
                  ),
                ),
              if (facts.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 5),
                  child: l.rtl
                      ? pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.end,
                          children: [
                            for (final f in facts.reversed)
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(left: 18),
                                child: fact(f),
                              ),
                          ],
                        )
                      : pw.Wrap(
                          spacing: 20,
                          runSpacing: 4,
                          children: [for (final f in facts) fact(f)],
                        ),
                ),
            ],
          ),
        ),
        if (ln.amountSar != null) ...[
          pw.SizedBox(width: 12),
          pw.SizedBox(
            width: 112,
            child: pw.Column(
              crossAxisAlignment: l.rtl
                  ? pw.CrossAxisAlignment.start
                  : pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  _inPkr(ln)
                      ? l.moneyPkr((ln.amountSar ?? 0) * roe)
                      : l.moneySar(ln.amountSar ?? 0),
                  style: l.b(12, DocPdfColors.navy, bold: true),
                ),
                if (ln.rateLabel.isNotEmpty && !_inPkr(ln))
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 2),
                    child: pw.Text(
                      l.seq([l.pick('Rate', 'ریٹ'), ln.rateLabel]),
                      textAlign: l.rtl ? pw.TextAlign.left : pw.TextAlign.right,
                      style: l.b(8.5, DocPdfColors.ink),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ], l),
    ),
  );
}

pw.Widget _subtotal(DocumentSection s, DocStrings l, double roe) =>
    pw.Container(
      color: DocPdfColors.goldWash,
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: rtl([
          pw.Text(
            l.urdu
                ? l.seq([l.kicker(s.kicker), l.subtotal])
                : '${s.title} total',
            style: l.b(11, DocPdfColors.navy, bold: true),
          ),
          pw.Text(
            s.lines.every(_inPkr)
                ? l.moneyPkr((s.subtotalSar ?? 0) * roe)
                : l.moneySar(s.subtotalSar ?? 0),
            style: l.b(11, DocPdfColors.navy, bold: true),
          ),
        ], l),
      ),
    );

/// The total in large type, and the three figures it comes from.
pw.Widget _totalCard(QuotationDocument doc, DocStrings l) {
  final p = doc.pricing;
  final cross = l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  // QA-08: shared only over the travellers who are charged; infants
  // nobody charges are not counted.
  final sharedBy = doc.perPersonCount ?? doc.totalPax;
  final pax = sharedBy <= 0 ? 1 : sharedBy;
  final perPkr = p.netTotalPkr.roundToDouble() / pax;
  final infantsLeftOut =
      doc.perPersonCount != null &&
      doc.infants > 0 &&
      doc.perPersonCount! < doc.totalPax;
  // QA-07: the by-age prices are before any discount, so what is left
  // for the other services is the price BEFORE discount less them.
  // The discount and the total follow in the right-hand column.
  final byAgeSum = doc.byAge.fold<double>(0, (s, a) => s + a.subtotalPkr);
  final otherPkr = p.grossTotalPkr - byAgeSum;
  final faceSar = pkrPricedSar(doc);
  final riyals = p.grossTotalSar - faceSar;
  final rupees = faceSar * p.roe + p.pkrItems;

  pw.Widget line(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: rtl([
        pw.Text(label, style: l.b(9.5, DocPdfColors.onNavyMuted)),
        pw.Text(value, style: l.b(9.5, PdfColors.white, bold: true)),
      ], l),
    ),
  );

  return pw.Container(
    decoration: pw.BoxDecoration(
      gradient: DocPdfColors.navyGradientPremium(),
      borderRadius: pw.BorderRadius.circular(8),
    ),
    padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: rtl([
        pw.Expanded(
          flex: 10,
          child: pw.Column(
            crossAxisAlignment: cross,
            children: [
              pw.Text(
                l.pick('Total price', 'کل قیمت'),
                style: l.b(10.5, PdfColors.white, bold: true),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                l.moneyPkr(p.netTotalPkr),
                style: l.b(25, DocPdfColors.gold, bold: true),
              ),
              // Charged by age: each group at its own rate. The total
              // is never divided equally among the travellers.
              if (doc.byAge.isNotEmpty) ...[
                pw.SizedBox(height: 5),
                // QA-11: each group at its own rate; a group whose
                // lines cover different numbers of people prints each
                // part, never an average.
                for (final a in doc.byAge)
                  pw.Text(
                    a.describe(pdfMoney0, cents: pdfMoney),
                    style: l.b(9, PdfColors.white),
                  ),
                // QA-07: never negative, never the discount.
                if (otherPkr >= 0.5)
                  pw.Text(
                    'Other services and charges: PKR '
                    '${pdfMoney0(otherPkr)}',
                    style: l.b(9, PdfColors.white),
                  ),
              ] else if (pax > 1) ...[
                pw.SizedBox(height: 4),
                pw.Text(
                  l.urdu
                      ? l.seq([l.moneyPkr(perPkr), l.perPerson])
                      : 'PKR ${pdfMoney0(perPkr)} per person · $pax travellers'
                            '${infantsLeftOut ? ' (infants not counted)' : ''}',
                  style: l.b(9.5, PdfColors.white),
                ),
              ],
            ],
          ),
        ),
        pw.SizedBox(width: 18),
        pw.Expanded(
          flex: 11,
          child: pw.Column(
            crossAxisAlignment: cross,
            children: [
              if (riyals > 0.005) ...[
                line(
                  l.pick('Price in Saudi Riyal', 'قیمت ریال میں'),
                  l.moneySar(riyals),
                ),
                line(
                  l.pick('Exchange rate', 'ایکسچینج ریٹ'),
                  l.pick(
                    '1 SAR = PKR ${pdfMoney(p.roe)}',
                    '1 ریال = ${pdfMoney(p.roe)} روپے',
                  ),
                ),
              ],
              if (riyals > 0.005 && rupees > 0.5)
                line(
                  l.pick('Priced in rupees', 'روپے والی سروسز'),
                  l.moneyPkr(rupees),
                ),
              if (p.discountPkr > 0) ...[
                line(
                  l.pick('Price before discount', 'رعایت سے پہلے'),
                  l.moneyPkr(p.grossTotalPkr),
                ),
                line(l.discount, l.seq(['-', l.moneyPkr(p.discountPkr)])),
              ],
              if (p.totalReceivedPkr > 0) ...[
                line(l.totalReceived, l.moneyPkr(p.totalReceivedPkr)),
                line(l.remainingBalance, l.moneyPkr(p.remainingPkr)),
              ],
              pw.SizedBox(height: 4),
              pw.Text(
                l.noHiddenCharges,
                textAlign: blockAlign(l),
                style: l.b(8, DocPdfColors.onNavyMuted),
              ),
            ],
          ),
        ),
      ], l),
    ),
  );
}

pw.Widget _steps(DocStrings l) => pw.Container(
  width: double.infinity,
  decoration: pw.BoxDecoration(
    color: DocPdfColors.paper,
    border: pw.Border.all(color: DocPdfColors.hairline, width: 0.8),
    borderRadius: pw.BorderRadius.circular(6),
  ),
  padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
  child: pw.Column(
    crossAxisAlignment: l.rtl
        ? pw.CrossAxisAlignment.end
        : pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        l.pick('How to book', 'بکنگ کیسے کریں'),
        style: l.b(12, DocPdfColors.navy, bold: true),
      ),
      pw.SizedBox(height: 4),
      for (final step in l.howToPaySteps)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 2),
          child: pw.Text(
            step,
            textAlign: blockAlign(l),
            style: l.b(9.5, DocPdfColors.ink, height: 1.3),
          ),
        ),
    ],
  ),
);

pw.Widget _list(
  String header,
  List<String> items,
  PdfColor mark,
  DocStrings l,
) => pw.Column(
  crossAxisAlignment: l.rtl
      ? pw.CrossAxisAlignment.end
      : pw.CrossAxisAlignment.start,
  children: [
    _heading(header, l),
    for (final item in items)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3.5),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: rtl([
            dotBullet(mark),
            pw.Expanded(
              child: l.para(
                item,
                textAlign: blockAlign(l),
                style: l.b(9.5, DocPdfColors.ink, height: 1.3),
              ),
            ),
          ], l),
        ),
      ),
  ],
);

pw.Widget _numbered(int n, String text, DocStrings l) => pw.Row(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: rtl([
    pw.SizedBox(
      width: 16,
      child: pw.Text(
        l.urdu ? '۔$n' : '$n.',
        style: l.b(9, DocPdfColors.navy, bold: true),
      ),
    ),
    pw.Expanded(
      child: l.para(
        text,
        textAlign: blockAlign(l),
        style: l.b(9, DocPdfColors.ink, height: 1.3),
      ),
    ),
  ], l),
);

/// "Questions? Call or WhatsApp us" with every way to reach the desk.
pw.Widget _help(QuotationDocument doc, DocStrings l) {
  final c = doc.company;
  return pw.Container(
    width: double.infinity,
    decoration: pw.BoxDecoration(
      color: DocPdfColors.goldWash,
      border: pw.Border.all(color: DocPdfColors.gold, width: 0.8),
      borderRadius: pw.BorderRadius.circular(6),
    ),
    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    child: pw.Column(
      crossAxisAlignment: l.rtl
          ? pw.CrossAxisAlignment.end
          : pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          l.helpStrip,
          textAlign: blockAlign(l),
          style: l.b(12, DocPdfColors.navy, bold: true),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          l.contactLine(c.managerPhone, c.supportPhone),
          textAlign: blockAlign(l),
          style: l.b(10.5, DocPdfColors.ink, bold: true),
        ),
        pw.SizedBox(height: 2),
        pw.Text('${c.email} · ${c.website}', style: l.b(9, DocPdfColors.ink)),
      ],
    ),
  );
}

pw.Widget _footer(QuotationDocument doc, DocStrings l, int page, int pages) =>
    pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(_side, 8, _side, 0),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: rtl([
          pw.Text(
            '${doc.company.name} · ${doc.company.address}',
            style: l.b(8.5, DocPdfColors.ink),
          ),
          pw.Text(
            l.urdu
                ? l.seq([
                    _docNo(doc, l),
                    '·',
                    l.pick('', 'صفحہ'),
                    '$page/$pages',
                  ])
                : '${_docNo(doc, l)} · Page $page of $pages',
            style: l.b(8.5, DocPdfColors.ink),
          ),
        ], l),
      ),
    );
