// The invoice's service forms: the line each one writes, the airport
// search, the one-line-per-passenger ticket form, and the Admin
// (Manager) role's CEO-only permissions.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/data/models/permissions.dart';
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';

final _airports = parseAirports(
    File('assets/data/airports.txt').readAsStringSync());

void main() {
  group('airports', () {
    test('the bundled list covers the world and reads cleanly', () {
      expect(_airports.length, greaterThan(3000));
      for (final code in ['LHE', 'KHI', 'ISB', 'JED', 'MED', 'DXB', 'LHR', 'JFK']) {
        expect(_airports.any((a) => a.code == code), isTrue, reason: code);
      }
      expect({for (final a in _airports) a.code}.length, _airports.length);
    });

    test('search: the exact code first, then cities that start with it', () {
      expect(matchingAirports(_airports, 'lhe').first.short, 'LHE Lahore');
      expect(matchingAirports(_airports, 'Jedd').first.code, 'JED');
      expect(matchingAirports(_airports, 'laho').first.code, 'LHE');
      expect(matchingAirports(_airports, ''), isEmpty);
      expect(matchingAirports(_airports, 'zzzzzz'), isEmpty);
      expect(matchingAirports(_airports, 'a').length, 8);
    });
  });

  group('the line each form writes', () {
    test('air ticket: one passenger, one line', () {
      final l = airTicketLine(
          passenger: 'Ayesha Khan',
          airline: 'Saudia',
          from: 'LHE Lahore',
          to: 'JED Jeddah',
          depart: DateTime(2026, 12, 12),
          returnOn: DateTime(2026, 12, 26),
          pnr: 'qx7m2k',
          ticketNo: '065-1234567890',
          farePkr: 185000);
      expect(
          l.title,
          'Air ticket · Ayesha Khan · Saudia · Lahore (LHE) › Jeddah (JED) · '
          '12 Dec 2026 · return 26 Dec 2026 · PNR QX7M2K · '
          'Ticket 065-1234567890');
      expect([l.qty, l.unitPkr, l.totalPkr], [1, 185000, 185000]);
    });

    test('air ticket with a connection: every flight is on the line', () {
      final l = airTicketLine(
          passenger: 'Ayesha Khan',
          airline: 'Qatar Airways (QR)',
          from: 'LHE Lahore',
          to: 'DOH Doha',
          flightNo: 'qr 629',
          depart: DateTime(2026, 12, 12),
          onward: [
            FlightLeg(
                from: 'DOH Doha',
                to: 'JED Jeddah',
                flightNo: 'qr 1184',
                depart: DateTime(2026, 12, 12)),
            const FlightLeg(from: '', to: ''),
          ],
          farePkr: 210000);
      expect(
          l.title,
          'Air ticket · Ayesha Khan · Qatar Airways (QR) · '
          'Lahore (LHE) › Doha (DOH) · Flight QR 629 · 12 Dec 2026 · '
          'then Doha (DOH) › Jeddah (JED) · Flight QR 1184 · 12 Dec 2026');
    });

    test('every fact of a line is kept for the PDF and the statements', () {
      final l = airTicketLine(
          passenger: 'Ayesha Khan',
          passport: 'ab1234567',
          airline: 'Saudia (SV)',
          from: 'LHE Lahore',
          to: 'JED Jeddah',
          baggage: '30 kg',
          farePkr: 185000);
      expect([for (final d in l.details) '${d.label}=${d.value}'], [
        'Passenger=Ayesha Khan',
        'Passport no.=AB1234567',
        'Airline=Saudia (SV)',
        'Sector=Lahore (LHE) › Jeddah (JED)',
        'Baggage=30 kg',
      ]);
      // Saved with the invoice and read back the same.
      final back = InvoiceItem.fromMap(l.toMap());
      expect(back.details.length, 5);
      expect(back.heading, 'Air ticket');
      // A line typed by hand has no facts and saves no empty list.
      const typed = InvoiceItem(title: 'Travel insurance', unitPkr: 4500);
      expect(typed.toMap().containsKey('details'), isFalse);
      expect(typed.detailRows, isEmpty);
      final h = hotelLine(
          hotel: 'Hilton',
          guestNames: 'Ayesha Khan · AB1\n\nBilal Khan · CD2',
          checkIn: DateTime(2026, 12, 12),
          checkOut: DateTime(2026, 12, 15),
          ratePerNightPkr: 1);
      expect(h.detailRows, [
        'Hotel: Hilton', 'Check-in: 12 Dec 2026', 'Check-out: 15 Dec 2026',
        'Nights: 3', 'Rooms: 1', 'Traveller 1: Ayesha Khan · AB1',
        'Traveller 2: Bilal Khan · CD2',
        'Rate basis: Per room per night',
        'Calculation: PKR 1 × 1 room × 3 nights = PKR 3',
      ]);
    });

    test('airlines are found by code or by name', () {
      expect(matchingAirlines('sv').first, ('SV', 'Saudia'));
      expect(matchingAirlines('qatar').single.$1, 'QR');
      expect(matchingAirlines(''), isEmpty);
      // No code is listed twice.
      expect({for (final a in kAirlines) a.$1}.length, kAirlines.length);
    });

    test('hotel: the meal plan and the guests are on the line', () {
      final l = hotelLine(
          hotel: 'Hilton',
          city: 'Makkah',
          roomType: 'Quad',
          mealPlan: 'Breakfast',
          guests: 4,
          checkIn: DateTime(2026, 12, 12),
          checkOut: DateTime(2026, 12, 15),
          ratePerNightPkr: 30000);
      expect(l.title,
          'Hotel · Hilton, Makkah · Quad · Breakfast · 4 guests · '
          '12 Dec 2026 › 15 Dec 2026 · 3 nights × 1 room');
    });

    test('hotel: nights are counted, rooms multiply', () {
      final l = hotelLine(
          hotel: 'Hilton',
          city: 'Makkah',
          roomType: 'Quad',
          checkIn: DateTime(2026, 12, 12),
          checkOut: DateTime(2026, 12, 15),
          rooms: 2,
          ratePerNightPkr: 30000);
      expect(l.title,
          'Hotel · Hilton, Makkah · Quad · 12 Dec 2026 › 15 Dec 2026 · 3 nights × 2 rooms');
      expect([l.qty, l.totalPkr], [6, 180000]);
      expect(hotelNights(DateTime(2026, 3, 28), DateTime(2026, 3, 30)), 2);
    });

    test('visa, transport and package', () {
      final v = visaLine(
          visaType: 'Umrah', country: 'Saudi Arabia', travellers: 4, feePkr: 45000);
      expect([v.title, v.totalPkr], ['Visa · Umrah · Saudi Arabia', 180000]);
      final t = transportLine(
          route: 'Jeddah Airport › Makkah',
          vehicle: 'HiAce',
          date: DateTime(2026, 12, 12),
          vehicles: 2,
          ratePkr: 18000);
      expect([t.title, t.totalPkr],
          ['Transport · Jeddah Airport › Makkah · HiAce · 12 Dec 2026', 36000]);
      final p = packageLine(
          title: '15 Days Economy',
          nights: 14,
          makkahHotel: 'Al Kiswah',
          travellers: 3,
          pricePerPersonPkr: 250000);
      expect([p.title, p.totalPkr],
          ['Umrah package · 15 Days Economy · 14 nights · Makkah: Al Kiswah', 750000]);
    });
  });

  test('the selling price is worked out of cost, rate, charges and margin', () {
    // The owner's ticket example: SAR 800 at 77, 1,400 charges, 3,000 margin.
    final t = priceFromCost(cost: 800, rate: 77, chargesPkr: 1400, marginPkr: 3000);
    expect([t.costPkr, t.totalCostPkr, t.sellingPkr], [61600, 63000, 66000]);
    // The visa example: SAR 520 at 77.
    expect(priceFromCost(cost: 520, rate: 77).costPkr, 40040);
    // A rupee cost has no rate.
    expect(priceFromCost(cost: 50000, marginPkr: 2500).sellingPkr, 52500);
    expect(
        airTicketLine(
                passenger: 'A', airline: 'Saudia', from: 'LHE', to: 'JED',
                flightNo: 'sv 739', bookingClass: 'Economy',
                baggage: '23 kg + 7 kg cabin', farePkr: 1)
            .title,
        'Air ticket · A · Saudia · Lahore (LHE) › Jeddah (JED) · '
        'Flight SV 739 · Economy · '
        'Baggage 23 kg + 7 kg cabin');
    expect(
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia',
                duration: '28 days', feePkr: 1)
            .title,
        'Visa · Umrah · Saudi Arabia · 28 days');
  });

  testWidgets('the visa form works the fee out of the cost and margin',
      (t) async {
    t.view.physicalSize = const Size(1200, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<InvoiceItem>? lines;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () async =>
                lines = await showInvoiceServiceForm(
                    ctx, InvoiceService.visa,
                    costing: true),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-visaType')), 'Umrah');
    await t.enterText(find.byKey(const ValueKey('svc-duration')), '28 days');
    await t.enterText(find.byKey(const ValueKey('svc-pCost')), '520');
    await t.enterText(find.byKey(const ValueKey('svc-pRate')), '77');
    await t.enterText(find.byKey(const ValueKey('svc-pMargin')), '4960');
    await t.pumpAndSettle();
    expect(find.textContaining('Selling PKR 45,000'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('svc-pricing-apply')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(lines!.single.unitPkr, 45000);
    expect(lines!.single.title, 'Visa · Umrah · 28 days');
    // The cost and the margin are nowhere on the line.
    expect(lines!.single.title.contains('520'), isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('the ticket form: airports while typing, one line per passenger',
      (t) async {
    t.view.physicalSize = const Size(1200, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<InvoiceItem>? lines;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () async => lines = await showInvoiceServiceForm(
                ctx, InvoiceService.airTicket,
                airports: _airports),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    // Nothing filled in: refused in words.
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(find.text('Choose where the flight is from and to.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('svc-from')), 'laho');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('svc-from-LHE')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-to')), 'jed');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('svc-to-JED')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-airline')), 'Saudia');
    await t.enterText(find.byKey(const ValueKey('svc-passenger-0')), 'Ayesha Khan');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('svc-fare-0')),
            matching: find.byType(TextField)),
        '185,000');
    await t.pumpAndSettle();
    // The airline is offered from the list while typing.
    expect(find.byKey(const ValueKey('svc-airline-SV')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('svc-add-passenger')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-passenger-1')), 'Bilal Khan');
    await t.pumpAndSettle();
    // The second passenger starts with the first one's fare.
    expect(find.text('Total PKR 370,000'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(lines!.length, 2);
    expect(lines![0].title,
        'Air ticket · Ayesha Khan · Saudia · Lahore (LHE) › Jeddah (JED)');
    expect(lines![1].title, startsWith('Air ticket · Bilal Khan'));
    expect([for (final l in lines!) l.unitPkr], [185000, 185000]);
    expect(t.takeException(), isNull);
  });

  testWidgets('the ticket form: a connecting flight starts where the last landed',
      (t) async {
    t.view.physicalSize = const Size(1200, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<InvoiceItem>? lines;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () async => lines = await showInvoiceServiceForm(
                ctx, InvoiceService.airTicket,
                airports: _airports),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-from')), 'LHE Lahore');
    await t.enterText(find.byKey(const ValueKey('svc-to')), 'DOH Doha');
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('svc-add-leg')));
    await t.tap(find.byKey(const ValueKey('svc-add-leg')));
    await t.pumpAndSettle();
    expect(
        t.widget<TextField>(find.byKey(const ValueKey('svc-from1')))
            .controller!
            .text,
        'DOH Doha');
    await t.enterText(find.byKey(const ValueKey('svc-passenger-0')), 'Ayesha Khan');
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('svc-fare-0')),
            matching: find.byType(TextField)),
        '210,000');
    await t.pumpAndSettle();
    // The second flight has no destination yet: refused in words.
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(find.text('Choose where flight 2 is from and to.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('svc-to1')), 'JED Jeddah');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(lines!.single.title,
        'Air ticket · Ayesha Khan · Lahore (LHE) › Doha (DOH) · then Doha (DOH) › Jeddah (JED)');
    expect(t.takeException(), isNull);
  });

  group('names from the saved traveller list', () {
    Future<List<InvoiceItem>?> Function() open(
        WidgetTester t, InvoiceService service) {
      List<InvoiceItem>? lines;
      t.view.physicalSize = const Size(1200, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      return () async {
        await t.pumpWidget(ProviderScope(
          overrides: [
            travellerListApiProvider.overrideWithValue(_Travellers()),
            // The picker is the whole Traveller Register now.
            travellerRegisterLoaderProvider.overrideWithValue(() async =>
                const [
                  RegisterTraveller(
                      key: 't1',
                      name: 'Ali Raza',
                      passportNumber: 'AB1234567',
                      account: 'Al Noor Travels'),
                  RegisterTraveller(
                      key: 't2',
                      name: 'Sara Raza',
                      passportNumber: 'CD7654321',
                      account: 'Al Noor Travels'),
                ]),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () async => lines = await showInvoiceServiceForm(
                      ctx, service,
                      airports: _airports, customerName: 'Al Noor Travels'),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ));
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        await t.ensureVisible(find.byKey(const ValueKey('svc-pick-travellers')));
        await t.tap(find.byKey(const ValueKey('svc-pick-travellers')));
        await t.pumpAndSettle();
        // Opens on the invoice's own account.
        await t.tap(find.byKey(const ValueKey('register-row-t1')));
        await t.tap(find.byKey(const ValueKey('register-row-t2')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('register-use')));
        await t.pumpAndSettle();
        return lines;
      };
    }

    testWidgets('a ticket: passengers and passports are filled', (t) async {
      await open(t, InvoiceService.airTicket)();
      String text(String key) => t
          .widget<TextField>(find.byKey(ValueKey(key)))
          .controller!
          .text;
      expect([text('svc-passenger-0'), text('svc-passport-0')],
          ['Ali Raza', 'AB1234567']);
      expect([text('svc-passenger-1'), text('svc-passport-1')],
          ['Sara Raza', 'CD7654321']);
      expect(find.byKey(const ValueKey('svc-passenger-2')), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('a visa: the names box and the head count are filled',
        (t) async {
      await open(t, InvoiceService.visa)();
      expect(
          t.widget<TextField>(find.byKey(const ValueKey('svc-names')))
              .controller!
              .text,
          'Ali Raza · Passport AB1234567\nSara Raza · Passport CD7654321');
      expect(
          t.widget<TextField>(find.byKey(const ValueKey('svc-travellers')))
              .controller!
              .text,
          '2');
      expect(t.takeException(), isNull);
    });
  });

  // Owner, 22 Dec: a group of 60 needs several rooms; rates come per
  // person per night, per person for the stay, or per room per night;
  // the rooms must be in sight wherever a hotel is entered or costed.
  group('hotel rooms and rate bases (owner, 22 Dec)', () {
    final inD = DateTime(2027, 1, 10), outD = DateTime(2027, 1, 20);
    InvoiceItem zz(HotelRateMode mode, num rate) => hotelLine(
        hotel: 'ZZ Test Hotel',
        city: 'Makkah',
        roomType: 'Quad',
        checkIn: inD,
        checkOut: outD,
        rooms: 15,
        guests: 60,
        ratePerNightPkr: rate,
        mode: mode);
    Map<String, String> facts(InvoiceItem l) =>
        {for (final d in l.details) d.label: d.value};

    test('hotel: per person for the stay multiplies by persons only', () {
      final l = zz(HotelRateMode.perPersonStay, 60000);
      expect([l.qty, l.totalPkr], [60, 3600000]);
      expect(l.title,
          endsWith('10 nights × 15 rooms · (per person for the stay)'));
      expect(facts(l)['Rate basis'], 'Per person for the stay');
      expect(
          facts(l)['Calculation'],
          'PKR 60,000 per person for the stay × 60 persons = PKR 3,600,000 '
          '(15 rooms, 10 nights)');
      expect(unitIsPerPerson(l), isTrue);
      expect(hotelModeOfInvoiceLine(l), HotelRateMode.perPersonStay);
    });

    test('hotel: per person per night says the rooms', () {
      final l = zz(HotelRateMode.perPerson, 2500);
      expect([l.qty, l.totalPkr], [600, 1500000]);
      expect(
          facts(l)['Calculation'],
          'PKR 2,500 per person × 60 persons × 10 nights = PKR 1,500,000 '
          '(15 rooms)');
      expect(facts(l)['Rate basis'], 'Per person per night');
      expect(hotelModeOfInvoiceLine(l), HotelRateMode.perPerson);
      // The room rate and the total read as before.
      expect(facts(zz(HotelRateMode.perRoomNight, 9000))['Calculation'],
          'PKR 9,000 × 15 rooms × 10 nights = PKR 1,350,000');
      expect(facts(zz(HotelRateMode.total, 1350000))['Calculation'],
          'Total for the stay: PKR 1,350,000 (10 nights × 15 rooms, 60 persons)');
      expect(hotelModeOfInvoiceLine(zz(HotelRateMode.total, 1)),
          HotelRateMode.total);
      expect(hotelModeOfInvoiceLine(zz(HotelRateMode.perRoomNight, 1)),
          HotelRateMode.perRoomNight);
    });

    test('an old line with the old label still reads right', () {
      // Stored 20–22 Dec: "Rate basis: Per person" and the sharing tag.
      const old = InvoiceItem(
          title: 'Hotel · ZZ Test Hotel, Makkah · Quad · 4 guests · '
              '25 Dec 2026 › 29 Dec 2026 · 4 nights × 2 rooms · '
              '(per person sharing)',
          qty: 16,
          unitPkr: 2500,
          details: [
            ItemDetail('Hotel', 'ZZ Test Hotel'),
            ItemDetail('Guests', '4'),
            ItemDetail('Nights', '4'),
            ItemDetail('Rooms', '2'),
            ItemDetail('Rate basis', 'Per person'),
            ItemDetail('Calculation',
                'PKR 2,500 per person × 4 persons × 4 nights = PKR 40,000'),
          ]);
      expect(hotelModeOfInvoiceLine(old), HotelRateMode.perPerson);
      expect(perPersonCalculation(old),
          'PKR 2,500 per person × 4 persons × 4 nights = PKR 40,000 (2 rooms)');
      expect(
          factsAtPrice(old.details, 3000, 'PKR')
              .firstWhere((d) => d.label == 'Calculation')
              .value,
          'PKR 3,000 per person × 4 persons × 4 nights = PKR 48,000 (2 rooms)');
    });

    test('rooms and nights are read from words when the facts are missing',
        () {
      const typed = InvoiceItem(
          title: 'Hotel stay Makkah 4 nights 2 rooms', unitPkr: 50000);
      expect(roomsOnInvoiceLine(typed), 2);
      expect(roomsStatedOnInvoiceLine(typed), 2);
      expect(nightsOnInvoiceLine(typed), 4);
      // A Service Rates line carries only its rate working.
      const rated = InvoiceItem(
          title: 'ZZ Test Hotel · Makkah · Quad',
          qty: 12,
          unitPkr: 26950,
          details: [
            ItemDetail('Rate', 'SAR 350 × 2 rooms × 6 nights (per room per night)'),
          ]);
      expect([roomsOnInvoiceLine(rated), nightsOnInvoiceLine(rated)], [2, 6]);
      expect(hotelModeOfInvoiceLine(rated), HotelRateMode.perRoomNight);
      // "Room type: Quad" is never a count.
      const bare = InvoiceItem(
          title: 'Hotel · ZZ Test Hotel',
          unitPkr: 1,
          details: [ItemDetail('Room type', 'Quad')]);
      expect(roomsOnInvoiceLine(bare), 1);
      expect(roomsStatedOnInvoiceLine(bare), 0);
      expect(nightsOnInvoiceLine(bare), 1);
      expect(hotelModeOfInvoiceLine(bare), isNull);
    });

    test('hotelModeOfLabel reads every label, old and new', () {
      const perPerson = [
        'Per person per night', 'Per person', 'Per person sharing',
        'Per person / night', 'per person (sharing)',
      ];
      for (final s in perPerson) {
        expect(hotelModeOfLabel(s), HotelRateMode.perPerson, reason: s);
      }
      for (final s in ['Per person for the stay', 'Per person / stay']) {
        expect(hotelModeOfLabel(s), HotelRateMode.perPersonStay, reason: s);
      }
      for (final s in ['Per room per night', 'Per room / night']) {
        expect(hotelModeOfLabel(s), HotelRateMode.perRoomNight, reason: s);
      }
      for (final s in ['Total', 'Total for the stay', 'Total amount']) {
        expect(hotelModeOfLabel(s), HotelRateMode.total, reason: s);
      }
      for (final s in ['Per room', 'Per night', 'Per adult / child / infant', '']) {
        expect(hotelModeOfLabel(s), isNull, reason: s);
      }
    });

    test('hotelModeOfInvoiceLine from a booking Priced fact and the tags',
        () {
      InvoiceItem priced(String p) => InvoiceItem(
          title: 'Hotel · ZZ Test Hotel, Makkah',
          unitPkr: 1,
          details: [ItemDetail('Priced', p)]);
      expect(hotelModeOfInvoiceLine(priced('2 rooms × 10 nights, per room per night')),
          HotelRateMode.perRoomNight);
      expect(
          hotelModeOfInvoiceLine(
              priced('60 persons × 10 nights, per person per night')),
          HotelRateMode.perPerson);
      expect(hotelModeOfInvoiceLine(priced('60 persons, per person')),
          HotelRateMode.perPersonStay);
      expect(hotelModeOfInvoiceLine(priced('2 rooms, per room')), isNull);
      InvoiceItem titled(String tag) =>
          InvoiceItem(title: 'Hotel · ZZ Test Hotel · 10 nights × 15 rooms · $tag', unitPkr: 1);
      expect(hotelModeOfInvoiceLine(titled('(per person sharing)')),
          HotelRateMode.perPerson);
      expect(hotelModeOfInvoiceLine(titled('(per person for the stay)')),
          HotelRateMode.perPersonStay);
      expect(hotelModeOfInvoiceLine(titled('(total for the stay)')),
          HotelRateMode.total);
      expect(hotelModeOfInvoiceLine(titled('(per room per night)')),
          HotelRateMode.perRoomNight);
      // A booking total says so in its calculation.
      const total = InvoiceItem(
          title: 'Hotel · ZZ Test Hotel · 2 rooms × 10 nights · 4 guests',
          unitPkr: 300000,
          details: [
            ItemDetail('Calculation',
                'PKR 300,000 for the whole stay: 2 rooms × 10 nights'),
          ]);
      expect(hotelModeOfInvoiceLine(total), HotelRateMode.total);
    });

    test('roomsNeeded: how many rooms a party takes in a room type', () {
      expect(roomsNeeded(60, 'Quad'), 15);
      expect(roomsNeeded(7, 'Triple'), 3);
      expect(roomsNeeded(5, 'Double'), 3);
      expect(roomsNeeded(4, 'Twin'), 2);
      expect(roomsNeeded(3, 'single'), 3);
      expect(roomsNeeded(9, 'Quint'), 2);
      expect(roomsNeeded(60, 'Deluxe'), isNull);
      expect(roomsNeeded(60, ''), isNull);
      expect(roomsNeeded(0, 'Quad'), isNull);
    });

    test('hotelStayFacts says a count the line does not state', () {
      expect(hotelStayFacts(rooms: 15, nights: 10, persons: 60),
          'Rooms 15 · Nights 10 · Persons 60');
      expect(hotelStayFacts(rooms: 0, nights: 10, persons: 60),
          'Rooms not stated (1 used) · Nights 10 · Persons 60');
      expect(hotelStayFacts(rooms: 0, nights: 1, persons: 0),
          'Rooms not stated (1 used) · Nights 1 · Persons not stated (1 used)');
      // The nights too: a hand line never shows "Nights 1" as a fact.
      expect(hotelStayFacts(rooms: 0, nights: 0, persons: 0),
          'Rooms not stated (1 used) · Nights not stated (1 used) · '
          'Persons not stated (1 used)');
    });

    test('nights stated: the fact, the dates, the words, else 0 (1 used)',
        () {
      const dated = InvoiceItem(
          title: 'Sample Towers, Makkah',
          unitPkr: 1,
          details: [
            ItemDetail('Rooms', '2'),
            ItemDetail('Check-in', '2027-01-10'),
            ItemDetail('Check-out', '2027-01-20'),
          ]);
      expect(nightsStatedOnInvoiceLine(dated), 10);
      const worded = InvoiceItem(
          title: 'Hotel stay Makkah 4 nights 2 rooms', unitPkr: 1);
      expect(nightsStatedOnInvoiceLine(worded), 4);
      const bare = InvoiceItem(title: 'Hotel · ZZ Test Hotel', unitPkr: 1);
      expect(nightsStatedOnInvoiceLine(bare), 0);
      expect(nightsOnInvoiceLine(bare), 1);
    });

    test('a total priced before the dates are known never says 0 nights',
        () {
      expect(
          hotelModeCalculation(HotelRateMode.total, 'PKR', 450000,
              persons: 6, rooms: 3, nights: 0),
          'Total for the stay: PKR 450,000 (3 rooms, 6 persons)');
      expect(
          hotelModeCalculation(HotelRateMode.total, 'PKR', 450000,
              persons: 0, rooms: 0, nights: 0),
          'Total for the stay: PKR 450,000');
      expect(
          hotelModeCalculation(HotelRateMode.total, 'PKR', 240000,
              persons: 4, rooms: 2, nights: 10),
          'Total for the stay: PKR 240,000 (10 nights × 2 rooms, 4 persons)');
      expect(
          hotelModeCalculation(HotelRateMode.total, 'PKR', 240000,
              persons: 4, rooms: 0, nights: 10),
          'Total for the stay: PKR 240,000 (10 nights, 4 persons)');
    });

    test('a foreign bill says its rupees before the brackets', () {
      const then = ' at 75 = PKR 3,150,000';
      expect(
          hotelModeCalculation(HotelRateMode.perPersonStay, 'SAR', 700,
              persons: 60, rooms: 15, nights: 10, then: then),
          'SAR 700 per person for the stay × 60 persons = SAR 42,000 '
          'at 75 = PKR 3,150,000 (15 rooms, 10 nights)');
      expect(
          hotelModeCalculation(HotelRateMode.perPerson, 'SAR', 70,
              persons: 60, rooms: 15, nights: 10, then: then),
          'SAR 70 per person × 60 persons × 10 nights = SAR 42,000 '
          'at 75 = PKR 3,150,000 (15 rooms)');
      expect(
          hotelModeCalculation(HotelRateMode.perRoomNight, 'SAR', 50,
              persons: 60, rooms: 15, nights: 10,
              then: ' at 75 = PKR 562,500'),
          'SAR 50 × 15 rooms × 10 nights = SAR 7,500 at 75 = PKR 562,500');
      expect(
          hotelModeCalculation(HotelRateMode.total, 'SAR', 42000,
              persons: 60, rooms: 15, nights: 10, then: then),
          'Total for the stay: SAR 42,000 at 75 = PKR 3,150,000 '
          '(10 nights × 15 rooms, 60 persons)');
    });

    test('a Service Rates hotel line is a hotel line by its facts alone', () {
      // The rate's own title: no "Hotel" heading, no dates.
      const rated = InvoiceItem(
          title: 'ZZ Test Hotel Quad',
          qty: 12,
          unitPkr: 26950,
          details: [
            ItemDetail('Rate',
                '350 × 2 rooms × 6 nights = SAR 4200 (per room per night)'),
            ItemDetail('Rooms', '2'),
            ItemDetail('Nights', '6'),
            ItemDetail('Rate basis', 'Per room per night'),
          ]);
      expect(isHotelLine(rated), isTrue);
      const counted = InvoiceItem(
          title: 'ZZ Test Hotel Quad',
          unitPkr: 2100,
          details: [ItemDetail('Rooms', '2'), ItemDetail('Nights', '6')]);
      expect(isHotelLine(counted), isTrue);
      const visa = InvoiceItem(
          title: 'Umrah visa',
          qty: 3,
          unitPkr: 37730,
          details: [
            ItemDetail('Rate', '470 × 3 persons = SAR 1410 (per person)'),
            ItemDetail('Travellers', '3'),
          ]);
      expect(isHotelLine(visa), isFalse);
      const transfer = InvoiceItem(
          title: 'Transport · Jeddah Airport › ZZ Test Hotel',
          unitPkr: 7500,
          details: [ItemDetail('Rate basis', 'Total')]);
      expect(isHotelLine(transfer), isFalse);
      const package = InvoiceItem(
          title: 'Umrah package · ZZ Test Package · 10 nights',
          unitPkr: 250000,
          details: [ItemDetail('Nights', '10'), ItemDetail('Travellers', '2')]);
      expect(isHotelLine(package), isFalse);
    });
  });

  group('the Admin (Manager) role', () {
    const admin = StaffMember(
        email: 'manager@example.test',
        name: 'Manager',
        department: Department.sales,
        role: 'systemAdmin',
        enabled: true);
    test('everything in operations, but not costs, profit or reports', () {
      for (final p in ['bookings.update', 'invoices.create', 'users.create', 'crm.view']) {
        expect(staffCan(admin, p), isTrue, reason: p);
      }
      expect(staffCan(admin, 'accounts.costing'), isFalse);
      expect(staffCan(admin, 'accounts.reports'), isFalse);
    });
    test('its own door, and never the CEO door', () {
      expect(workspacesFor(admin), [Workspace.sales, Workspace.admin]);
      const staff = StaffMember(
          email: 's@example.test', name: 'S', department: Department.sales, enabled: true);
      expect(canEnterWorkspace(staff, Workspace.admin), isFalse);
    });
  });
}


class _Travellers implements TravellerListApi {
  @override
  Future<List<TravellerAccount>> accounts() async => const [
        TravellerAccount(id: 'cash', name: 'Cash sale', type: 'cash'),
        TravellerAccount(id: 'AG1', name: 'Al Noor Travels', type: 'agent'),
      ];

  @override
  Future<List<ListedTraveller>> travellers(String accountId) async =>
      accountId != 'AG1'
          ? const []
          : const [
              ListedTraveller(
                  id: 't1', name: 'Ali Raza', passportNumber: 'AB1234567'),
              ListedTraveller(
                  id: 't2', name: 'Sara Raza', passportNumber: 'CD7654321'),
            ];

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
