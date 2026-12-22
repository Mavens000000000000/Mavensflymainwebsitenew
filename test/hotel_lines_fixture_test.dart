// The invoice lines the server reads hotel stays from are the lines the
// console really writes.
//
// tool/rules/hotelstays.fixtures.json holds invoices and the stays the
// server must find in them (tool/rules/hotelstays.test.mjs). Here the same
// lines are made again by the console's own builders, so a changed word on
// the invoice cannot quietly take stays off the board.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/service_entry_types.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';

/// One line as the fixture writes it.
Map<String, Object?> _asFixture(InvoiceItem i) => {
      'title': i.title,
      'qty': i.qty,
      'unitPkr': i.unitPkr,
      if (i.details.isNotEmpty)
        'details': [
          for (final d in i.details) {'l': d.label, 'v': d.value},
        ],
    };

InvoiceItem _editorHotel(HotelRateMode mode) => hotelLine(
      hotel: 'Sample Towers',
      city: 'Makkah',
      roomType: 'Quad',
      mealPlan: 'Breakfast',
      checkIn: DateTime(2027, 1, 10),
      checkOut: DateTime(2027, 1, 15),
      rooms: 2,
      guests: 4,
      children: 1,
      infants: 1,
      confirmationNo: 'HCN-7781',
      guestNames:
          'Adeel Sample · Passport ZZ0000001 · Male\nSana Sample',
      ratePerNightPkr: 30000,
      mode: mode,
    );

/// A booking with one hotel, as the Booking CRM stores it: the picked days
/// are midnight in Lahore, read back from the database in UTC.
ConfirmedBooking _booking(Map<String, dynamic> fields,
        {required num sell, String ref = 'HCN-77'}) =>
    ConfirmedBooking.fromMap('MF-BKG-1', {
      'number': 'MF-BKG-1',
      'customerName': 'Sample Agency',
      'components': [
        {
          'id': 'c1',
          'kind': 'hotel',
          'status': 'confirmed',
          'startAt': '2027-01-09T19:00:00.000Z',
          'endAt': '2027-01-14T19:00:00.000Z',
          'supplierRef': ref,
          'sellPkr': sell,
          'fields': {
            'hotelName': 'Sample Towers',
            'city': 'Makkah',
            'roomType': 'Quad',
            'rooms': '2',
            'adults': '4',
            'children': '1',
            'mealPlan': 'Breakfast',
            ...fields,
          },
        },
      ],
    });

const _staffNames = {'travellers': 'ADEEL SAMPLE\nSANA SAMPLE'};
const _invoiceNames = {'infants': '1', 'travellers': 'Adeel Sample\nSana Sample'};

