// H3 — quotation -> invoice conversion: the pure mapping behind
// "Create invoice" (quotation_to_invoice.dart).
//
// Every figure below is hand-computed from the quotation pricing
// grammar (SAR lines x the quotation's frozen ROE, discount, NET)
// and asserted against the prefill the invoice editor will open
// with. The invariant under test: prefilled total == quotation
// NET, to the rupee, for every discount type and rounding case.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';

QuotationDraft draft({
  List<HotelLine> hotels = const [],
  List<VisaLine> visas = const [],
  List<TransportLine> transport = const [],
  List<ServiceLine> services = const [],
  double roe = 77,
  DiscountType discountType = DiscountType.none,
  double? discountValue,
  QuotationClientType clientType = QuotationClientType.b2c,
  QuotationType type = QuotationType.umrahFullPackage,
  QuotationHeader header = const QuotationHeader(
    customer: 'Ayesha Ali',
    contact: '+92 300 1112222',
    email: 'ayesha@example.com',
  ),
}) =>
    QuotationDraft(
      type: type,
      clientType: clientType,
      header: header,
      hotels: hotels,
      visas: visas,
      transport: transport,
      services: services,
      payments: const [],
      roe: roe,
      discountType: discountType,
      discountValue: discountValue,
      theme: DocumentTheme.premium,
      language: DocumentLanguage.english,
      preparedBy: 'Test',
    );

HotelLine hotel216() => HotelLine(
      city: 'Makkah',
      hotel: 'Test Hotel',
      roomType: 'Double',
      rooms: 2,
      checkIn: DateTime(2026, 12, 10),
      checkOut: DateTime(2026, 12, 13), // 3 nights
      rateSar: 36,
      basis: RateBasis.perRoom,
    ); // 36 x 2 rooms x 3 nights = 216 SAR

