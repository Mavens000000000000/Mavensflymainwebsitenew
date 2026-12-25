import '../../../core/utils/format.dart';
import '../../../data/airports.dart';
import '../speed_log.dart';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/invoice_service_lines.dart'
    show
        isLegacyPerPersonTransport,
        isTransportLine,
        kRupeeSourceLabel,
        perPersonCalculation,
        vehiclesOnInvoiceLine;
import '../../../data/models/cms_models.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

final _money = MoneyFormat();
final _date = DateFormat('d MMMM y');

/// A receipt's foreign total as its line writes it: the decimals the
/// amount was kept with, up to four, and never fewer than two. `200` is
/// `200.00`, `276.44` stays, and `177.7146` is not cut to `177.71` beside
/// a line that says `177.7146`.
String fxTotalText(num v) {
  var s = v.toStringAsFixed(4);
  final dot = s.indexOf('.');
  while (s.endsWith('0') && s.length - dot - 1 > 2) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

const _band = PdfColor.fromInt(0xFFE8F2FC);

/// Branded A4 invoice/receipt → browser print & save-as-PDF dialog.
///
/// Light premium layout: color logo left, a clean document heading
/// right (Invoice / Official Receipt — never repeating the company name
/// beside the logo), one accent rule, airy tables, full B2B/B2C and
/// discount/margin/tax/paid/balance support.
Future<void> printInvoicePdf(
  InvoiceDoc doc, {
  Map<String, dynamic>? bankDetails,
  Map<String, dynamic>? docSettings,
}) async {
  await timed(
    doc.kind == 'receipt' ? 'Receipt PDF' : 'Invoice PDF',
    () async => deliverPdf(
      await buildInvoicePdfBytes(
        doc,
        bankDetails: bankDetails,
        docSettings: docSettings,
      ),
      invoicePdfTitle(doc),
    ),
  );
}

/// The same document opened in a browser tab, to read before sending.
Future<void> previewInvoicePdf(
  InvoiceDoc doc, {
  Map<String, dynamic>? bankDetails,
  Map<String, dynamic>? docSettings,
}) async {
  await timed(
    doc.kind == 'receipt' ? 'Receipt preview' : 'Invoice preview',
    () async => previewPdf(
      await buildInvoicePdfBytes(
        doc,
        bankDetails: bankDetails,
        docSettings: docSettings,
      ),
      invoicePdfTitle(doc),
    ),
  );
}

/// The file title of an invoice or receipt PDF.
String invoicePdfTitle(InvoiceDoc doc) => '${doc.number}-${doc.customerName}';

/// The agency under the name of who paid, on a receipt: '' when it only says
/// the name again, as the account of an agent does.
String agencyLine(InvoiceDoc doc) {
  String said(String v) =>
      v.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return doc.kind == 'receipt' && said(doc.agencyName) == said(doc.customerName)
      ? ''
      : doc.agencyName;
}

/// The same document as bytes, for Print and for Send email.
Future<Uint8List> buildInvoicePdfBytes(
  InvoiceDoc doc, {
  Map<String, dynamic>? bankDetails,
  Map<String, dynamic>? docSettings,
}) async {
  final isReceipt = doc.kind == 'receipt';
  final isB2b = doc.isB2b;
  final logo = await mfLogoImage();
  docSettings ??= await mfDocSettings();
  String setting(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  final terms = doc.terms.isNotEmpty
      ? doc.terms
      : setting('terms', kDefaultTerms);
  final footerLine = setting(
    isReceipt ? 'receiptFooter' : 'invoiceFooter',
    isReceipt
        ? 'JazakAllah for your payment.'
        : 'This invoice is valid for 7 days.',
  );
  final signatureLabel = setting('signatureLabel', 'Authorized Signature');
  final heading = isReceipt ? 'OFFICIAL RECEIPT' : 'INVOICE';

  // An invoice priced in SAR or USD (its prices typed in that currency)
  // prints in it: its prices and totals, then its one rate of exchange
  // and what the total comes to in rupees. A line at 0 (a complimentary
  // item) prints as 0 in that currency. Decided as the editor decides
  // it (review RV-INV-4). Lines kept in rupees (an invoice made from a
  // quotation: no line has a foreign price) print in rupees as before.
  final inFx =
      !isReceipt && doc.isForeign && doc.items.any((i) => i.unitFx > 0);
  final cur = inFx ? doc.currency : 'PKR';
  num lineFx(InvoiceItem i) => money2(i.qty * i.unitFx);
  final subtotalFx = inFx
      ? money2(doc.items.fold<num>(0, (a, i) => a + lineFx(i)))
      : 0;

  pw.Widget totalLine(
    String label,
    num amount, {
    bool bold = false,
    PdfColor? color,
    String currency = 'PKR',
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: bold ? 10 : 9,
              color: color ?? (bold ? mfNavy : PdfColors.grey800),
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            '$currency ${_money.format(amount)}',
            style: pw.TextStyle(
              fontSize: bold ? 10.5 : 9,
              color: color ?? (bold ? mfNavy : PdfColors.grey800),
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  const body = pw.TextStyle(fontSize: 9.5);
  pw.Widget cell(pw.Widget child, int column) => pw.Container(
    alignment: switch (column) {
      0 || 2 => pw.Alignment.topCenter,
      3 || 4 => pw.Alignment.topRight,
      _ => pw.Alignment.topLeft,
    },
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: child,
  );

  // The service in bold, then every fact of it: label and value, two
  // to a row. A line typed by hand prints as it was typed.
  pw.Widget itemCell(InvoiceItem item) {
    // On an invoice in SAR no line prints a rate of its own: the
    // invoice's one rate is printed under the total.
    // Every entered fact prints, labelled (owner, 25 Dec): the
    // statement's tidy suppression dropped guest, hotel, city and
    // check-in from a comma-summary line because its title already
    // ran them together. The invoice is the document of record.
    var shown = [
      for (final d in item.invoiceDetails)
        if (d.label != kRupeeSourceLabel &&
            !(inFx && (d.label == 'Rate of exchange' || d.label == 'ROE')))
          d,
    ];
    // Facts stand in reading order whatever order the form kept
    // them: who, what, where, then check-in beside check-out.
    const order = [
      'Guest name', 'Passenger name', 'Hotel', 'City', 'Room category',
      'Room type', 'Check-in', 'Check-out', 'Nights', 'Rooms', 'Adults',
      'Children', 'Infants', 'Guests', 'Meal plan', 'Booking reference',
      'Confirmation number', 'Visa type', 'Country', 'Sector', 'Airline',
      'PNR', 'Ticket number', 'Travel date', 'Return date', 'Pickup',
      'Drop-off', 'Vehicle', 'Package', 'Destination', 'Description',
      'Calculation', 'Priced at',
    ];
    int rank(ItemDetail d) {
      final i = order.indexOf(d.label);
      return i < 0 ? 50 : i;
    }

    final indexed = shown.indexed.toList()
      ..sort((a, b) {
        final byRank = rank(a.$2).compareTo(rank(b.$2));
        return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
      });
    shown = [for (final e in indexed) e.$2];
    // A hotel stay says its nights: entered, or the days between
    // the entered check-in and check-out when the form kept only
    // those. Nothing is invented beyond that subtraction.
    if (!shown.any((d) => d.label == 'Nights')) {
      DateTime? day(String label) {
        for (final d in shown) {
          if (d.label == label) return DateTime.tryParse(d.value.trim());
        }
        return null;
      }

      final from = day('Check-in'), to = day('Check-out');
      if (from != null && to != null && to.isAfter(from)) {
        final nights = to.difference(from).inDays;
        final at = shown.indexWhere((d) => d.label == 'Check-out');
        shown = [
          ...shown.sublist(0, at + 1),
          ItemDetail('Nights', '$nights'),
          ...shown.sublist(at + 1),
        ];
      }
    }
    // The entered detail after the heading ("Visa · Umrah Visa ·
    // Saudia · 15 Days …") must print even when the line also carries
    // facts (e.g. only "Travellers 3"): dropping it left invoices
    // reading just the heading. Segments a fact already says are
    // not repeated.
    final rest = item.enteredDetailSegments;
    final facts = [
      // The entered facts first, in the order they were entered:
      // guest, hotel, city, check-in, check-out, nights, adults,
      // room category — then the money working.
      ...shown.where((d) => d.label != 'Priced at'),
      // Always: however many facts the line carries, the entered
      // hotel / airline / visa wording prints (owner, 19 Dec).
      if (rest.isNotEmpty) ItemDetail('Details', rest.join(' · ')),
      // Per service — per person, except transport whose rate is
      // per vehicle for the route (owner rule). A hotel line's
      // figure is its per-person share of the room total, labelled
      // as such.
      if (!isReceipt)
        ItemDetail(
          isTransportLine(item) ? 'Per vehicle' : 'Per person',
          perPersonCalculation(
            item,
            currency: cur,
            total: inFx ? lineFx(item) : item.totalPkr,
            unit: inFx ? item.unitFx : item.unitPkr,
          ),
        ),
      ...shown.where((d) => d.label == 'Priced at'),
    ];
    if (facts.isEmpty && rest.isEmpty) {
      return pw.Text(withCityNames(item.title), style: body);
    }
    // An entered date prints as a date a customer reads
    // (23 Dec 2026), not as the form stored it (2026-12-23).
    String shownValue(ItemDetail d) {
      if (d.label.toLowerCase().contains('date') ||
          d.label == 'Check-in' ||
          d.label == 'Check-out') {
        final parsed = DateTime.tryParse(d.value.trim());
        if (parsed != null) return DateFormat('d MMM y').format(parsed);
      }
      return d.value;
    }

    pw.Widget fact(ItemDetail d) => pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(
            text: '${d.label}  ',
            style: const pw.TextStyle(fontSize: 8, color: mfMuted),
          ),
          pw.TextSpan(
            text: withCityNames(shownValue(d)),
            style: const pw.TextStyle(fontSize: 9, color: mfInk),
          ),
        ],
      ),
    );
    // A name with a passport, or a whole flight, takes the full width.
    bool wide(ItemDetail d) =>
        d.value.length > 30 ||
        d.label.startsWith('Traveller') ||
        RegExp(r'^Flight \d').hasMatch(d.label);
    final rows = <(ItemDetail, ItemDetail?)>[];
    for (var k = 0; k < facts.length; k++) {
      final next = k + 1 < facts.length ? facts[k + 1] : null;
      if (wide(facts[k]) || next == null || wide(next)) {
        rows.add((facts[k], null));
      } else {
        rows.add((facts[k], next));
        k++;
      }
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          item.invoiceHeading,
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: pw.FontWeight.bold,
            color: mfNavy,
          ),
        ),
        pw.SizedBox(height: 3),
        if (facts.isEmpty)
          pw.Text(
            rest.join('  ·  '),
            style: const pw.TextStyle(fontSize: 8.5, color: mfInk),
          )
        else
          for (final row in rows)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(child: fact(row.$1)),
                  if (row.$2 != null || !wide(row.$1)) ...[
                    pw.SizedBox(width: 8),
                    pw.Expanded(
                      child: row.$2 == null
                          ? pw.SizedBox()
                          : fact(row.$2!),
                    ),
                  ],
                ],
              ),
            ),
      ],
    );
  }

  final pdf = pw.Document(theme: await mfDocTheme());
  pdf.addPage(
    pw.MultiPage(
      maxPages:
          10000, // owner: unlimited — a long statement/ledger must never die at page 20
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      header: (context) => context.pageNumber == 1
          ? pw.SizedBox()
          : pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 10),
              child: pw.Text(
                '$heading ${doc.number}  ·  ${doc.customerName}  ·  continued',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  color: mfNavy,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
      footer: (context) => pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          mfDocFooter(note: footerLine, docSettings: docSettings),
          if (context.pagesCount > 1)
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 7, color: mfMuted),
              ),
            ),
        ],
      ),
      build: (context) => [
        // Shared premium header band: logo + identity left, document
        // heading + number (and B2B marker) right.
        mfDocHeader(
          docType: heading,
          number: doc.number,
          tag: isB2b ? 'B2B — TRAVEL TRADE' : '',
          // Receipts are proof of payment — PAID by nature; the
          // invoice carries its live payment status.
          status: isReceipt ? 'PAID' : doc.status,
          logo: logo,
        ),
        pw.SizedBox(height: 18),
        // Party + meta row
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  isReceipt ? 'RECEIVED FROM' : (isB2b ? 'AGENT' : 'BILLED TO'),
                  style: pw.TextStyle(
                    color: mfAccent,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  doc.customerName,
                  style: pw.TextStyle(
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                    color: mfNavy,
                  ),
                ),
                if (agencyLine(doc).isNotEmpty)
                  pw.Text(
                    agencyLine(doc),
                    style: const pw.TextStyle(fontSize: 10, color: mfBlue),
                  ),
                if (doc.phone.isNotEmpty)
                  pw.Text(doc.phone, style: const pw.TextStyle(fontSize: 9.5)),
                if (doc.email.isNotEmpty)
                  pw.Text(doc.email, style: const pw.TextStyle(fontSize: 9.5)),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'Date: ${_date.format(doc.createdAt ?? DateTime.now())}',
                  style: const pw.TextStyle(fontSize: 9.5),
                ),
                // The day the money came in, which a correction can move;
                // the date of issue above stays what it was. Without this
                // line a receipt recorded late, or corrected to another day,
                // printed only the day it was typed.
                if (isReceipt && doc.paidAt != null)
                  pw.Text(
                    'Received on: ${_date.format(doc.paidAt!)}',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                // Money on account is for nothing a department sold.
                if (!doc.onAccount)
                  pw.Text(
                    'Department: ${Department.byId(doc.dept).label}',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                if (doc.serviceCategory.isNotEmpty)
                  pw.Text(
                    'Service: ${doc.serviceCategory}',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                if (isReceipt && doc.relatedNumber != null)
                  pw.Text(
                    'Against invoice: ${doc.relatedNumber}',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                if (doc.paymentMethod != null)
                  pw.Text(
                    'Method: ${doc.paymentMethod}',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 16),
        // Items table
        pw.Table(
          columnWidths: const {
            0: pw.FixedColumnWidth(30),
            1: pw.FlexColumnWidth(4.4),
            2: pw.FixedColumnWidth(34),
            3: pw.FlexColumnWidth(1.3),
            4: pw.FlexColumnWidth(1.3),
          },
          children: [
            pw.TableRow(
              // reduced-motion-exempt: a PDF table header repeated on each
              // page, not an animation.
              repeat: true,
              decoration: const pw.BoxDecoration(
                color: _band,
                border: pw.Border(
                  bottom: pw.BorderSide(color: mfAccent, width: 0.8),
                ),
              ),
              children: [
                for (final (i, h) in [
                  '#', 'Service and details', 'Qty', 'Price ($cur)',
                  'Total ($cur)', //
                ].indexed)
                  cell(
                    pw.Text(
                      h,
                      style: pw.TextStyle(
                        color: mfNavy,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    i,
                  ),
              ],
            ),
            for (final (i, item) in doc.items.indexed)
              pw.TableRow(
                decoration: pw.BoxDecoration(
                  color: i.isOdd ? mfPaper : null,
                  border: const pw.Border(
                    bottom: pw.BorderSide(color: mfLine, width: 0.5),
                  ),
                ),
                children: [
                  cell(pw.Text('${i + 1}', style: body), 0),
                  cell(itemCell(item), 1),
                  // A legacy per-person transport line displays as
                  // the vehicle rate it is: qty is its vehicles,
                  // price the route rate, total unchanged.
                  cell(
                    pw.Text(
                      '${isLegacyPerPersonTransport(item) ? vehiclesOnInvoiceLine(item) : item.qty}',
                      style: body,
                    ),
                    2,
                  ),
                  cell(
                    pw.Text(
                      _money.format(
                        isLegacyPerPersonTransport(item)
                            ? (inFx ? lineFx(item) : item.totalPkr) /
                                  vehiclesOnInvoiceLine(item)
                            : inFx
                            ? item.unitFx
                            : item.unitPkr,
                      ),
                      style: body,
                    ),
                    3,
                  ),
                  cell(
                    pw.Text(
                      _money.format(inFx ? lineFx(item) : item.totalPkr),
                      style: body.copyWith(fontWeight: pw.FontWeight.bold),
                    ),
                    4,
                  ),
                ],
              ),
          ],
        ),
        if (!isReceipt) ...[
          pw.SizedBox(height: 12),
          // The whole working at the end, per service (per person,
          // per vehicle for transport), then the grand total.
          // Inseparable: the box must move whole to the next page
          // instead of leaving an empty shell overlapping the footer
          // (owner sample, 20 Dec).
          pw.Inseparable(
            child: pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 10,
              ),
              decoration: pw.BoxDecoration(
                color: mfPaper,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: mfAccentSoft, width: 0.8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'CALCULATION — PER SERVICE',
                    style: pw.TextStyle(
                      color: mfNavy,
                      fontSize: 8.5,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  for (final (i, item) in doc.items.indexed)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 2),
                      child: pw.Text(
                        '${i + 1}. ${withCityNames(item.calculationLabel)}: '
                        '${perPersonCalculation(item, currency: cur, total: inFx ? lineFx(item) : item.totalPkr, unit: inFx ? item.unitFx : item.unitPkr)}',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                    ),
                  pw.Divider(color: mfAccentSoft, thickness: .6),
                  pw.Text(
                    'Grand total: $cur '
                    '${_money.format(inFx ? subtotalFx : doc.subtotalPkr)}'
                    '${(inFx ? doc.discountFx : doc.discountTotalPkr) > 0 ? ' less discount $cur ${_money.format(inFx ? doc.discountFx : doc.discountTotalPkr)}' : ''}'
                    '${!inFx && doc.marginPkr > 0 ? ' plus service charges $cur ${_money.format(doc.marginPkr)}' : ''}'
                    '${!inFx && doc.taxPkr > 0 ? ' plus tax & fees $cur ${_money.format(doc.taxPkr)}' : ''}'
                    '${(inFx ? doc.discountFx : doc.discountTotalPkr) > 0 || (!inFx && (doc.marginPkr > 0 || doc.taxPkr > 0)) ? ' = $cur ${_money.format(inFx ? doc.totalFx : doc.totalPkr)}' : ''}',
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: mfNavy,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        pw.SizedBox(height: 12),
        // Totals block
        pw.Inseparable(
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: doc.notes.isEmpty
                    ? pw.SizedBox()
                    : pw.Padding(
                        padding: const pw.EdgeInsets.only(right: 16),
                        child: pw.Text(
                          'Notes: ${doc.notes}',
                          style: const pw.TextStyle(fontSize: 8.5),
                        ),
                      ),
              ),
              pw.Container(
                width: 220,
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: pw.BoxDecoration(
                  color: mfPaper,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: mfAccentSoft, width: 0.8),
                ),
                child: pw.Column(
                  children: inFx
                      ? [
                          totalLine('Subtotal', subtotalFx, currency: cur),
                          if (doc.discountFx > 0)
                            totalLine(
                              'Discount',
                              -doc.discountFx,
                              currency: cur,
                            ),
                          pw.Divider(color: mfAccentSoft, thickness: .6),
                          totalLine(
                            'Total',
                            doc.totalFx,
                            bold: true,
                            currency: cur,
                          ),
                          pw.SizedBox(height: 3),
                          pw.Align(
                            alignment: pw.Alignment.centerRight,
                            child: pw.Text(
                              'Rate of exchange: 1 ${doc.currency} = PKR ${doc.fxRate}',
                              style: const pw.TextStyle(
                                fontSize: 8.5,
                                color: mfMuted,
                              ),
                            ),
                          ),
                          totalLine('Total in PKR', doc.totalPkr),
                          if (doc.paidPkr > 0) ...[
                            totalLine('Received', doc.paidPkr),
                            totalLine(
                              'Balance due',
                              doc.balanceFx,
                              bold: true,
                              currency: cur,
                              color: doc.balancePkr > 0
                                  ? const PdfColor.fromInt(0xFFC62828)
                                  : const PdfColor.fromInt(0xFF1E8E5A),
                            ),
                          ],
                        ]
                      : [
                          totalLine('Subtotal', doc.subtotalPkr),
                          if (doc.discountTotalPkr > 0)
                            totalLine(
                              'Discount'
                              '${doc.discountPct > 0 ? ' (${doc.discountPct.toStringAsFixed(doc.discountPct.truncateToDouble() == doc.discountPct ? 0 : 1)}%)' : ''}',
                              -doc.discountTotalPkr,
                            ),
                          if (doc.marginPkr > 0)
                            totalLine('Service charges', doc.marginPkr),
                          if (doc.taxPkr > 0)
                            totalLine('Tax & fees', doc.taxPkr),
                          pw.Divider(color: mfAccentSoft, thickness: .6),
                          totalLine(
                            isReceipt ? 'Amount received' : 'Total',
                            doc.totalPkr,
                            bold: true,
                          ),
                          if (doc.isForeign)
                            pw.Align(
                              alignment: pw.Alignment.centerRight,
                              child: pw.Text(
                                // A receipt's line carries the dollars as
                                // they were kept (up to four decimals, as
                                // amountInCurrency gives them); the total
                                // under it shows the same figure, not a
                                // second one rounded to two.
                                '${doc.currency} ${isReceipt ? fxTotalText(doc.totalFx) : _money.format(doc.totalFx)} '
                                'at 1 ${doc.currency} = PKR ${doc.fxRate}',
                                style: const pw.TextStyle(
                                  fontSize: 8.5,
                                  color: mfMuted,
                                ),
                              ),
                            ),
                          if (!isReceipt && doc.paidPkr > 0) ...[
                            totalLine('Paid', doc.paidPkr),
                            totalLine(
                              'Balance due',
                              doc.balancePkr,
                              bold: true,
                              color: doc.balancePkr > 0
                                  ? const PdfColor.fromInt(0xFFC62828)
                                  : const PdfColor.fromInt(0xFF1E8E5A),
                            ),
                          ],
                        ],
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 18),
        // Bank + footer
        if (!isReceipt && bankDetails != null) ...[
          pw.Inseparable(
            child: pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: mfPaper,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: mfAccentSoft, width: 0.6),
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
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Bank: ${bankDetails['bankName'] ?? '-'}   ·   '
                    'Title: ${bankDetails['accountTitle'] ?? '-'}   ·   '
                    'IBAN: ${bankDetails['iban'] ?? '-'}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 8),
        ],
        pw.Inseparable(
          child: pw.Container(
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
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  terms,
                  style: const pw.TextStyle(
                    fontSize: 7.5,
                    color: PdfColors.grey800,
                  ),
                ),
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 22),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.end,
          children: [
            pw.Column(
              children: [
                pw.Container(
                  width: 160,
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(width: 0.7)),
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  signatureLabel,
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  return pdf.save();
}
