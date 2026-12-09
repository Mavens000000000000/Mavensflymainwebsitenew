/// PREMIUM theme quotation renderer - mirrors the owner's real 4-page
/// navy+gold sample (MFLY-UMR-2026-0312): navy header band, gold hairline,
/// meta strip, journey hero, numbered sections 01-04 with tables + gold
/// subtotal pills, navy investment card, payment schedule, included /
/// excluded, numbered terms, back cover with QR placeholder.
///
/// Bilingual: every string goes through [DocStrings]; Urdu renders with
/// Noto Naskh Arabic (shaped) and mirrored RTL layout. Client-understanding
/// fixes: plain-language "what you pay" box, 3-step how-to-pay, help strip,
/// jargon removed (B2C/ROE/PAX as bare codes).
///
/// Palette: #0F2547 navy / #C9A961 gold (the Sheets system's REAL colours).
/// A4. The QR is an empty framed box labelled "WhatsApp QR" - the real QR
/// is generated server-side; no QR payload is ever invented here.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'document_models.dart';
import 'document_pdf_theme.dart';
import 'document_strings.dart';

/// Builds the premium [pw.Document] (sync - lets tests count pages).
pw.Document buildPremiumQuotationDocument(QuotationDocument doc) {
  final L = DocStrings(doc.language);
  final title = splitDocTitle(doc.documentTitle, L);
  final title1 = L.rs(title[0]);
  final title2 = L.rs(title[1]);
  final pdf = pw.Document(
    title: 'Quotation ${doc.quotationNo}',
    author: doc.company.name,
  );
  final cross = L.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;

  /// Sections on page 1: Urdu needs 2 (taller Naskh metrics), English fits 3.
  /// The pdf package silently blanks a pw.Page whose Column overflows —
  /// never pack more than fits (verified by render proof).
  final page1Count = L.rtl ? 2 : 3;

  // ---- Page 1: cover + journey + first sections -------------------------
  pdf.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.Column(
      crossAxisAlignment: cross,
      children: [
        sampleBanner(L, show: doc.isSample),
        premiumHeaderBand(doc.company, title1, title2, L),
        goldHairline(),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: pw.Column(
            crossAxisAlignment: cross,
            children: [
              docMetaStrip([
                DocMeta(L.quotationNo, _docNo(doc, L)),
                DocMeta(L.dateOfIssue, L.dateFmt(doc.generatedDate)),
                DocMeta(L.validUntil, L.dateFmt(doc.validUntil)),
                DocMeta(L.preparedFor, doc.customer,
                    L.clientTypeLine(doc.clientType)),
              ], L),
              pw.SizedBox(height: 16),
              _journeyHero(doc, L),
              pw.SizedBox(height: 12),
              for (final s in doc.sections.take(page1Count)) _sectionBlock(s, L),
            ],
          ),
        ),
        pw.Spacer(),
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: footerContinued(doc.quotationNo, L),
        ),
      ],
    ),
  ));

  // ---- Page 2: remaining sections -----------------------------------------
  final rest = doc.sections.skip(page1Count).toList();
  if (rest.isNotEmpty) {
    pdf.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Column(
        crossAxisAlignment: cross,
        children: [
          sampleBanner(L, show: doc.isSample),
          _pageMiniHeader(doc, L.pageContinued, L),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: pw.Column(
              crossAxisAlignment: cross,
              children: [
                for (final s in rest) _sectionBlock(s, L),
              ],
            ),
          ),
          pw.Spacer(),
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 12),
            child: footerContinued(doc.quotationNo, L),
          ),
        ],
      ),
    ));
  }

  // ---- Page 3: investment, payments, how-to-pay -------------------------
  // Urdu splits included/excluded + terms onto page 4 (taller Naskh metrics
  // overflow a single page — the pdf package silently blanks on overflow).
  pdf.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.Column(
      crossAxisAlignment: cross,
      children: [
        sampleBanner(L, show: doc.isSample),
        _pageMiniHeader(doc, L.investmentTitle, L),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: pw.Column(
            crossAxisAlignment: cross,
            children: [
              _investmentCard(doc, L),
              pw.SizedBox(height: 14),
              pw.Text(L.paymentSchedule,
                  textAlign: blockAlign(L),
                  style: L.h(8, DocPdfColors.navy, bold: true, ls: 2)),
              pw.SizedBox(height: 6),
              _paymentSchedule(doc, L),
              pw.SizedBox(height: 10),
              _howToPay(L),
              if (!L.rtl) ...[
                pw.SizedBox(height: 14),
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                        child: _checkList(L.whatsIncluded, doc.included,
                            DocPdfColors.gold, L)),
                    pw.SizedBox(width: 18),
                    pw.Expanded(
                        child: _checkList(L.notIncluded, doc.excluded,
                            DocPdfColors.muted, L)),
                  ],
                ),
                pw.SizedBox(height: 14),
                pw.Text(L.termsTitle,
                    textAlign: blockAlign(L),
                    style: L.h(8, DocPdfColors.navy, bold: true, ls: 2)),
                pw.SizedBox(height: 6),
                _termsTwoCol(doc.terms, L),
              ],
            ],
          ),
        ),
        pw.Spacer(),
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: footerContinued(doc.quotationNo, L),
        ),
      ],
    ),
  ));

  // ---- Page 4 (Urdu only): included/excluded + terms --------------------
  if (L.rtl) {
    pdf.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Column(
        crossAxisAlignment: cross,
        children: [
          sampleBanner(L, show: doc.isSample),
          _pageMiniHeader(doc, L.termsTitle, L),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(20, 14, 20, 12),
            child: pw.Column(
              crossAxisAlignment: cross,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: rtl([
                    pw.Expanded(
                        child: _checkList(L.whatsIncluded, doc.included,
                            DocPdfColors.gold, L)),
                    pw.SizedBox(width: 18),
                    pw.Expanded(
                        child: _checkList(L.notIncluded, doc.excluded,
                            DocPdfColors.muted, L)),
                  ], L),
                ),
                pw.SizedBox(height: 16),
                _termsTwoCol(doc.terms, L),
              ],
            ),
          ),
          pw.Spacer(),
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 12),
            child: footerContinued(doc.quotationNo, L),
          ),
        ],
      ),
    ));
  }

  // ---- Page 4: back cover ----------------------------------------------
  // POLISH (2026-10-30): the old layout pinned content top + band bottom,
  // leaving a vast empty middle. The closing moment is now vertically
  // centred so the whitespace is intentional, and "Labbayk" appears once,
  // large, instead of being duplicated in the top row.
  pdf.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.Column(
      crossAxisAlignment: cross,
      children: [
        sampleBanner(L, show: doc.isSample),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(24, 18, 24, 0),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: rtl([
              pw.Column(
                children: [
                  pw.Container(
                    width: 88,
                    height: 88,
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(
                          color: DocPdfColors.gold, width: 1.5),
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Center(
                      child: pw.Text(L.whatsappQr,
                          textAlign: pw.TextAlign.center,
                          style: L.h(7.5, DocPdfColors.muted)),
                    ),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(L.scanWhatsapp,
                      textAlign: pw.TextAlign.center,
                      style: L.h(6.5, DocPdfColors.muted,
                          bold: true, ls: 1.2)),
                ],
              ),
              pw.SizedBox(width: 20),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: cross,
                  children: [
                    pw.Text(L.umrahDesk,
                        textAlign: blockAlign(L),
                        style: L.h(15, DocPdfColors.navy, bold: true)),
                    pw.SizedBox(height: 4),
                    pw.Text(
                        L.urdu
                            ? L.seq([L.preparedBy, L.rsAuto(doc.preparedBy)])
                            : 'PREPARED BY ${doc.preparedBy}',
                        textAlign: blockAlign(L),
                        style: L.h(8, DocPdfColors.muted, bold: true, ls: 1.6)),
                  ],
                ),
              ),
            ], L),
          ),
        ),
        // Centred closing moment — the page's visual anchor.
        pw.Expanded(
          child: pw.Center(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(L.headerKicker,
                    textAlign: pw.TextAlign.center,
                    style: L.h(7.5, DocPdfColors.gold, bold: true, ls: 2)),
                pw.SizedBox(height: 10),
                pw.Text(L.labbayk,
                    textAlign: pw.TextAlign.center,
                    style: L.t(24, DocPdfColors.navy, bold: true)),
                pw.SizedBox(height: 8),
                pw.Text(L.thankYou,
                    textAlign: pw.TextAlign.center,
                    style: L.h(9.5, DocPdfColors.muted, height: 1.4)),
                pw.SizedBox(height: 16),
                pw.Container(
                    width: 72, height: 2, color: DocPdfColors.gold),
              ],
            ),
          ),
        ),
        _helpStrip(doc, L),
        pw.SizedBox(height: 14),
        _backCoverBand(doc, L),
      ],
    ),
  ));

  return pdf;
}

