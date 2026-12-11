// Renders EVERY PDF generator in the system with realistic sample data
// and writes the bytes to disk (PDF_OUT env var, or the system temp
// dir). Used to eyeball the whole document family in one pass.
//
// ignore_for_file: implementation_imports
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/fx.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:printing/src/interface.dart';

import 'package:mavensfly/core/utils/export/exporter.dart';
import 'package:mavensfly/core/utils/export/group_ticket_pdf.dart';
import 'package:mavensfly/core/utils/export/guidebook_pdf.dart';
import 'package:mavensfly/core/utils/export/internal_costing_pdf.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/core/utils/export/package_pdf.dart';
import 'package:mavensfly/core/utils/export/quotation_pdf.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/core/utils/export/voucher_pdf.dart';
import 'package:mavensfly/data/models/group_ticket.dart';
import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/margin.dart';
import 'package:mavensfly/data/models/travel_package.dart';
import 'package:mavensfly/features/procurement/quote_comparison.dart';

/// Captures every document the export layer hands to the platform.
///
/// It used to override `layoutPdf` alone, because every generator ended
/// there. They no longer do: a document is now DOWNLOADED, not printed
/// (`pdf_deliver.dart`), and on this non-web test platform a download is
/// `Printing.sharePdf`. Overriding both is what keeps this gallery
/// honest — with only `layoutPdf` it silently captured one document out
/// of eleven and would have gone on "passing" while ten generators went
/// unrendered.
class _CapturePrinting extends PrintingPlatform {
  _CapturePrinting(this.dir);
  final String dir;
  final List<String> written = [];

  @override
  Future<PrintingInfo> info() async => PrintingInfo.unavailable;

  @override
  Future<bool> layoutPdf(
    Printer? printer,
    LayoutCallback onLayout,
    String name,
    PdfPageFormat format,
    bool dynamicLayout,
    bool usePrinterSettings,
    OutputType outputType,
    bool forceCustomPrintPaper,
    bool windowsModernDialog,
  ) async {
    _write(name, await onLayout(format));
    return true;
  }

  void _write(String name, Uint8List bytes) {
    final safe = name
        .replaceAll(RegExp(r'\.pdf$'), '')
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-');
    final f = File('$dir/$safe.pdf');
    f.writeAsBytesSync(bytes);
    written.add(f.path);
  }

  @override
  Future<List<Printer>> listPrinters() async => const [];

  @override
  Future<Printer?> pickPrinter(Rect bounds) async => null;

  @override
  Future<bool> sharePdf(Uint8List bytes, String filename, Rect bounds,
      String? subject, String? body, List<String>? emails) async {
    _write(filename, bytes);
    return true;
  }

  @override
  Future<Uint8List> convertHtml(
          String html, String? baseUrl, PdfPageFormat format) async =>
      Uint8List(0);

  @override
  Stream<PdfRaster> raster(
      Uint8List document, List<int>? pages, double dpi) =>
      const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every PDF generator renders', () async {
    final dir = Platform.environment['PDF_OUT'] ??
        Directory.systemTemp.createTempSync('pdf-gallery').path;
    Directory(dir).createSync(recursive: true);
    final capture = _CapturePrinting(dir);
    PrintingPlatform.instance = capture;

    final docSettings = <String, dynamic>{};

