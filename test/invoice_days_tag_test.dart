// Owner, 22 Dec: Invoices & Receipts mein har invoice ke saath
// chhota din tag — total stay days / visa days, taake costing add
// karte waqt pata chale visa/tour kitne din ka tha. Din sirf
// entered data se; dates/duration na hon to jhoota tag nahi.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/invoice_days.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/features/admin/widgets/invoice_days_tag.dart';

import 'support/test_output.dart';

InvoiceDoc _doc(String number, List<InvoiceItem> items,
        {String customer = 'Gill Travel',
        String kind = 'invoice',
        Map<String, dynamic> travel = const {}}) =>
    InvoiceDoc(
      id: number,
      number: number,
      kind: kind,
      partyType: 'b2b',
      customerName: customer,
      phone: '',
      dept: 'umrah',
      items: items,
      status: 'unpaid',
      createdAt: DateTime(2026, 12, 22),
      travel: travel,
    );

List<String> _labels(InvoiceDoc d) =>
    [for (final t in invoiceDaysTags(d)) t.label];

const _people = [
  'Test Traveller One', 'Test Traveller Two', 'Test Traveller Three',
  'Test Traveller Four', 'Test Traveller Five', //
];

/// A line as the Posting Center writes it on an agent's invoice
/// (functions/service-posting.js, invoiceItem).
InvoiceItem _posted(String title, Map<String, String> facts) =>
    InvoiceItem.fromMap({
      'title': title,
      'qty': 1,
      'unitPkr': 45000,
      'details': [
        for (final f in facts.entries) {'l': f.key, 'v': f.value},
      ],
      'postingRowId': 'row',
    });

InvoiceItem _hotel(String city, DateTime from, DateTime to) => hotelLine(
    hotel: 'Sample Hotel',
    city: city,
    checkIn: from,
    checkOut: to,
    ratePerNightPkr: 9000);