/// Renders the premium quotation PDF bytes.
Future<Uint8List> buildQuotationPdfPremium(QuotationDocument doc) =>
    buildPremiumQuotationDocument(doc).save();

String _docNo(QuotationDocument doc, DocStrings l) =>
    doc.quotationNo.isEmpty ? l.issuedOnSave : doc.quotationNo;

/// Mini page header for continued pages (2-3): navy logo left, quotation
/// reference right, gold hairline beneath — mirrors the real sample.
pw.Widget _pageMiniHeader(QuotationDocument doc, String label, DocStrings l) {
  return pw.Column(
    crossAxisAlignment:
        l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
    children: [
      pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(20, 10, 20, 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: rtl([
            logoNavy(64),
            pw.Text(
                l.urdu
                    ? l.seq([l.quotationNo, _docNo(doc, l), '·', label])
                    : 'QUOTATION ${_docNo(doc, l)} · $label'.toUpperCase(),
                textAlign: blockAlign(l),
                style: l.h(7, DocPdfColors.muted, bold: true, ls: 1.4)),
          ], l),
        ),
      ),
      goldHairline(),
    ],
  );
}

/// Journey hero: eyebrow + serif title + route, pax badge at the far end
/// (vertically centred against the title block — POLISH).
pw.Widget _journeyHero(QuotationDocument doc, DocStrings l) {
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: rtl([
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment:
              l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
          children: [
            pw.Text(l.journeyEyebrow,
                textAlign: blockAlign(l),
                style: l.h(8, DocPdfColors.gold, bold: true, ls: 2.4)),
            pw.SizedBox(height: 4),
            pw.Text(l.rsAuto(doc.journeyTitle),
                textAlign: blockAlign(l),
                style: l.t(22, DocPdfColors.navy, bold: true, height: 1.1)),
            if (doc.journeyRoute.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 4),
                child: pw.Text(l.rsAuto(doc.journeyRoute),
                    textAlign: blockAlign(l),
                    style: l.h(9.5, DocPdfColors.muted)),
              ),
          ],
        ),
      ),
      pw.SizedBox(width: 12),
      // Outlined pill like the real sample (white, navy border + text).
      pw.Container(
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          border: pw.Border.all(color: DocPdfColors.navy, width: 1),
          borderRadius: pw.BorderRadius.circular(10),
        ),
        padding:
            const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: pw.Text(l.paxBadge(doc.adults, doc.children, doc.infants),
            style: l.h(8.5, DocPdfColors.navy, bold: true, ls: 0.8)),
      ),
    ], l),
  );
}