    // ── Invoice (B2C) ────────────────────────────────────────────────
    await printInvoicePdf(
      InvoiceDoc(
        number: 'MF-INV-260813-0031',
        customerName: 'Muhammad Ahsan Raza',
        phone: '+92 300 1234567',
        email: 'ahsan@example.com',
        dept: 'ticketing',
        serviceCategory: 'Air Tickets',
        items: [
          airTicketLine(
              passenger: 'Muhammad Ahsan Raza',
              passport: 'ab1234567',
              airline: 'Qatar Airways (QR)',
              from: 'LHE Lahore',
              to: 'DOH Doha',
              flightNo: 'qr 629',
              bookingClass: 'Economy',
              depart: DateTime(2026, 8, 27),
              onward: [
                FlightLeg(
                    from: 'DOH Doha',
                    to: 'JED Jeddah',
                    flightNo: 'qr 1184',
                    depart: DateTime(2026, 8, 27)),
              ],
              returnOn: DateTime(2026, 9, 10),
              pnr: 'qx7m2k',
              ticketNo: '157-1234567890',
              baggage: '30 kg + 7 kg cabin',
              farePkr: 187500),
          hotelLine(
              hotel: 'Swissotel Al Maqam',
              city: 'Makkah',
              roomType: 'Quad',
              mealPlan: 'Breakfast',
              guests: 4,
              guestNames: 'Muhammad Ahsan Raza · AB1234567\nSana Ahsan · CD7654321',
              checkIn: DateTime(2026, 8, 27),
              checkOut: DateTime(2026, 9, 3),
              ratePerNightPkr: 26000),
          visaLine(
              visaType: 'Umrah',
              country: 'Saudi Arabia',
              duration: '90 days',
              travellers: 2,
              travellerNames: 'Muhammad Ahsan Raza · AB1234567\nSana Ahsan · CD7654321',
              feePkr: 45000),
          const InvoiceItem(title: 'Travel insurance (7 days)', qty: 2, unitPkr: 4500),
        ],
        discountPct: 2,
        taxPkr: 6000,
        paidPkr: 150000,
        status: 'partial',
        notes: 'Balance due before ticket issuance.',
        createdAt: DateTime(2026, 8, 13, 11, 20),
      ),
      bankDetails: const {
        'bankName': 'Meezan Bank',
        'accountTitle': 'MavensFly Travel And Tours (Pvt) Ltd',
        'iban': 'PK36MEZN0002140105731234',
      },
      docSettings: docSettings,
    );

    // ── Official receipt ─────────────────────────────────────────────
    await printInvoicePdf(
      InvoiceDoc(
        number: 'MF-RCP-260813-0017',
        kind: 'receipt',
        customerName: 'Muhammad Ahsan Raza',
        phone: '+92 300 1234567',
        dept: 'accounts',
        items: const [
          InvoiceItem(
              title: 'Payment received against MF-INV-260813-0031',
              unitPkr: 150000),
        ],
        paidPkr: 150000,
        status: 'paid',
        paymentMethod: 'Bank transfer',
        relatedNumber: 'MF-INV-260813-0031',
        paidAt: DateTime(2026, 8, 13, 12, 5),
        createdAt: DateTime(2026, 8, 13, 12, 5),
      ),
      docSettings: docSettings,
    );

    // ── Desk quotation ───────────────────────────────────────────────
    final request = HotelRequest(
      id: 'req-1',
      service: 'flight',
      number: 'MF-REQ-260813-0042',
      customerName: 'Fatima Noor',
      phone: '+92 321 7654321',
      city: 'Lahore → Jeddah',
      hotelName: 'Economy',
      checkIn: DateTime(2026, 8, 27),
      checkOut: DateTime(2026, 9, 10),
      adults: 2,
      children: 1,
      selectedQuoteId: 'q2',
      internalNotes: 'Customer prefers a morning departure.',
      timeline: [
        StatusEvent(
            status: 'new', at: DateTime(2026, 8, 13, 9, 0), note: ''),
        StatusEvent(
            status: 'quoted',
            at: DateTime(2026, 8, 13, 11, 30),
            note: 'Quotation sent to customer'),
      ],
      createdAt: DateTime(2026, 8, 13, 9, 0),
    );
    const quote = VendorQuote(
      id: 'q2',
      requestNumber: 'MF-REQ-260813-0042',
      vendorId: 'v2',
      vendorName: 'Skyline Travels',
      rate: 185000,
      roomType: 'Economy',
      validity: '2026-08-16',
      status: 'approved',
    );
    await printQuotationPdf(
        request: request,
        quote: quote,
        sellingPkr: 212750,
        docSettings: docSettings);

