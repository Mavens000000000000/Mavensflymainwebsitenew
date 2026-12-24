// What changed on a hotel stay (D17) or a transfer, in the words of its
// history.
//
// The Booking CRM and the server (functions/invoice-stays.js, functions/
// invoice-transfers.js) write the same keys and the window of a stay or a
// trip reads both, so the field names, the days and the words are held here.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_line_changes.dart';

/// A stay as the Booking CRM stores one: midnights in Lahore.
BookingComponent _stay({
  String id = 'c1',
  ComponentStatus status = ComponentStatus.requested,
  String checkIn = '2027-01-09T19:00:00.000Z',
  String? checkOut = '2027-01-14T19:00:00.000Z',
  String hcn = 'HCN-7781',
  String supplier = '',
  int pax = 0,
  Map<String, dynamic> fields = const {},
}) =>
    BookingComponent(
      id: id,
      kind: 'hotel',
      status: status,
      startAt: DateTime.parse(checkIn),
      endAt: checkOut == null ? null : DateTime.parse(checkOut),
      supplierRef: hcn,
      supplierName: supplier,
      pax: pax,
      sellPkr: 300000,
      fields: {
        'hotelName': 'Sample Towers',
        'city': 'Makkah',
        'roomType': 'Quad',
        'rooms': '2',
        'adults': '4',
        'children': '1',
        ...fields,
      },
    );

/// A transfer as the Booking CRM stores one: 14:30 on a Lahore clock.
BookingComponent _ride({
  String id = 'c1',
  DateTime? startAt,
  String ref = '',
  int pax = 0,
  Map<String, dynamic> fields = const {},
}) =>
    BookingComponent(
      id: id,
      kind: 'transport',
      status: ComponentStatus.requested,
      startAt: startAt,
      supplierRef: ref,
      pax: pax,
      sellPkr: 22000,
      costPkr: 15000,
      fields: {'route': 'Jeddah Airport › Makkah', ...fields},
    );