/// The lines each writer of the console makes for a case of the fixture.
final Map<String, List<InvoiceItem> Function()> _writers = {
  'invoice editor, per person sharing': () =>
      [_editorHotel(HotelRateMode.perPerson)],
  'invoice editor, per room and night': () =>
      [_editorHotel(HotelRateMode.perRoomNight)],
  'invoice editor, total for the stay': () =>
      [_editorHotel(HotelRateMode.total)],
  'a confirmed quotation': () => quotationToInvoicePrefill(
        QuotationDraft(
          type: QuotationType.hotel,
          clientType: QuotationClientType.b2c,
          header: const QuotationHeader(customer: 'Adeel Sample'),
          hotels: [
            HotelLine(
              hotel: 'Sample Towers',
              city: 'Makkah',
              roomType: 'Quad',
              rooms: 2,
              pax: 5,
              checkIn: DateTime(2027, 1, 10),
              checkOut: DateTime(2027, 1, 15),
              rateSar: 400,
              basis: RateBasis.perRoom,
              confirmationNo: 'HCN-1',
            ),
          ],
          visas: const [],
          transport: const [],
          services: const [],
          payments: const [],
          roe: 77,
          discountType: DiscountType.none,
          discountValue: null,
          theme: DocumentTheme.premium,
          language: DocumentLanguage.english,
          preparedBy: 'Sample Clerk',
        ),
        quotationNo: 'MFLY-HTL-2026-0001',
      ).items,
  'Posting Center, Add entry': () {
    final hotel = kBuiltInEntryTypes.firstWhere((t) => t.id == 'hotel');
    const values = {
      'name': 'Adeel Sample',
      'hotel': 'Sample Towers',
      'city': 'Makkah',
      'checkIn': '2027-01-10',
      'checkOut': '2027-01-15',
      'rooms': '2',
      'adults': '4',
      'children': '1',
      'roomType': 'Quad',
      'mealPlan': 'Breakfast',
      'bookingRef': 'HCN-9',
    };
    return [
      InvoiceItem(
        title: entrySummary(hotel, values),
        unitPkr: 1,
        details: [
          for (final d in entryDetails(hotel, values)) ItemDetail(d.l, d.v),
        ],
      ),
    ];
  },
  'raised from a staff booking': () =>
      bookingInvoiceLines(_booking(_staffNames, sell: 500000)),
  'raised from a staff booking, priced by age: one stay': () =>
      bookingInvoiceLines(_booking({
        ..._staffNames,
        'sellBasis_basis': 'paxType',
        'sellBasis_adults': '4',
        'sellBasis_children': '1',
        'sellBasis_rateAdult': '100000',
        'sellBasis_rateChild': '100000',
      }, sell: 500000)),
  'an invoice-made stay after "Refresh details from booking"': () =>
      bookingInvoiceLines(_booking({
        ..._invoiceNames,
        'title': 'Hotel · Sample Towers, Makkah · Quad · Breakfast · 4 guests'
            ' · 10 Jan 2027 › 15 Jan 2027 · 5 nights × 2 rooms',
      }, sell: 300000, ref: 'HCN-7781')),
  'a posted stay after "Refresh details from booking"': () =>
      bookingInvoiceLines(_booking({
        ..._invoiceNames,
        'title': 'Sample Towers, Makkah — Adeel Sample',
      }, sell: 300000, ref: 'HCN-7781')),
  'billed travellers are people, not stays': () => travellerInvoiceLines(
        'Hotel',
        const [Pilgrim(name: 'ADEEL SAMPLE', passportNumber: 'ZZ0000001')],
      ),
  'an Umrah package names hotels without dates: no stay': () => [
        packageLine(
          title: '15 days Umrah',
          nights: 14,
          makkahHotel: 'Sample Towers',
          madinahHotel: 'Sample Garden',
          travellers: 4,
          pricePerPersonPkr: 200000,
        ),
      ],
  'the Umrah travel box beside a hotel line: one stay for the line, one for '
      'the other row': () => [_editorHotel(HotelRateMode.total)],
};

/// Lines no builder of today's console makes: typed by hand, made by the
/// server, or old paper.
const _notBuiltHere = {
  'Posting Center, an imported sheet',
  'raised from a staff booking before this build: printed one day early',
  'an invoice-made stay refreshed before this build: only the title is left',
  'a transfer from a hotel is no stay',
  'typed by hand with no dates: an undated hotel',
};

void main() {
  final cases = (jsonDecode(
              File('tool/rules/hotelstays.fixtures.json').readAsStringSync())
          as List)
      .cast<Map<String, dynamic>>();

  test('every case of the fixture is made here, or named as not made here',
      () {
    expect({for (final c in cases) c['name'] as String},
        {..._writers.keys, ..._notBuiltHere});
  });

  group('the console writes the very line the server reads', () {
    for (final c in cases) {
      final make = _writers[c['name']];
      if (make == null) continue;
      test(c['name'] as String, () {
        expect([for (final i in make()) _asFixture(i)], c['items']);
      });
    }
  });

  test('a stay stored at midnight in Lahore prints its own day', () {
    final line = bookingInvoiceLines(_booking(const {}, sell: 500000)).single;
    String fact(String label) =>
        line.details.firstWhere((d) => d.label == label).value;
    expect(fact('Check-in'), '10 Jan 2027');
    expect(fact('Check-out'), '15 Jan 2027');
    expect(line.title, contains('10 Jan 2027 to 15 Jan 2027'));
  });
}
