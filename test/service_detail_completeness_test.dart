// Owner, 19 Dec evening: fix har cheez — har service A to Z, vendor
// mein bhi poori information, invoice ke andar, aur ledgers /
// statements ke andar. Hotel name aur airline name sample invoice
// mein miss thay: the entered wording was dropped whenever a line
// carried more than two facts.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/core/utils/export/voucher_pdf.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/pricing_basis.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show voucherDetailLines;
import 'package:mavensfly/features/admin/service_rate_picker.dart'
    show serviceRateFacts;

import 'support/test_output.dart';

const _travellers =
    'Test Traveller One · Passport ZZ0000001 · Female\n'
    'Test Traveller Two · Passport ZZ0000002 · Female\n'
    'Test Traveller Three · Passport ZZ0000003 · Male';

InvoiceDoc _gill() => InvoiceDoc(
      id: 'inv-gill',
      number: 'MF-INV-261219-112439',
      customerName: 'Gill Travel',
      phone: '',
      dept: 'accounts',
      partyType: 'b2b',
      bookingNumber: 'MF-BKG-261219-112439',
      createdBy: 'ceo@example.test',
      items: [
        visaLine(
            visaType: 'Umrah Visa',
            country: 'Saudia',
            duration: '15 Days',
            travellers: 3,
            travellerNames: _travellers,
            feePkr: 37730),
        visaLine(
            visaType: 'Dubai Visa',
            country: 'UAE',
            duration: '30 Days',
            travellers: 2,
            feePkr: 25025),
        hotelLine(
            hotel: 'Badar Al Maasa',
            city: 'Makkah',
            roomType: 'Double',
            mealPlan: 'Room only',
            checkIn: DateTime(2026, 12, 6),
            checkOut: DateTime(2026, 12, 11),
            guests: 3,
            guestNames: _travellers,
            ratePerNightPkr: 26180),
        hotelLine(
            hotel: 'Burj Muwaadah',
            city: 'Madina',
            roomType: 'Double',
            mealPlan: 'Room only',
            checkIn: DateTime(2026, 12, 11),
            checkOut: DateTime(2026, 12, 12),
            guests: 3,
            guestNames: _travellers,
            ratePerNightPkr: 20944),
        airTicketLine(
            passenger: 'Test Traveller One',
            airline: 'Airblue (PA)',
            from: 'LHE Lahore',
            to: 'JED Jeddah',
            depart: DateTime(2026, 12, 6),
            bookingClass: 'Economy',
            baggage: '20 kg + 7 kg cabin',
            passport: 'ZZ0000001',
            gender: 'Female',
            farePkr: 115115),
        transportLine(
            route: 'Jeddah Airport › Makkah Hotel',
            vehicle: 'HiAce',
            date: DateTime(2026, 12, 6),
            persons: 3,
            passengers: 'Test Traveller One, Test Traveller Two, Test Traveller Three',
            ratePkr: 9240),
        packageLine(
            title: 'Ramadan Umrah 21 Nights',
            nights: 21,
            makkahHotel: 'Badar Al Maasa',
            madinahHotel: 'Burj Muwaadah',
            travellers: 3,
            travellerNames: _travellers,
            pricePerPersonPkr: 550000),
        const InvoiceItem(
            title: 'Tour · Taif Day Tour · Private car · 7 Dec 2026',
            qty: 3,
            unitPkr: 5000,
            details: [
              ItemDetail('Destination', 'Taif'),
              ItemDetail('Persons', '3'),
            ]),
        const InvoiceItem(
            title: 'Other service · Zamzam 5L · 3 bottles',
            qty: 3,
            unitPkr: 2000,
            details: [ItemDetail('Persons', '3')]),
      ],
    );

final _now = DateTime.utc(2026, 12, 19, 2, 19);

FinTxn _bill(InvoiceDoc inv, int line, String vendor, String service,
        num amount,
        {String currency = 'PKR', num fx = 0, double rate = 1}) =>
    buildCostBill(
      invoice: inv,
      n: line + 1,
      vendorId: 'VE-$vendor',
      vendorName: vendor,
      service: service,
      amountPkr: amount,
      by: 'ceo@example.test',
      approved: true,
      now: _now,
      currency: currency,
      fxAmount: fx,
      fxRate: rate,
      note: costLineTag(line, inv.items[line].title),
    );

