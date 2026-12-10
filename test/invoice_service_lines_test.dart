// The invoice's service forms: the line each one writes, the airport
// search, the one-line-per-passenger ticket form, and the Admin
// (Manager) role's CEO-only permissions.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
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
          'Air ticket · Ayesha Khan · Saudia · LHE Lahore › JED Jeddah · '
          '12 Dec 2026 · return 26 Dec 2026 · PNR QX7M2K · '
          'Ticket 065-1234567890');
      expect([l.qty, l.unitPkr, l.totalPkr], [1, 185000, 185000]);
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
    await t.tap(find.byKey(const ValueKey('svc-add-passenger')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('svc-passenger-1')), 'Bilal Khan');
    await t.pumpAndSettle();
    // The second passenger starts with the first one's fare.
    expect(find.text('Total PKR 370000'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('svc-add')));
    await t.pumpAndSettle();
    expect(lines!.length, 2);
    expect(lines![0].title,
        'Air ticket · Ayesha Khan · Saudia · LHE Lahore › JED Jeddah');
    expect(lines![1].title, startsWith('Air ticket · Bilal Khan'));
    expect([for (final l in lines!) l.unitPkr], [185000, 185000]);
    expect(t.takeException(), isNull);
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
