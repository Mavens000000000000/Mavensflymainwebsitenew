/// Voucher renderer - PRICE-FREE by construction.
///
/// Renders in BOTH theme shells (navy-band premium style / dense simple
/// style) but NEVER prints an amount column, a rate, or a subtotal:
/// [VoucherDocument.issue] already throws [StateError] if any amount is
/// present, and this renderer additionally never reads the amount fields
/// (tables are built with `priceFree: true`), so even a hand-built
/// document cannot leak prices into a voucher.
///
/// Bilingual: [DocStrings] + RTL mirroring, same as the quotations.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'document_models.dart';
import 'document_pdf_theme.dart';
import 'document_strings.dart';

/// Builds the voucher [pw.Document] in the document's own theme (sync).
pw.Document buildVoucherDocument(VoucherDocument doc) {
  switch (doc.theme) {
    case DocumentTheme.premium:
      return _premiumVoucher(doc);
    case DocumentTheme.simple:
      return _simpleVoucher(doc);
  }
}

/// Renders the voucher PDF bytes.
Future<Uint8List> buildVoucherPdf(VoucherDocument doc) =>
    buildVoucherDocument(doc).save();

/// The band a voucher page carries. A not-yet-issued voucher (the
/// builder's numberless preview) says PREVIEW — NOT ISSUED; a
/// numbered voucher rendered locally (test samples) keeps the
/// SAMPLE band. Issued vouchers are rendered by the server and
/// never reach this code (Console UX Phase 1, item 17).
pw.Widget _voucherBand(VoucherDocument doc, DocStrings l) =>
    doc.isPreview ? previewBanner(l) : sampleBanner(l);

// ---------------------------------------------------------------------------
// Premium shell: navy band header + numbered sections, no amounts.
// ---------------------------------------------------------------------------

pw.Document _premiumVoucher(VoucherDocument doc) {
  final L = DocStrings(doc.language);
  final cross = L.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  final pdf = pw.Document(
    title: 'Voucher ${doc.voucherNo}',
    author: doc.company.name,
  );

  // Urdu: 2 sections on page 1 (taller Naskh metrics overflow with 3 —
  // the pdf package silently blanks on overflow).
  final page1Count = L.rtl ? 2 : 3;
  final first = doc.sections.take(page1Count).toList();
  final rest = doc.sections.skip(page1Count).toList();

  pw.Widget body(List<DocumentSection> sections, {bool isFirst = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(20, 14, 20, 12),
        child: pw.Column(
          crossAxisAlignment: cross,
          children: [
            if (isFirst) ...[
              docMetaStrip([
                DocMeta(L.voucherNo, doc.voucherNo),
                DocMeta(L.scope, L.voucherScopeLabel(doc.scope)),
                DocMeta(L.dateOfIssue, L.dateFmt(doc.generatedDate)),
                DocMeta(L.preparedFor, doc.customer),
              ], L),
              pw.SizedBox(height: 10),
              pw.Text(
                _paxLine(doc, L),
                textAlign: blockAlign(L),
                style: L.h(8.5, DocPdfColors.muted),
              ),
              pw.SizedBox(height: 12),
            ],
            for (final s in sections) _voucherSectionBlock(s, L),
          ],
        ),
      );

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Column(
        crossAxisAlignment: cross,
        children: [
          _voucherBand(doc, L),
          premiumHeaderBand(
            doc.company,
            L.voucherTitle(doc.scope),
            L.voucherWord,
            L,
          ),
          goldHairline(),
          body(first, isFirst: true),
          pw.Spacer(),
          _voucherFooter(doc, L),
        ],
      ),
    ),
  );

  if (rest.isNotEmpty) {
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Column(
          crossAxisAlignment: cross,
          children: [
            _voucherBand(doc, L),
            goldHairline(),
            body(rest),
            pw.Spacer(),
            _voucherFooter(doc, L),
          ],
        ),
      ),
    );
  }

  return pdf;
}

pw.Widget _voucherSectionBlock(DocumentSection s, DocStrings l) {
  return pw.Column(
    crossAxisAlignment: l.rtl
        ? pw.CrossAxisAlignment.end
        : pw.CrossAxisAlignment.start,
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
              pw.Text(
                l.kicker(s.kicker),
                textAlign: blockAlign(l),
                style: l.h(7, DocPdfColors.muted, bold: true, ls: 2.2),
              ),
              pw.Text(
                l.rsAuto(s.title),
                textAlign: blockAlign(l),
                style: l.t(15, DocPdfColors.navy, bold: true),
              ),
            ],
          ),
        ], l),
      ),
      pw.SizedBox(height: 6),
      // priceFree: no RATE / AMOUNT columns, no subtotal row - by design.
      serviceTable(s, l, priceFree: true),
      pw.SizedBox(height: 10),
    ],
  );
}

