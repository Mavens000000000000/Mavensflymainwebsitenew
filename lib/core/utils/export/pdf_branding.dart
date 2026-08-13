import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Shared premium document palette — mirrors the server's
/// functions/doc-theme.js design language: navy header band, blue
/// accents, neutral base, thin rules.
const mfNavy = PdfColor.fromInt(0xFF102748);
const mfBlue = PdfColor.fromInt(0xFF004577);
const mfAccent = PdfColor.fromInt(0xFF1E78C8);
const mfAccentSoft = PdfColor.fromInt(0xFF8FC1F0);
const mfPaper = PdfColor.fromInt(0xFFF7FAFD);
const mfInk = PdfColor.fromInt(0xFF1C2733);
const mfMuted = PdfColor.fromInt(0xFF5D6570);
const mfLine = PdfColor.fromInt(0xFFD9DEE5);

/// Light blue used for meta text inside the navy header band.
const _headerMeta = PdfColor.fromInt(0xFF9FC3E8);

/// Company logo for PDF headers, loaded once from the bundled asset.
///
/// The WHITE silhouette on purpose: every mfDocHeader draws the logo
/// on the navy band, where the site's navy logo was invisible. The
/// navy original stays at assets/images/logo.png for white
/// backgrounds (the website header).
Uint8List? _logoBytes;
bool _logoTried = false;

Future<pw.MemoryImage?> mfLogoImage() async {
  if (!_logoTried) {
    _logoTried = true;
    try {
      final data = await rootBundle.load('assets/images/logo_white.png');
      _logoBytes = data.buffer.asUint8List();
    } catch (_) {
      _logoBytes = null;
    }
  }
  return _logoBytes == null ? null : pw.MemoryImage(_logoBytes!);
}

/// Document-wide type theme on the bundled brand fonts.
///
/// The pdf package's built-in Helvetica has no glyph for the em dash
/// or the route arrow, so "Lahore → Jeddah" and "INTERNAL — …" drew
/// tofu boxes wherever operator-typed or model text carried them.
/// Nunito (already bundled for the website) covers both — and puts
/// the site's own text face on the paper. Null (default Helvetica)
/// only if the asset cannot load, so a broken bundle degrades to the
/// old rendering instead of no document.
pw.ThemeData? _docTheme;
bool _docThemeTried = false;

Future<pw.ThemeData?> mfDocTheme() async {
  if (!_docThemeTried) {
    _docThemeTried = true;
    try {
      final regular = pw.Font.ttf(
          await rootBundle.load('assets/google_fonts/Nunito-Regular.ttf'));
      final bold = pw.Font.ttf(
          await rootBundle.load('assets/google_fonts/Nunito-Bold.ttf'));
      // Nunito has no U+2192 (the route arrow); Montserrat does, so it
      // rides along as the per-glyph fallback.
      final fallback = pw.Font.ttf(await rootBundle
          .load('assets/google_fonts/Montserrat-Regular.ttf'));
      _docTheme = pw.ThemeData.withFont(
          base: regular,
          bold: bold,
          italic: regular,
          boldItalic: bold,
          fontFallback: [fallback]);
    } catch (_) {
      _docTheme = null;
    }
  }
  return _docTheme;
}

/// Shared premium document header: a full-width navy band with the
/// company identity at left and the document type + reference at right.
///
/// [tag] is an optional extra marker line (e.g. "B2B — TRAVEL TRADE" or
/// a statement scope) rendered small beneath the number/date.
pw.Widget mfDocHeader({
  required String docType,
  String number = '',
  String date = '',
  String tag = '',
  pw.ImageProvider? logo,
}) {
  final meta =
      [number, date].where((s) => s.isNotEmpty).join('  ·  ');
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(16),
    color: mfNavy,
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (logo != null) ...[
          pw.Image(logo, height: 34),
          pw.SizedBox(width: 10),
        ],
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('MAVENS FLY',
                style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 2)),
            pw.SizedBox(height: 1),
            pw.Text('TRAVEL & TOURS',
                style: const pw.TextStyle(
                    color: _headerMeta,
                    fontSize: 6.5,
                    letterSpacing: 3)),
          ],
        ),
        pw.Spacer(),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(docType.toUpperCase(),
                style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 2)),
            if (meta.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Text(meta,
                  style: const pw.TextStyle(
                      color: _headerMeta, fontSize: 8.5)),
            ],
            if (tag.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Text(tag,
                  style: const pw.TextStyle(
                      color: mfAccentSoft,
                      fontSize: 7,
                      letterSpacing: 1.5)),
            ],
          ],
        ),
      ],
    ),
  );
}

/// Shared document footer: thin rule, centered muted contact block,
/// plus an optional per-document [note] line.
///
/// [docSettings] (settings/docs) may carry admin-set overrides for the
/// two contact lines — footerAddressLine / footerContactLine — so an
/// office move or number change never needs a developer. Empty or
/// absent keys keep the built-in lines.
pw.Widget mfDocFooter({String? note, Map<String, dynamic>? docSettings}) {
  String line(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: const pw.BoxDecoration(
        border: pw.Border(
            top: pw.BorderSide(color: mfLine, width: 0.6))),
    child: pw.Column(
      children: [
        pw.Text(
            line(
                'footerAddressLine',
                'MavensFly Travel & Tours (Pvt) Ltd · 3rd Floor, City '
                    'Star Centre, 51-B Main Maulana Shaukat Ali Road, '
                    'Township, Lahore'),
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 7.5, color: mfMuted)),
        pw.SizedBox(height: 1.5),
        pw.Text(
            line(
                'footerContactLine',
                'ticketing@mavensflytravel.com · wa.me/923257359610 · '
                    'mavensflytravel.com'),
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 7.5, color: mfMuted)),
        if (note != null && note.isNotEmpty) ...[
          pw.SizedBox(height: 3),
          pw.Text(note,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 7.5, color: mfInk)),
        ],
      ],
    ),
  );
}

/// Default terms shown on customer documents until the admin sets their
/// own in Settings → Document Branding.
const kDefaultTerms =
    'All bookings are subject to availability and confirmation. Rates '
    'may change with airline/hotel inventory until confirmed in writing. '
    'Payments are refundable per our refund policy at '
    'mavensflytravel.com/info/refund-policy.';
