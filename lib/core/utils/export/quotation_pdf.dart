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

const _band = PdfColor.fromInt(0xFFE8F2FC);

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

  final pdf = pw.Document(theme: await mfDocTheme());
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          mfDocHeader(
              docType: 'QUOTATION',
              number: request.number,
              logo: logo),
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
                          color: mfAccent,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.5)),
                  pw.SizedBox(height: 3),
                  pw.Text(request.customerName,
                      style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: mfNavy)),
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
                color: mfNavy, fontSize: 9, fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(
              color: _band,
              border: pw.Border(
                  bottom: pw.BorderSide(color: mfAccent, width: 0.8)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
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
              color: mfPaper,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: mfAccentSoft, width: 0.8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('TOTAL — ${serviceLabel.toUpperCase()}',
                    style: pw.TextStyle(
                        color: mfNavy,
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.2)),
                pw.Text('PKR ${_money.format(sellingPkr)}',
                    style: pw.TextStyle(
                        color: mfNavy,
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
                        color: mfNavy,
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
          mfDocFooter(note: footerLine, docSettings: docSettings),
        ],
      ),
    ),
  );

  await Printing.layoutPdf(
      onLayout: (_) => pdf.save(),
      name: 'Quotation-${request.number}');
}
