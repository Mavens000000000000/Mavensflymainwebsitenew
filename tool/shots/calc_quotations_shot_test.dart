import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf_fonts.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';

/// Pictures of the quotation calculation fixes for the owner (made-up
/// customer and hotels). Run:
///   `OUT=dir flutter test --no-pub tool/shots/calc_quotations_shot_test.dart`
///
/// 1  calc-quo-1-pdf-by-age.png: the quotation PDF that is emailed and
///    shared, with each age group at its own price, an add-on taken by
///    one adult shown as its own part, the hotel as Other services, and
///    the discount on its own line: they add up to the total.
/// 2  calc-quo-2-mixed-invoice.png: the invoice raised from a quotation
///    with one line priced in rupees and one in riyals: a rupee invoice,
///    the riyal line at the quotation's own ROE.
/// 3  calc-quo-3-pdf-by-age-roe.png: by age at ROE 76.35, where 3 x
///    SAR 485 is PKR 111,089.25: the PDF says "in all, about each"
///    instead of a product that does not multiply out (QR-5).
/// 4  calc-quo-4-per-person-infant.png: a Per Person package for two
///    adults and an infant: each of the three pays PKR 100,000 (QR-1).
final _out = Platform.environment['OUT'] ?? 'build/shots';

/// Page [page] of [pdf] as a PNG in [_out], through pdftoppm.
void _png(Uint8List pdf, String name, {int page = 1}) {
  Directory(_out).createSync(recursive: true);
  final tmp = File('${Directory.systemTemp.path}/$name.pdf')
    ..writeAsBytesSync(pdf);
  final r = Process.runSync('pdftoppm', [
    '-png', '-r', '110', '-f', '$page', '-l', '$page', '-singlefile',
    tmp.path, '$_out/$name',
  ]);
  tmp.deleteSync();
  if (r.exitCode != 0) throw StateError('pdftoppm: ${r.stderr}');
}

/// The page of [pdf] whose words contain [text] (1-based).
int _pageWith(Uint8List pdf, String text) {
  final tmp = File('${Directory.systemTemp.path}/find-page.pdf')
    ..writeAsBytesSync(pdf);
  try {
    for (var p = 1; p <= 12; p++) {
      final r = Process.runSync('pdftotext',
          ['-layout', '-f', '$p', '-l', '$p', tmp.path, '-']);
      if (r.exitCode != 0) break;
      if ('${r.stdout}'.replaceAll(RegExp(r'\s+'), ' ').contains(text)) {
        return p;
      }
    }
    return 1;
  } finally {
    tmp.deleteSync();
  }
}

