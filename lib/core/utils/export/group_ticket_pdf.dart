import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../data/models/group_ticket.dart';
import 'pdf_branding.dart';

final _money = NumberFormat('#,##0', 'en_PK');

const _navy = PdfColor.fromInt(0xFF102748);
const _blue = PdfColor.fromInt(0xFF004577);
const _accent = PdfColor.fromInt(0xFF1E78C8);
const _paper = PdfColor.fromInt(0xFFF7FAFD);

/// Branded fare sheet for one group ticket — clean, light, print-ready.
Future<void> printGroupTicketPdf(GroupTicket t) async {
  final logo = await mfLogoImage();
  final pdf = pw.Document();
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (logo != null) pw.Image(logo, height: 44),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('GROUP FARE',
                      style: pw.TextStyle(
                          color: _navy,
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 2)),
                  pw.Text(
                      '${t.tripType.label} · ${t.cabinClass}',
                      style:
                          const pw.TextStyle(color: _blue, fontSize: 10)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
              height: 2,
              decoration: const pw.BoxDecoration(
                  gradient: pw.LinearGradient(
                      colors: [_accent, PdfColor.fromInt(0xFF8FC1F0)]))),
          pw.SizedBox(height: 18),
          pw.Text(
              '${t.headlineAirline}  —  ${t.routeLabel}',
              style: pw.TextStyle(
                  color: _navy,
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: [
              'Airline', 'Flight', 'From', 'To', 'Date', 'Departs',
              'Arrives'
            ],
            data: [
              for (final s in t.segments)
                [
                  s.airline, s.flightNo, s.fromCity, s.toCity,
                  s.departDate, s.departTime, s.arriveTime
                ],
            ],
            headerStyle: pw.TextStyle(
                color: _navy,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFE8F2FC),
              border: pw.Border(
                  bottom: pw.BorderSide(color: _accent, width: 0.8)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            oddRowDecoration: const pw.BoxDecoration(color: _paper),
            border: null,
            cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8, vertical: 6),
          ),
          pw.SizedBox(height: 16),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _fact('Baggage', t.baggage),
                    _fact('Seats available',
                        '${t.seatsAvailable} of ${t.seatsTotal}'),
                    _fact('Status', GroupTicket.statusLabel(t.status)),
                    if (t.notes.isNotEmpty) _fact('Notes', t.notes),
                  ],
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
                decoration: pw.BoxDecoration(
                  color: const PdfColor.fromInt(0xFFE8F2FC),
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: _accent, width: 0.8),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('PER SEAT',
                        style: pw.TextStyle(
                            color: _blue,
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 1.5)),
                    pw.SizedBox(height: 2),
                    pw.Text(
                        '${t.currency} ${_money.format(t.sellingPrice)}',
                        style: pw.TextStyle(
                            color: _navy,
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          pw.Spacer(),
          if (t.terms.isNotEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border:
                    pw.Border.all(color: PdfColors.grey400, width: .5),
                borderRadius: pw.BorderRadius.circular(5),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('TERMS & CONDITIONS',
                      style: pw.TextStyle(
                          color: _navy,
                          fontSize: 7.5,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.2)),
                  pw.SizedBox(height: 2),
                  pw.Text(t.terms,
                      style: const pw.TextStyle(
                          fontSize: 7.5, color: PdfColors.grey800)),
                ],
              ),
            ),
          pw.SizedBox(height: 8),
          pw.Divider(color: _accent, thickness: 0.6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('mavensflytravel.com  ·  WhatsApp +92 325 7359610',
                  style: const pw.TextStyle(fontSize: 8)),
              pw.Text('Seats are subject to availability.',
                  style: const pw.TextStyle(
                      fontSize: 8, color: PdfColors.grey700)),
            ],
          ),
        ],
      ),
    ),
  );
  await Printing.layoutPdf(
      onLayout: (_) => pdf.save(),
      name: 'group-fare-${t.routeLabel.replaceAll(' ', '')}');
}

pw.Widget _fact(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 110,
            child: pw.Text(label.toUpperCase(),
                style: pw.TextStyle(
                    fontSize: 7.5,
                    color: _blue,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1)),
          ),
          pw.Expanded(
              child: pw.Text(value,
                  style: const pw.TextStyle(fontSize: 9.5))),
        ],
      ),
    );