String _paxLine(VoucherDocument doc, DocStrings l) {
  final dates = doc.takeOff != null && doc.returnDate != null
      ? l.dateRange(doc.takeOff, doc.returnDate)
      : l.dateFmt(doc.takeOff ?? doc.returnDate);
  return l.seq([l.paxBadge(doc.adults, doc.children, doc.infants), '·', dates]);
}

pw.Widget _voucherFooter(VoucherDocument doc, DocStrings l) {
  final c = doc.company;
  return pw.Container(
    width: double.infinity,
    decoration: pw.BoxDecoration(gradient: DocPdfColors.navyGradientPremium()),
    padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: pw.Column(
      crossAxisAlignment: l.rtl
          ? pw.CrossAxisAlignment.end
          : pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '${c.name} · ${c.address}',
          textAlign: blockAlign(l),
          style: l.h(7.5, PdfColors.white, bold: true),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          l.urdu
              ? l.seq([
                  l.voucherPriceFreeNote,
                  l.voucherNo,
                  // The number, then the full stop at its left.
                  l.seq([doc.voucherNo, '۔'], gap: ''),
                ])
              : '${l.voucherPriceFreeNote} Voucher ${doc.voucherNo}.',
          textAlign: blockAlign(l),
          style: l.h(7, DocPdfColors.onNavyMuted),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Simple shell: dense tables, no amounts.
// ---------------------------------------------------------------------------

pw.Document _simpleVoucher(VoucherDocument doc) {
  final L = DocStrings(doc.language);
  final cross = L.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  final pdf = pw.Document(
    title: 'Voucher ${doc.voucherNo}',
    author: doc.company.name,
  );

  pw.Widget metaCell(String label, String value) => pw.Column(
    crossAxisAlignment: cross,
    children: [
      pw.Text(
        L.urdu ? label : label.toUpperCase(),
        textAlign: blockAlign(L),
        style: L.s(6, DocPdfColors.muted, bold: true, ls: 0.8),
      ),
      // The preparer's name may be typed in Urdu and run over two
      // lines in its 120 pt cell: para keeps the first words first.
      L.para(
        value,
        textAlign: blockAlign(L),
        style: L.s(7.5, DocPdfColors.navy, bold: true),
      ),
    ],
  );

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(18),
      build: (_) => pw.Column(
        crossAxisAlignment: cross,
        children: [
          _voucherBand(doc, L),
          pw.SizedBox(height: 6),
          pw.Row(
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
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: pw.Center(
                    child: pw.Text(
                      L.voucherTitle(doc.scope),
                      textAlign: pw.TextAlign.center,
                      style: L.barT(9.5, PdfColors.white),
                    ),
                  ),
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Column(
                crossAxisAlignment: cross,
                children: [
                  pw.Row(
                    children: rtl([
                      pw.SizedBox(
                        width: 96,
                        child: metaCell(
                          L.scope,
                          L.voucherScopeLabel(doc.scope),
                        ),
                      ),
                      pw.SizedBox(
                        width: 120,
                        child: metaCell(L.voucherNo, doc.voucherNo),
                      ),
                    ], L),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Row(
                    children: rtl([
                      pw.SizedBox(
                        width: 96,
                        child: metaCell(L.date, L.dateFmt(doc.generatedDate)),
                      ),
                      pw.SizedBox(
                        width: 120,
                        child: metaCell(L.preparedBy, doc.preparedBy),
                      ),
                    ], L),
                  ),
                ],
              ),
            ], L),
          ),
          pw.SizedBox(height: 7),
          navyBar(L.customerTripDetails, L),
          pw.Container(
            width: double.infinity,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: DocPdfColors.hairline, width: 0.5),
            ),
            padding: const pw.EdgeInsets.all(6),
            child: pw.Column(
              crossAxisAlignment: cross,
              children: [
                pw.Text(
                  L.pick('Customer: ${doc.customer}', 'کسٹمر: ${doc.customer}'),
                  textAlign: blockAlign(L),
                  style: L.s(7.5, DocPdfColors.ink, bold: true),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  _paxLine(doc, L),
                  textAlign: blockAlign(L),
                  style: L.s(7.2, DocPdfColors.muted),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 7),
          for (final s in doc.sections) ...[
            navyBar(L.rsAuto(s.title), L),
            serviceTable(s, L, dense: true, priceFree: true),
            pw.SizedBox(height: 6),
          ],
          pw.Spacer(),
          _voucherFooter(doc, L),
        ],
      ),
    ),
  );

  return pdf;
}
