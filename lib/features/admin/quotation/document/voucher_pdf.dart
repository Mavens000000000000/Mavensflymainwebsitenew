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
///
/// The pages flow: whatever a voucher holds is printed, however many hotels
/// or rides a group has.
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

/// The band over the pages. The builder's numberless preview says PREVIEW —
/// NOT ISSUED (Console UX Phase 1, item 17), a sample says that it is one. A
/// voucher with its number carries none: it is the real paper.
pw.Widget _voucherBand(VoucherDocument doc, DocStrings l) =>
    doc.isPreview ? previewBanner(l) : sampleBanner(l, show: doc.isSample);

// ---------------------------------------------------------------------------
// The pages of both shells.
// ---------------------------------------------------------------------------

/// Sets [doc] on as many pages as it needs. (On a page of its own fixed size
/// a list that outgrew it was not printed at all, nor the footer under it.)
///
/// [top] heads every page, by its number; [opening] stands under it on the
/// first; [heading] opens a section. [side] stays free beside the words,
/// [gap] between two sections, [foot] over the footer.
pw.Document _flowingVoucher(
  VoucherDocument doc,
  DocStrings l, {
  required bool dense,
  double margin = 0,
  double side = 0,
  required double gap,
  required double foot,
  required List<pw.Widget> Function(int page) top,
  required List<pw.Widget> opening,
  required List<pw.Widget> Function(DocumentSection s) heading,
}) {
  const format = PdfPageFormat.a4;
  final cross = l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  pw.Widget column(List<pw.Widget> pieces) =>
      pw.Column(crossAxisAlignment: cross, children: pieces);
  List<pw.Widget> inset(List<pw.Widget> pieces) => [
    for (final piece in pieces)
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(horizontal: side),
        child: piece,
      ),
  ];
  pw.Widget header(int page) => column([
    ...top(page),
    if (page > 1) ...inset([_whoseVoucher(doc, l, dense: dense)]),
  ]);
  pw.Widget footer(int page, int pages) =>
      column([pw.SizedBox(height: foot), _voucherFooter(doc, l, page, pages)]);

  final pdf = pw.Document(
    title: 'Voucher ${doc.voucherNo}',
    author: doc.company.name,
  );
  pdf.addPage(
    pw.MultiPage(
      maxPages: 10000,
      pageFormat: format,
      margin: pw.EdgeInsets.all(margin),
      crossAxisAlignment: cross,
      header: (page) => header(page.pageNumber),
      footer: (page) => footer(page.pageNumber, page.pagesCount),
      build: (page) {
        double height(List<pw.Widget> pieces) => pw.Widget.measure(
          column(pieces),
          context: page,
          constraints: pw.BoxConstraints(maxWidth: format.width - 2 * margin),
        ).y;
        // What a page after the first holds, a point to spare.
        final room =
            format.height - 2 * margin - height([header(2), footer(2, 2)]) - 1;

        List<pw.Widget> section(DocumentSection s) {
          List<pw.Widget> pieces(Iterable<DocumentLine> lines) => inset([
            ...heading(s),
            ...serviceTableParts(
              DocumentSection(
                number: s.number,
                kicker: s.kicker,
                title: s.title,
                columns: s.columns,
                lines: lines.toList(),
                footnotes: s.footnotes,
              ),
              l,
              dense: dense,
              priceFree: true,
              headOnEveryPage: true,
            ),
          ]);
          double tall(Iterable<DocumentLine> lines) => height(pieces(lines));

          final lines = [
            for (final line in s.lines)
              if (tall([line]) <= room)
                line
              else
                ..._cut(line, (part) => tall([part]) <= format.height / 3),
          ];
          // A hotel or a ride is never cut in two by the end of a page. A
          // list of up to half a sheet stands whole on one; a longer one
          // begins where its first two lines find room.
          return tall(lines) <= format.height / 2
              ? [pw.Inseparable(child: column(pieces(lines)))]
              : [pw.NewPage(freeSpace: tall(lines.take(2))), ...pieces(lines)];
        }

        return [
          ...inset(opening),
          for (final (i, s) in doc.sections.indexed) ...[
            if (i > 0) pw.SizedBox(height: gap),
            ...section(s),
          ],
        ];
      },
    ),
  );
  return pdf;
}

/// A line with more words than a page holds, as lines that go on one under
/// the other. (A page cannot cut a line of a table: it would ask for a new
/// page for ever, and the browser with it.)
List<DocumentLine> _cut(
  DocumentLine line,
  bool Function(DocumentLine part) fits,
) {
  if (line.columns.isNotEmpty &&
      !fits(DocumentLine(title: '', columns: line.columns))) {
    // Words without end in a narrow column are read under the name instead.
    final detail = [line.detail, ...line.columns].join(' · ');
    return _cut(
      DocumentLine(title: line.title, subtitle: line.subtitle, detail: detail),
      fits,
    );
  }
  final words = [
    for (final (i, text) in [line.title, line.subtitle, line.detail].indexed)
      for (final m in RegExp(r'\S{1,100}\s*').allMatches(text)) (i, m[0]!),
  ];
  DocumentLine part(int from, int to) {
    String said(int place) => [
      for (final (i, word) in words.sublist(from, to))
        if (i == place) word,
    ].join().trimRight();
    return DocumentLine(
      title: said(0),
      subtitle: said(1),
      detail: said(2),
      columns: from == 0 ? line.columns : const [],
    );
  }

  final parts = <DocumentLine>[];
  for (var from = 0; from < words.length;) {
    // As many words as fit, and one at least.
    var to = from + 1;
    for (var most = words.length; to < most;) {
      final half = (to + most + 1) ~/ 2;
      if (fits(part(from, half))) {
        to = half;
      } else {
        most = half - 1;
      }
    }
    parts.add(part(from, to));
    from = to;
  }
  return parts;
}