/// Numbered section: "01" + kicker + serif title + table + gold pill.
pw.Widget _sectionBlock(DocumentSection s, DocStrings l) {
  return pw.Column(
    crossAxisAlignment:
        l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: rtl([
          pw.Text(s.number, style: l.t(24, DocPdfColors.gold, bold: true)),
          pw.SizedBox(width: 10),
          pw.Column(
            crossAxisAlignment: l.rtl
                ? pw.CrossAxisAlignment.end
                : pw.CrossAxisAlignment.start,
            children: [
              pw.Text(l.kicker(s.kicker),
                  textAlign: blockAlign(l),
                  style: l.h(7, DocPdfColors.muted, bold: true, ls: 2.2)),
              pw.Text(s.title,
                  textAlign: blockAlign(l),
                  style: l.t(15, DocPdfColors.navy, bold: true)),
            ],
          ),
        ], l),
      ),
      pw.SizedBox(height: 6),
      serviceTable(s, l),
      pw.SizedBox(height: 10),
    ],
  );
}

/// Navy investment card: summary lines + NET, plus a plain-language
/// "what you pay" box (client-understanding fix).
pw.Widget _investmentCard(QuotationDocument doc, DocStrings l) {
  final p = doc.pricing;
  final pax = doc.totalPax == 0 ? 1 : doc.totalPax;
  final perPkr = p.netTotalPkr.roundToDouble() / pax;
  final perSar = netSarDisplay(p) / pax;
  // Sample-faithful split: SAR-priced services vs PKR-priced items.
  // Always sums to the model's grossTotalPkr (see pkrPricedSar).
  final pkrFaceSar = pkrPricedSar(doc);
  final sarInPkr = (p.grossTotalSar - pkrFaceSar) * p.roe;
  final pkrPriced = pkrFaceSar * p.roe + p.pkrItems;
  // Multi-currency step 1 (design 2.8): with dollar or dirham lines, one
  // line per currency in place of the riyal three (at most three, so
  // this fixed page does not grow).
  final currencies = _currencyLines(doc);

  pw.Widget line(String label, String value, {bool strong = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: rtl([
            pw.Text(label,
                textAlign: blockAlign(l),
                style: l.h(8, DocPdfColors.onNavyMuted, height: 1.3)),
            pw.Text(value,
                textAlign: l.rtl ? pw.TextAlign.left : pw.TextAlign.right,
                style: l.h(8.5, PdfColors.white,
                    bold: strong, height: 1.3)),
          ], l),
        ),
      );

  return pw.Container(
    width: double.infinity,
    decoration: pw.BoxDecoration(
      gradient: DocPdfColors.navyGradientPremium(),
      borderRadius: pw.BorderRadius.circular(10),
    ),
    padding: const pw.EdgeInsets.all(18),
    child: pw.Column(
      crossAxisAlignment:
          l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
      children: [
        pw.Text(l.investmentTitle,
            textAlign: blockAlign(l),
            style: l.t(17, PdfColors.white, bold: true, ls: 0.5)),
        pw.SizedBox(height: 10),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: rtl([
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: l.rtl
                    ? pw.CrossAxisAlignment.end
                    : pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(l.investmentSummary,
                      textAlign: blockAlign(l),
                      style: l.h(8, DocPdfColors.gold, bold: true, ls: 1.6)),
                  pw.SizedBox(height: 6),
                  if (currencies == null) ...[
                    line(l.totalServicesSar, l.moneySar(p.grossTotalSar)),
                    line(l.roeLine(p.roe), ''),
                    line(l.sarServicesInPkr, l.moneyPkr(sarInPkr)),
                  ] else
                    for (final c in currencies)
                      line(l.currencyLine(c.code, c.subtotal, c.roe),
                          l.moneyPkr(c.subtotal * c.roe)),
                  line(l.pkrPricedItems, l.moneyPkr(pkrPriced)),
                  line(l.grossTotal, l.moneyPkr(p.grossTotalPkr),
                      strong: true),
                  line(l.discountLine(l.discountTypeLabel(p.discountType)),
                      l.seq(['-', l.moneyPkr(p.discountPkr)])),
                  pw.SizedBox(height: 6),
                  pw.Text(l.netLockedNote,
                      textAlign: blockAlign(l),
                      style: l.h(7, DocPdfColors.onNavyMuted)),
                ],
              ),
            ),
            pw.SizedBox(width: 18),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: l.rtl
                    ? pw.CrossAxisAlignment.end
                    : pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(l.netInvestment,
                      textAlign: blockAlign(l),
                      style: l.h(8, DocPdfColors.gold, bold: true, ls: 2)),
                  pw.SizedBox(height: 4),
                  pw.Text(l.moneyPkr(p.netTotalPkr),
                      textAlign: blockAlign(l),
                      style: l.t(27, DocPdfColors.gold, bold: true)),
                  pw.SizedBox(height: 2),
                  pw.Text(
                      currencies == null
                          ? l.pick(
                              'SAR ${pdfMoney(netSarDisplay(p))} × ${pdfRate(p.roe)}',
                              '${pdfMoney(netSarDisplay(p))} ریال × ${pdfRate(p.roe)}')
                          : l.ratesUsedLine([
                              for (final c in currencies)
                                (code: c.code, roe: c.roe),
                            ]),
                      textAlign: blockAlign(l),
                      style: l.h(9, PdfColors.white)),
                  pw.SizedBox(height: 4),
                  pw.Text(l.noHiddenCharges,
                      textAlign: blockAlign(l),
                      style: l.h(7, DocPdfColors.onNavyMuted)),
                  pw.SizedBox(height: 10),
                  pw.Text(
                      l.seq([
                        l.perTraveller,
                        '·',
                        '$pax',
                        l.pick('travellers', 'مسافر'),
                      ]),
                      textAlign: blockAlign(l),
                      style: l.h(7.5, DocPdfColors.gold, bold: true, ls: 1.4)),
                  pw.SizedBox(height: 3),
                  pw.Text(
                      l.urdu
                          ? l.seq([l.moneyPkr(perPkr), l.perPerson])
                          : 'PKR ${pdfMoney0(perPkr)} / person',
                      textAlign: blockAlign(l),
                      style: l.h(10.5, PdfColors.white, bold: true)),
                  pw.Text(
                      l.urdu
                          ? l.seq([l.moneySar(perSar), l.perPerson])
                          : 'SAR ${pdfMoney(perSar)} / person',
                      textAlign: blockAlign(l),
                      style: l.h(8.5, DocPdfColors.onNavyMuted)),
                ],
              ),
            ),
          ], l),
        ),
        // Plain-language summary box (client-understanding fix).
        pw.SizedBox(height: 12),
        pw.Container(
          width: double.infinity,
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          padding:
              const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: pw.Text(
              l.whatYouPay(l.moneyPkr(p.netTotalPkr),
                  l.moneyPkr(p.totalReceivedPkr), l.moneyPkr(p.remainingPkr)),
              textAlign: blockAlign(l),
              style: l.h(9, DocPdfColors.navy, bold: true, height: 1.4)),
        ),
      ],
    ),
  );
}

