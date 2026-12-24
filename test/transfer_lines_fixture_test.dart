// The invoice lines Transport dispatch reads its transfers from are the
// lines the console really writes.
//
// tool/rules/transfers.fixtures.json holds invoices, the transfers the
// server must find in them (tool/rules/transfers.test.mjs), and what the
// words of each line tell. Here the same lines are made again by the
// console's own builders, so a changed word on the invoice cannot quietly
// take a transfer off the board; and the board's own reading of the words
// gives the same answers as the server's.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/service_entry_types.dart';
import 'package:mavensfly/features/admin/booking_service_form.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/trip_words.dart';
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

InvoiceItem _editor({
  String route = 'Jeddah Airport › Makkah hotel',
  String vehicle = 'HiAce',
  DateTime? date,
  int vehicles = 1,
  int persons = 0,
  String names = '',
  num rate = 22000,
}) => transportLine(
  route: route,
  vehicle: vehicle,
  date: date,
  vehicles: vehicles,
  passengers: names,
  persons: persons,
  ratePkr: rate,
);

/// A transfer of the booking form, as the Booking CRM stores it.
List<InvoiceItem> _raised(Map<String, dynamic> more) => bookingInvoiceLines(
  ConfirmedBooking.fromMap('MF-BKG-1', {
    'number': 'MF-BKG-1',
    'customerName': 'Sample Agency',
    'partyType': 'b2b',
    'components': [
      {
        'id': 'c1',
        'kind': 'transport',
        'status': 'confirmed',
        'startAt': '2027-01-10T09:30:00.000Z',
        'endAt': '2027-01-10T11:00:00.000Z',
        'supplierRef': 'TR-55',
        'sellPkr': 22000,
        'pax': 0,
        'fields': {
          'vehicle': 'HiAce',
          'route': 'Jeddah Airport to Makkah',
          'pax': '6',
          'pickupPoint': 'Jeddah Airport, Terminal 1',
          'dropPoint': 'Sample Towers, Makkah',
          'travellers': 'Adeel Sample\nSana Sample',
          'flightNo': 'SV 739',
          ...withPickedClock(
            'transport',
            const {},
            DateTime(2027, 1, 10, 14, 30),
            DateTime(2027, 1, 10, 16),
          ),
          ...more,
        },
      },
    ],
  }),
);

List<InvoiceItem> _quotation(List<TransportLine> transport) =>
    quotationToInvoicePrefill(
      QuotationDraft(
        type: QuotationType.transportZiyarat,
        clientType: QuotationClientType.b2c,
        header: const QuotationHeader(customer: 'Adeel Sample'),
        hotels: const [],
        visas: const [],
        transport: transport,
        services: const [],
        payments: const [],
        roe: 77,
        discountType: DiscountType.none,
        discountValue: null,
        theme: DocumentTheme.premium,
        language: DocumentLanguage.english,
        preparedBy: 'Sample Clerk',
      ),
      quotationNo: 'MFLY-TRN-2026-0001',
    ).items;

TransportLine _priced(
  String service,
  String route,
  String vehicle,
  double rate, {
  int qty = 1,
}) => TransportLine(
  service: service,
  route: route,
  vehicle: vehicle,
  qty: qty,
  rate: rate,
);

InvoiceItem _entered() {
  final transport = kBuiltInEntryTypes.firstWhere((t) => t.id == 'transport');
  const typed = {
    'name': 'Adeel Sample',
    'pickup': 'Jeddah Airport',
    'dropoff': 'Sample Towers, Makkah',
    'vehicle': 'HiAce',
    'vehicles': '1',
    'date': '2027-01-10',
    'passengers': '6',
  };
  return InvoiceItem(
    title: entrySummary(transport, typed),
    unitPkr: 22000,
    details: [
      for (final d in entryDetails(transport, typed)) ItemDetail(d.l, d.v),
    ],
  );
}

final _package = packageLine(
  title: '15 days Umrah',
  nights: 14,
  makkahHotel: 'Sample Towers',
  madinahHotel: 'Sample Garden',
  travellers: 4,
  pricePerPersonPkr: 200000,
);

