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

import '../../../core/utils/format.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/models/hotel_procurement.dart';
import '../../../data/models/procurement.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

final _money = MoneyFormat();
final _date = DateFormat('d MMMM y');

const _band = PdfColor.fromInt(0xFFE8F2FC);

/// One drawable flight segment off the reviewed ticket map.
class _Seg {
  const _Seg({
    this.from = '',
    this.to = '',
    this.departDate = '',
    this.departTime = '',
    this.arriveDate = '',
    this.arriveTime = '',
    this.duration = '',
    this.stops = -1,
    this.airline = '',
    this.flightNumber = '',
  });
  final String from, to, departDate, departTime, arriveDate, arriveTime;
  final String duration, airline, flightNumber;
  final int stops;
}

/// The quote's reviewed ticket reshaped into outbound + return segments
/// — same derivation as the server's quote-doc-model, so both documents
/// draw the same journey. Empty when the quote carries no ticket.
List<_Seg> _ticketSegments(Map<String, dynamic> ticket) {
  String s(String k) => (ticket[k] as String?)?.trim() ?? '';
  final segs = <_Seg>[];
  if (s('fromAirport').isNotEmpty ||
      s('toAirport').isNotEmpty ||
      s('airline').isNotEmpty) {
    segs.add(
      _Seg(
        from: s('fromAirport'),
        to: s('toAirport'),
        departDate: s('departDate'),
        departTime: s('departTime'),
        arriveDate: s('arriveDate'),
        arriveTime: s('arriveTime'),
        duration: s('duration'),
        stops: (ticket['stops'] as num?)?.toInt() ?? -1,
        airline: s('airline'),
        flightNumber: s('flightNumber'),
      ),
    );
  }
  if (s('returnDepartDate').isNotEmpty || s('returnFlightNumber').isNotEmpty) {
    segs.add(
      _Seg(
        from: s('toAirport'),
        to: s('fromAirport'),
        departDate: s('returnDepartDate'),
        departTime: s('returnDepartTime'),
        arriveDate: s('returnArriveDate'),
        arriveTime: s('returnArriveTime'),
        airline: s('airline'),
        flightNumber: s('returnFlightNumber'),
      ),
    );
  }
  return segs;
}

