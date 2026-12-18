// What a booking prints on its invoice: every detail of the service,
// and adults, children and infants priced on their own lines.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/data/pricing_basis.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';

ConfirmedBooking _b(BookingComponent c) => ConfirmedBooking(
    number: 'BK-1', customerName: 'Ali', components: [c]);

void main() {
  test('every service that counts people counts infants', () {
    for (final k in ['flight', 'hotel', 'visa', 'umrah', 'tour']) {
      final keys = {for (final f in bookingSpecFor(k).fields) f.key};
      expect(keys, containsAll(['adults', 'children', 'infants']), reason: k);
    }
  });

  test('by-age pricing adds up, and an infant may be free', () {
    expect(paxTypeTotal({'adults': 2, 'children': 1, 'infants': 1},
        {'rateAdult': 50000, 'rateChild': 30000, 'rateInfant': 5000}), 135000);
    expect(paxTypeTotal({'adults': 2, 'infants': 1}, {'rateAdult': 50000}),
        100000);
    expect(paxTypeTotal({'adults': 2, 'children': 1}, {'rateAdult': 50000}),
        isNull);
    expect(pricingCounts(fields: {'adults': '2', 'children': '1', 'infants': '1'})
        ['persons'], 4);
    expect(pricingBasesFor('visa').map((b) => b.id), contains('paxType'));
    expect(pricingBasesFor('transport').map((b) => b.id), contains('paxType'));
  });

  test('a hotel line carries the hotel, city, room, dates and nights', () {
    final lines = bookingInvoiceLines(_b(BookingComponent(
        id: 'c1',
        kind: 'hotel',
        supplierRef: 'HCN-77',
        startAt: DateTime(2026, 12, 20),
        endAt: DateTime(2026, 12, 25),
        sellPkr: 500000,
        fields: const {
          'hotelName': 'Swissotel Makkah',
          'city': 'Makkah',
          'roomType': 'Quad',
          'rooms': '2',
          'adults': '3',
          'children': '1',
          'infants': '1',
          'mealPlan': 'Breakfast',
          'travellers': 'ALI KHAN\nSARA KHAN',
          'sellBasis_basis': 'roomNight',
          'sellBasis_rate': '50000',
          'sellBasis_rooms': '2',
          'sellBasis_nights': '5',
          'sellBasis_qty': '10',
          'sellBasis_calc': '50000 × 2 rooms × 5 nights = PKR 500000',
        })));
    expect(lines, hasLength(1));
    final l = lines.single;
    expect(l.title, contains('Swissotel Makkah'));
    expect(l.qty * l.unitPkr, 500000);
    final d = {for (final x in l.details) x.label: x.value};
    expect(d['Hotel'], 'Swissotel Makkah');
    expect(d['City'], 'Makkah');
    expect(d['Room type'], 'Quad');
    expect(d['Rooms'], '2');
    expect(d['Meal plan'], 'Breakfast');
    expect(d['Check-in'], '20 Dec 2026');
    expect(d['Check-out'], '25 Dec 2026');
    expect(d['Nights'], '5');
    expect(d['Travellers'], '3 adults, 1 child, 1 infant (5 in all)');
    expect(d['Hotel confirmation number'], 'HCN-77');
    expect(d['Names'], 'ALI KHAN, SARA KHAN');
    expect(d['Calculation'], contains('2 rooms × 5 nights'));
  });

  test('priced by age: one line each for adults, children and infants', () {
    final lines = bookingInvoiceLines(_b(const BookingComponent(
        id: 'c1',
        kind: 'visa',
        sellPkr: 135000,
        fields: {
          'visaType': 'Umrah',
          'country': 'Saudi Arabia',
          'sellBasis_basis': 'paxType',
          'sellBasis_adults': '2',
          'sellBasis_children': '1',
          'sellBasis_infants': '1',
          'sellBasis_rateAdult': '50000',
          'sellBasis_rateChild': '30000',
          'sellBasis_rateInfant': '5000',
          'sellBasis_qty': '4',
          'sellBasis_calc': 'x',
        })));
    expect([for (final l in lines) (l.qty, l.unitPkr)],
        [(2, 50000), (1, 30000), (1, 5000)]);
    expect(lines.first.title, contains('2 adults'));
    expect(lines[2].title, contains('1 infant'));
    expect(lines.first.details.map((d) => d.label), contains('Visa type'));
    expect(lines[1].details, isEmpty);
  });
}
