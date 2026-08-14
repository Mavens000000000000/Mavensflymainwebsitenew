// The desk's booking summary must say the same thing the server's does.
//
// summariseBookingDocument (Dart) and summariseDocument (JS, in
// functions/document-extract.js) are the same function in two languages
// — the server reads the document, the desk renders it. These
// expectations are copied verbatim from tool/rules/docextract.test.mjs
// §8, so a change to one that is not made to the other fails here.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/booking_document.dart';

void main() {
  test('a flight reads like a flight', () {
    expect(
      summariseBookingDocument('flight', const {
        'airline': 'Saudia',
        'flightNumber': 'SV705',
        'fromAirport': 'LHE',
        'toAirport': 'JED',
        'departDate': '2026-09-15',
        'pnr': 'XY7QZ2',
        'cabin': 'Economy',
        'confirmationNumber': null,
      }),
      'Saudia · SV705 · LHE → JED · 2026-09-15 · PNR XY7QZ2 · Economy',
    );
  });

  test('a hotel reads like a hotel', () {
    expect(
      summariseBookingDocument('hotel', const {
        'hotelName': 'Swissotel',
        'city': 'Makkah',
        'checkIn': '2026-09-15',
        'checkOut': '2026-09-20',
        'nights': 5,
        'confirmationNumber': 'HTL-9',
      }),
      'Swissotel · Makkah · 2026-09-15 → 2026-09-20 · 5 nights · #HTL-9',
    );
  });

  test('an unknown service still gets a line', () {
    expect(
      summariseBookingDocument('mystery', const {
        'serviceDescription': 'Airport meet',
        'serviceDate': '2026-09-15',
      }),
      'Airport meet · 2026-09-15',
    );
  });

  test('an all-null extraction summarises to nothing, not "null · null"', () {
    expect(
      summariseBookingDocument('flight', const {
        'airline': null,
        'flightNumber': null,
        'pnr': null,
        'confirmationNumber': null,
      }),
      '',
    );
    // The string "null" is what a JSON round-trip of a null field can
    // leave behind; it must not reach the operator either.
    expect(
      summariseBookingDocument('hotel', const {'hotelName': 'null'}),
      '',
    );
  });

  test('a half-read document shows what WAS read', () {
    expect(
      summariseBookingDocument('flight', const {
        'airline': 'Saudia',
        'pnr': null,
        'cabin': 'Economy',
      }),
      'Saudia · Economy',
    );
  });

  test('one missing half of a pair never prints a dangling arrow', () {
    expect(
      summariseBookingDocument('flight',
          const {'fromAirport': 'LHE', 'toAirport': null}),
      '',
    );
    expect(
      summariseBookingDocument('hotel',
          const {'checkIn': '2026-09-15', 'checkOut': null}),
      '',
    );
  });
}