void main() {
  group('a transfer', () {
    test('its day and its hour are those of the voucher', () {
      final typed = _ride(fields: {
        'serviceDate': '2027-01-10',
        'pickupTime': '14:30',
      });
      expect(tripFact(typed, 'day'), '2027-01-10');
      expect(tripFact(typed, 'time'), '14:30');
      final older = _ride(startAt: DateTime.utc(2027, 1, 9, 22, 15));
      expect(tripFact(older, 'day'), '2027-01-10');
      expect(tripFact(older, 'time'), '03:15');
      expect(tripFact(_ride(fields: {'pickupTime': 'after Zuhr'}), 'time'),
          'after Zuhr');
      expect(tripFact(_ride(), 'day'), '');
    });

    test('the quantity of an invoice\'s line is no number of passengers', () {
      expect(tripFact(_ride(id: 'c1', pax: 6), 'pax'), '6');
      for (final id in ['inv1', 'trvT2']) {
        expect(tripFact(_ride(id: id, pax: 2), 'pax'), '');
        expect(tripFact(_ride(id: id, pax: 2, fields: {'pax': '6'}), 'pax'),
            '6');
      }
    });

    test('what the board\'s window filled in, and never a price', () {
      final before = _ride();
      final after = BookingComponent.fromMap({
        ..._ride(fields: {
          'serviceDate': '2027-01-10',
          'pickupTime': '14:30',
          'vehicle': 'HiAce',
          'driverName': 'Usman Sample',
          'driverContact': '+966 50 0000000',
        }).toMap(),
        'sellPkr': 30000,
        'costPkr': 20000,
      });
      final changes = lineChanges(before, after);
      expect([
        for (final c in changes)
          changeWords(c['field']!, c['from']!, c['to']!, kTripFacts),
      ], [
        'Day not set › 10 Jan 2027',
        'Time none › 14:30',
        'Vehicle none › HiAce',
        'Driver none › Usman Sample',
      ]);
      expect({for (final c in changes) c['componentId']}, {'c1'});
    });

    test('who is a guest in a hotel is a passenger here', () {
      expect(changeWords('pax', '4', '6', kTripFacts), 'Passengers 4 › 6');
      expect(changeWords('travellers', '', 'Adeel Sample', kTripFacts),
          'Passenger names none › Adeel Sample');
      expect(changeWords('hotelName', 'a', 'b', kTripFacts), '');
      expect(changeWords('day', '2027-01-10', '2027-01-12'), '',
          reason: 'a stay has no such fact');
    });

    test('any other service tells no changes', () {
      BookingComponent visa(String country) => BookingComponent(
          id: 'v1', kind: 'visa', fields: {'country': country});
      expect(lineChanges(visa('KSA'), visa('UAE')), isEmpty);
    });
  });

  group('stayFact reads a stay as the server does', () {
    test('days are days in Pakistan, whatever zone the moment is in', () {
      final c = _stay();
      expect(stayFact(c, 'checkIn'), '2027-01-10');
      expect(stayFact(c, 'checkOut'), '2027-01-15');
      expect(stayFact(_stay(checkIn: '2027-01-10T00:00:00+05:00'), 'checkIn'),
          '2027-01-10');
      expect(stayFact(_stay(checkOut: null), 'checkOut'), '');
    });

    test('the reference, the count, the supplier and the status', () {
      final c = _stay(
          hcn: ' HCN-9 ',
          pax: 5,
          supplier: 'Sample Supplier',
          status: ComponentStatus.confirmed);
      expect(stayFact(c, 'hcn'), 'HCN-9');
      expect(stayFact(c, 'pax'), '5');
      expect(stayFact(_stay(), 'pax'), '');
      expect(stayFact(c, 'supplierName'), 'Sample Supplier');
      expect(stayFact(c, 'status'), 'confirmed');
    });

    test('a number stored as a number reads like a typed one', () {
      expect(stayFact(_stay(fields: {'rooms': 3}), 'rooms'), '3');
      expect(stayFact(_stay(fields: {'rooms': 3.0}), 'rooms'), '3');
      expect(stayFact(_stay(fields: {'rooms': null}), 'rooms'), '');
    });
  });

  group('lineChanges', () {
    test('nothing changed: nothing said, and a price is never said', () {
      expect(lineChanges(_stay(), _stay()), isEmpty);
      final dearer = BookingComponent.fromMap(
          {..._stay().toMap(), 'sellPkr': 310000, 'costPkr': 250000});
      expect(lineChanges(_stay(), dearer), isEmpty);
    });

    test('each changed fact once, in the order a guest checks them', () {
      expect(
          lineChanges(
              _stay(),
              _stay(
                checkOut: '2027-01-16T19:00:00.000Z',
                status: ComponentStatus.confirmed,
                supplier: 'Sample Supplier',
                hcn: '',
                fields: {'rooms': 3, 'roomType': 'Triple'},
              )),
          [
            {
              'componentId': 'c1',
              'field': 'roomType',
              'from': 'Quad',
              'to': 'Triple',
            },
            {
              'componentId': 'c1',
              'field': 'checkOut',
              'from': '2027-01-15',
              'to': '2027-01-17',
            },
            {'componentId': 'c1', 'field': 'rooms', 'from': '2', 'to': '3'},
            {
              'componentId': 'c1',
              'field': 'hcn',
              'from': 'HCN-7781',
              'to': '',
            },
            {
              'componentId': 'c1',
              'field': 'status',
              'from': 'requested',
              'to': 'confirmed',
            },
            {
              'componentId': 'c1',
              'field': 'supplierName',
              'from': '',
              'to': 'Sample Supplier',
            },
          ]);
    });

    test('nobody counted and none counted are the same thing', () {
      expect(lineChanges(_stay(), _stay(fields: {'infants': '0'})), isEmpty);
      expect(lineChanges(_stay(fields: {'infants': 0}), _stay()), isEmpty);
      expect(
          lineChanges(_stay(), _stay(fields: {'infants': '1'})).single['to'],
          '1');
    });

    test('a stay that is new has nothing to compare with', () {
      expect(lineChanges(null, _stay()), isEmpty);
    });

    test('names are copied without what a clerk typed beside them', () {
      final before = _stay(
          fields: {'travellers': 'Adeel Sample · Passport ZZ0000001 · Male'});
      final after = _stay(fields: {
        'travellers': 'Adeel Sample, ZZ0000002\nSana Sample ZZ0000003',
      });
      expect(lineChanges(before, after), [
        {
          'componentId': 'c1',
          'field': 'travellers',
          'from': 'Adeel Sample',
          'to': 'Adeel Sample\nSana Sample',
        },
      ]);
      // Only the passport number changed: the history says nothing.
      expect(
          lineChanges(before,
              _stay(fields: {'travellers': 'Adeel Sample · ZZ0000009'})),
          isEmpty);
    });
  });

  group('guest names never carry a passport number', () {
    for (final (typed, name) in [
      ('Adeel Sample', 'Adeel Sample'),
      ('  Adeel   Sample  ', 'Adeel Sample'),
      ('Adeel Sample · Passport ZZ0000001 · Male', 'Adeel Sample'),
      ('Adeel Sample, ZZ0000001, Male', 'Adeel Sample'),
      ('Adeel Sample ZZ0000001', 'Adeel Sample'),
      ('Adeel Sample (ZZ0000001)', 'Adeel Sample'),
      ('Adeel Sample - ZZ0000001', 'Adeel Sample'),
      ('Adeel Sample passport no ZZ 000 0001', 'Adeel Sample'),
      ('Adeel Sample ZZ 000 0001', 'Adeel Sample ZZ'),
      ('ZZ0000001 Adeel Sample', 'Adeel Sample'),
      ('عادل سیمپل ٠٠٠٠٠٠١', 'عادل سیمپل'),
      ('Guest 2', 'Guest 2'),
      ('ZZ0000001', ''),
      ('', ''),
    ]) {
      test('"$typed"', () => expect(guestNameOnly(typed), name));
    }

    test('one name a line, empty lines left out, namesakes kept', () {
      expect(guestNamesIn('Adeel Sample\n\n Sana Sample \r\nAdeel Sample'),
          ['Adeel Sample', 'Sana Sample', 'Adeel Sample']);
      expect(guestNamesIn(null), isEmpty);
      expect(guestNamesIn(''), isEmpty);
    });
  });

  group('the words of a change', () {
    for (final (field, from, to, words) in [
      (
        'checkOut',
        '2027-01-15',
        '2027-01-17',
        'Check-out 15 Jan 2027 › 17 Jan 2027'
      ),
      ('checkIn', '', '2027-01-10', 'Check-in not set › 10 Jan 2027'),
      ('rooms', '2', '3', 'Rooms 2 › 3'),
      ('hcn', '', 'HCN-9', 'Confirmation no. none › HCN-9'),
      ('pax', '4', '6', 'Guests 4 › 6'),
      (
        'travellers',
        'Adeel Sample',
        'Adeel Sample\nSana Sample',
        'Guest names Adeel Sample › Adeel Sample, Sana Sample'
      ),
      ('status', 'draft', 'confirmed', 'Status Draft › Confirmed'),
      ('supplierName', '', 'Sample Supplier', 'Supplier none › Sample Supplier'),
    ]) {
      test(words, () => expect(changeWords(field, from, to), words));
    }

    test('a field nobody here knows says nothing rather than its key', () {
      expect(changeWords('postingRow', 'a', 'b'), '');
    });

    test('a passport number stored in an old entry is not shown', () {
      expect(changeWords('travellers', 'Adeel Sample · ZZ0000001', ''),
          'Guest names Adeel Sample › none');
    });

    test('a day that is no day is shown as it stands', () {
      expect(changeWords('checkIn', 'soon', '2027-01-10'),
          'Check-in soon › 10 Jan 2027');
    });
  });
}
