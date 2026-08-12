/// Branded customer quotation — the desk's approved (or shortlisted)
/// rate as an A4 document the customer can hold, forward, and pay
/// against.
///
/// CONTAINS THE SELLING PRICE ONLY. The supplier's identity, their cost
/// and our margin are desk-internal and never printed: a quotation that
/// names the wholesale vendor invites the customer to go direct, and one
/// that shows cost+margin re-prices every future booking. The caller
/// passes `sellingPkr` explicitly for exactly that reason — there is no
/// code path from the vendor's raw rate to this page.
library;

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../data/models/hotel_procurement.dart';
import 'pdf_branding.dart';

final _money = NumberFormat('#,##0', 'en_PK');
final _date = DateFormat('d MMMM y');

const _navy = PdfColor.fromInt(0xFF102748);
const _blue = PdfColor.fromInt(0xFF004577);
const _accent = PdfColor.fromInt(0xFF1E78C8);
const _accentSoft = PdfColor.fromInt(0xFF8FC1F0);
const _band = PdfColor.fromInt(0xFFE8F2FC);
const _paper = PdfColor.fromInt(0xFFF7FAFD);

/// The WhatsApp message that accompanies the PDF when the desk sends
/// the quotation to the customer's own number. One source of truth so
/// the chat message and the document can never disagree on the figure.
String quotationWhatsAppMessage({
  required HotelRequest request,
  required VendorQuote quote,
  required int sellingPkr,
}) {
  final serviceLine = switch (request.service) {
    'transport' => 'transport in ${request.city}',
    'flight' => 'flights (${request.city})',
    _ => 'your stay in ${request.city}'
        '${request.hotelName.isNotEmpty ? ' — ${request.hotelName}' : ''}',
  };
  return 'Assalam o Alaikum ${request.customerName}!\n\n'
      'MavensFly quotation for $serviceLine '
      '(request ${request.number}):\n\n'
      'Total: PKR ${_money.format(sellingPkr)}'
      '${quote.roomType.isNotEmpty ? '\nRoom: ${quote.roomType}' : ''}'
      '${quote.mealPlan.isNotEmpty ? '\nMeals: ${quote.mealPlan}' : ''}'
      '${quote.validity.isNotEmpty ? '\nValid: ${quote.validity}' : ''}'
      '\n\nThe detailed quotation PDF is attached. No payment is due '
      'until you confirm — reply here to book or ask anything.';
}