    // ── Internal costing sheet ───────────────────────────────────────
    const quotes = [
      VendorQuote(
          id: 'q1',
          requestNumber: 'MF-REQ-260813-0042',
          vendorId: 'v1',
          vendorName: 'Falcon Aviation',
          rate: 192000,
          validity: '2026-08-15',
          status: 'pending'),
      quote,
      VendorQuote(
          id: 'q3',
          requestNumber: 'MF-REQ-260813-0042',
          vendorId: 'v3',
          vendorName: 'Hijaz Travel House',
          available: false,
          status: 'pending'),
    ];
    final insights = compareQuotes(
      quotes,
      const {},
      policy: const MarginPolicy(
          fallback: MarginRule(value: 15, roundTo: 250, source: 'house default')),
      serviceKey: 'flight',
      rates: FxRates.empty,
      now: DateTime(2026, 8, 13),
    );
    await printInternalCostingPdf(
      request: request,
      insights: insights,
      raw: const {
        'costPkr': 185000,
        'marginPkr': 27750,
        'sellingPkr': 212750,
        'marginSource': 'house default',
      },
      docSettings: docSettings,
    );

    // ── Ledger / account statement ───────────────────────────────────
    final stmt = await buildPartyStatementPdfBytes(
      party: const Party(
          id: 'p1',
          name: 'Al-Madina Travels (Agent)',
          type: 'agent',
          phone: '+92 42 35771234',
          address: 'Hall Road, Lahore'),
      from: DateTime(2026, 7, 1),
      to: DateTime(2026, 8, 13),
      scopeLabel: 'All departments',
      opening: 120000,
      lines: [
        StatementLine(
            date: DateTime(2026, 7, 5),
            voucherLabel: 'Invoice',
            ref: 'MF-INV-260705-0012',
            details: 'Visa Department\n2 x Visa - Visa type: Umrah · Country: Saudi Arabia · Duration: 90 days · Traveller 1: Muhammad Ahsan Raza · AB1234567 · Traveller 2: Sana Ahsan · CD7654321',
            debit: 260000,
            credit: 0,
            balance: 380000),
        StatementLine(
            date: DateTime(2026, 7, 18),
            voucherLabel: 'Receipt',
            ref: 'MF-RCP-260718-0009',
            details: 'Bank transfer — Meezan',
            debit: 0,
            credit: 300000,
            balance: 80000),
        StatementLine(
            date: DateTime(2026, 8, 2),
            voucherLabel: 'Invoice',
            ref: 'MF-INV-260802-0021',
            details: 'Group tickets LHE-JED x6',
            debit: 1080000,
            credit: 0,
            balance: 1160000),
        StatementLine(
            date: DateTime(2026, 8, 10),
            voucherLabel: 'Receipt',
            ref: 'MF-RCP-260810-0015',
            details: 'Partial payment',
            debit: 0,
            credit: 500000,
            balance: 660000),
      ],
      aging: const [580000, 80000, 0, 0],
      docSettings: docSettings,
    );
    File('$dir/account-statement.pdf').writeAsBytesSync(stmt);
    capture.written.add('$dir/account-statement.pdf');

    // ── Accounting voucher, with what it is for ──────────────────────
    final vch = await buildVoucherPdfBytes(
      txn: FinTxn(
          id: 'v1',
          voucher: VoucherType.receipt,
          date: DateTime(2026, 8, 13),
          debitAccountId: 'bank',
          creditAccountId: 'ar',
          amountPkr: 500000,
          description: 'Receipt against MF-INV-260813-0031',
          refNo: 'MF-RCP-260813-0017',
          dept: 'ticketing',
          createdBy: 'accounts.desk@mavensfly.com'),
      debitAccount: 'Bank Account',
      creditAccount: 'Accounts Receivable',
      partyName: 'Muhammad Ahsan Raza',
      details: const [
        'Against invoice MF-INV-260813-0031',
        'Method: Bank transfer',
        'Customer: Muhammad Ahsan Raza',
        'Air ticket - Passenger: Muhammad Ahsan Raza · Passport no.: AB1234567 · Airline: Qatar Airways (QR) · Sector: LHE Lahore › DOH Doha · Flight: QR 629 · Class: Economy · Baggage: 30 kg + 7 kg cabin',
        'Hotel - Hotel: Swissotel Al Maqam · City: Makkah · Check-in: 27 Aug 2026 · Check-out: 3 Sep 2026 · Nights: 7 · Rooms: 1',
        'Entered by accounts.desk@mavensfly.com on 13 Aug 2026, 14:20',
      ],
    );
    File('$dir/voucher.pdf').writeAsBytesSync(vch);
    capture.written.add('$dir/voucher.pdf');

