// Typing travellers onto an invoice, who of those picked is still on it
// when it is saved, and a booking's ready invoice lines.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart'
    show InvoiceItem, ItemDetail;
import 'package:mavensfly/data/traveller_lists.dart' show ListedTraveller;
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

  group('of the travellers picked, the register is told of those still on a '
      'line of the invoice', () {
    const one = ListedTraveller(
        id: 'r1', name: 'Test Traveller One', passportNumber: 'ZZ0000001',
        gender: 'Male');
    const two = ListedTraveller(id: 'r2', name: 'Test Traveller Two');
    const three = ListedTraveller(
        id: 'r3', name: 'Test Traveller Three', passportNumber: 'ZZ0000003');
    List<String> on(List<InvoiceItem> items,
            {List<ListedTraveller> picked = const [one, two, three]}) =>
        [for (final t in travellersStillOnLines(picked, items)) t.id];

    /// The line "Pick from Traveller Register" writes.
    InvoiceItem picked(ListedTraveller t, {String? title}) => InvoiceItem(
            title: title ??
                travellerLineTitle('Umrah visa', t.name, t.passportNumber),
            unitPkr: 45000,
            details: [
              ItemDetail('Traveller', t.name),
              if (t.passportNumber.isNotEmpty)
                ItemDetail('Passport no.', t.passportNumber),
            ]);

    test('a line for each: the one whose line was deleted is left out', () {
      expect(on([picked(one), picked(two), picked(three)]), ['r1', 'r2', 'r3']);
      expect(on([picked(one), picked(two)]), ['r1', 'r2']);
      expect(on([picked(three)]), ['r3']);
      expect(on(const []), isEmpty);
    });

    test('by the name alone, in the title or under it', () {
      expect(on(const [InvoiceItem(title: 'Visa · Test Traveller Two',
          unitPkr: 1)]), ['r2']);
      expect(on([picked(two, title: 'Umrah visa')]), ['r2']);
    });

    test('several on one line of a service form, each in his own words', () {
      expect(on([
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia', travellers: 2,
            feePkr: 45000,
            travellerNames: '${one.detailLine}\n${two.detailLine}'),
      ]), ['r1', 'r2']);
      expect(on([
        hotelLine(hotel: 'Test Hotel', city: 'Makkah',
            checkIn: DateTime(2027, 1, 10), checkOut: DateTime(2027, 1, 12),
            rooms: 1, ratePerNightPkr: 9000, guestNames: three.detailLine),
      ]), ['r3']);
      // The passengers of a transport stand in one box, a line each.
      expect(on([
        transportLine(route: 'Jeddah to Makkah', ratePkr: 9000,
            passengers: '${two.detailLine}\n${three.detailLine}'),
      ]), ['r2', 'r3']);
      expect(on([
        airTicketLine(passenger: one.name, passport: one.passportNumber,
            airline: 'Test Air', from: 'LHE', to: 'JED', farePkr: 90000),
      ]), ['r1']);
    });

    test('a line written over without his name does not bill him', () {
      // The form's own words go with a title that is typed anew.
      expect(on(const [InvoiceItem(title: 'Umrah visa, family of three',
          unitPkr: 135000)]), isEmpty);
    });

    test('somebody else of the same name, with a passport of his own, is not '
        'he', () {
      const other = ListedTraveller(id: 'r9', name: 'Test Traveller One',
          passportNumber: 'ZZ0000009');
      expect(on([picked(one)], picked: const [one, other]), ['r1']);
      expect(on([
        airTicketLine(passenger: one.name, passport: one.passportNumber,
            airline: 'Test Air', from: 'LHE', to: 'JED', farePkr: 90000),
      ], picked: const [other]), isEmpty);
    });

    test('picked for two services, he is told of once', () {
      expect(on([picked(two)], picked: const [two, two]), ['r2']);
    });

    test('and the save sends those alone, and nothing when nobody is left', () {
      final save = File('lib/features/admin/admin_invoices.dart')
          .readAsStringSync();
      expect(save, contains(
          'travellersStillOnLines(pickedTravellers, doc.items)'));
      expect(RegExp(r'\.postUse\(\s*pickedTravellers').hasMatch(save), isFalse);
      expect(save, contains('if (used.isNotEmpty)'));
    });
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
