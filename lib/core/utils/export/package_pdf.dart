import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../data/models/travel_package.dart';

const _navy = PdfColor.fromInt(0xFF102748);
const _blue = PdfColor.fromInt(0xFF004577);
const _accent = PdfColor.fromInt(0xFF1E78C8);
const _paper = PdfColor.fromInt(0xFFF2F6FC);

final _money = NumberFormat('#,##0', 'en_PK');

pw.Widget _header(String eyebrow) => pw.Container(
      padding: const pw.EdgeInsets.all(18),
      decoration: const pw.BoxDecoration(
        gradient: pw.LinearGradient(
          begin: pw.Alignment.topLeft,
          end: pw.Alignment.bottomRight,
          colors: [_navy, _blue],
        ),
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('MAVENSFLY TRAVEL AND TOURS',
                  style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.2)),
              pw.SizedBox(height: 2),
              pw.Text('Where Devotion Meets Destination',
                  style: const pw.TextStyle(
                      color: _accent, fontSize: 8.5)),
            ],
          ),
          pw.Text(eyebrow,
              style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold)),
        ],
      ),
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

/// Branded package brochure — customers download this from the site.
Future<void> printPackagePdf(TravelPackage p) async {
  final doc = pw.Document();
  final isUmrah = p.category == PackageCategory.umrah;
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (_) => _footer(),
      build: (context) => [
        _header(isUmrah ? 'UMRAH PACKAGE' : 'TOUR PACKAGE'),
        pw.SizedBox(height: 16),
        pw.Text(p.title,
            style: pw.TextStyle(
                fontSize: 20,
                color: _navy,
                fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text(p.subtitle,
            style: const pw.TextStyle(
                fontSize: 10.5, color: PdfColors.grey800)),
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: _paper,
            borderRadius: pw.BorderRadius.circular(8),
            border: pw.Border.all(color: _accent, width: .6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _fact('Duration', p.durationLabel),
              if (isUmrah && p.makkahHotel != null)
                _fact('Makkah hotel', p.makkahHotel!),
              if (isUmrah && p.madinahHotel != null)
                _fact('Madinah hotel', p.madinahHotel!),
              if (!isUmrah && p.destination != null)
                _fact('Destination', p.destination!),
              _fact('Price per person',
                  'PKR ${_money.format(p.pricePkr)} (indicative)'),
            ],
          ),
        ),
        if (p.inclusions.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text('INCLUDED IN THIS PACKAGE',
              style: pw.TextStyle(
                  fontSize: 10,
                  color: _accent,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 1)),
          pw.SizedBox(height: 6),
          for (final inc in p.inclusions)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Row(children: [
                pw.Container(
                    width: 4,
                    height: 4,
                    margin: const pw.EdgeInsets.only(right: 6),
                    decoration: const pw.BoxDecoration(
                        color: _accent, shape: pw.BoxShape.circle)),
                pw.Expanded(
                    child: pw.Text(inc,
                        style: const pw.TextStyle(fontSize: 9.5))),
              ]),
            ),
        ],
        if (p.itinerary.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text('ITINERARY',
              style: pw.TextStyle(
                  fontSize: 10,
                  color: _accent,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 1)),
          pw.SizedBox(height: 6),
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
        pw.SizedBox(height: 16),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: .5),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Text(
              'Prices are indicative and confirmed by our team based on '
              'travel dates, hotel availability and group size. Book on '
              'our website or WhatsApp +92 325 7359610.',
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
  final doc = pw.Document();
  final d = DateFormat('d MMMM y');
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _header('BOOKING SUMMARY'),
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
              border: pw.Border.all(color: _accent, width: .6),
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
