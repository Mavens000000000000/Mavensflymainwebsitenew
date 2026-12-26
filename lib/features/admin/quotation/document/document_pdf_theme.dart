/// Shared visual tokens, fonts, formatting helpers and section widgets for
/// the MavensFLY quotation / voucher PDF renderers (Phase 6, fixed).
///
/// Everything here is forensically mirrored from the owner's two real PDFs:
/// - 0312 premium (4 pages): navy header band is a VERTICAL GRADIENT
///   #0D2241 -> #10284B (sampled row by row — NOT flat #0F2547), gold
///   hairline #C9A961, paper #FBFAF7, real white logo IMAGE (extracted from
///   the PDF itself), Cormorant Garamond Regular display + Manrope Regular
///   body (quality pass 2026-10-30: stepped up from the sample's Light /
///   ExtraLight — the owner judged the thin weights washed-out; Medium
///   weights carry emphasis).
/// - 0287 simple (1 page): navy bars are a VERTICAL GRADIENT
///   #0F2547 -> #1B3A6B, pale-gold subtotal banding #F3EAD3, real navy logo
///   IMAGE, Arimo body (metric-compatible with the sample's Arial) +
///   Montserrat Bold bars.
///
/// Fonts + logos load via [DocPdfFonts.init] (document_pdf_fonts.dart). When
/// assets are not initialized (unit tests), every accessor falls back to the
/// pdf package's built-in fonts and a styled-text logo so nothing throws.
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'document_models.dart';
import 'document_pdf_fonts.dart';
import 'document_strings.dart';

/// Brand + ink tokens shared by both proforma themes.
/// Sampled pixel-by-pixel from the owner's real PDFs (see PDF-THEMES.md).
class DocPdfColors {
  const DocPdfColors._();

  /// Premium navy band gradient top (0312 header, sampled).
  static const PdfColor navyGradTop = PdfColor.fromInt(0xFF1C3A63);

  /// Premium navy band gradient bottom (0312 header, sampled).
  static const PdfColor navyGradBottom = PdfColor.fromInt(0xFF2B4F7E);

  /// Base navy — simple bars gradient top (0287, sampled).
  static const PdfColor navy = PdfColor.fromInt(0xFF23466E);

  /// The logo's own navy, for the bars of the Summary: the console's
  /// AppColors.ink800, the other papers' mfNavy and the page behind Copy
  /// link have the same one. White on it measures 14.9:1.
  static const PdfColor brandNavy = PdfColor.fromInt(0xFF102748);

  /// Simple navy bar gradient bottom (0287, sampled).
  static const PdfColor navyBarBottom = PdfColor.fromInt(0xFF345A82);

  /// Sheets system accent — hairlines, eyebrows, subtotal pills, QR frame.
  static const PdfColor gold = PdfColor.fromInt(0xFFB49B6D);

  /// Pale gold wash for dense subtotal rows (simple theme banding, sampled).
  static const PdfColor goldWash = PdfColor.fromInt(0xFFF7F1E3);

  /// Warm paper (both samples, sampled).
  static const PdfColor paper = PdfColor.fromInt(0xFFFBFAF7);
  static const PdfColor paperLight = PdfColor.fromInt(0xFFFAFAF8);
  static const PdfColor ink = PdfColor.fromInt(0xFF1F2937);
  static const PdfColor muted = PdfColor.fromInt(0xFF6B7280);
  static const PdfColor hairline = PdfColor.fromInt(0xFFE9E3D5);

  /// Muted light text for use on navy bands.
  static const PdfColor onNavyMuted = PdfColor.fromInt(0xFFCBD6E4);

  /// Premium navy vertical gradient (header band, investment card,
  /// back-cover band, voucher footers).
  static pw.LinearGradient navyGradientPremium() => pw.LinearGradient(
    begin: pw.Alignment.topCenter,
    end: pw.Alignment.bottomCenter,
    colors: const [navyGradTop, navyGradBottom],
  );