/// The currency lines of a quotation with dollar or dirham lines
/// (design 2.8): SAR, USD, AED, each with a subtotal above 0, with its
/// rate. The riyal subtotal is the card's own split (gross riyals less
/// the rupee-priced lines). Null for a riyal and rupee quotation, whose
/// card is exactly as before.
List<({String code, double subtotal, double roe})>? _currencyLines(
    QuotationDocument doc) {
  final p = doc.pricing;
  if (p.otherCurrencies.isEmpty) return null;
  final riyals = p.grossTotalSar - pkrPricedSar(doc);
  return [
    // Rounding noise of the split is not a riyal line: the line prints
    // its subtotal to 2 decimals.
    if ((riyals * 100).round() > 0)
      (code: 'SAR', subtotal: riyals, roe: p.roe),
    for (final c in p.otherCurrencies)
      if (c.subtotal > 0) (code: c.code, subtotal: c.subtotal, roe: c.roe),
  ];
}

pw.Widget _pill(String label, bool navyFilled, DocStrings l) => pw.Container(
      decoration: pw.BoxDecoration(
        color: navyFilled ? DocPdfColors.navy : DocPdfColors.gold,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      child: pw.Text(label,
          style: l.h(7, navyFilled ? PdfColors.white : DocPdfColors.navy,
              bold: true, ls: 1)),
    );

/// Two payment cards: ADVANCE (PENDING) / BALANCE DUE.
pw.Widget _paymentSchedule(QuotationDocument doc, DocStrings l) {
  final p = doc.pricing;
  final received = p.totalReceivedPkr;
  final remaining = p.remainingPkr;

  pw.Widget card(
      String title, String sub, String amount, String pill, bool pillNavy) {
    return pw.Expanded(
      child: pw.Container(
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          border: pw.Border.all(color: DocPdfColors.hairline, width: 1),
          borderRadius: pw.BorderRadius.circular(8),
        ),
        padding: const pw.EdgeInsets.all(12),
        child: pw.Column(
          crossAxisAlignment:
              l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: rtl([
                pw.Text(title,
                    textAlign: blockAlign(l),
                    style: l.h(9, DocPdfColors.navy, bold: true, ls: 0.6)),
                _pill(pill, pillNavy, l),
              ], l),
            ),
            pw.SizedBox(height: 3),
            pw.Text(sub,
                textAlign: blockAlign(l),
                style: l.h(7.5, DocPdfColors.muted)),
            pw.SizedBox(height: 7),
            pw.Text(amount,
                textAlign: blockAlign(l),
                style: l.h(13, DocPdfColors.navy, bold: true)),
          ],
        ),
      ),
    );
  }

  return pw.Row(
    children: rtl([
      card(
          l.advancePayment,
          l.payableToConfirm,
          l.moneyPkr(received),
          remaining <= 0 ? l.paid : l.pending,
          remaining <= 0),
      pw.SizedBox(width: 10),
      card(l.balanceDue, l.beforeTicketing,
          l.moneyPkr(remaining), remaining <= 0 ? l.settled : l.due, true),
    ], l),
  );
}