/// Renders and opens the print/save dialog for the quotation.
Future<void> printQuotationPdf({
  required HotelRequest request,
  required VendorQuote quote,
  required int sellingPkr,
  Map<String, dynamic>? docSettings,
}) async {
  final logo = await mfLogoImage();
  String setting(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  final terms = setting(
      'quotationTerms',
      'This quotation is indicative until confirmed in writing and is '
          'subject to availability at the time of booking. No payment is '
          'due until MavensFly confirms your booking in writing. '
          '$kDefaultTerms');
  final footerLine = setting('quotationFooter',
      'Reply on WhatsApp to confirm — we hold nothing without your word.');
  final validityLine = quote.validity.isNotEmpty
      ? quote.validity
      : setting('quotationValidity', '7 days from the date above');

  final serviceLabel = switch (request.service) {
    'transport' => 'Transport',
    'flight' => 'Air Tickets',
    'groupTicket' => 'Group Tickets',
    _ => 'Hotel Reservation',
  };

  // Service-specific detail rows. Empty values are dropped so the table
  // never prints a labelled blank.
  final details = <(String, String)>[
    ('Request No', request.number),
    ('Service', serviceLabel),
    if (request.hotelName.isNotEmpty) ('Hotel', request.hotelName),
    (
      'Destination',
      '${request.city}${request.country.isNotEmpty ? ', ${request.country}' : ''}'
    ),
    if (request.service == 'hotel') ...[
      ('Check-in', _date.format(request.checkIn)),
      ('Check-out', _date.format(request.checkOut)),
      ('Nights', '${request.nights}'),
      ('Rooms', '${request.rooms}'),
      (
        'Guests',
        '${request.adults} adult${request.adults == 1 ? '' : 's'}'
            '${request.children > 0 ? ' · ${request.children} child'
                '${request.children == 1 ? '' : 'ren'}' : ''}'
      ),
      if (quote.roomType.isNotEmpty) ('Room type', quote.roomType),
      if (quote.mealPlan.isNotEmpty)
        ('Meal plan', quote.mealPlan)
      else if (request.mealPlan.isNotEmpty)
        ('Meal plan', request.mealPlan),
      if (request.stars > 0) ('Category', '${request.stars}-star'),
      if (request.maxDistance.isNotEmpty)
        ('Distance', request.maxDistance),
    ] else ...[
      ('Travel date', _date.format(request.checkIn)),
      (
        'Travellers',
        '${request.adults + request.children}'
      ),
      if (quote.roomType.isNotEmpty) ('Details', quote.roomType),
    ],
  ];

  final pdf = pw.Document();
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              if (logo != null)
                pw.Image(logo, height: 48)
              else
                pw.Text('MAVENS FLY',
                    style: pw.TextStyle(
                        color: _navy,
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 2)),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('QUOTATION',
                      style: pw.TextStyle(
                          color: _navy,
                          fontSize: 20,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 2.5)),
                  pw.SizedBox(height: 3),
                  pw.Text(request.number,
                      style: const pw.TextStyle(
                          color: _blue, fontSize: 10)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Container(
              height: 2.2,
              decoration: const pw.BoxDecoration(
                  gradient: pw.LinearGradient(
                      colors: [_accent, _accentSoft]))),
          pw.SizedBox(height: 18),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('PREPARED FOR',
                      style: pw.TextStyle(
                          color: _accent,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.5)),
                  pw.SizedBox(height: 3),
                  pw.Text(request.customerName,
                      style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: _navy)),
                  if (request.phone.isNotEmpty)
                    pw.Text(request.phone,
                        style: const pw.TextStyle(fontSize: 9.5)),
                  if (request.email.isNotEmpty)
                    pw.Text(request.email,
                        style: const pw.TextStyle(fontSize: 9.5)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Date: ${_date.format(DateTime.now())}',
                      style: const pw.TextStyle(fontSize: 9.5)),
                  pw.Text('Valid: $validityLine',
                      style: const pw.TextStyle(fontSize: 9.5)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: ['Detail', 'Description'],
            data: [
              for (final (label, value) in details) [label, value],
            ],
            headerStyle: pw.TextStyle(
                color: _navy, fontSize: 9, fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(
              color: _band,
              border: pw.Border(
                  bottom: pw.BorderSide(color: _accent, width: 0.8)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            oddRowDecoration: const pw.BoxDecoration(color: _paper),
            border: null,
            columnWidths: {
              0: const pw.FlexColumnWidth(1.2),
              1: const pw.FlexColumnWidth(3),
            },
            cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8, vertical: 6),
          ),
          pw.SizedBox(height: 14),
          // The number. One figure, customer-facing, tax-inclusive as
          // quoted — no cost, no margin, no supplier.
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(
                horizontal: 16, vertical: 14),
            decoration: pw.BoxDecoration(
              color: _paper,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _accentSoft, width: 0.8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('TOTAL — ${serviceLabel.toUpperCase()}',
                    style: pw.TextStyle(
                        color: _navy,
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.2)),
                pw.Text('PKR ${_money.format(sellingPkr)}',
                    style: pw.TextStyle(
                        color: _navy,
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          if (quote.notes.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text('Notes: ${quote.notes}',
                style: const pw.TextStyle(fontSize: 8.5)),
          ],
          pw.Spacer(),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: .5),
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
                pw.Text(terms,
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
              pw.Text(footerLine,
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
      name: 'Quotation-${request.number}');
}