/// The name of the customer. Its box in the console has no end; a page has,
/// so a whole list pasted into it is cut after [most] letters.
String _customer(VoucherDocument doc, int most) {
  final letters = doc.customer.runes;
  return letters.length <= most
      ? doc.customer
      : '${String.fromCharCodes(letters.take(most))}...';
}

/// Over every page after the first: a page that comes loose from the others
/// still says whose voucher it is.
pw.Widget _whoseVoucher(
  VoucherDocument doc,
  DocStrings l, {
  required bool dense,
}) {
  final type = dense ? l.s : l.h;
  pw.Widget pair(pw.Widget over, String under, pw.CrossAxisAlignment side) =>
      pw.Column(
        crossAxisAlignment: side,
        children: [
          over,
          pw.SizedBox(height: 2),
          pw.Text(
            under,
            textAlign: blockAlign(l),
            style: type(8, DocPdfColors.muted),
          ),
        ],
      );
  final near = l.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;
  final far = l.rtl ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.end;
  final name = type(10, DocPdfColors.navy, bold: true);
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 9),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: rtl([
        pw.Expanded(
          child: pair(
            l.para(_customer(doc, 90), textAlign: blockAlign(l), style: name),
            _paxLine(doc, l),
            near,
          ),
        ),
        pw.SizedBox(width: 12),
        if (doc.voucherNo.trim().isNotEmpty)
          pair(pw.Text(doc.voucherNo, style: name), l.voucherNo, far),
      ], l),
    ),
  );
}

// ---------------------------------------------------------------------------
// Premium shell: navy band header + numbered sections, no amounts.
// ---------------------------------------------------------------------------

pw.Document _premiumVoucher(VoucherDocument doc) {
  final L = DocStrings(doc.language);
  return _flowingVoucher(
    doc,
    L,
    dense: false,
    side: 20,
    gap: 10,
    foot: 12,
    top: (page) => [
      _voucherBand(doc, L),
      if (page == 1)
        premiumHeaderBand(
          doc.company,
          L.voucherTitle(doc.scope),
          L.voucherWord,
          L,
        ),
      goldHairline(),
    ],
    opening: [
      pw.SizedBox(height: 14),
      docMetaStrip([
        DocMeta(L.voucherNo, doc.voucherNo),
        DocMeta(L.scope, L.voucherScopeLabel(doc.scope)),
        DocMeta(L.dateOfIssue, L.dateFmt(doc.generatedDate)),
        DocMeta(L.preparedFor, _customer(doc, 400)),
      ], L),
      pw.SizedBox(height: 10),
      pw.Text(
        _paxLine(doc, L),
        textAlign: blockAlign(L),
        style: L.h(8.5, DocPdfColors.muted),
      ),
      pw.SizedBox(height: 12),
    ],
    heading: (s) => _premiumHeading(s, L),
  );
}

List<pw.Widget> _premiumHeading(DocumentSection s, DocStrings l) => [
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
];

String _paxLine(VoucherDocument doc, DocStrings l) {
  final dates = doc.takeOff != null && doc.returnDate != null
      ? l.dateRange(doc.takeOff, doc.returnDate)
      : l.dateFmt(doc.takeOff ?? doc.returnDate);
  return l.seq([l.paxBadge(doc.adults, doc.children, doc.infants), '·', dates]);
}

pw.Widget _voucherFooter(
  VoucherDocument doc,
  DocStrings l,
  int page,
  int pages,
) {
  final c = doc.company;
  final band = pw.Container(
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
  if (pages == 1) return band;
  // Laid over the band, which stays as high as it is: how many pages there
  // are is only known when the last one is set.
  return pw.Stack(
    children: [
      band,
      pw.Positioned(
        top: 10,
        left: l.rtl ? 16 : null,
        right: l.rtl ? null : 16,
        child: pw.Text(
          l.pageXofY(page, pages),
          style: l.h(7.5, PdfColors.white, bold: true),
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Simple shell: dense tables, no amounts.
// ---------------------------------------------------------------------------

pw.Document _simpleVoucher(VoucherDocument doc) {
  final L = DocStrings(doc.language);
  final cross = L.rtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start;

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

  return _flowingVoucher(
    doc,
    L,
    dense: true,
    margin: 18,
    gap: 6,
    foot: 6,
    top: (_) => [_voucherBand(doc, L)],
    opening: [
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
                    child: metaCell(L.scope, L.voucherScopeLabel(doc.scope)),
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
              L.pick(
                'Customer: ${_customer(doc, 400)}',
                'کسٹمر: ${_customer(doc, 400)}',
              ),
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
    ],
    heading: (s) => [navyBar(L.rsAuto(s.title), L)],
  );
}
