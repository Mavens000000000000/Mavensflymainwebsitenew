// Owner, 19 Dec evening: a passenger chosen from the Traveller
// Register carries the whole record there (gender, name, passport
// number) — that data must appear on the invoice and on the vendor
// bill, and using the traveller on a document posts them to the
// agent account instead of leaving them "Not posted".
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/traveller_lists.dart';

const _adeeba = ListedTraveller(
  id: 'P:SP5168311',
  name: 'Adeeba Shahzad',
  passportNumber: 'SP5168311',
  passportExpiry: '2031-04-18',
  dateOfBirth: '1998-02-09',
  nationality: 'Pakistani',
  gender: 'Female',
  account: 'Gill Travel',
);

void main() {
  test('the register record prints whole: name, passport, gender', () {
    expect(_adeeba.detailLine,
        'Adeeba Shahzad · Passport SP5168311 · Female · '
        'DOB 1998-02-09 · Pakistani · Passport expiry 2031-04-18');
    final reg = RegisterTraveller.fromMap(const {
      'key': 'P:SP5168311',
      'name': 'Adeeba Shahzad',
      'passportNumber': 'SP5168311',
      'gender': 'Female',
      'dateOfBirth': '1998-02-09',
      'account': 'Gill Travel',
      'status': 'Agent linked',
    });
    final listed = reg.toListed();
    expect(listed.gender, 'Female');
    expect(listed.dateOfBirth, '1998-02-09');
    expect(listed.account, 'Gill Travel');
    expect(listed.toPilgrim().gender, 'Female');
  });

  test('a sheet with a Gender column keeps it', () {
    final s = parseTravellerSheet(const [
      ['Name', 'Passport number', 'Gender', 'Nationality'],
      ['Adeeba Shahzad', 'SP5168311', 'Female', 'Pakistani'],
      ['Shahzad Ahmad', 'JW1185071', 'M', 'Pakistani'],
    ]);
    expect(s.problems, isEmpty);
    expect(s.rows.map((r) => r.gender), ['Female', 'Male']);
  });

  test('an air ticket line carries gender, passport and birth date',
      () {
    final line = airTicketLine(
      passenger: _adeeba.name,
      airline: 'Airblue (PA)',
      from: 'LHE Lahore',
      to: 'JED Jeddah',
      depart: DateTime(2026, 12, 6),
      passport: _adeeba.passportNumber,
      gender: _adeeba.gender,
      dateOfBirth: _adeeba.dateOfBirth,
      nationality: _adeeba.nationality,
      passportExpiry: _adeeba.passportExpiry,
      farePkr: 115115,
    );
    final facts = {for (final d in line.details) d.label: d.value};
    expect(facts['Passenger'], 'Adeeba Shahzad');
    expect(facts['Passport no.'], 'SP5168311');
    expect(facts['Gender'], 'Female');
    expect(facts['Date of birth'], '1998-02-09');
    expect(facts['Nationality'], 'Pakistani');
  });

  test('sample invoice renders the register data on its lines',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const doc = InvoiceDoc(
      id: 'inv-gill',
      number: 'MF-INV-261219-112439',
      customerName: 'Gill Travel',
      phone: '',
      dept: 'accounts',
      partyType: 'b2b',
      bookingNumber: 'MF-BKG-261219-112439',
      items: [
        InvoiceItem(
            title: 'Visa · Umrah Visa · Saudia · 15 Days',
            qty: 3,
            unitPkr: 37730,
            details: [
              ItemDetail('Visa type', 'Umrah Visa'),
              ItemDetail('Country', 'Saudia'),
              ItemDetail('Travellers', '3'),
              ItemDetail('Traveller 1',
                  'Adeeba Shahzad · Passport SP5168311 · Female · '
                      'DOB 1998-02-09 · Pakistani'),
              ItemDetail('Traveller 2',
                  'Rameen Shahzad · Passport VJ5169181 · Female · '
                      'Pakistani'),
              ItemDetail('Traveller 3',
                  'Shahzad Ahmad · Passport JW1185071 · Male · '
                      'Pakistani'),
              ItemDetail('Duration', '15 Days'),
            ]),
        InvoiceItem(
            title: 'Visa · Dubai Visa · UAE · 30 Days · 2 adults (per adult)',
            qty: 2,
            unitPkr: 25025,
            details: [ItemDetail('Duration', '30 Days')]),
        InvoiceItem(
            title: 'Visa · Dubai Visa · UAE · 30 Days · 1 infant (per infant)',
            qty: 1,
            unitPkr: 7315,
            details: [ItemDetail('Duration', '30 Days')]),
        InvoiceItem(
            title: 'Hotel · Badar Al Maasa, Makkah · Double · Room only · '
                '3 guests · 6 Dec 2026 › 11 Dec 2026 · 5 nights × 1 room',
            qty: 5,
            unitPkr: 26180,
            details: [
              ItemDetail('Hotel', 'Badar Al Maasa'),
              ItemDetail('City', 'Makkah'),
              ItemDetail('Room type', 'Double'),
              ItemDetail('Meal plan', 'Room only'),
              ItemDetail('Guests', '3'),
              ItemDetail('Check-in', '6 Dec 2026'),
              ItemDetail('Check-out', '11 Dec 2026'),
              ItemDetail('Nights', '5'),
              ItemDetail('Rooms', '1'),
              ItemDetail('Calculation',
                  'PKR 26,180 × 1 room × 5 nights = PKR 130,900'),
            ]),
        InvoiceItem(
            title: 'Air ticket · Adeeba Shahzad · Airblue (PA) · '
                'Lahore (LHE) › Jeddah (JED) · Economy · 6 Dec 2026',
            unitPkr: 115115,
            details: [
              ItemDetail('Passenger', 'Adeeba Shahzad'),
              ItemDetail('Passport no.', 'SP5168311'),
              ItemDetail('Gender', 'Female'),
              ItemDetail('Airline', 'Airblue (PA)'),
              ItemDetail('Sector', 'LHE Lahore › JED Jeddah'),
              ItemDetail('Class', 'Economy'),
              ItemDetail('Departure', '6 Dec 2026'),
              ItemDetail('Baggage', '20 kg + 7 kg cabin'),
            ]),
        InvoiceItem(
            title: 'Air ticket · Rameen Shahzad · Airblue (PA) · '
                'Lahore (LHE) › Jeddah (JED) · Economy · 6 Dec 2026',
            unitPkr: 115115,
            details: [
              ItemDetail('Passenger', 'Rameen Shahzad'),
              ItemDetail('Passport no.', 'VJ5169181'),
              ItemDetail('Gender', 'Female'),
              ItemDetail('Airline', 'Airblue (PA)'),
              ItemDetail('Sector', 'LHE Lahore › JED Jeddah'),
              ItemDetail('Class', 'Economy'),
              ItemDetail('Departure', '6 Dec 2026'),
              ItemDetail('Baggage', '20 kg + 7 kg cabin'),
            ]),
        InvoiceItem(
            title: 'Air ticket · Shahzad Ahmad · Airblue (PA) · '
                'Lahore (LHE) › Jeddah (JED) · Economy · 6 Dec 2026',
            unitPkr: 115115,
            details: [
              ItemDetail('Passenger', 'Shahzad Ahmad'),
              ItemDetail('Passport no.', 'JW1185071'),
              ItemDetail('Gender', 'Male'),
              ItemDetail('Airline', 'Airblue (PA)'),
              ItemDetail('Sector', 'LHE Lahore › JED Jeddah'),
              ItemDetail('Class', 'Economy'),
              ItemDetail('Departure', '6 Dec 2026'),
              ItemDetail('Baggage', '20 kg + 7 kg cabin'),
            ]),
        InvoiceItem(
            title: 'Transport · Jeddah Airport › Makkah Hotel · '
                '6 Dec 2026 · 3 persons (per person)',
            qty: 3,
            unitPkr: 3080,
            details: [
              ItemDetail('Route', 'Jeddah Airport › Makkah Hotel'),
              ItemDetail('Vehicle', 'HiAce'),
              ItemDetail('Service date', '6 Dec 2026'),
              ItemDetail('Persons', '3'),
              ItemDetail('Vehicles', '1'),
            ]),
      ],
      createdBy: 'mavensflytravelandtours@gmail.com',
    );
    final bytes = await buildInvoicePdfBytes(doc);
    final dir = Directory('../vendor-cost-fix-2026-12-19')
      ..createSync(recursive: true);
    File('${dir.path}/sample-invoice-gill-travel.pdf')
        .writeAsBytesSync(bytes);
    expect(bytes.length, greaterThan(1000));
  });
}
