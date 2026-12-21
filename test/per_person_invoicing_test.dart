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