void main() {
  test('every service builder carries its entered fields as facts', () {
    final inv = _gill();
    String facts(int i) =>
        inv.items[i].detailRows.join('\n');
    expect(facts(0), contains('Visa type: Umrah Visa'));
    expect(facts(0), contains('Country: Saudia'));
    expect(facts(0), contains('ZZ0000001'));
    expect(facts(2), contains('Hotel: Badar Al Maasa'));
    expect(facts(2), contains('City: Makkah'));
    expect(facts(2), contains('Room type: Double'));
    expect(facts(2), contains('Check-in: 6 Dec 2026'));
    expect(facts(3), contains('Hotel: Burj Muwaadah'));
    expect(facts(3), contains('City: Madina'));
    expect(facts(4), contains('Airline: Airblue (PA)'));
    expect(facts(4), contains('Sector:'));
    expect(facts(4), contains('Jeddah'));
    expect(facts(4), contains('Class: Economy'));
    expect(facts(4), contains('Baggage: 20 kg + 7 kg cabin'));
    expect(facts(5), contains('Route: Jeddah Airport'));
    expect(facts(5), contains('Vehicle: HiAce'));
    expect(facts(6), contains('Makkah hotel: Badar Al Maasa'));
    expect(facts(6), contains('Madinah hotel: Burj Muwaadah'));
    expect(facts(7), contains('Taif Day Tour'));
    expect(facts(8), contains('Zamzam 5L'));
  });

  // Owner, 22 Dec: a line priced from Service Rates carries its stay.
  test('a Service Rates hotel line carries Rooms, Nights, Guests and Rate '
      'basis', () {
    Map<String, String> facts(List<ItemDetail> l) =>
        {for (final d in l) d.label: d.value};
    final roomNight = facts(serviceRateFacts(
        basis: pricingBasis('roomNight'),
        counts: const {'rooms': 2, 'nights': 6},
        price: 350,
        currency: 'SAR',
        hotel: true));
    expect(roomNight['Rate'],
        '350 × 2 rooms × 6 nights = SAR 4200 (per room per night)');
    expect(roomNight['Rooms'], '2');
    expect(roomNight['Nights'], '6');
    expect(roomNight.containsKey('Guests'), isFalse);
    expect(roomNight['Rate basis'], 'Per room per night');
    final personNight = facts(serviceRateFacts(
        basis: pricingBasis('personNight'),
        counts: const {'persons': 60, 'nights': 10},
        price: 100,
        currency: 'SAR',
        hotel: true,
        roe: '75'));
    expect(personNight['Guests'], '60');
    expect(personNight['Nights'], '10');
    expect(personNight['Rate basis'], 'Per person per night');
    expect(personNight['ROE'], '1 SAR = PKR 75');
    expect(
        facts(serviceRateFacts(
            basis: pricingBasis('person'),
            counts: const {'persons': 60},
            price: 800,
            currency: 'SAR',
            hotel: true))['Rate basis'],
        'Per person for the stay');
    // A visa (or transport) rate per person is no stay: it carries its
    // rate alone, as before, so no paper calls a visa "per person for
    // the stay" and no costing window takes it for a hotel.
    final visa = facts(serviceRateFacts(
        basis: pricingBasis('person'),
        counts: const {'persons': 3},
        price: 470,
        currency: 'SAR',
        hotel: false));
    expect(visa.keys, ['Rate']);
    expect(visa['Rate'], startsWith('470 × 3 persons'));
    expect(visa['Rate'], endsWith('(per person)'));
    // "Per room" for the stay is no hotel way: no basis is written.
    final room = facts(serviceRateFacts(
        basis: pricingBasis('room'),
        counts: const {'rooms': 2},
        price: 2100,
        currency: 'SAR',
        hotel: true));
    expect(room.containsKey('Rate basis'), isFalse);
    expect(room['Rooms'], '2');
    // A total has only its rate.
    expect(
        serviceRateFacts(
            basis: pricingBasis('total'),
            counts: const {},
            price: 12500.5,
            currency: 'PKR',
            hotel: true),
        hasLength(1));
    expect(
        serviceRateFacts(
                basis: pricingBasis('total'),
                counts: const {},
                price: 12500.5,
                currency: 'PKR',
                hotel: true)
            .single
            .value,
        'PKR 12,500.50');
    // The line those facts make is read as 2 rooms, 6 nights, per room
    // per night by every costing surface.
    final line = InvoiceItem(
        title: 'ZZ Test Hotel · Makkah · Quad',
        qty: 12,
        unitPkr: 26950,
        details: serviceRateFacts(
            basis: pricingBasis('roomNight'),
            counts: const {'rooms': 2, 'nights': 6},
            price: 350,
            currency: 'SAR',
            hotel: true));
    expect([roomsOnInvoiceLine(line), nightsOnInvoiceLine(line)], [2, 6]);
    expect(hotelModeOfInvoiceLine(line), HotelRateMode.perRoomNight);
    // Its title is the rate's own, with no "Hotel" heading and no
    // dates: the facts alone make it a hotel line for the costing
    // windows and the editor's stay helper.
    expect(isHotelLine(line), isTrue);
  });

  test('sparse stored lines still print hotel, airline, visa wording',
      () {
    const hotel = InvoiceItem(
        title: 'Hotel · Badar Al Maasa, Makkah · Double · Room only · '
            '3 guests · 6 Dec 2026 › 11 Dec 2026 · 5 nights × 1 room',
        qty: 5,
        unitPkr: 26180,
        details: [
          ItemDetail('Guests', '3'),
          ItemDetail('Nights', '5'),
          ItemDetail('Rooms', '1'),
          ItemDetail('Calculation', 'PKR 26,180 × 1 room × 5 nights'),
        ]);
    expect(hotel.enteredDetailSegments.join(' · '),
        contains('Badar Al Maasa, Makkah'));
    expect(hotel.statementLine, contains('Badar Al Maasa'));
    expect(hotel.detailRows.join('\n'), contains('Double'));
    expect(hotel.calculationLabel, contains('Badar Al Maasa'));

    const ticket = InvoiceItem(
        title: 'Air ticket · Test Traveller One · Airblue (PA) · '
            'Lahore (LHE) › Jeddah (JED) · Economy · 6 Dec 2026',
        unitPkr: 115115,
        details: [
          ItemDetail('Passenger', 'Test Traveller One'),
          ItemDetail('Passport no.', 'ZZ0000001'),
          ItemDetail('Gender', 'Female'),
        ]);
    expect(ticket.enteredDetailSegments.join(' · '),
        contains('Airblue (PA)'));
    expect(ticket.statementLine, contains('Airblue'));
    expect(ticket.statementLine, contains('Jeddah'));
  });

  test('vendor bill + vendor statement: only own service, whole', () {
    final inv = _gill();
    final cases = <(int, String, String, num, String, String)>[
      (0, 'kashif MTTL', 'visas', 108570, 'Umrah Visa', 'Badar Al Maasa'),
      (1, 'Shah Sheraz DXB VISAS', 'visas', 47500, 'Dubai Visa',
          'Umrah Visa'),
      (2, 'Zafar Dar Travels', 'hotels', 110880, 'Badar Al Maasa',
          'Burj Muwaadah'),
      (4, 'Airblue Desk', 'ticketing', 90000, 'Airblue (PA)',
          'Badar Al Maasa'),
      (5, 'Makkah Transport Co', 'transport', 7500, 'Jeddah Airport',
          'Airblue'),
    ];
    for (final (line, vendor, service, amount, want, unwanted)
        in cases) {
      final bill = _bill(inv, line, vendor, service, amount,
          currency: line == 0 ? 'SAR' : 'PKR',
          fx: line == 0 ? 1410 : 0,
          rate: line == 0 ? 77 : 1);
      final voucher =
          voucherDetailLines(bill, [inv]).join('\n');
      expect(voucher, contains(want), reason: vendor);
      expect(voucher, isNot(contains(unwanted)), reason: vendor);
      expect(voucher, isNot(contains('115,115')), reason: vendor);
      if (service == 'transport') {
        expect(voucher, contains('per vehicle'), reason: vendor);
        expect(voucher, isNot(contains('per person')), reason: vendor);
      }
      final stmt = costStatementDetails(bill, [inv]).join('\n');
      expect(stmt, contains(want), reason: 'statement $vendor');
      expect(stmt, contains('Against invoice ${inv.number}'));
      expect(stmt, isNot(contains(unwanted)),
          reason: 'statement $vendor');
    }
  });

  test('samples: invoice, vendor bills, vendor statement render',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final inv = _gill();
    final dir = testOutputDir('vendor-cost-fix-2026-12-19');
    File('${dir.path}/sample-invoice-all-services.pdf')
        .writeAsBytesSync(await buildInvoicePdfBytes(inv));

    final bills = [
      _bill(inv, 0, 'kashif MTTL', 'visas', 108570,
          currency: 'SAR', fx: 1410, rate: 77),
      _bill(inv, 2, 'Zafar Dar Travels', 'hotels', 110880),
      _bill(inv, 4, 'Airblue Desk', 'ticketing', 90000),
      _bill(inv, 5, 'Makkah Transport Co', 'transport', 7500),
    ];
    for (final (i, bill) in bills.indexed) {
      final bytes = await buildVoucherPdfBytes(
        txn: bill,
        debitAccount: 'Cost of Sales',
        creditAccount: 'Payable - Vendors',
        partyName: ['kashif MTTL', 'Zafar Dar Travels', 'Airblue Desk',
            'Makkah Transport Co'][i],
        details: voucherDetailLines(bill, [inv]),
      );
      File('${dir.path}/sample-vendor-bill-$i.pdf')
          .writeAsBytesSync(bytes);
      expect(bytes.length, greaterThan(1000));
    }

    var bal = 0.0;
    final lines = [
      for (final bill in bills.take(1))
        StatementLine(
          date: bill.date,
          voucherLabel: 'Vendor Bill',
          ref: bill.refNo,
          details: [
            bill.description,
            ...costStatementDetails(bill, [inv]),
          ].join('\n'),
          debit: bill.amountPkr,
          credit: 0,
          balance: bal += bill.amountPkr.toDouble(),
        ),
    ];
    final stmt = await buildPartyStatementPdfBytes(
      party: const Party(name: 'kashif MTTL', type: 'vendor'),
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
      scopeLabel: 'All departments',
      opening: 0,
      lines: lines,
      aging: const [0, 0, 0, 0],
    );
    File('${dir.path}/sample-vendor-statement.pdf')
        .writeAsBytesSync(stmt);
    expect(stmt.length, greaterThan(1000));
  });
}