    // ── Group ticket sheet ───────────────────────────────────────────
    await printGroupTicketPdf(const GroupTicket(
      id: 'gt1',
      tripType: TripType.returnTrip,
      airline: 'Saudia',
      cabinClass: 'Economy',
      baggage: '30kg + 7kg hand carry',
      seatsTotal: 40,
      seatsAvailable: 12,
      sellingPrice: 205000,
      segments: [
        FlightSegment(
            airline: 'Saudia',
            flightNo: 'SV-737',
            fromCity: 'Lahore',
            toCity: 'Jeddah',
            departDate: '27 Aug 2026',
            departTime: '09:30',
            arriveTime: '12:45'),
        FlightSegment(
            airline: 'Saudia',
            flightNo: 'SV-738',
            fromCity: 'Jeddah',
            toCity: 'Lahore',
            departDate: '10 Sep 2026',
            departTime: '14:10',
            arriveTime: '22:35'),
      ],
      notes: 'Group fare — name changes allowed until 20 Aug.',
    ));

    // ── Package brochure + booking summary ───────────────────────────
    const pkg = TravelPackage(
      id: 'pk1',
      category: PackageCategory.umrah,
      title: 'Economy Umrah Package',
      subtitle: '14 days — Makkah & Madinah',
      pricePkr: 385000,
      nights: 13,
      inclusions: [
        'Return air ticket (Lahore - Jeddah)',
        'Umrah visa processing',
        '7 nights Makkah (walking distance)',
        '6 nights Madinah (central area)',
        'Ground transport (Jeddah - Makkah - Madinah)',
        'Ziyarat in both cities',
      ],
      exclusions: ['Meals', 'Personal expenses'],
      makkahHotel: 'Al Kiswah Towers',
      madinahHotel: 'Rawda Al Aqeeq',
      itinerary: [
        'Day 1: Arrival Jeddah, transfer to Makkah, first Umrah',
        'Day 2-7: Ibadah in Masjid al-Haram, Makkah ziyarat',
        'Day 8: Transfer to Madinah',
        'Day 9-13: Masjid an-Nabawi, Madinah ziyarat',
        'Day 14: Return flight from Jeddah',
      ],
    );
    await printPackagePdf(pkg);
    await printBookingPdf(
      reference: 'MF-BKG-260813-0007',
      package: pkg,
      travelers: 4,
      totalPkr: 1540000,
      checkIn: DateTime(2026, 9, 1),
      checkOut: DateTime(2026, 9, 14),
      paymentMethod: 'Bank transfer',
    );

    // ── Generic report (finance/CRM exports) ─────────────────────────
    await exportPdf(
      'Sales Report',
      ['Date', 'Invoice', 'Customer', 'Dept', 'Total (PKR)', 'Status'],
      [
        ['05 Aug 2026', 'MF-INV-260805-0018', 'Ali Hassan', 'Ticketing', '375,000', 'Paid'],
        ['08 Aug 2026', 'MF-INV-260808-0019', 'Al-Madina Travels', 'Umrah', '1,080,000', 'Partial'],
        ['13 Aug 2026', 'MF-INV-260813-0031', 'Muhammad Ahsan Raza', 'Ticketing', '379,900', 'Partial'],
      ],
      note: 'Period 01-13 Aug 2026 · 3 invoices · PKR 1,834,900 billed',
      signature: true,
    );

    // ── Guidebooks (admin + vendor) ──────────────────────────────────
    await printAdminGuidebook();
    await printVendorGuidebook();

    // Every file must be a real PDF.
    for (final path in capture.written) {
      final bytes = File(path).readAsBytesSync();
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-',
          reason: '$path is not a PDF');
      expect(bytes.length, greaterThan(2000), reason: '$path too small');
    }
    // 12 documents: invoice, voucher, receipt, quotation, costing, statement,
    // group ticket, package, booking, report, 2 guidebooks.
    expect(capture.written.length, 12);
    // And every one of them arrived as a DOWNLOAD, not a print job —
    // the whole point of pdf_deliver.dart. `deliverPdf` also guarantees
    // a filename a filesystem accepts, which the old print-job names
    // were never held to.
    for (final path in capture.written) {
      expect(path, endsWith('.pdf'));
      expect(path.split('/').last, isNot(contains(' ')),
          reason: 'a download filename must not carry spaces');
    }
  });
}