void main() {
  group('days come only from what was entered', () {
    test('visa duration alone: 30-day visa', () {
      final d = _doc('A', [
        visaLine(
            visaType: 'Visit visa',
            country: 'Dubai UAE',
            duration: '30 days',
            travellers: 3,
            feePkr: 20000),
      ]);
      expect(_labels(d), ['30-day visa']);
    });

    test('hotel dates: check-in to check-out inclusive', () {
      // 5 Jan to 19 Jan = 14 nights, 15 days by hand.
      final d = _doc('B', [
        hotelLine(
            hotel: 'Badar Al Maasa',
            city: 'Makkah',
            checkIn: DateTime(2027, 1, 5),
            checkOut: DateTime(2027, 1, 19),
            ratePerNightPkr: 9000),
      ]);
      expect(_labels(d), ['15-day stay']);
      expect(invoiceDaysTags(d).single.detail, contains('5 Jan 2027'));
      expect(invoiceDaysTags(d).single.detail, contains('19 Jan 2027'));
    });

    test('package nights: 14 nights is a 15-day stay', () {
      final d = _doc('C', [
        packageLine(title: 'Umrah 14 nights', nights: 14,
            pricePerPersonPkr: 250000),
      ]);
      expect(_labels(d), ['15-day stay']);
    });

    test('stay and a longer visa both show, each its own days', () {
      final d = _doc('D', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '30 days', feePkr: 40000),
        hotelLine(
            hotel: 'Badar Al Maasa',
            city: 'Makkah',
            checkIn: DateTime(2027, 1, 5),
            checkOut: DateTime(2027, 1, 12),
            ratePerNightPkr: 9000),
        hotelLine(
            hotel: 'Al Ansar',
            city: 'Madinah',
            checkIn: DateTime(2027, 1, 12),
            checkOut: DateTime(2027, 1, 19),
            ratePerNightPkr: 8000),
      ]);
      // 5 Jan to 19 Jan = 15 days; the visa itself is 30.
      expect(_labels(d), ['15-day stay', '30-day visa']);
    });

    test('stay equal to the visa is said once', () {
      final d = _doc('E', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '15 days', feePkr: 40000),
        packageLine(title: 'Umrah', nights: 14,
            pricePerPersonPkr: 250000),
      ]);
      expect(_labels(d), ['15 days']);
    });

    test('travel details on the invoice count too', () {
      final d = _doc('F', [
        const InvoiceItem(title: 'Umrah package', unitPkr: 250000),
      ], travel: {
        'flights': [
          {'departOn': '2027-02-01', 'returnOn': '2027-02-15'},
        ],
      });
      expect(_labels(d), ['15-day stay']);
    });

    test('no dates and no duration: no tag, nothing invented', () {
      final d = _doc('G', [
        const InvoiceItem(title: 'Visa · Umrah', unitPkr: 40000),
        const InvoiceItem(title: 'Transport · Jeddah to Makkah',
            unitPkr: 20000),
      ]);
      expect(invoiceDaysTags(d), isEmpty);
    });

    test('a receipt never carries the tag', () {
      final d = _doc('H', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '30 days', feePkr: 40000),
      ], kind: 'receipt');
      expect(invoiceDaysTags(d), isEmpty);
    });

    test('different visa durations on one invoice each show', () {
      final d = _doc('I', [
        visaLine(visaType: 'Visit visa', country: 'Dubai UAE',
            duration: '30 days', travellers: 2, feePkr: 20000),
        visaLine(visaType: 'Visit visa', country: 'Dubai UAE',
            duration: '60 days', feePkr: 30000),
      ]);
      expect(_labels(d), ['30-day visa', '60-day visa']);
    });
  });

  // Repair of 22 Dec: any two dates of an invoice used to become a
  // "stay". A stay is the two dates one line carries; the dates of
  // different travellers are never pooled.
  group('a stay is one trip, never different lines pooled', () {
    test('five visa travellers posted on one agent invoice: no stay', () {
      // 5 Jan to 2 Feb used to be shown as a 29-day stay.
      final d = _doc('V1', [
        for (final (i, day) in const [
          '2027-01-05', '2027-01-12', '2027-01-19', '2027-01-26',
          '2027-02-02', //
        ].indexed)
          _posted('Umrah visa — ${_people[i]}', {
            'Passenger name': _people[i],
            'Passport number': 'ZZ100000$i',
            'Visa type': 'Umrah',
            'Travel date': day,
          }),
      ]);
      expect(_labels(d), isEmpty);
    });

    // Turned round on 22 Dec (audit 29, orders-E2): with this case empty,
    // an ordinary visa invoice had no tag at all, and the order was to
    // show the visa's days while its cost is entered.
    test('a visa\'s own travel and return date are the traveller\'s stay',
        () {
      InvoiceDoc visa(Map<String, String> dates) => _doc('V2', [
            _posted('Umrah visa — ${_people[0]}', {
              'Passenger name': _people[0],
              'Visa type': 'Umrah',
              ...dates,
            }),
          ]);
      expect(
          _labels(visa(const {
            'Travel date': '2027-01-05',
            'Return date': '2027-01-19',
          })),
          ['15-day stay']);
      expect(_labels(visa(const {'Travel date': '2027-01-05'})), isEmpty);
      expect(_labels(visa(const {'Return date': '2027-01-19'})), isEmpty);
    });

    test('ten visas in three groups, each traveller away 15 days', () {
      final d = _doc('V5', [
        for (final (from, to, travellers) in const [
          ('2027-01-05', '2027-01-19', ['Bilal Test', 'Sana Test', 'Omar Test',
            'Hina Test']),
          ('2027-01-15', '2027-01-29', ['Faisal Test', 'Nadia Test',
            'Imran Test']),
          ('2027-02-01', '2027-02-15', ['Zara Test', 'Adeel Test',
            'Rabia Test']),
        ])
          for (final name in travellers)
            _posted('Umrah visa — $name', {
              'Passenger name': name,
              'Visa type': 'Umrah',
              'Travel date': from,
              'Return date': to,
            }),
      ]);
      // It read '42-day stay', first day to last day of all ten.
      expect(_labels(d), ['15-day stay']);
      expect(
          invoiceDaysTags(d).single.detail,
          allOf(contains('5 Jan 2027 to 19 Jan 2027'),
              contains('15 Jan 2027 to 29 Jan 2027'),
              contains('1 Feb 2027 to 15 Feb 2027')));
    });

    test('a visa\'s service date never stretches the hotel stay', () {
      final d = _doc('V3', [
        const InvoiceItem(title: 'Visa · Umrah · Saudi Arabia',
            unitPkr: 40000, details: [
          ItemDetail('Visa type', 'Umrah'),
          ItemDetail('Service date', '20 Dec 2026'),
        ]),
        _hotel('Makkah', DateTime(2027, 1, 5), DateTime(2027, 1, 12)),
      ]);
      // 5 Jan to 12 Jan is 8 days; from the visa's date it was 24.
      expect(_labels(d), ['8-day stay']);
      expect(invoiceDaysTags(d).single.detail, contains('5 Jan 2027'));
      expect(invoiceDaysTags(d).single.detail, isNot(contains('Dec')));
    });

    test('a tour with the word visa in its name still has its stay', () {
      final d = _doc('V4', [
        _posted('Turkey with visa tour — ${_people[0]}', {
          'Traveller name': _people[0],
          'Destination': 'Turkey with visa',
          'Travel date': '2027-01-05',
          'Return date': '2027-01-12',
        }),
      ]);
      expect(_labels(d), ['8-day stay']);
    });

    test('hotels that touch or overlap are one stay', () {
      List<String> madinahFrom(int day) => _labels(_doc('H1', [
            _hotel('Makkah', DateTime(2027, 1, 5), DateTime(2027, 1, 12)),
            _hotel('Madinah', DateTime(2027, 1, day), DateTime(2027, 1, 19)),
          ]));
      expect(madinahFrom(11), ['15-day stay']);
      expect(madinahFrom(12), ['15-day stay']);
      // Out on the 12th, in on the 13th: no day is left out.
      expect(madinahFrom(13), ['15-day stay']);
      // A day in between is not ours to fill in.
      expect(madinahFrom(14), ['6-day stay', '8-day stay']);
    });

    test('a flight or a transfer within two days lengthens the stay', () {
      List<String> stay(DateTime out, DateTime back) => _labels(_doc('F1', [
            _hotel('Makkah', DateTime(2027, 1, 5), DateTime(2027, 1, 12)),
            _hotel('Madinah', DateTime(2027, 1, 12), DateTime(2027, 1, 19)),
            airTicketLine(passenger: _people[0], airline: 'Sample Air',
                from: 'LHE', to: 'JED', depart: out, farePkr: 90000),
            transportLine(route: 'Madinah hotel › Madinah Airport',
                date: back, ratePkr: 20000),
          ]));
      // 4 Jan to 20 Jan, by hand 17 days; two days each side 19.
      expect(stay(DateTime(2027, 1, 4), DateTime(2027, 1, 20)),
          ['17-day stay']);
      expect(stay(DateTime(2027, 1, 3), DateTime(2027, 1, 21)),
          ['19-day stay']);
      // Three days away is another matter: the hotels say 15.
      expect(stay(DateTime(2027, 1, 2), DateTime(2027, 1, 22)),
          ['15-day stay']);
    });

    test('dates of two lines with no stay between them make none', () {
      final d = _doc('F2', [
        airTicketLine(passenger: _people[0], airline: 'Sample Air',
            from: 'LHE', to: 'JED', depart: DateTime(2027, 1, 5),
            farePkr: 90000),
        transportLine(route: 'Jeddah Airport › Makkah hotel',
            date: DateTime(2027, 1, 20), ratePkr: 20000),
      ]);
      expect(_labels(d), isEmpty);
    });

    test('a return typed before the departure is no stay', () {
      final d = _doc('F3', [
        airTicketLine(passenger: _people[0], airline: 'Sample Air',
            from: 'LHE', to: 'JED', depart: DateTime(2027, 1, 19),
            returnOn: DateTime(2027, 1, 5), farePkr: 90000),
      ]);
      expect(_labels(d), isEmpty);
    });

    test('separate trips: a tag for each length', () {
      final d = _doc('S1', [
        _hotel('Makkah', DateTime(2027, 3, 1), DateTime(2027, 3, 15)),
        _hotel('Makkah', DateTime(2027, 1, 5), DateTime(2027, 1, 12)),
      ]);
      // It used to say 70 days, 5 Jan to 15 Mar.
      expect(_labels(d), ['8-day stay', '15-day stay']);
      final [short, long] = invoiceDaysTags(d);
      expect(short.detail, contains('5 Jan 2027 to 12 Jan 2027'));
      expect(long.detail, contains('1 Mar 2027 to 15 Mar 2027'));
    });

    test('separate trips of one length: one tag that names both', () {
      final d = _doc('S2', [
        _hotel('Makkah', DateTime(2027, 1, 5), DateTime(2027, 1, 12)),
        _hotel('Makkah', DateTime(2027, 3, 5), DateTime(2027, 3, 12)),
      ]);
      expect(_labels(d), ['8-day stay']);
      expect(invoiceDaysTags(d).single.detail,
          allOf(contains('5 Jan 2027 to 12 Jan 2027'),
              contains('5 Mar 2027 to 12 Mar 2027')));
    });

    test('guests of one agent invoice keep their own stays', () {
      // Overlapping dates of different guests: 5 Jan to 2 Feb is
      // nobody's stay (it used to be a 29-day stay).
      final d = _doc('G1', [
        for (final (i, (from, to)) in const [
          ('2027-01-05', '2027-01-12'), ('2027-01-10', '2027-01-17'),
          ('2027-01-15', '2027-01-29'), ('2027-01-26', '2027-02-02'), //
        ].indexed)
          _posted('Sample Hotel, Makkah — ${_people[i]}', {
            'Guest name': _people[i],
            'Hotel': 'Sample Hotel',
            'City': 'Makkah',
            'Check-in': from,
            'Check-out': to,
          }),
      ]);
      expect(_labels(d), ['8-day stay', '15-day stay']);
    });

    test('one guest\'s Makkah and Madinah on it are one stay', () {
      InvoiceItem row(String who, String city, String from, String to) =>
          _posted('Sample Hotel, $city — $who', {
            'Guest name': who,
            'Hotel': 'Sample Hotel',
            'City': city,
            'Check-in': from,
            'Check-out': to,
          });
      final d = _doc('G2', [
        row(_people[0], 'Makkah', '2027-01-05', '2027-01-12'),
        row(_people[1], 'Makkah', '2027-01-12', '2027-01-16'),
        row(_people[0], 'Madinah', '2027-01-12', '2027-01-19'),
      ]);
      expect(_labels(d), ['5-day stay', '15-day stay']);
    });

    test('a hotel that names nobody goes with the tickets around it', () {
      final d = _doc('G3', [
        for (final who in _people.take(2))
          airTicketLine(passenger: who, airline: 'Sample Air',
              from: 'LHE', to: 'JED', depart: DateTime(2027, 1, 4),
              returnOn: DateTime(2027, 1, 20), farePkr: 90000),
        _hotel('Makkah', DateTime(2027, 1, 5), DateTime(2027, 1, 12)),
        _hotel('Madinah', DateTime(2027, 1, 12), DateTime(2027, 1, 19)),
      ]);
      expect(_labels(d), ['17-day stay']);
    });

    test('hotels inside the flights are one trip, however the name is '
        'spelled', () {
      final d = _doc('G5', [
        airTicketLine(passenger: 'TRAVELLER ONE TEST', airline: 'Sample Air',
            from: 'LHE', to: 'JED', depart: DateTime(2027, 1, 4),
            returnOn: DateTime(2027, 1, 20), farePkr: 90000),
        for (final (city, from, to) in const [
          ('Makkah', 5, 12), ('Madinah', 12, 19), //
        ])
          hotelLine(
              hotel: 'Sample Hotel', city: city,
              checkIn: DateTime(2027, 1, from),
              checkOut: DateTime(2027, 1, to),
              guestNames: _people[0], ratePerNightPkr: 9000),
      ]);
      expect(_labels(d), ['17-day stay']);
    });

    test('a hotel left without its guest closes the gap between two', () {
      InvoiceItem hotel(String city, int from, int to, String names) =>
          hotelLine(
              hotel: 'Sample Hotel', city: city,
              checkIn: DateTime(2027, 1, from),
              checkOut: DateTime(2027, 1, to),
              guestNames: names, ratePerNightPkr: 9000);
      final d = _doc('G4', [
        hotel('Makkah', 1, 5, '${_people[0]} · Passport ZZ1000001 · Male'),
        hotel('Madinah', 5, 10, ''),
        hotel('Makkah', 10, 15, _people[0]),
      ]);
      expect(_labels(d), ['15-day stay']);
    });

    test('pilgrims with packages of different nights: a tag for each', () {
      final d = _doc('P1', [
        for (final (i, nights) in const ['14', '20', '14'].indexed)
          _posted('Economy Umrah — ${_people[i]}', {
            'Pilgrim name': _people[i],
            'Package': 'Economy Umrah',
            'Travel date': '2027-01-0${i + 1}',
            'Nights': nights,
          }),
      ]);
      expect(_labels(d), ['15-day stay', '21-day stay']);
    });

    test('more than three lengths are one tag, with the visa beside it',
        () {
      final d = _doc('M1', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '10 days', feePkr: 40000),
        for (final (i, last) in const [7, 9, 12, 14, 19].indexed)
          _posted('Sample Hotel, Makkah — ${_people[i]}', {
            'Guest name': _people[i],
            'Hotel': 'Sample Hotel',
            'City': 'Makkah',
            'Check-in': '2027-01-05',
            'Check-out': '2027-01-${'$last'.padLeft(2, '0')}',
          }),
      ]);
      expect(_labels(d), ['3–15-day stays', '10-day visa']);
      expect(invoiceDaysTags(d).first.detail,
          'Stays of 3, 5, 8, 10, 15 days entered on this invoice.');
    });

    test('the travel details follow the same rule', () {
      final d = _doc('T1', [
        const InvoiceItem(title: 'Umrah package', unitPkr: 250000),
      ], travel: {
        'hotels': [
          {'city': 'Makkah', 'checkIn': '2027-02-01',
            'checkOut': '2027-02-08'},
          {'city': 'Madinah', 'checkIn': '2027-02-08',
            'checkOut': '2027-02-13'},
        ],
        'flights': [
          {'departOn': '2027-01-31'},
        ],
        'transport': [
          {'route': 'Madinah hotel › Madinah Airport',
            'date': '2027-02-14'},
        ],
      });
      // 31 Jan to 14 Feb, by hand 15 days.
      expect(_labels(d), ['15-day stay']);
    });
  });

  testWidgets('in the list: no tag for five visa travellers, one low tag '
      'for a bulk hotel invoice', (t) async {
    t.view.physicalSize = const Size(1500, 520);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final rows = [
      _doc('MF-INV-20261222-0011', [
        for (final (i, who) in _people.indexed)
          _posted('Umrah visa — $who', {
            'Passenger name': who,
            'Visa type': 'Umrah',
            'Travel date': serviceDate(DateTime(2027, 1, 5 + 7 * i)),
          }),
      ], customer: 'Sample Agency'),
      _doc('MF-INV-20261222-0012', [
        for (final (i, who) in _people.indexed)
          _posted('Sample Hotel, Makkah — $who', {
            'Guest name': who,
            'Check-in': serviceDate(DateTime(2027, 1, 5 + i)),
            'Check-out': serviceDate(DateTime(2027, 1, 7 + 4 * i)),
          }),
      ], customer: 'ZZ Test Desk'),
    ];
    await t.pumpWidget(MaterialApp(
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      home: Scaffold(
        body: AppTable<InvoiceDoc>(
          stateKey: 'invoice-days-bulk',
          rows: rows,
          rowId: (d) => d.id,
          columns: invoiceColumns(),
          showSearch: false,
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('29-DAY'), findsNothing);
    expect(t.getSize(find.byType(InvoiceDaysTags).first), Size.zero);
    // 5–7 Jan (3 days) to 9–23 Jan (15 days): five lengths, one line.
    expect(find.text('3–15-DAY STAYS'), findsOneWidget);
    expect(t.getSize(find.byType(InvoiceDaysTags).last).height,
        lessThan(30));
  });

  testWidgets('tag stands beside the invoice row and on open',
      (t) async {
    await t.runAsync(() async {
      Future<void> load(String family, String file) async {
        final l = FontLoader(family)
          ..addFont(File('assets/google_fonts/$file')
              .readAsBytes()
              .then((b) => ByteData.view(b.buffer)));
        await l.load();
      }

      await load('Inter', 'Inter-Regular.ttf');
      await load('Roboto', 'Inter-Regular.ttf');
      await load('Inter_w400', 'Inter-Regular.ttf');
      await load('Inter_w500', 'Inter-Medium.ttf');
      await load('Inter_w600', 'Inter-SemiBold.ttf');
      await load('Inter_w700', 'Inter-Bold.ttf');
      await loadMaterialIconsFont();
    });
    t.view.physicalSize = const Size(1500, 520);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final rows = [
      _doc('MF-INV-20261222-0001', [
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
            duration: '30 days', travellers: 3, feePkr: 40000),
        hotelLine(
            hotel: 'Badar Al Maasa',
            city: 'Makkah',
            checkIn: DateTime(2027, 1, 5),
            checkOut: DateTime(2027, 1, 12),
            ratePerNightPkr: 9000),
        hotelLine(
            hotel: 'Al Ansar',
            city: 'Madinah',
            checkIn: DateTime(2027, 1, 12),
            checkOut: DateTime(2027, 1, 19),
            ratePerNightPkr: 8000),
      ]),
      _doc('MF-INV-20261222-0002', [
        visaLine(visaType: 'Visit visa', country: 'Dubai UAE',
            duration: '30 days', travellers: 2, feePkr: 20000),
      ], customer: 'Al Noor Travels'),
      _doc('MF-INV-20261222-0003', [
        packageLine(title: 'Ramadan Umrah', nights: 20,
            pricePerPersonPkr: 350000),
      ], customer: 'Skyline Travel'),
      _doc('MF-INV-20261222-0004', [
        const InvoiceItem(title: 'Transport · Jeddah to Makkah',
            unitPkr: 20000),
      ], customer: 'City Tours'),
    ];
    await t.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Invoices & Receipts',
                    style: TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                const Text(
                    'Har invoice ke saath din ka tag — stay aur visa, '
                    'jo entered hai wahi.'),
                const SizedBox(height: 14),
                Expanded(
                  child: AppTable<InvoiceDoc>(
                    stateKey: 'invoice-days-shot',
                    rows: rows,
                    rowId: (d) => d.id,
                    columns: invoiceColumns(),
                    showSearch: false,
                  ),
                ),
                const Divider(),
                const Text('Invoice khulne par / Costs and vendors par:',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                InvoiceDaysTags(rows.first),
              ],
            ),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('15-DAY STAY'), findsWidgets);
    expect(find.text('30-DAY VISA'), findsWidgets);
    expect(find.text('21-DAY STAY'), findsOneWidget);
    // The transport-only invoice earned no tag.
    expect(
        find.byKey(const ValueKey(
            'invoice-days-MF-INV-20261222-0004-1-day stay')),
        findsNothing);
    final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('invoice-days-tag/01-invoice-days-tag.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
