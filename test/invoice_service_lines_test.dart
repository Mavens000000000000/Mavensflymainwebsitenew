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
