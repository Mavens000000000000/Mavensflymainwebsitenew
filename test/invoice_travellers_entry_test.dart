// Typing travellers onto an invoice, and a booking's ready invoice lines.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart'
    show bookingInvoiceLines;

void main() {
  test('typed names: one per line, passport after a comma, no repeats', () {
    final t = parseTypedTravellers(
        'Ali  Raza, ab1234567\n\nSara Raza\nsara raza\nAli R, AB1234567');
    expect(t.map((e) => '${e.name}|${e.passport}').toList(),
        ['Ali Raza|AB1234567', 'Sara Raza|']);
  });

  test('a traveller already on the invoice is recognised', () {
    final titles = [
      travellerLineTitle('Umrah visa', 'Ali Raza', 'AB1234567'),
      travellerLineTitle('Umrah visa', 'Sara Raza', ''),
    ];
    expect(travellerAlreadyBilled(titles, 'Someone Else', 'ab1234567'), isTrue);
    expect(travellerAlreadyBilled(titles, 'sara raza', ''), isTrue);
    expect(travellerAlreadyBilled(titles, 'Ali Raza', 'ZZ999'), isFalse);
    expect(travellerAlreadyBilled(titles, 'Omar Raza', ''), isFalse);
  });

  test('a booking gives one priced line per live service', () {
    final b = ConfirmedBooking(
      number: 'MF-BKG-1',
      customerName: 'Al Noor Travels',
      components: [
        BookingComponent(
            id: 'c1',
            kind: 'hotel',
            sellPkr: 90000,
            pax: 2,
            startAt: DateTime(2027, 1, 10),
            endAt: DateTime(2027, 1, 15),
            fields: const {'travellers': 'Ali Raza\nSara Raza'}),
        const BookingComponent(
            id: 'c2',
            kind: 'visa',
            sellPkr: 40000,
            status: ComponentStatus.cancelled),
      ],
    );
    final lines = bookingInvoiceLines(b);
    expect(lines.length, 1);
    expect(lines.first.unitPkr, 90000);
    expect(lines.first.title, contains('10 Jan 2027 to 15 Jan 2027'));
    // Rooms everywhere (22 Dec): the title says the stay's nights and
    // guests (and its rooms when the booking states them).
    expect(lines.first.title, contains('5 nights · 2 guests'));
    // The whole service is on the paper, not only the names: a hotel shows
    // its guests, each by name, and what the price is for.
    expect({for (final d in lines.first.details) d.label: d.value}, {
      'Check-in': '10 Jan 2027',
      'Check-out': '15 Jan 2027',
      'Nights': '5',
      'Guests': '2',
      'Traveller 1': 'Ali Raza',
      'Traveller 2': 'Sara Raza',
      // A booking priced as one sum carries its basis as a fact (22 Dec).
      'Rate basis': 'Total',
      'Calculation': 'PKR 90,000 for the whole stay: 5 nights',
    });
  });
}
