// Owner, 19 Dec evening: per service, per person costing and
// invoicing — total nahi. Rates are entered and shown per person;
// the end of the invoice and the vendor bill shows the whole
// calculation, then the grand total. Totals reconcile exactly.
// Corrected same evening: transport has NO per-person rate — the
// rate is per vehicle for the route, however many people ride.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';

void main() {
  test('visa: per-person rate first, persons, line amount', () {
    final v = visaLine(
        visaType: 'Umrah Visa',
        country: 'Saudia',
        duration: '15 Days',
        travellers: 3,
        feePkr: 37730);
    expect(personsOnInvoiceLine(v), 3);
    expect(perPersonCalculation(v),
        'PKR 37,730 per person × 3 persons = PKR 113,190');
    expect(v.totalPkr, 113190);
  });

  test('Dubai adults and infant keep their own per-person rates', () {
    final lines = byAgeLines(
        visaLine(
            visaType: 'Dubai Visa',
            country: 'UAE',
            duration: '30 Days',
            feePkr: 0),
        adults: 2,
        infants: 1,
        adultPkr: 25025,
        infantPkr: 7315);
    expect(lines.map(perPersonCalculation), [
      'PKR 25,025 per person × 2 persons = PKR 50,050',
      'PKR 7,315 per person × 1 person = PKR 7,315',
    ]);
    expect(lines.fold<num>(0, (s, l) => s + l.totalPkr), 57365);
  });

  test('hotel: room total preserved, per-person share labelled, '
      'rounding shown so it lands exactly', () {
    final h = hotelLine(
        hotel: 'Badar Al Maasa',
        city: 'Makkah',
        roomType: 'Double',
        checkIn: DateTime(2026, 12, 6),
        checkOut: DateTime(2026, 12, 11),
        guests: 3,
        ratePerNightPkr: 26180);
    expect(h.totalPkr, 130900);
    expect(personsOnInvoiceLine(h), 3);
    expect(
        perPersonCalculation(h),
        'Per-person share: PKR 43,633.33 per person × 3 persons '
        '= PKR 130,899.99 + rounding PKR 0.01 = PKR 130,900');
  });

  test('transport: rate per vehicle for the route, persons never '
      'multiply it', () {
    for (final persons in [2, 3, 4]) {
      final t = transportLine(
          route: 'Jeddah Airport › Makkah Hotel',
          vehicle: 'HiAce',
          vehicles: 1,
          persons: persons,
          passengers: 'Traveller One, Traveller Two, Traveller Three',
          ratePkr: 20000);
      expect([t.qty, t.totalPkr], [1, 20000]);
      expect(perPersonCalculation(t),
          'PKR 20,000 per vehicle × 1 vehicle = PKR 20,000');
      expect(t.title, contains('HiAce'));
      expect(t.title, isNot(contains('per person')));
    }
    // A bigger vehicle is a different rate; two vehicles double.
    final two = transportLine(
        route: 'Makkah › Madinah',
        vehicle: 'GMC',
        vehicles: 2,
        persons: 4,
        ratePkr: 20000);
    expect([two.qty, two.totalPkr], [2, 40000]);
    expect(perPersonCalculation(two),
        'PKR 20,000 per vehicle × 2 vehicles = PKR 40,000');
  });

  test('legacy per-person transport line shows its total as the '
      'vehicle rate, total unchanged', () {
    const old = InvoiceItem(
        title: 'Transport · Jeddah Airport › Makkah Hotel · '
            '6 Dec 2026 · 3 persons (per person)',
        qty: 3,
        unitPkr: 3080,
        details: [
          ItemDetail('Route', 'Jeddah Airport › Makkah Hotel'),
          ItemDetail('Vehicle', 'HiAce'),
          ItemDetail('Persons', '3'),
          ItemDetail('Vehicles', '1'),
        ]);
    expect(old.totalPkr, 9240);
    expect(perPersonCalculation(old),
        'PKR 9,240 per vehicle × 1 vehicle = PKR 9,240');
  });

  test('transport vendor cost words: per vehicle, then the bill', () {
    expect(
        perVehicleCostWords(
            currency: 'PKR',
            perVehicleFx: 20000,
            vehicles: 1,
            fxAmount: 0,
            fxRate: 1,
            amountPkr: 20000),
        'PKR 20,000 per vehicle × 1 vehicle = PKR 20,000');
  });

  test('ticket fare is one person at their own fare', () {
    final t = airTicketLine(
        passenger: 'Test Traveller One',
        airline: 'Airblue (PA)',
        from: 'LHE Lahore',
        to: 'JED Jeddah',
        farePkr: 115115);
    expect(perPersonCalculation(t),
        'PKR 115,115 per person × 1 person = PKR 115,115');
  });

  group('a hotel line whose description was typed anew', () {
    // The invoice editor drops the facts of such a line; only its words,
    // its quantity and its price are left.
    InvoiceItem line(HotelRateMode mode, {int guests = 60, int children = 0}) =>
        hotelLine(
            hotel: 'Sample Towers',
            city: 'Makkah',
            roomType: 'Quad',
            checkIn: DateTime(2027, 1, 10),
            checkOut: DateTime(2027, 1, 20),
            rooms: 15,
            guests: guests,
            children: children,
            ratePerNightPkr: 1000,
            mode: mode);
    InvoiceItem typed(InvoiceItem l, {String words = ' · Haram view', int? qty}) =>
        InvoiceItem(
            title: '${l.title}$words', qty: qty ?? l.qty, unitPkr: l.unitPkr);
    (HotelRateMode?, int, int, int, String) read(InvoiceItem l) => (
          hotelModeOfInvoiceLine(l),
          roomsOnInvoiceLine(l),
          nightsOnInvoiceLine(l),
          personsOnInvoiceLine(l),
          perPersonCalculation(l),
        );

    test('reads as the line it was, in every basis: its quantity is not its '
        'persons', () {
      for (final mode in HotelRateMode.values) {
        final l = line(mode);
        expect(read(typed(l)), read(l), reason: mode.label);
      }
      expect(read(typed(line(HotelRateMode.perPerson))).$5,
          'PKR 1,000 per person × 60 persons × 10 nights = PKR 600,000 (15 rooms)');
    });

    test('counts the children of a price per person, whom the title leaves out',
        () {
      for (final mode in [HotelRateMode.perPerson, HotelRateMode.perPersonStay]) {
        final l = line(mode, guests: 40, children: 5);
        expect(personsOnInvoiceLine(typed(l)), 45, reason: mode.label);
        expect(perPersonCalculation(typed(l)), perPersonCalculation(l));
      }
    });

    test('raised from a booking or a quotation: the same', () {
      InvoiceItem raised(String tail, int qty) => InvoiceItem(
          title: 'Hotel · Sample Towers, Makkah, Quad · 10 Jan 2027 to '
              '20 Jan 2027 · $tail',
          qty: qty,
          unitPkr: 1000);
      expect(read(raised('15 rooms · 60 persons × 10 nights (per person per night)', 600)),
          (HotelRateMode.perPerson, 15, 10, 60,
              'PKR 1,000 per person × 60 persons × 10 nights = PKR 600,000 (15 rooms)'));
      expect(read(raised('15 rooms × 10 nights (per room per night)', 150)),
          (HotelRateMode.perRoomNight, 15, 10, 0, 'PKR 1,000 × 150 = PKR 150,000'),
          reason: '150 is rooms × nights, never a number of persons');
      expect(read(raised('15 rooms × 10 nights · 60 guests', 1)),
          (HotelRateMode.total, 15, 10, 60,
              'Total for the stay: PKR 1,000 (10 nights × 15 rooms, 60 persons)'));
      expect(personsOnInvoiceLine(raised('15 rooms (per room)', 15)), 0);
      expect(
          personsOnInvoiceLine(const InvoiceItem(
              title: 'Hotel: Sample Towers (Makkah, Quad) - 5 nights x 2 rooms '
                  '(5 pax) @ SAR 400',
              unitPkr: 308000)),
          5);
    });

    test('a quantity typed over the words is worked out as it stands', () {
      final l = typed(line(HotelRateMode.perPerson), qty: 605);
      expect(personsOnInvoiceLine(l), 60, reason: 'the title says so');
      expect(perPersonCalculation(l), 'PKR 1,000 × 605 = PKR 605,000');
      // Its size says neither a price per room nor one for the stay.
      expect(hotelModeOfInvoiceLine(typed(line(HotelRateMode.perRoomNight), qty: 7)),
          isNull);
    });

    test('a line that never said how many they are counts nobody', () {
      final l = line(HotelRateMode.perPerson, guests: 0);
      expect(l.qty, 10, reason: 'one person is used for the sum');
      expect(personsOnInvoiceLine(l), 1);
      expect(perPersonCalculation(l),
          'PKR 1,000 per person × 1 person × 10 nights = PKR 10,000 (15 rooms)');
    });

    test('a hotel line typed by hand keeps opening as it did', () {
      expect(
          hotelModeOfInvoiceLine(const InvoiceItem(
              title: 'Hotel Makkah, 10 nights × 15 rooms', unitPkr: 90000)),
          isNull);
    });
  });

  test('existing lump-sum line derives its per-person rate', () {
    const old = InvoiceItem(
        title: 'Visa · Dubai Visa · UAE · 30 Days',
        qty: 1,
        unitPkr: 50050,
        details: [ItemDetail('Travellers', '2')]);
    expect(personsOnInvoiceLine(old), 2);
    // Unit was the lump sum; the share is derived from the total.
    expect(perPersonCalculation(old, total: old.totalPkr, unit: 25025),
        'PKR 25,025 per person × 2 persons = PKR 50,050');
  });

  test('vendor cost words: per person first, then the bill total', () {
    expect(
        perPersonCostWords(
            currency: 'SAR',
            perPersonFx: 470,
            persons: 3,
            fxAmount: 1410,
            fxRate: 77,
            amountPkr: 108570),
        'SAR 470 per person × 3 persons = SAR 1,410 at 77 = PKR 108,570');
    expect(
        perPersonCostWords(
            currency: 'PKR',
            perPersonFx: 36190,
            persons: 3,
            fxAmount: 0,
            fxRate: 1,
            amountPkr: 108570),
        'PKR 36,190 per person × 3 persons = PKR 108,570');
  });

  test('Gill invoice lines reconcile to the grand total', () {
    final lines = [
      visaLine(
          visaType: 'Umrah Visa',
          country: 'Saudia',
          travellers: 3,
          feePkr: 37730),
      ...byAgeLines(
          visaLine(visaType: 'Dubai Visa', country: 'UAE', feePkr: 0),
          adults: 2,
          infants: 1,
          adultPkr: 25025,
          infantPkr: 7315),
      hotelLine(
          hotel: 'Badar Al Maasa',
          city: 'Makkah',
          checkIn: DateTime(2026, 12, 6),
          checkOut: DateTime(2026, 12, 11),
          guests: 3,
          ratePerNightPkr: 26180),
      for (final name in ['Traveller One', 'Traveller Two', 'Traveller Three'])
        airTicketLine(
            passenger: name,
            airline: 'Airblue (PA)',
            from: 'LHE Lahore',
            to: 'JED Jeddah',
            farePkr: 115115),
      transportLine(
          route: 'Jeddah Airport › Makkah Hotel',
          vehicle: 'HiAce',
          persons: 3,
          ratePkr: 9240),
    ];
    expect(lines.fold<num>(0, (s, l) => s + l.totalPkr), 656040);
  });
}
