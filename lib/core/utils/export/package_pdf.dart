import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../data/models/travel_package.dart';
import 'pdf_branding.dart';

const _navy = PdfColor.fromInt(0xFF102748);
const _blue = PdfColor.fromInt(0xFF004577);
const _accent = PdfColor.fromInt(0xFF1E78C8);
const _accentSoft = PdfColor.fromInt(0xFF8FC1F0);
const _paper = PdfColor.fromInt(0xFFF7FAFD);

final _money = NumberFormat('#,##0', 'en_PK');

/// Light premium header: color logo left, clean document heading right
/// (never repeating the company name beside the logo), one accent rule.
pw.Widget _header(pw.MemoryImage? logo, String heading) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            if (logo != null)
              pw.Image(logo, height: 44)
            else
              pw.Text('MAVENS FLY',
                  style: pw.TextStyle(
                      color: _navy,
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 2)),
            pw.Text(heading,
                style: pw.TextStyle(
                    color: _navy,
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 2.2)),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Container(
            height: 2,
            decoration: const pw.BoxDecoration(
                gradient:
                    pw.LinearGradient(colors: [_accent, _accentSoft]))),
      ],
    );

pw.Widget _footer() => pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: const pw.BoxDecoration(
          border:
              pw.Border(top: pw.BorderSide(color: _accent, width: .6))),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('WhatsApp +92 325 7359610 · mavensflytravel.com',
              style: const pw.TextStyle(
                  fontSize: 8, color: PdfColors.grey700)),
          pw.Text(DateFormat('d MMMM y').format(DateTime.now()),
              style: const pw.TextStyle(
                  fontSize: 8, color: PdfColors.grey700)),
        ],
      ),
    );

pw.Widget _fact(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(children: [
        pw.SizedBox(
            width: 110,
            child: pw.Text(label,
                style: pw.TextStyle(
                    fontSize: 9,
                    color: _blue,
                    fontWeight: pw.FontWeight.bold))),
        pw.Expanded(
            child:
                pw.Text(value, style: const pw.TextStyle(fontSize: 9.5))),
      ]),
    );

pw.Widget _sectionTitle(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Text(text,
          style: pw.TextStyle(
              fontSize: 10,
              color: _accent,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1)),
    );

pw.Widget _bullet(String text, {PdfColor color = _accent}) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(children: [
        pw.Container(
            width: 4,
            height: 4,
            margin: const pw.EdgeInsets.only(right: 6),
            decoration:
                pw.BoxDecoration(color: color, shape: pw.BoxShape.circle)),
        pw.Expanded(
            child:
                pw.Text(text, style: const pw.TextStyle(fontSize: 9.5))),
      ]),
    );