  /// Simple navy vertical gradient (title bar, section bars, NET band).
  static pw.LinearGradient navyGradientSimple() => pw.LinearGradient(
    begin: pw.Alignment.topCenter,
    end: pw.Alignment.bottomCenter,
    colors: const [navy, navyBarBottom],
  );
}

// ---------------------------------------------------------------------------
// Type styles.
//
// PREMIUM (0312): h/t/tI/hObl -> Manrope ExtraLight / Cormorant Garamond.
//   The sample embeds a single Manrope weight, so bold maps to the same
//   font — emphasis comes from size/colour, exactly like the sample.
// SIMPLE (0287): s/sI -> Arimo; barT -> Montserrat Bold.
// ---------------------------------------------------------------------------

/// Premium sans body (Manrope Regular 400 — quality pass: was ExtraLight).
pw.TextStyle h(
  double size,
  PdfColor color, {
  bool bold = false,
  double? ls,
  double? height,
}) => pw.TextStyle(
  font: bold ? DocPdfFonts.sansBold : DocPdfFonts.sans,
  fontSize: size,
  color: color,
  letterSpacing: ls,
  height: height,
);

/// Premium sans oblique — Manrope ships no italic; the sample's detail
/// lines are the same ExtraLight weight, so this maps to the regular face.
pw.TextStyle hObl(double size, PdfColor color) =>
    pw.TextStyle(font: DocPdfFonts.sansItalic, fontSize: size, color: color);

/// Premium serif display (Cormorant Garamond Regular 400 — quality pass:
/// was Light 300).
pw.TextStyle t(
  double size,
  PdfColor color, {
  bool bold = false,
  double? ls,
  double? height,
}) => pw.TextStyle(
  font: bold ? DocPdfFonts.serifBold : DocPdfFonts.serif,
  fontSize: size,
  color: color,
  letterSpacing: ls,
  height: height,
);

/// Premium serif italic (Cormorant Garamond Italic 400 — "Quotation").
pw.TextStyle tI(double size, PdfColor color, {double? ls}) => pw.TextStyle(
  font: DocPdfFonts.serifItalic,
  fontSize: size,
  color: color,
  letterSpacing: ls,
);

/// Simple body in the website face (Nunito).
pw.TextStyle s(
  double size,
  PdfColor color, {
  bool bold = false,
  double? ls,
  double? height,
}) => pw.TextStyle(
  font: bold ? DocPdfFonts.websiteBodyBold : DocPdfFonts.websiteBody,
  fontSize: size,
  color: color,
  letterSpacing: ls,
  height: height,
);

/// Website primary faces: Nunito body, Montserrat SemiBold emphasis.
pw.TextStyle b(
  double size,
  PdfColor color, {
  bool bold = false,
  double? height,
}) => pw.TextStyle(
  font: bold ? DocPdfFonts.websiteHead : DocPdfFonts.websiteBody,
  fontSize: size,
  color: color,
  height: height,
);

/// Simple sans italic (Arimo Italic).
pw.TextStyle sI(double size, PdfColor color) =>
    pw.TextStyle(font: DocPdfFonts.simpleItalic, fontSize: size, color: color);

/// Simple bar title (Montserrat Bold — the sample's bar typeface).
pw.TextStyle barT(double size, PdfColor color, {double? ls}) => pw.TextStyle(
  font: DocPdfFonts.websiteHeadBold,
  fontSize: size,
  color: color,
  letterSpacing: ls,
);

// ---------------------------------------------------------------------------
// Logos — the REAL extracted artwork, never styled text.
// ---------------------------------------------------------------------------

/// White logo lockup for navy bands (extracted from the 0312 sample PDF).
/// Falls back to styled text only when assets are not initialized (tests).
pw.Widget logoWhite(double width) {
  final img = DocPdfFonts.logoWhite;
  if (img != null) return pw.Image(img, width: width);
  return pw.Text(
    'MAVENS FLY',
    style: h(19, PdfColors.white, bold: true, ls: 1.2),
  );
}

