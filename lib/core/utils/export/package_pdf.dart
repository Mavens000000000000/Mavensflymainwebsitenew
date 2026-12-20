import '../../../core/utils/format.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/models/travel_package.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

final _money = MoneyFormat();

/// Shared footer with the print date preserved as the note line.
pw.Widget _footer([Map<String, dynamic>? docSettings]) => mfDocFooter(
    note: DateFormat('d MMMM y').format(DateTime.now()),
    docSettings: docSettings);

pw.Widget _fact(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(children: [
        pw.SizedBox(
            width: 110,
            child: pw.Text(label,
                style: pw.TextStyle(
                    fontSize: 9,
                    color: mfBlue,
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
              color: mfAccent,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1)),
    );

pw.Widget _bullet(String text, {PdfColor color = mfAccent}) => pw.Padding(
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
  final ds = await mfDocSettings();
  final doc = pw.Document(theme: await mfDocTheme());
  final isUmrah = p.category == PackageCategory.umrah;
  doc.addPage(
    pw.MultiPage(
      maxPages: 10000, // owner: unlimited — a long statement/ledger must never die at page 20
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (_) => _footer(ds),
      build: (context) => [
        mfDocHeader(docType: p.typeLabel, logo: logo),
        pw.SizedBox(height: 16),
        pw.Text(p.title,
            style: pw.TextStyle(
                fontSize: 20,
                color: mfNavy,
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
            color: mfPaper,
            borderRadius: pw.BorderRadius.circular(8),
            border: pw.Border.all(color: mfAccentSoft, width: .8),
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
                        color: mfNavy, shape: pw.BoxShape.circle),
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
          for (final d in p.requiredDocs) _bullet(d, color: mfBlue),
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
                          color: mfNavy,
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
  await deliverPdf(await doc.save(), '${p.title} — MavensFly');
}

/// Booking summary the customer downloads from the confirmation screen.
Future<void> printBookingPdf({
  required String reference,
  required TravelPackage package,
  required int travelers,
  required num totalPkr,
  DateTime? checkIn,
  DateTime? checkOut,
  required String paymentMethod,
}) async {
  final logo = await mfLogoImage();
  final ds = await mfDocSettings();
  final doc = pw.Document(theme: await mfDocTheme());
  final d = DateFormat('d MMMM y');
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          mfDocHeader(docType: 'BOOKING SUMMARY', logo: logo),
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
                      color: mfNavy,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 2)),
            ]),
          ),
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: mfPaper,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: mfAccentSoft, width: .8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _fact('Package', package.title),
                _fact('Duration', package.durationLabel),
                _fact('Travelers', '$travelers'),
                if (checkIn != null && checkOut != null)
                  _fact('Travel window',
                      '${d.format(checkIn)} – ${d.format(checkOut)}'),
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
          _footer(ds),
        ],
      ),
    ),
  );
  await deliverPdf(await doc.save(), 'Booking $reference — MavensFly');
}