/// The WhatsApp message that accompanies the PDF when the desk sends
/// the quotation to the customer's own number. One source of truth so
/// the chat message and the document can never disagree on the figure.
String quotationWhatsAppMessage({
  required HotelRequest request,
  required VendorQuote quote,
  required num sellingPkr,
}) {
  final serviceLine = switch (request.service) {
    'transport' => 'transport in ${request.city}',
    'flight' => 'flights (${request.city})',
    _ =>
      'your stay in ${request.city}'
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
  required num sellingPkr,
  Map<String, dynamic>? docSettings,
  Map<String, dynamic>? bankDetails,
}) async {
  final logo = await mfLogoImage();
  docSettings ??= await mfDocSettings();
  String setting(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  final terms = setting(
    'quotationTerms',
    'This quotation is indicative until confirmed in writing and is '
        'subject to availability at the time of booking. No payment is '
        'due until MavensFly confirms your booking in writing. '
        '$kDefaultTerms',
  );
  final footerLine = setting(
    'quotationFooter',
    'Reply on WhatsApp to confirm — we hold nothing without your word.',
  );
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
      '${request.city}${request.country.isNotEmpty ? ', ${request.country}' : ''}',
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
                      '${request.children == 1 ? '' : 'ren'}' : ''}',
      ),
      if (quote.roomType.isNotEmpty) ('Room type', quote.roomType),
      if (quote.mealPlan.isNotEmpty)
        ('Meal plan', quote.mealPlan)
      else if (request.mealPlan.isNotEmpty)
        ('Meal plan', request.mealPlan),
      if (request.stars > 0) ('Category', '${request.stars}-star'),
      if (request.maxDistance.isNotEmpty) ('Distance', request.maxDistance),
    ] else ...[
      ('Travel date', _date.format(request.checkIn)),
      ('Travellers', '${request.adults + request.children}'),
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
            // Customer-facing status vocabulary, mapped from the
            // request lifecycle: a quotation in hand is QUOTED, a
            // confirmed/completed booking prints CONFIRMED, a
            // cancelled request says so.
            status: switch (request.status) {
              RequestStatus.confirmed || RequestStatus.completed => 'CONFIRMED',
              RequestStatus.paymentPending => 'PENDING',
              RequestStatus.cancelled => 'CANCELLED',
              _ => 'QUOTED',
            },
            logo: logo,
          ),
          pw.SizedBox(height: 18),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'PREPARED FOR',
                    style: pw.TextStyle(
                      color: mfAccent,
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.5,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    request.customerName,
                    style: pw.TextStyle(
                      fontSize: 17,
                      fontWeight: pw.FontWeight.bold,
                      color: mfNavy,
                    ),
                  ),
                  if (request.phone.isNotEmpty)
                    pw.Text(
                      request.phone,
                      style: const pw.TextStyle(fontSize: 10.5),
                    ),
                  if (request.email.isNotEmpty)
                    pw.Text(
                      request.email,
                      style: const pw.TextStyle(fontSize: 10.5),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Date: ${_date.format(DateTime.now())}',
                    style: const pw.TextStyle(fontSize: 10.5),
                  ),
                  pw.Text(
                    'Valid: $validityLine',
                    style: const pw.TextStyle(fontSize: 10.5),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          // The reviewed ticket's itinerary, airline-style: one card
          // per segment (outbound + return), big city codes, times and
          // the airline/flight identity — the same facts the server
          // proforma draws, so the desk-printed and auto-sent
          // quotations for one request finally match.
          for (final seg in _ticketSegments(quote.ticket)) ...[
            pw.Container(
              width: double.infinity,
              margin: const pw.EdgeInsets.only(bottom: 8),
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 10,
              ),
              decoration: pw.BoxDecoration(
                color: mfPaper,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: mfAccentSoft, width: 0.6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'FLIGHT ITINERARY',
                        style: pw.TextStyle(
                          fontSize: 8,
                          color: mfAccent,
                          letterSpacing: 1.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        [
                          seg.airline,
                          seg.flightNumber,
                        ].where((s) => s.isNotEmpty).join('  '),
                        style: pw.TextStyle(
                          fontSize: 11,
                          color: mfNavy,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 6),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            seg.from.isEmpty ? '—' : seg.from,
                            style: pw.TextStyle(
                              fontSize: 17,
                              color: mfNavy,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.Text(
                            [
                              seg.departDate,
                              seg.departTime,
                            ].where((s) => s.isNotEmpty).join('  '),
                            style: const pw.TextStyle(
                              fontSize: 9.5,
                              color: mfInk,
                            ),
                          ),
                        ],
                      ),
                      pw.Column(
                        children: [
                          pw.Text(
                            seg.stops == 0
                                ? 'Direct'
                                : seg.stops > 0
                                ? '${seg.stops} stop'
                                      '${seg.stops > 1 ? 's' : ''}'
                                : '',
                            style: const pw.TextStyle(
                              fontSize: 9.5,
                              color: mfInk,
                            ),
                          ),
                          pw.Container(
                            width: 120,
                            height: 1,
                            margin: const pw.EdgeInsets.symmetric(vertical: 3),
                            color: mfAccent,
                          ),
                          pw.Text(
                            seg.duration,
                            style: const pw.TextStyle(
                              fontSize: 9.5,
                              color: mfInk,
                            ),
                          ),
                        ],
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text(
                            seg.to.isEmpty ? '—' : seg.to,
                            style: pw.TextStyle(
                              fontSize: 17,
                              color: mfNavy,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.Text(
                            [
                              seg.arriveDate,
                              seg.arriveTime,
                            ].where((s) => s.isNotEmpty).join('  '),
                            style: const pw.TextStyle(
                              fontSize: 9.5,
                              color: mfInk,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          pw.TableHelper.fromTextArray(
            headers: ['Detail', 'Description'],
            data: [
              for (final (label, value) in details) [label, value],
            ],
            headerStyle: pw.TextStyle(
              color: mfNavy,
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: _band,
              border: pw.Border(
                bottom: pw.BorderSide(color: mfAccent, width: 0.8),
              ),
            ),
            cellStyle: const pw.TextStyle(fontSize: 10.5),
            oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
            border: null,
            columnWidths: {
              0: const pw.FlexColumnWidth(1.2),
              1: const pw.FlexColumnWidth(3),
            },
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
          ),
          pw.SizedBox(height: 14),
          // The number. One figure, customer-facing, tax-inclusive as
          // quoted — no cost, no margin, no supplier.
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            decoration: pw.BoxDecoration(
              color: mfPaper,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: mfAccentSoft, width: 0.8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'TOTAL — ${serviceLabel.toUpperCase()}',
                  style: pw.TextStyle(
                    color: mfNavy,
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                pw.Text(
                  'PKR ${_money.format(sellingPkr)}',
                  style: pw.TextStyle(
                    color: mfNavy,
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          if (quote.notes.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text(
              'Notes: ${quote.notes}',
              style: const pw.TextStyle(fontSize: 9.5),
            ),
          ],
          // Payment block — the same settings/payment facts the server
          // proforma prints, so a customer holding both documents sees
          // one set of bank details.
          if (bankDetails != null &&
              ((bankDetails['bankName'] as String?)?.isNotEmpty == true ||
                  (bankDetails['iban'] as String?)?.isNotEmpty == true)) ...[
            pw.SizedBox(height: 10),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              decoration: pw.BoxDecoration(
                color: mfPaper,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: mfLine, width: 0.6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'PAYMENT — BANK TRANSFER',
                    style: pw.TextStyle(
                      color: mfNavy,
                      fontSize: 8.5,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    [
                      if ((bankDetails['bankName'] as String?)?.isNotEmpty ==
                          true)
                        'Bank: ${bankDetails['bankName']}',
                      if ((bankDetails['accountTitle'] as String?)
                              ?.isNotEmpty ==
                          true)
                        'Title: ${bankDetails['accountTitle']}',
                      if ((bankDetails['iban'] as String?)?.isNotEmpty == true)
                        'IBAN: ${bankDetails['iban']}',
                    ].join('   ·   '),
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                ],
              ),
            ),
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
                pw.Text(
                  'TERMS & CONDITIONS',
                  style: pw.TextStyle(
                    color: mfNavy,
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  terms,
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey800,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          mfDocFooter(note: footerLine, docSettings: docSettings),
        ],
      ),
    ),
  );

  await deliverPdf(await pdf.save(), 'Quotation-${request.number}');
}