/// Navy logo lockup for light backgrounds (extracted from the 0287 sample).
pw.Widget logoNavy(double width) {
  final img = DocPdfFonts.logoNavy;
  if (img != null) return pw.Image(img, width: width);
  return pw.Text(
    'MAVENS FLY',
    style: s(12, DocPdfColors.navy, bold: true, ls: 0.8),
  );
}

/// Thousands-grouped money: 12087.89 -> "12,087.89", 918000 -> "918,000.00".
String pdfMoney(double value, {int decimals = 2}) {
  final fixed = value.abs().toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final grouped = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final dec = parts.length > 1 ? '.${parts[1]}' : '';
  return '${value < 0 ? '- ' : ''}$grouped$dec';
}

/// Whole-unit money: 918000 -> "918,000".
String pdfMoney0(double value) => pdfMoney(value, decimals: 0);

/// "16 Jan 2027". Never invents: null -> em dash.
String pdfDate(DateTime? d) {
  if (d == null) return '-';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

/// Mirrors a Row's children for RTL documents (Urdu). The pdf package
/// lays Rows out LTR, so RTL mirroring is done explicitly at each site.
List<pw.Widget> rtl(List<pw.Widget> children, DocStrings l) =>
    l.rtl ? children.reversed.toList() : children;

/// Block-text alignment for the document language.
pw.TextAlign blockAlign(DocStrings l) =>
    l.rtl ? pw.TextAlign.right : pw.TextAlign.left;

/// Glyph safety net for the built-in fallback fonts (used by unit tests).
/// With the real brand fonts loaded, the sample's special characters all
/// exist in the TTFs, so renderer literals keep their exact characters.
/// (Arrow/star are written as escapes here: the build's glyph check scans
/// source text for raw non-bundled characters.)
String pdfSafe(String s) => s
    .replaceAll('—', '-')
    .replaceAll('–', '-')
    .replaceAll('•', '·')
    .replaceAll('\u2192', '->')
    .replaceAll('\u2605', '-star');

/// Drawn bullet dot — used where the design wants a coloured marker.
pw.Widget dotBullet(PdfColor color, {double size = 4}) => pw.Container(
  width: size,
  height: size,
  margin: pw.EdgeInsets.only(top: 2.5, right: 6),
  decoration: pw.BoxDecoration(color: color, shape: pw.BoxShape.circle),
);

/// Unmistakable sample marker - printed at the top of EVERY sample page.
/// Production renders never include this (D-09: the caller passes
/// `show: doc.isSample`; a saved, numbered quotation renders with no
/// banner, so the Drive PDF is the real document).
pw.Widget sampleBanner(DocStrings l, {bool show = true}) {
  if (!show) return pw.SizedBox();
  return pw.Container(
    width: double.infinity,
    color: DocPdfColors.navy,
    padding: const pw.EdgeInsets.symmetric(vertical: 5),
    child: pw.Center(
      child: pw.Text(
        l.sampleWatermark,
        style: l.h(7, DocPdfColors.gold, bold: true, ls: 1.6),
      ),
    ),
  );
}

/// "PREVIEW — NOT ISSUED" band for a voucher that has no issued
/// number yet (the builder's local preview). Same chrome as the
/// sample band so the two never read as one another by accident;
/// only the words differ (Console UX Phase 1, item 17).
pw.Widget previewBanner(DocStrings l, {bool show = true}) {
  if (!show) return pw.SizedBox();
  return pw.Container(
    width: double.infinity,
    color: DocPdfColors.navy,
    padding: const pw.EdgeInsets.symmetric(vertical: 5),
    child: pw.Center(
      child: pw.Text(
        l.previewBandText,
        style: l.h(7, DocPdfColors.gold, bold: true, ls: 1.6),
      ),
    ),
  );
}

/// Gold hairline (premium band divider) — #C9A961, ~4pt like the sample.
pw.Widget goldHairline() =>
    pw.Container(width: double.infinity, height: 2, color: DocPdfColors.gold);

/// WHITE premium header (owner, 20 Dec — every print the same):
/// the actual transparent navy logo left with the kicker beneath it,
/// document title + contact block right in navy, thin navy rule
/// closing the band. Was a navy gradient band with the white
/// silhouette logo.
pw.Widget premiumHeaderBand(
  DocumentCompany c,
  String titleLine1,
  String titleLine2,
  DocStrings l,
) {
  return pw.Container(
    width: double.infinity,
    decoration: pw.BoxDecoration(
      color: PdfColors.white,
      border: pw.Border(
        bottom: pw.BorderSide(color: DocPdfColors.navy, width: 2.2),
      ),
    ),
    padding: const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: rtl([
        pw.Column(
          crossAxisAlignment: l.rtl
              ? pw.CrossAxisAlignment.end
              : pw.CrossAxisAlignment.start,
          children: [
            logoNavy(168),
            pw.SizedBox(height: 5),
            // Kicker sits under the logo artwork in the real sample.
            pw.Text(
              l.headerKicker,
              textAlign: blockAlign(l),
              style: l.h(6.5, DocPdfColors.navy, ls: 1.6),
            ),
          ],
        ),
        pw.Column(
          crossAxisAlignment: l.rtl
              ? pw.CrossAxisAlignment.start
              : pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              l.urdu ? titleLine1 : titleLine1.toUpperCase(),
              textAlign: blockAlign(l),
              style: l.h(11, DocPdfColors.navy, bold: true, ls: 1.6),
            ),
            if (titleLine2.isNotEmpty)
              pw.Text(
                titleLine2,
                textAlign: blockAlign(l),
                style: l.urdu
                    ? l.t(13, DocPdfColors.gold, bold: true)
                    : tI(13, DocPdfColors.gold),
              ),
            pw.SizedBox(height: 6),
            pw.Text(
              l.contactLine(c.managerPhone, c.supportPhone),
              textAlign: blockAlign(l),
              style: l.h(8, DocPdfColors.ink),
            ),
            pw.Text(
              c.email,
              textAlign: blockAlign(l),
              style: l.h(8, DocPdfColors.ink),
            ),
            pw.Text(
              '${c.website} · ${c.address}',
              textAlign: blockAlign(l),
              style: l.h(8, DocPdfColors.ink),
            ),
          ],
        ),
      ], l),
    ),
  );
}