/// 3 simple steps (client-understanding fix).
pw.Widget _howToPay(DocStrings l) {
  return pw.Container(
    width: double.infinity,
    decoration: pw.BoxDecoration(
      color: DocPdfColors.paper,
      border: pw.Border.all(color: DocPdfColors.hairline, width: 1),
      borderRadius: pw.BorderRadius.circular(8),
    ),
    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    child: pw.Column(
      crossAxisAlignment:
          l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
      children: [
        pw.Text(l.howToPay,
            textAlign: blockAlign(l),
            style: l.h(8, DocPdfColors.navy, bold: true, ls: 1.4)),
        pw.SizedBox(height: 5),
        for (final step in l.howToPaySteps)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Text(step,
                textAlign: blockAlign(l),
                style: l.h(8, DocPdfColors.ink, height: 1.35)),
          ),
      ],
    ),
  );
}

/// Gold-dot / muted-dot two-column list (bullets are drawn — the • glyph
/// is not in the built-in fonts).
pw.Widget _checkList(
    String header, List<String> items, PdfColor mark, DocStrings l) {
  return pw.Column(
    crossAxisAlignment:
        l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
    children: [
      pw.Text(header,
          textAlign: blockAlign(l),
          style: l.h(8, DocPdfColors.navy, bold: true, ls: 1.6)),
      pw.SizedBox(height: 6),
      for (final item in items)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: rtl([
              dotBullet(mark),
              pw.Expanded(
                  child: l.para(item,
                      textAlign: blockAlign(l),
                      style: l.h(8, DocPdfColors.ink, height: 1.35))),
            ], l),
          ),
        ),
    ],
  );
}