QuotationDraft _draft({
  required QuotationHeader header,
  List<HotelLine> hotels = const [],
  List<VisaLine> visas = const [],
  List<ServiceLine> services = const [],
  double roe = 77,
  DiscountType dt = DiscountType.none,
  double? dv,
}) =>
    QuotationDraft(
        type: QuotationType.umrahFullPackage,
        clientType: QuotationClientType.b2c,
        header: header,
        hotels: hotels,
        visas: visas,
        transport: const [],
        services: services,
        payments: const [],
        roe: roe,
        discountType: dt,
        discountValue: dv,
        theme: DocumentTheme.premium,
        language: DocumentLanguage.english,
        preparedBy: 'Imaginary Rep');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await DocPdfFonts.init(
        (name) async => File('assets/pdf/$name').readAsBytesSync());
  });

  test('1 the shared quotation PDF prints each age group at its own price',
      () async {
    final d = _draft(
      header: QuotationHeader(
        customer: 'Imaginary Family Rauf',
        contact: '0300 0000000',
        adults: 2,
        children: 1,
        infants: 1,
        takeOff: DateTime(2027, 2, 10),
        returnDate: DateTime(2027, 2, 24),
        preparedBy: 'Imaginary Rep',
        validUntil: DateTime(2027, 1, 5),
      ),
      hotels: [
        HotelLine(
            city: 'Makkah',
            hotel: 'Imaginary Towers Makkah',
            stars: '4 star',
            roomType: 'Quad',
            rooms: 1,
            pax: 4,
            rateSar: 300,
            checkIn: DateTime(2027, 2, 11),
            checkOut: DateTime(2027, 2, 15)),
      ],
      services: const [
        ServiceLine(service: 'Umrah package 14 days', basis: RateBasis.perAdult, qty: 2, rate: 150000, currency: 'PKR'),
        ServiceLine(service: 'Umrah package 14 days', basis: RateBasis.perChild, qty: 1, rate: 100000, currency: 'PKR'),
        ServiceLine(service: 'Umrah package 14 days', basis: RateBasis.perInfant, qty: 1, rate: 35000, currency: 'PKR'),
        ServiceLine(service: 'Taif tour (one adult)', basis: RateBasis.perAdult, qty: 1, rate: 20000, currency: 'PKR'),
      ],
      dt: DiscountType.pkrAmount,
      dv: 7400,
    );
    // The document the saved quotation is emailed, shared and downloaded as.
    final doc = buildQuotationDocumentFromDraft(d, quotationNo: 'MFLY-UMR-2027-0101');
    // Adults 320,000 + Children 100,000 + Infants 35,000 + hotel 92,400
    // = 547,400 before discount; less 7,400 = 540,000.
    expect(doc.pricing.grossTotalPkr.round(), 547400);
    expect(doc.pricing.netTotalPkr.round(), 540000);
    expect(doc.byAge.fold<double>(0, (s, a) => s + a.subtotalPkr), 455000);
    final pdf = await renderQuotationPdf(doc);
    _png(pdf, 'calc-quo-1-pdf-by-age', page: _pageWith(pdf, 'Adults:'));
    expect(File('$_out/calc-quo-1-pdf-by-age.png').existsSync(), isTrue);
  });

  test('2 the invoice from a quotation with a rupee line and a riyal line',
      () async {
    final d = _draft(
      header: QuotationHeader(
        customer: 'Imaginary Traveller Nadia',
        contact: '0300 0000000',
        adults: 2,
        takeOff: DateTime(2027, 3, 1),
        returnDate: DateTime(2027, 3, 15),
      ),
      visas: const [
        VisaLine(visaType: 'Umrah Visa', duration: '30 days', category: 'Adult', pax: 2, rateSar: 500),
      ],
      services: const [
        ServiceLine(service: 'Imaginary Air LHE-JED-LHE', route: 'LHE › JED › LHE', basis: RateBasis.perTicket, qty: 2, rate: 85000, currency: 'PKR'),
      ],
    );
    final p = quotationToInvoicePrefill(d, quotationNo: 'MFLY-UMR-2027-0102');
    expect(p.currency, 'PKR');
    expect(p.totalPkr, 247000);
    // What the server stores for the invoice: the prefill's lines, in
    // rupees, no SAR fields (functions/quotation-confirm.js).
    final inv = InvoiceDoc(
      number: 'MF-INV-20270101-0001',
      customerName: p.customerName,
      phone: p.phone,
      dept: p.dept,
      serviceCategory: p.serviceCategory,
      items: p.items,
      discountPkr: p.discountPkr,
      notes: p.notes,
      createdAt: DateTime(2027, 1, 1),
      quotationNumber: 'MFLY-UMR-2027-0102',
    );
    final pdf = await buildInvoicePdfBytes(inv, docSettings: const {});
    _png(pdf, 'calc-quo-2-mixed-invoice');
    expect(File('$_out/calc-quo-2-mixed-invoice.png').existsSync(), isTrue);
  });

  test('3 by age at a fractional ROE: no product that does not multiply out',
      () async {
    final d = _draft(
      header: QuotationHeader(
        customer: 'Imaginary Family Saeed',
        contact: '0300 0000000',
        adults: 3,
        children: 2,
        takeOff: DateTime(2027, 2, 10),
        returnDate: DateTime(2027, 2, 24),
        preparedBy: 'Imaginary Rep',
        validUntil: DateTime(2027, 1, 5),
      ),
      visas: const [
        VisaLine(visaType: 'Umrah Visa', duration: '30 days', category: 'Adult', pax: 3, rateSar: 485),
        VisaLine(visaType: 'Umrah Visa', duration: '30 days', category: 'Child', pax: 2, rateSar: 310),
      ],
      roe: 76.35,
    );
    final doc = buildQuotationDocumentFromDraft(d, quotationNo: 'MFLY-UMR-2027-0103');
    expect([for (final a in doc.byAge) a.subtotalPkr.round()], [111089, 47337]);
    final pdf = await renderQuotationPdf(doc);
    _png(pdf, 'calc-quo-3-pdf-by-age-roe', page: _pageWith(pdf, 'Adults:'));
    expect(File('$_out/calc-quo-3-pdf-by-age-roe.png').existsSync(), isTrue);
  });

  test('4 a Per Person package that covers the infant counts the infant',
      () async {
    final d = _draft(
      header: QuotationHeader(
        customer: 'Imaginary Family Tariq',
        contact: '0300 0000000',
        adults: 2,
        infants: 1,
        takeOff: DateTime(2027, 2, 10),
        returnDate: DateTime(2027, 2, 24),
        preparedBy: 'Imaginary Rep',
        validUntil: DateTime(2027, 1, 5),
      ),
      services: const [
        ServiceLine(service: 'Imaginary Umrah package', basis: RateBasis.perPerson, qty: 3, rate: 100000, currency: 'PKR'),
      ],
    );
    final doc = buildQuotationDocumentFromDraft(d, quotationNo: 'MFLY-UMR-2027-0104');
    expect(doc.perPersonCount, 3);
    final pdf = await renderQuotationPdf(doc);
    _png(pdf, 'calc-quo-4-per-person-infant',
        page: _pageWith(pdf, 'per person'));
    expect(File('$_out/calc-quo-4-per-person-infant.png').existsSync(), isTrue);
  });
}