/// Branded package/service brochure — customers download this from the
/// site; the admin downloads it per item from Packages & Services.
Future<void> printPackagePdf(TravelPackage p) async {
  final logo = await mfLogoImage();
  final doc = pw.Document();
  final isUmrah = p.category == PackageCategory.umrah;
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (_) => _footer(),
      build: (context) => [
        _header(logo, p.typeLabel.toUpperCase()),
        pw.SizedBox(height: 16),
        pw.Text(p.title,
            style: pw.TextStyle(
                fontSize: 20,
                color: _navy,
                fontWeight: pw.FontWeight.bold)),
        if (p.subtitle.isNotEmpty) ...[
          pw.SizedBox(height: 4),
          pw.Text(p.subtitle,
              style: const pw.TextStyle(
                  fontSize: 10.5, color: PdfColors.grey800)),
        ],
        if (p.description.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Text(p.description,
              style: const pw.TextStyle(
                  fontSize: 9.5, color: PdfColors.grey800)),
        ],
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: _paper,
            borderRadius: pw.BorderRadius.circular(8),
            border: pw.Border.all(color: _accentSoft, width: .8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (p.nights > 0) _fact('Duration', p.durationLabel),
              if (isUmrah && p.makkahHotel != null)
                _fact('Makkah hotel', p.makkahHotel!),
              if (isUmrah && p.madinahHotel != null)
                _fact('Madinah hotel', p.madinahHotel!),
              if (p.destination != null && p.destination!.isNotEmpty)
                _fact('Destination', p.destination!),
              for (final f in p.customFields) _fact(f.label, f.value),
              _fact('Price per person',
                  '${p.currency} ${_money.format(p.pricePkr)} (indicative)'),
            ],
          ),
        ),
        if (p.inclusions.isNotEmpty) ...[
          _sectionTitle('INCLUDED IN THIS PACKAGE'),
          for (final inc in p.inclusions) _bullet(inc),
        ],
        if (p.exclusions.isNotEmpty) ...[
          _sectionTitle('NOT INCLUDED'),
          for (final exc in p.exclusions)
            _bullet(exc, color: PdfColors.grey500),
        ],
        if (p.itinerary.isNotEmpty) ...[
          _sectionTitle('ITINERARY'),
          for (var i = 0; i < p.itinerary.length; i++)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: 16,
                    height: 16,
                    margin: const pw.EdgeInsets.only(right: 8),
                    decoration: const pw.BoxDecoration(
                        color: _navy, shape: pw.BoxShape.circle),
                    child: pw.Center(
                        child: pw.Text('${i + 1}',
                            style: const pw.TextStyle(
                                color: PdfColors.white, fontSize: 8))),
                  ),
                  pw.Expanded(
                      child: pw.Text(p.itinerary[i],
                          style: const pw.TextStyle(fontSize: 9.5))),
                ],
              ),
            ),
        ],
        if (p.requiredDocs.isNotEmpty) ...[
          _sectionTitle('REQUIRED DOCUMENTS'),
          for (final d in p.requiredDocs) _bullet(d, color: _blue),
        ],
        if (p.faqs.isNotEmpty) ...[
          _sectionTitle('FREQUENTLY ASKED QUESTIONS'),
          for (final f in p.faqs)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(f.question,
                      style: pw.TextStyle(
                          fontSize: 9.5,
                          color: _navy,
                          fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 1),
                  pw.Text(f.answer,
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey800)),
                ],
              ),
            ),
        ],
        pw.SizedBox(height: 16),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: .5),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Text(
              p.terms.isNotEmpty
                  ? p.terms
                  : 'Prices are indicative and confirmed by our team '
                      'based on travel dates, hotel availability and '
                      'group size. Book on our website or WhatsApp '
                      '+92 325 7359610.',
              style: const pw.TextStyle(
                  fontSize: 8.5, color: PdfColors.grey700)),
        ),
      ],
    ),
  );
  await Printing.layoutPdf(
      onLayout: (_) => doc.save(), name: '${p.title} — MavensFly');
}

/// Booking summary the customer downloads from the confirmation screen.
Future<void> printBookingPdf({
  required String reference,
  required TravelPackage package,
  required int travelers,
  required int totalPkr,
  DateTime? checkIn,
  DateTime? checkOut,
  required String paymentMethod,
}) async {
  final logo = await mfLogoImage();
  final doc = pw.Document();
  final d = DateFormat('d MMMM y');
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _header(logo, 'BOOKING SUMMARY'),
          pw.SizedBox(height: 20),
          pw.Center(
            child: pw.Column(children: [
              pw.Text('Booking reference',
                  style: const pw.TextStyle(
                      fontSize: 9, color: PdfColors.grey700)),
              pw.SizedBox(height: 2),
              pw.Text(reference,
                  style: pw.TextStyle(
                      fontSize: 22,
                      color: _navy,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 2)),
            ]),
          ),
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: _paper,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: _accentSoft, width: .8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _fact('Package', package.title),
                _fact('Duration', package.durationLabel),
                _fact('Travelers', '$travelers'),
                if (checkIn != null && checkOut != null)
                  _fact('Travel window',
                      '${d.format(checkIn)} → ${d.format(checkOut)}'),
                _fact('Payment method', paymentMethod),
                _fact('Total payable',
                    'PKR ${_money.format(totalPkr)} (indicative)'),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
              'Our team verifies your payment and documents, then '
              'confirms on WhatsApp. Keep this reference for all '
              'communication.',
              style: const pw.TextStyle(
                  fontSize: 9.5, color: PdfColors.grey800)),
          pw.Spacer(),
          _footer(),
        ],
      ),
    ),
  );
  await Printing.layoutPdf(
      onLayout: (_) => doc.save(), name: 'Booking $reference — MavensFly');
}
