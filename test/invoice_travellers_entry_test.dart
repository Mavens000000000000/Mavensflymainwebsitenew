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

  test('a traveller already on the invoice is recognised by person and '
      'service', () {
    // Lines typed before lines carried travellers: their words.
    final typed = [
      (
        title: travellerLineTitle('Umrah visa', 'Ali Raza', 'AB1234567'),
        keys: <String>[],
        serviceKey: 'visa'
      ),
      (
        title: travellerLineTitle('Umrah visa', 'Sara Raza', ''),
        keys: <String>[],
        serviceKey: 'visa'
      ),
    ];
    bool billed(List<({String title, List<String> keys, String serviceKey})> l,
            String key, String name, String passport, String service) =>
        travellerAlreadyBilled(l,
            key: key, name: name, passport: passport, serviceKey: service);
    expect(billed(typed, '', 'Someone Else', 'ab1234567', 'visa'), isTrue);
    expect(billed(typed, '', 'sara raza', '', 'visa'), isTrue);
    expect(billed(typed, '', 'Ali Raza', 'ZZ999', 'visa'), isFalse);
    expect(billed(typed, '', 'Omar Raza', '', 'visa'), isFalse);
    // The same person on another service is a new line, not a repeat.
    expect(billed(typed, '', 'Ali Raza', 'AB1234567', 'hotel'), isFalse);
    // Lines that carry travellers: by the register key, never by words.
    final linked = [
      (
        title: 'Visa · Umrah · Saudi Arabia',
        keys: ['P:AB1234567', 'P:CD7654321'],
        serviceKey: 'visa'
      ),
    ];
    expect(billed(linked, 'P:AB1234567', 'Ali Raza', 'AB1234567', 'visa'),
        isTrue);
    expect(billed(linked, 'P:AB1234567', 'Ali Raza', 'AB1234567', 'hotel'),
        isFalse);
    expect(billed(linked, 'P:EF0000001', 'Visa', '', 'visa'), isFalse);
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
    expect(lines.first.title, contains('2 travellers'));
    // The whole service is on the paper, not only the names.
    expect({for (final d in lines.first.details) d.label: d.value}, {
      'Check-in': '10 Jan 2027',
      'Check-out': '15 Jan 2027',
      'Nights': '5',
      'Travellers': '2',
      'Names': 'Ali Raza, Sara Raza',
    });
  });
}