/// One meta-strip cell.
class DocMeta {
  const DocMeta(this.label, this.value, [this.sub = '']);
  final String label;
  final String value;
  final String sub;
}

/// 4-column meta strip with hairline dividers (premium header area).
/// In RTL the cell order mirrors and the divider swaps sides.
pw.Widget docMetaStrip(List<DocMeta> items, DocStrings l) {
  final cells = <pw.Widget>[];
  for (var i = 0; i < items.length; i++) {
    final first = i == 0;
    cells.add(
      pw.Expanded(
        child: pw.Container(
          decoration: first
              ? null
              : pw.BoxDecoration(
                  border: pw.Border(
                    left: l.rtl
                        ? pw.BorderSide.none
                        : const pw.BorderSide(
                            color: DocPdfColors.hairline,
                            width: 1,
                          ),
                    right: l.rtl
                        ? const pw.BorderSide(
                            color: DocPdfColors.hairline,
                            width: 1,
                          )
                        : pw.BorderSide.none,
                  ),
                ),
          padding: pw.EdgeInsets.only(
            left: first || l.rtl ? 0 : 12,
            right: first || !l.rtl ? 0 : 12,
          ),
          child: pw.Column(
            crossAxisAlignment: l.rtl
                ? pw.CrossAxisAlignment.end
                : pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                l.urdu ? items[i].label : items[i].label.toUpperCase(),
                textAlign: blockAlign(l),
                style: l.h(7.5, DocPdfColors.muted, bold: true, ls: 1.2),
              ),
              pw.SizedBox(height: 3),
              // A customer name typed in Urdu can run over two lines in a
              // quarter-width cell: [DocStrings.para] keeps its first words
              // on the first line. Everything else stays the plain Text.
              l.para(
                items[i].value,
                textAlign: blockAlign(l),
                style: l.h(11, DocPdfColors.navy, bold: true),
              ),
              if (items[i].sub.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: pw.Text(
                    items[i].sub,
                    textAlign: blockAlign(l),
                    style: l.h(8.5, DocPdfColors.ink, ls: 0.4),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
  return pw.Row(children: rtl(cells, l));
}

/// Generic service-section table shared by both themes.
///
/// `dense` is the simple theme (Arimo + Montserrat); non-dense is premium
/// (Manrope + Cormorant). Column 0 is always the lead column.
/// RATE + AMOUNT columns are appended unless [priceFree] (vouchers).
/// In RTL (Urdu) the column order mirrors and lead/amount alignments swap.
pw.Widget serviceTable(
  DocumentSection section,
  DocStrings l, {
  bool priceFree = false,
  bool dense = false,
  String amountHeader = 'AMOUNT',
}) => pw.Column(
  crossAxisAlignment: l.rtl
      ? pw.CrossAxisAlignment.end
      : pw.CrossAxisAlignment.start,
  children: serviceTableParts(
    section,
    l,
    priceFree: priceFree,
    dense: dense,
    amountHeader: amountHeader,
  ),
);

/// The pieces of [serviceTable], for a list that may be longer than a page:
/// given to the page one by one, the table goes over it row by row. Inside a
/// column it cannot: a column is only broken between its children. With
/// [headOnEveryPage] the names of the columns stand over it on every page.
List<pw.Widget> serviceTableParts(
  DocumentSection section,
  DocStrings l, {
  bool priceFree = false,
  bool dense = false,
  bool headOnEveryPage = false,
  String amountHeader = 'AMOUNT',
}) {
  final headSize = dense ? 7.5 : 8.0;
  final bodySize = dense ? 8.5 : 9.5;
  final pad = dense ? 4.0 : 6.0;
  final colCount = section.columns.length;

  // Theme type styles: dense == simple theme. Urdu switches to Naskh.
  pw.TextStyle tx(
    double sz,
    PdfColor c, {
    bool b = false,
    double? ls,
    double? ht,
  }) => dense
      ? l.s(sz, c, bold: b, ls: ls, height: ht)
      : l.h(sz, c, bold: b, ls: ls, height: ht);
  pw.TextStyle txI(double sz, PdfColor c) =>
      dense ? l.sI(sz, c) : l.h(sz, c, height: 1.3);

  final alignLead = l.rtl ? pw.TextAlign.right : pw.TextAlign.left;
  final alignAmt = l.rtl ? pw.TextAlign.left : pw.TextAlign.right;
  final crossLead = l.rtl
      ? pw.CrossAxisAlignment.end
      : pw.CrossAxisAlignment.start;

  pw.Widget leadCell(DocumentLine ln) {
    final parts = <pw.Widget>[
      l.para(
        ln.title,
        textAlign: alignLead,
        style: tx(bodySize, DocPdfColors.ink, b: true),
      ),
    ];
    if (ln.subtitle.isNotEmpty) {
      parts.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 1.5),
          child: l.para(
            ln.subtitle,
            textAlign: alignLead,
            style: tx(bodySize - 0.5, DocPdfColors.ink),
          ),
        ),
      );
    }
    if (ln.detail.isNotEmpty) {
      parts.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 1.5),
          child: l.para(
            ln.detail,
            textAlign: alignLead,
            style: txI(bodySize - 0.5, DocPdfColors.ink),
          ),
        ),
      );
    }
    return pw.Column(crossAxisAlignment: crossLead, children: parts);
  }

  pw.Widget dataCell(String value, {bool amount = false}) => pw.Padding(
    padding: pw.EdgeInsets.all(pad),
    child: pw.Text(
      value,
      textAlign: amount ? alignAmt : pw.TextAlign.center,
      style: tx(bodySize, DocPdfColors.ink),
    ),
  );

  final widths = <int, pw.TableColumnWidth>{
    0: pw.FlexColumnWidth(dense ? 2.4 : 2.8),
  };
  for (var i = 1; i < colCount; i++) {
    widths[i] = const pw.FlexColumnWidth(1);
  }
  if (!priceFree) {
    widths[colCount] = const pw.FlexColumnWidth(1.15);
    widths[colCount + 1] = const pw.FlexColumnWidth(1.05);
  }
  // RTL: mirror the column-width map to match the reversed children.
  final effWidths = <int, pw.TableColumnWidth>{};
  final nCols = widths.length;
  widths.forEach((k, v) => effWidths[l.rtl ? nCols - 1 - k : k] = v);

  List<pw.Widget> maybeFlip(List<pw.Widget> cells) => rtl(cells, l);

  final rows = <pw.TableRow>[];

  // Header row.
  final headerCells = <pw.Widget>[];
  for (var i = 0; i < colCount; i++) {
    headerCells.add(
      pw.Padding(
        padding: pw.EdgeInsets.all(pad),
        child: pw.Text(
          l.urdu ? section.columns[i] : section.columns[i].toUpperCase(),
          textAlign: i == 0 ? alignLead : pw.TextAlign.center,
          style: tx(headSize, DocPdfColors.muted, b: true, ls: 0.8),
        ),
      ),
    );
  }
  if (!priceFree) {
    headerCells.add(
      pw.Padding(
        padding: pw.EdgeInsets.all(pad),
        child: pw.Text(
          l.rate,
          textAlign: pw.TextAlign.center,
          style: tx(headSize, DocPdfColors.muted, b: true, ls: 0.8),
        ),
      ),
    );
    headerCells.add(
      pw.Padding(
        padding: pw.EdgeInsets.all(pad),
        child: pw.Text(
          l.urdu ? amountHeader : amountHeader.toUpperCase(),
          textAlign: alignAmt,
          style: tx(headSize, DocPdfColors.muted, b: true, ls: 0.8),
        ),
      ),
    );
  }
  rows.add(
    pw.TableRow(
      repeat: headOnEveryPage,
      decoration: const pw.BoxDecoration(color: DocPdfColors.paper),
      children: maybeFlip(headerCells),
    ),
  );

  // Body rows.
  for (var r = 0; r < section.lines.length; r++) {
    final ln = section.lines[r];
    final cells = <pw.Widget>[
      pw.Padding(padding: pw.EdgeInsets.all(pad), child: leadCell(ln)),
    ];
    for (var i = 0; i < colCount - 1; i++) {
      final v = i < ln.columns.length ? ln.columns[i] : '';
      cells.add(dataCell(v));
    }
    if (!priceFree) {
      cells.add(dataCell(ln.rateLabel));
      final amountParts = <pw.Widget>[
        l.para(
          l.moneySarText(ln.amountSar ?? 0),
          textAlign: alignAmt,
          style: tx(bodySize, DocPdfColors.ink, b: true),
        ),
      ];
      if (ln.amountNote.isNotEmpty) {
        amountParts.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 1.5),
            child: pw.Text(
              ln.amountNote,
              textAlign: alignAmt,
              style: tx(bodySize - 1.5, DocPdfColors.muted),
            ),
          ),
        );
      }
      cells.add(
        pw.Padding(
          padding: pw.EdgeInsets.all(pad),
          // The figures end where their heading ends.
          child: pw.Column(
            crossAxisAlignment: l.rtl
                ? pw.CrossAxisAlignment.start
                : pw.CrossAxisAlignment.end,
            children: amountParts,
          ),
        ),
      );
    }
    rows.add(
      pw.TableRow(
        decoration: (dense && r.isOdd)
            ? const pw.BoxDecoration(color: DocPdfColors.paperLight)
            : null,
        verticalAlignment: pw.TableCellVerticalAlignment.middle,
        children: maybeFlip(cells),
      ),
    );
  }

  final table = pw.Table(
    border: pw.TableBorder.all(color: DocPdfColors.hairline, width: 0.5),
    columnWidths: effWidths,
    children: rows,
  );

  // Card layout: one bordered card a line, its facts labelled. Kept to
  // three lines, where it is no taller than the table it replaces.
  final asCards =
      !dense &&
      !priceFree &&
      section.layout != 'table' &&
      section.lines.isNotEmpty &&
      section.lines.length <= 3 &&
      section.lines.every((ln) => ln.facts.isNotEmpty);
  pw.Widget card(DocumentLine ln) {
    final sectorLeads =
        section.layout == 'flightCards' && ln.subtitle.isNotEmpty;
    final head = sectorLeads ? ln.subtitle : ln.title;
    final under =
        ln.cardNote ??
        [
          sectorLeads ? ln.title : ln.subtitle,
          ln.detail,
        ].where((x) => x.isNotEmpty).join(' · ');
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 4),
      decoration: pw.BoxDecoration(
        color: DocPdfColors.paperLight,
        border: pw.Border.all(color: DocPdfColors.hairline, width: 0.5),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: maybeFlip([
          pw.Container(width: 3, height: 34, color: DocPdfColors.gold),
          pw.Expanded(
            flex: 30,
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 7,
                vertical: 4,
              ),
              child: pw.Column(
                crossAxisAlignment: crossLead,
                children: [
                  l.para(
                    head,
                    textAlign: alignLead,
                    style: l.t(10.5, DocPdfColors.navy, bold: true),
                  ),
                  if (under.isNotEmpty)
                    l.para(
                      under,
                      textAlign: alignLead,
                      style: tx(8.5, DocPdfColors.ink),
                    ),
                ],
              ),
            ),
          ),
          for (final f in ln.facts)
            pw.Expanded(
              flex: 13,
              child: pw.Column(
                children: [
                  pw.Text(
                    l.kicker(f.$1),
                    textAlign: pw.TextAlign.center,
                    style: tx(7, DocPdfColors.muted, b: true, ls: 0.6),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    f.$2.isEmpty ? '—' : f.$2,
                    textAlign: pw.TextAlign.center,
                    style: tx(9, DocPdfColors.ink, b: true),
                  ),
                ],
              ),
            ),
          pw.Expanded(
            flex: 18,
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 7),
              child: pw.Column(
                crossAxisAlignment: l.rtl
                    ? pw.CrossAxisAlignment.start
                    : pw.CrossAxisAlignment.end,
                children: [
                  l.para(
                    l.moneySarText(ln.amountSar ?? 0),
                    textAlign: alignAmt,
                    style: tx(9, DocPdfColors.navy, b: true),
                  ),
                  if (ln.amountNote.isNotEmpty || ln.rateLabel.isNotEmpty)
                    pw.Text(
                      ln.rateLabel,
                      textAlign: alignAmt,
                      style: tx(7.5, DocPdfColors.ink),
                    ),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  final parts = <pw.Widget>[
    if (!dense && !priceFree && section.highlights.isNotEmpty)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Row(
          mainAxisAlignment: l.rtl
              ? pw.MainAxisAlignment.end
              : pw.MainAxisAlignment.start,
          children: [
            for (final h in section.highlights)
              pw.Container(
                margin: const pw.EdgeInsets.only(right: 5),
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2.5,
                ),
                decoration: pw.BoxDecoration(
                  color: DocPdfColors.navy,
                  borderRadius: pw.BorderRadius.circular(7),
                ),
                child: pw.Text(
                  l.urdu ? l.rsAuto(h) : h,
                  style: tx(7, PdfColors.white, b: true, ls: 0.8),
                ),
              ),
          ],
        ),
      ),
    if (asCards)
      pw.Column(children: [for (final ln in section.lines) card(ln)])
    else
      table,
  ];

  // Subtotal.
  if (!priceFree && section.subtotalSar != null) {
    final label = section.subtotalLabel.isEmpty
        ? l.subtotal
        : (l.urdu
              ? l.rsAuto(section.subtotalLabel)
              : section.subtotalLabel.toUpperCase());
    if (dense) {
      parts.add(
        pw.Container(
          width: double.infinity,
          color: DocPdfColors.goldWash,
          padding: pw.EdgeInsets.symmetric(horizontal: pad, vertical: pad),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pw.Text(
                l.seq([label, '·', l.moneySar(section.subtotalSar!)]),
                textAlign: alignAmt,
                style: l.s(bodySize, DocPdfColors.navy, bold: true),
              ),
            ],
          ),
        ),
      );
    } else {
      parts.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 5),
          child: pw.Row(
            mainAxisAlignment: l.rtl
                ? pw.MainAxisAlignment.start
                : pw.MainAxisAlignment.end,
            children: [
              pw.Container(
                decoration: pw.BoxDecoration(
                  color: DocPdfColors.goldWash,
                  border: pw.Border.all(color: DocPdfColors.gold, width: 1),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                child: pw.Text(
                  l.seq([label, l.moneySar0(section.subtotalSar!)], gap: '   '),
                  style: l.h(7.5, DocPdfColors.navy, bold: true, ls: 0.5),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  // Footnotes (basis math etc.).
  for (final f in section.footnotes) {
    parts.add(
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 2),
        child: pw.Text(
          l.urdu ? f : '* $f',
          textAlign: blockAlign(l),
          style: tx(7.5, DocPdfColors.ink),
        ),
      ),
    );
  }

  return parts;
}

/// Navy section bar (simple theme): sampled vertical gradient + Montserrat.
/// Urdu keeps its natural casing (no uppercase transform).
pw.Widget navyBar(String text, DocStrings l) => pw.Container(
  width: double.infinity,
  decoration: pw.BoxDecoration(gradient: DocPdfColors.navyGradientSimple()),
  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  child: pw.Text(
    l.urdu ? text : text.toUpperCase(),
    textAlign: l.rtl ? pw.TextAlign.right : pw.TextAlign.left,
    style: l.barT(8.5, PdfColors.white),
  ),
);

/// `"QUOTATION <no> · CONTINUED"` footer strip (premium pages 1–2).
pw.Widget footerContinued(String quotationNo, DocStrings l) => pw.Center(
  child: pw.Text(
    l.continuedFooter(quotationNo),
    style: l.h(7, DocPdfColors.muted, ls: 1.2),
  ),
);

/// Builds the "UMRAH PACKAGE" / "Quotation" title pair from a document
/// title like "UMRAH PACKAGE QUOTATION". Urdu titles split on " کوٹیشن".
List<String> splitDocTitle(String documentTitle, DocStrings l) {
  final t = documentTitle.trim();
  if (l.urdu) {
    const suffix = ' کوٹیشن';
    if (t.endsWith(suffix)) {
      return [t.substring(0, t.length - suffix.length), 'کوٹیشن'];
    }
    return [t, ''];
  }
  if (t.toUpperCase().endsWith(' QUOTATION')) {
    return [t.substring(0, t.length - ' QUOTATION'.length), 'Quotation'];
  }
  return [t, ''];
}