/// Numbered terms in two columns.
pw.Widget _termsTwoCol(List<String> terms, DocStrings l) {
  if (terms.isEmpty) return pw.SizedBox();
  final mid = (terms.length / 2).ceil();
  pw.Widget col(List<String> slice, int start) => pw.Expanded(
        child: pw.Column(
          crossAxisAlignment:
              l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < slice.length; i++)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 5),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: rtl([
                    // Urdu is written in drawing order here: the full
                    // stop sits LEFT of the number, so a reader coming
                    // from the right meets "1" first, then "۔" (as in
                    // the how-to-pay steps).
                    pw.Text(l.urdu ? '۔${start + i + 1}' : '${start + i + 1}.',
                        style: l.h(8, DocPdfColors.navy, bold: true)),
                    pw.SizedBox(width: 5),
                    pw.Expanded(
                        child: l.para(slice[i],
                            textAlign: blockAlign(l),
                            style: l.h(8, DocPdfColors.ink, height: 1.35))),
                  ], l),
                ),
              ),
          ],
        ),
      );
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: rtl([
      col(terms.sublist(0, mid), 0),
      pw.SizedBox(width: 18),
      col(terms.sublist(mid), mid),
    ], l),
  );
}

/// "Questions? Call or WhatsApp us" help strip (client-understanding fix).
pw.Widget _helpStrip(QuotationDocument doc, DocStrings l) {
  final c = doc.company;
  return pw.Padding(
    padding: const pw.EdgeInsets.fromLTRB(24, 0, 24, 8),
    child: pw.Container(
      width: double.infinity,
      decoration: pw.BoxDecoration(
        color: DocPdfColors.goldWash,
        border: pw.Border.all(color: DocPdfColors.gold, width: 1),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: pw.Column(
        crossAxisAlignment:
            l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
        children: [
          pw.Text(l.helpStrip,
              textAlign: blockAlign(l),
              style: l.h(9, DocPdfColors.navy, bold: true)),
          pw.SizedBox(height: 3),
          pw.Text(l.contactLine(c.managerPhone, c.supportPhone),
              textAlign: blockAlign(l),
              style: l.h(9, DocPdfColors.ink, bold: true)),
        ],
      ),
    ),
  );
}

/// Back-cover navy band: logo, services, contacts, generation line.
pw.Widget _backCoverBand(QuotationDocument doc, DocStrings l) {
  final c = doc.company;
  return pw.Container(
    width: double.infinity,
    decoration: pw.BoxDecoration(
      gradient: DocPdfColors.navyGradientPremium(),
    ),
    padding: const pw.EdgeInsets.all(20),
    child: pw.Column(
      crossAxisAlignment:
          l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: rtl([
            pw.Column(
              crossAxisAlignment: l.rtl
                  ? pw.CrossAxisAlignment.end
                  : pw.CrossAxisAlignment.start,
              children: [
                logoWhite(84),
                pw.SizedBox(height: 4),
                pw.Text(l.headerKicker,
                    textAlign: blockAlign(l),
                    style: l.h(7.5, DocPdfColors.gold, bold: true, ls: 1.2)),
              ],
            ),
            pw.Column(
              crossAxisAlignment: l.rtl
                  ? pw.CrossAxisAlignment.start
                  : pw.CrossAxisAlignment.end,
              children: [
                pw.Text(c.website,
                    textAlign: blockAlign(l),
                    style: l.h(7.5, PdfColors.white)),
                pw.Text(c.email,
                    textAlign: blockAlign(l),
                    style: l.h(7.5, PdfColors.white)),
                pw.Text(l.contactLine(c.managerPhone, c.supportPhone),
                    textAlign: blockAlign(l),
                    style: l.h(7.5, PdfColors.white)),
                pw.Text(c.address,
                    textAlign: blockAlign(l),
                    style: l.h(7.5, DocPdfColors.onNavyMuted)),
              ],
            ),
          ], l),
        ),
        pw.SizedBox(height: 10),
        pw.Divider(color: DocPdfColors.gold, thickness: 0.75),
        pw.SizedBox(height: 8),
        pw.Text(
            l.urdu
                ? l.seq([
                    l.preparedBy,
                    l.rsAuto(doc.preparedBy),
                    '·',
                    l.dateFmt(doc.generatedDate),
                    '·',
                    l.quotationNo,
                    _docNo(doc, l),
                  ])
                : 'Prepared by ${doc.preparedBy} · Generated ${l.dateFmt(doc.generatedDate)} · ${l.quotationNo} ${_docNo(doc, l)}',
            textAlign: blockAlign(l),
            style: l.h(7, DocPdfColors.onNavyMuted)),
      ],
    ),
  );
}