void main() {
  group('quotation -> invoice prefill totals', () {
    test('REPORT example: 5% discount lands on the NET exactly', () {
      // Hotels 216 + visa 900 (450 x 2) + transport 300 (150 x 2)
      // = 1,416 SAR x 77 = Rs 109,032 gross.
      // 5% discount = Rs 5,451.60 -> NET Rs 103,580.40 -> 103,580.
      final p = quotationToInvoicePrefill(
        draft(
          hotels: [hotel216()],
          visas: const [
            VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 450),
          ],
          transport: const [
            TransportLine(service: 'Airport transfer', qty: 2, rate: 150),
          ],
          discountType: DiscountType.percentage,
          discountValue: 5,
        ),
        quotationNo: 'MFLY-UMR-2026-0001',
      );
      expect(p.items.map((i) => i.unitPkr), [16632, 69300, 23100]);
      expect(p.subtotalPkr, 109032);
      expect(p.discountPkr, 5452); // 5,451.60 rounded
      expect(p.quotationNetPkr, 103580);
      expect(p.totalPkr, p.quotationNetPkr);
    });

    test('per-line rounding drift is absorbed, total still == NET',
        () {
      // Two 1.5 SAR lines: each 1.5 x 77 = Rs 115.50 -> rounds to
      // 116, sum 232; but gross 3 SAR x 77 = Rs 231. The -1 drift
      // comes off the largest line: 115 + 116 = 231 = NET.
      final p = quotationToInvoicePrefill(
        draft(
          hotels: [
            HotelLine(
              hotel: 'Tiny Hotel',
              rooms: 1,
              checkIn: DateTime(2026, 12, 10),
              checkOut: DateTime(2026, 12, 11),
              rateSar: 1.5,
              basis: RateBasis.perRoom,
            ),
          ],
          visas: const [
            VisaLine(visaType: 'Umrah Visa', pax: 1, rateSar: 1.5),
          ],
        ),
        quotationNo: 'MFLY-UMR-2026-0002',
      );
      expect(p.subtotalPkr, 231);
      expect(p.discountPkr, 0);
      expect(p.totalPkr, 231);
      expect(p.totalPkr, p.quotationNetPkr);
    });

    test('PKR transport line carries over without ROE round trip',
        () {
      // 25,000 x 2 = Rs 50,000 (pricing converts /77 then x77;
      // the invoice line keeps the original Rs 50,000).
      final p = quotationToInvoicePrefill(
        draft(transport: const [
          TransportLine(
              service: 'Lahore airport drop',
              qty: 2,
              rate: 25000,
              currency: 'PKR'),
        ]),
        quotationNo: 'MFLY-TRN-2026-0003',
      );
      expect(p.items.single.unitPkr, 50000);
      expect(p.totalPkr, 50000);
      expect(p.totalPkr, p.quotationNetPkr);
    });

    test('Round To Total discount carries as the flat bridge', () {
      // Gross Rs 109,032 (as above), target NET Rs 100,000 ->
      // discount Rs 9,032 flat.
      final p = quotationToInvoicePrefill(
        draft(
          hotels: [hotel216()],
          visas: const [
            VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 450),
          ],
          transport: const [
            TransportLine(service: 'Airport transfer', qty: 2, rate: 150),
          ],
          discountType: DiscountType.roundToTotal,
          discountValue: 100000,
        ),
        quotationNo: 'MFLY-UMR-2026-0004',
      );
      expect(p.discountPkr, 9032);
      expect(p.totalPkr, 100000);
      expect(p.totalPkr, p.quotationNetPkr);
    });

    test('extra beds price into the hotel line', () {
      // 36 x 2 x 3 = 216 + 1 bed x 10 x 3 nights = 30 -> 246 SAR
      // x 77 = Rs 18,942.
      final p = quotationToInvoicePrefill(
        draft(hotels: [
          hotel216().copyWith(extraBeds: 1, extraBedRatePerNightSar: 10),
        ]),
        quotationNo: 'MFLY-HTL-2026-0005',
      );
      expect(p.items.single.unitPkr, 18942);
      expect(p.totalPkr, p.quotationNetPkr);
    });

    test('blank-name and zero lines are excluded, like pricing', () {
      final p = quotationToInvoicePrefill(
        draft(
          hotels: [
            const HotelLine(hotel: '', rooms: 2, rateSar: 500),
            hotel216(),
          ],
          visas: const [
            VisaLine(visaType: '', pax: 3, rateSar: 450),
          ],
        ),
        quotationNo: 'MFLY-UMR-2026-0006',
      );
      expect(p.items, hasLength(1));
      expect(p.totalPkr, 16632);
      expect(p.totalPkr, p.quotationNetPkr);
    });

    test('frozen ROE is used, not the default', () {
      // Same 216 SAR hotel at ROE 80 -> Rs 17,280.
      final p = quotationToInvoicePrefill(
        draft(hotels: [hotel216()], roe: 80),
        quotationNo: 'MFLY-HTL-2026-0007',
      );
      expect(p.items.single.unitPkr, 17280);
      expect(p.totalPkr, p.quotationNetPkr);
      expect(p.notes, contains('ROE 1 SAR = PKR 80'));
    });
  });

  group('quotation -> invoice prefill fields', () {
    test('B2C customer, dept and category map from the quotation',
        () {
      final p = quotationToInvoicePrefill(
        draft(hotels: [hotel216()]),
        quotationNo: 'MFLY-UMR-2026-0008',
      );
      expect(p.partyType, 'b2c');
      expect(p.customerName, 'Ayesha Ali');
      expect(p.phone, '+92 300 1112222');
      expect(p.email, 'ayesha@example.com');
      expect(p.dept, 'umrah');
      expect(p.serviceCategory, 'Umrah Full Package');
      expect(p.notes, contains('MFLY-UMR-2026-0008'));
    });

    test('B2B invoices the agent, traveller rides in notes', () {
      final p = quotationToInvoicePrefill(
        draft(
          hotels: [hotel216()],
          clientType: QuotationClientType.b2b,
          header: const QuotationHeader(
            customer: 'Bilal Khan',
            contact: '+92 321 9998888',
            agentOrAgency: 'Sunrise Travels',
            agentCode: 'AGT-07',
          ),
        ),
        quotationNo: 'MFLY-UMR-2026-0009',
      );
      expect(p.partyType, 'b2b');
      expect(p.customerName, 'Sunrise Travels');
      expect(p.agencyName, 'Sunrise Travels');
      expect(p.notes, contains('Traveller: Bilal Khan'));
      expect(p.notes, contains('AGT-07'));
    });

    test('hotel-only quotation maps to the hotels department', () {
      final p = quotationToInvoicePrefill(
        draft(hotels: [hotel216()], type: QuotationType.hotel),
        quotationNo: 'MFLY-HTL-2026-0010',
      );
      expect(p.dept, 'hotels');
      expect(p.serviceCategory, 'Hotel');
    });

    // Owner, 22 Dec: the rooms in sight whichever basis prices the
    // line, and the line says its unit is the stay total.
    test('hotel lines say rooms and pax in the title and carry Rate basis '
        'Total', () {
      HotelLine zz(RateBasis basis) => HotelLine(
            city: 'Makkah',
            hotel: 'ZZ Test Hotel',
            roomType: 'Quad',
            rooms: 15,
            pax: 60,
            checkIn: DateTime(2027, 1, 10),
            checkOut: DateTime(2027, 1, 20),
            rateSar: 100,
            basis: basis,
          );
      final perRoom = quotationToInvoicePrefill(
        draft(hotels: [zz(RateBasis.perRoom)], roe: 75),
        quotationNo: 'MFLY-HTL-2027-0001',
      ).items.single;
      expect(perRoom.title,
          'Hotel: ZZ Test Hotel (Makkah, Quad) - 10 nights x 15 rooms (60 pax) @ SAR 100');
      expect(perRoom.unitPkr, 15 * 10 * 100 * 75);
      final perPerson = quotationToInvoicePrefill(
        draft(hotels: [zz(RateBasis.perPerson)], roe: 75),
        quotationNo: 'MFLY-HTL-2027-0002',
      ).items.single;
      expect(perPerson.title,
          'Hotel: ZZ Test Hotel (Makkah, Quad) - 10 nights x 60 pax (15 rooms) @ SAR 100');
      expect(perPerson.unitPkr, 60 * 10 * 100 * 75);
      for (final l in [perRoom, perPerson]) {
        final d = {for (final x in l.details) x.label: x.value};
        expect(d['Rooms'], '15');
        expect(d['Guests'], '60');
        expect(d['Nights'], '10');
        expect(d['Rate basis'], 'Total');
        expect(l.qty, 1);
      }
      // A count of 0 is left out of the brackets.
      final noRooms = quotationToInvoicePrefill(
        draft(hotels: [zz(RateBasis.perPerson).copyWith(rooms: 0)], roe: 75),
        quotationNo: 'MFLY-HTL-2027-0003',
      ).items.single;
      expect(noRooms.title, contains('10 nights x 60 pax @ SAR 100'));
    });
  });
}
