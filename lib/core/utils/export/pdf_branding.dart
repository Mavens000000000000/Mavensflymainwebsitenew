import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/firebase/firebase_bootstrap.dart';
import '../app_messenger.dart';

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

/// Company logo for PDF headers, loaded once from the bundled asset.
///
/// The ACTUAL transparent navy logo (owner, 20 Dec): every print
/// header is WHITE now, so the real artwork sits on white exactly
/// as on the website. The white silhouette (logo_white.png) is no
/// longer used on paper.
Uint8List? _logoBytes;
bool _logoTried = false;

Future<pw.MemoryImage?> mfLogoImage() async {
  if (!_logoTried) {
    _logoTried = true;
    try {
      final data = await rootBundle.load('assets/images/logo.png');
      _logoBytes = data.buffer.asUint8List();
    } catch (_) {
      _logoBytes = null;
    }
  }
  return _logoBytes == null ? null : pw.MemoryImage(_logoBytes!);
}

/// The NAVY logo — the admin's own brand logo (BrandLogo,
/// assets/images/logo.png). For documents whose header is WHITE
/// (the voucher proforma), where the white silhouette would be
/// invisible. Same caching pattern as [mfLogoImage].
Uint8List? _logoNavyBytes;
bool _logoNavyTried = false;

Future<pw.MemoryImage?> mfLogoImageNavy() async {
  if (!_logoNavyTried) {
    _logoNavyTried = true;
    try {
      final data = await rootBundle.load('assets/images/logo.png');
      _logoNavyBytes = data.buffer.asUint8List();
    } catch (_) {
      _logoNavyBytes = null;
    }
  }
  return _logoNavyBytes == null ? null : pw.MemoryImage(_logoNavyBytes!);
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

/// Warn-once for the Helvetica fallback (audit M-9): the quotation
/// fonts have said so since the warn-once fix, but this theme — the
/// one EVERY core PDF uses — degraded in complete silence, so an
/// em dash or route arrow could print as a tofu box with nothing
/// on screen to explain it. Said once per session, never per PDF.
bool _docThemeWarned = false;

void _warnDocThemeFallback() {
  if (_docThemeWarned) return;
  _docThemeWarned = true;
  showRootSnack(
    'Brand fonts could not be loaded, so PDFs are using fallback '
    'fonts. Some characters may not print correctly.',
    error: true,
  );
}

/// The one theme load, remembered as a future so a caller arriving
/// mid-load waits for the fonts instead of printing in Helvetica.
Future<pw.ThemeData?>? _docThemeLoad;

Future<pw.ThemeData?> mfDocTheme() => _docThemeLoad ??= _loadDocTheme();

/// Fetches what every document needs (fonts, logos, document settings)
/// ahead of the first PDF, so that one opens without a wait. Safe to
/// call any number of times; failures are left to the real call.
void warmDocumentAssets() {
  mfDocTheme().catchError((_) => null);
  mfLogoImage().catchError((_) => null);
  mfLogoImageNavy().catchError((_) => null);
  mfDocSettings().catchError((_) => null);
}

Future<pw.ThemeData?> _loadDocTheme() async {
  if (!_docThemeTried) {
    _docThemeTried = true;
    // Each face loads on its own: a missing bold or arrow-fallback
    // font must not take the whole theme down to Helvetica when the
    // regular face arrived fine. Only a missing regular face (the
    // base every style inherits) means no theme at all.
    Future<pw.Font?> face(String asset) async {
      try {
        return pw.Font.ttf(await rootBundle.load(asset));
      } catch (_) {
        return null;
      }
    }

    final regular = await face('assets/google_fonts/Nunito-Regular.ttf');
    if (regular == null) {
      _docTheme = null;
      _warnDocThemeFallback();
    } else {
      final bold = await face('assets/google_fonts/Nunito-Bold.ttf');
      // Nunito has no U+2192 (the route arrow); Montserrat does, so it
      // rides along as the per-glyph fallback.
      final fallback = await face('assets/google_fonts/Montserrat-Regular.ttf');
      if (bold == null || fallback == null) _warnDocThemeFallback();
      _docTheme = pw.ThemeData.withFont(
        base: regular,
        bold: bold ?? regular,
        italic: regular,
        boldItalic: bold ?? regular,
        fontFallback: fallback == null ? const [] : [fallback],
      );
    }
  }
  return _docTheme;
}

/// Colors for the document-status chip in the header band. Keyed by
/// upper-cased status; anything unknown renders neutral grey.
const Map<String, PdfColor> _statusColors = {
  'DRAFT': PdfColor.fromInt(0xFF7A8290),
  'PENDING': PdfColor.fromInt(0xFFB07D2B),
  'QUOTED': PdfColor.fromInt(0xFF1E78C8),
  'TENTATIVE': PdfColor.fromInt(0xFFB07D2B),
  'CONFIRMED': PdfColor.fromInt(0xFF1F7A4D),
  'PAID': PdfColor.fromInt(0xFF1F7A4D),
  'PARTIAL': PdfColor.fromInt(0xFFB07D2B),
  'UNPAID': PdfColor.fromInt(0xFFB3261E),
  'EXPIRED': PdfColor.fromInt(0xFFB3261E),
  'CANCELLED': PdfColor.fromInt(0xFFB3261E),
  // A voided accounting voucher (MF-VCH-…) is stamped VOID in its PDF
  // header — same red as CANCELLED, because it is excluded from every
  // balance and report. Added for the per-voucher PDF download.
  'VOID': PdfColor.fromInt(0xFFB3261E),
};

/// Shared premium document header (owner, 20 Dec): WHITE header,
/// the actual transparent logo at left, document type + reference
/// at right in navy, closed by a thin navy/blue rule. Every print
/// (invoice, vendor bill, statement, ledger, report, voucher,
/// receipt, quotation) reads the same.
///
/// BRANDING IS NEVER DUPLICATED: the logo artwork already reads
/// "Mavens Fly — Travel and Tours", so when it is present it stands
/// alone; the typographic wordmark only appears as the fallback when
/// the logo asset failed to load. (The owner flagged the double
/// name — logo plus a giant heading — as amateur, and it was.)
///
/// [tag] is an optional extra marker line (e.g. "B2B — TRAVEL TRADE" or
/// a statement scope) rendered small beneath the number/date.
/// [status] renders a small rounded status chip (QUOTED, PAID,
/// CONFIRMED…) under the document title.
pw.Widget mfDocHeader({
  required String docType,
  String number = '',
  String date = '',
  String tag = '',
  String status = '',
  pw.ImageProvider? logo,
}) {
  final meta = [number, date].where((s) => s.isNotEmpty).join('  ·  ');
  final statusLabel = status.trim().toUpperCase();
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.fromLTRB(18, 14, 18, 12),
    decoration: const pw.BoxDecoration(
      color: PdfColors.white,
      border: pw.Border(bottom: pw.BorderSide(color: mfNavy, width: 2.2)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (logo != null)
          // The logo IS the identity — nothing repeated beside it.
          pw.Image(
            logo,
            height: 58,
          ) // owner 20 Dec: logo thoda wadda, har print
        else
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'MAVENS FLY',
                style: pw.TextStyle(
                  color: mfNavy,
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
              pw.SizedBox(height: 1),
              pw.Text(
                'TRAVEL & TOURS',
                style: const pw.TextStyle(
                  color: mfBlue,
                  fontSize: 6.5,
                  letterSpacing: 3,
                ),
              ),
            ],
          ),
        pw.Spacer(),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              docType.toUpperCase(),
              style: pw.TextStyle(
                color: mfNavy,
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            if (meta.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Text(
                meta,
                style: const pw.TextStyle(color: mfMuted, fontSize: 8.5),
              ),
            ],
            if (statusLabel.isNotEmpty) ...[
              pw.SizedBox(height: 4),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2.5,
                ),
                decoration: pw.BoxDecoration(
                  color: mfPaper,
                  border: pw.Border.all(
                    color:
                        _statusColors[statusLabel] ??
                        const PdfColor.fromInt(0xFF7A8290),
                    width: 0.7,
                  ),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Text(
                  statusLabel,
                  style: pw.TextStyle(
                    color:
                        _statusColors[statusLabel] ??
                        const PdfColor.fromInt(0xFF7A8290),
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
            if (tag.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Text(
                tag,
                style: const pw.TextStyle(
                  color: mfBlue,
                  fontSize: 7,
                  letterSpacing: 1.5,
                ),
              ),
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
      border: pw.Border(top: pw.BorderSide(color: mfLine, width: 0.6)),
    ),
    child: pw.Column(
      children: [
        pw.Text(
          line(
            'footerAddressLine',
            'MavensFly Travel & Tours (Pvt) Ltd · 3rd Floor, City '
                'Star Centre, 51-B, Main Maulana Shaukat Ali Road, '
                'Lahore',
          ),
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 7.5, color: mfMuted),
        ),
        pw.SizedBox(height: 1.5),
        pw.Text(
          line(
            'footerContactLine',
            'ticketing@mavensflytravel.com · wa.me/923257359610 · '
                'mavensflytravel.com',
          ),
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 7.5, color: mfMuted),
        ),
        if (note != null && note.isNotEmpty) ...[
          pw.SizedBox(height: 3),
          pw.Text(
            note,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 7.5, color: mfInk),
          ),
        ],
      ],
    ),
  );
}

/// The admin's Document Branding (settings/docs), fetched here so EVERY
/// generator honors it — the audit found the branding editor promising
/// "applies to all new PDFs" while most generators had no path to the
/// settings at all. Cached for a minute (an admin edit then re-export
/// should not need a reload); any failure (offline, rules, tests
/// without Firebase) degrades to the built-in wording.
Map<String, dynamic>? _docSettingsCache;
DateTime? _docSettingsAt;

Future<Map<String, dynamic>?> mfDocSettings() async {
  final at = _docSettingsAt;
  if (at != null &&
      DateTime.now().difference(at) < const Duration(seconds: 60)) {
    return _docSettingsCache;
  }
  _docSettingsAt = DateTime.now();
  try {
    if (FirebaseBootstrap.initialized) {
      _docSettingsCache =
          (await FirebaseFirestore.instance.doc('settings/docs').get()).data();
    }
  } catch (_) {
    /* keep the previous cache (or null -> defaults) */
  }
  return _docSettingsCache;
}

/// Default terms shown on customer documents until the admin sets their
/// own in Settings → Document Branding.
const kDefaultTerms =
    'All bookings are subject to availability and confirmation. Rates '
    'may change with airline/hotel inventory until confirmed in writing. '
    'Payments are refundable per our refund policy at '
    'mavensflytravel.com/info/refund-policy.';