void main() {
  final cases = [
    for (final c
        in jsonDecode(
              File('tool/rules/transfers.fixtures.json').readAsStringSync(),
            )
            as List)
      (c as Map).cast<String, dynamic>(),
  ];

  test('every line of the shared cases is the one its builder writes', () {
    final written = <String, List<InvoiceItem>>{
      'invoice editor, everything filled in': [
        _editor(
          date: DateTime(2027, 1, 10),
          persons: 6,
          names: 'Adeel Sample · Passport ZZ0000001 · Male\nSana Sample',
        ),
      ],
      'invoice editor, two vehicles': [
        _editor(
          route: 'Makkah › Madinah',
          date: DateTime(2027, 1, 15),
          vehicles: 2,
          persons: 12,
          rate: 38000,
        ),
      ],
      'invoice editor, no date': [
        _editor(
          route: 'Madinah › Madinah Airport',
          vehicle: 'GMC',
          rate: 15000,
        ),
      ],
      'a confirmed quotation: it has no day': _quotation([
        _priced('Airport transfer', 'Jeddah Airport to Makkah', 'GMC', 350),
        _priced('Makkah ziyarat', 'Makkah', 'Coaster', 500),
      ]),
      'a confirmed quotation, two vehicles': _quotation([
        _priced(
          'Airport transfer',
          'Jeddah Airport to Makkah',
          'GMC',
          350,
          qty: 2,
        ),
      ]),
      'Posting Center, Add entry': [_entered()],
      'raised from a staff booking': _raised(const {}),
      'raised from a staff booking, priced per vehicle': _raised(const {
        'sellBasis_basis': 'vehicle',
        'sellBasis_rate': '11000',
        'sellBasis_vehicles': '2',
        'sellBasis_qty': '2',
      }),
      'an invoice-made transfer after "Refresh details from booking"':
          _raised(const {
            'title':
                'Transport · Jeddah Airport › Makkah hotel · HiAce · '
                '10 Jan 2027 · 6 persons',
          }),
      'billed travellers are people, not transfers': travellerInvoiceLines(
        'Transport',
        const [Pilgrim(name: 'ADEEL SAMPLE', passportNumber: 'ZZ0000001')],
      ),
      'an Umrah package names no transfer': [_package],
    };
    for (final MapEntry(key: name, value: lines) in written.entries) {
      final c = cases.singleWhere((c) => c['name'] == name);
      expect([for (final i in lines) _asFixture(i)], c['items'], reason: name);
    }
  });

  test('the words of a line tell the board what they tell the server', () {
    for (final c in cases) {
      final items = c['items'] as List, told = c['words'] as List;
      for (var i = 0; i < items.length; i++) {
        final title = '${(items[i] as Map)['title']}';
        final want = told[i] as Map?;
        if (want == null) continue;
        final w = tripWordsOf(title);
        expect(
          {
            if (w.day != null) 'day': w.day!.iso,
            if (w.route.isNotEmpty) 'route': w.route,
            if (w.vehicle.isNotEmpty) 'vehicle': w.vehicle,
            if (w.persons != null) 'pax': '${w.persons}',
          },
          want,
          reason: title,
        );
      }
    }
  });

  test('a price in the words is never repeated, an hour is', () {
    for (final (words, left) in const [
      ('Transport: GMC x 1 @ SAR 350', 'Transport: GMC'),
      ('Transport: GMC x 3 @ PKR 22,000.50', 'Transport: GMC x 3'),
      ('Transport Jeddah Rs. 22,000/- HiAce', 'Transport Jeddah HiAce'),
      ('Jeddah to Makkah 350 SAR', 'Jeddah to Makkah'),
      ('Pick-up @ 14:30, flight SV 739', 'Pick-up @ 14:30, flight SV 739'),
      ('Pick-up @ 2 pm', 'Pick-up @ 2 pm'),
      ('Coaster 50 seats, 10 Jan 2027', 'Coaster 50 seats, 10 Jan 2027'),
    ]) {
      expect(wordsWithoutPrice(words), left, reason: words);
    }
  });

  test('an impossible day is no day', () {
    expect(tripWordsOf('Transport · A › B · 31 Feb 2027').day, isNull);
    expect(
      tripWordsOf('Transport · A › B · 28 Feb 2027').day,
      const OpsDay(2027, 2, 28),
    );
  });

  test('names only, never a passport number', () {
    expect(
      passengerNames(
        'ADEEL SAMPLE · Passport ZZ0000001 · Male\n'
        'Sana Sample, Passport no. ZZ0000002\nZZ0000003 Omar Sample\n\n'
        'ADEEL SAMPLE',
      ),
      ['ADEEL SAMPLE', 'Sana Sample', 'Omar Sample'],
    );
    expect(passengerNames(null), isEmpty);
  });
}
