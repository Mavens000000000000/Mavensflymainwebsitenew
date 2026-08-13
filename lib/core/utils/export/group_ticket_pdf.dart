import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../data/models/group_ticket.dart';
import 'pdf_branding.dart';

final _money = NumberFormat('#,##0', 'en_PK');

/// Branded fare sheet for one group ticket — clean, light, print-ready.
Future<void> printGroupTicketPdf(GroupTicket t) async {
  final logo = await mfLogoImage();
  final ds = await mfDocSettings();
  final pdf = pw.Document(theme: await mfDocTheme());
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          mfDocHeader(
              docType: 'GROUP FARE',
              number: '${t.tripType.label} · ${t.cabinClass}',
              logo: logo),
          pw.SizedBox(height: 18),
          pw.Text(
              '${t.headlineAirline}  —  ${t.routeLabel}',
              style: pw.TextStyle(
                  color: mfNavy,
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
                color: mfNavy,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFE8F2FC),
              border: pw.Border(
                  bottom: pw.BorderSide(color: mfAccent, width: 0.8)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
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
                  border: pw.Border.all(color: mfAccent, width: 0.8),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('PER SEAT',
                        style: pw.TextStyle(
                            color: mfBlue,
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 1.5)),
                    pw.SizedBox(height: 2),
                    pw.Text(
                        '${t.currency} ${_money.format(t.sellingPrice)}',
                        style: pw.TextStyle(
                            color: mfNavy,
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
                          color: mfNavy,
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
          mfDocFooter(note: 'Seats are subject to availability.',
              docSettings: ds),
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
                    color: mfBlue,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1)),
          ),
          pw.Expanded(
              child: pw.Text(value,
                  style: const pw.TextStyle(fontSize: 9.5))),
        ],
      ),
    );
