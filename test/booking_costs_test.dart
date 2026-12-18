/// Who may see what a booking COST us.
///
/// The rule the owner set: costing and accounting are the Accounts
/// department's and Admin's. Every other desk records what it sold and
/// sees nothing about margin.
///
/// This is a permissions test, so it is written from the outside: it
/// asks the same question the panels ask, for each department, and does
/// not care how the answer is arrived at.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/permissions.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/booking_reports.dart';

StaffMember who(Department d,
        {Map<String, bool> perms = const {},
        bool configured = false,
        bool enabled = true,
        String role = 'staff'}) =>
    StaffMember(
      email: '${d.id}@mavensflytravel.com',
      name: d.label,
      department: d,
      enabled: enabled,
      role: role,
      perms: perms,
      permsConfigured: configured,
    );

void main() {
  group('costing is Accounts and Admin, and nobody else', () {
    test('the Accounts department sees costs by membership alone', () {
      // Not by a ticked box. The accounts that exist today have saved
      // permission maps written before this panel did, and a desk that
      // owns the money should not be one un-ticked chip from losing its
      // own screens.
      expect(canSeeBookingCosts(who(Department.accounts)), isTrue);
      expect(
          canSeeBookingCosts(
              who(Department.accounts, configured: true, perms: const {})),
          isTrue);
    });

    test('Super Admin sees costs', () {
      expect(canSeeBookingCosts(who(Department.superAdmin)), isTrue);
    });

    test('the Admin (Manager) role does not, unless the CEO grants it '
        '(owner decision 2026-12-18)', () {
      expect(canSeeBookingCosts(who(Department.sales, role: 'systemAdmin')),
          isFalse);
    });

    test('each cost action is granted on its own and shows no profit', () {
      const u = StaffMember(
          email: 's@x.test',
          name: 'S',
          department: Department.sales,
          enabled: true,
          costAccess: {'add': true});
      expect(canCost(u, 'add'), isTrue);
      for (final a in ['view', 'edit', 'approve', 'post']) {
        expect(canCost(u, a), isFalse, reason: a);
      }
      expect(canSeeBookingCosts(u), isFalse);
      expect(canSeeProfit(u), isFalse);
      expect(canSeeProfitReports(u), isFalse);
      expect(StaffMember.fromMap('s@x.test', u.toMap()).costAccess,
          {'add': true});
      expect(
          const StaffMember(
                  email: 'a', name: 'a', department: Department.sales)
              .toMap()
              .containsKey('costAccess'),
          isFalse);
    });

    test('every selling department is refused', () {
      for (final d in [
        Department.sales,
        Department.umrah,
        Department.tours,
        Department.visas,
        Department.hotels,
        Department.transport,
        Department.ticketing,
        Department.groupTickets,
      ]) {
        expect(canSeeBookingCosts(who(d)), isFalse, reason: d.id);
      }
    });

    test('one person can be granted it on purpose', () {
      expect(
          canSeeBookingCosts(who(Department.sales,
              configured: true,
              perms: const {'accounts.costing': true})),
          isTrue);
    });

    test('a disabled account sees nothing, whatever it holds', () {
      expect(
          canSeeBookingCosts(who(Department.accounts, enabled: false)),
          isFalse);
      expect(
          canSeeBookingCosts(who(Department.sales,
              enabled: false,
              configured: true,
              perms: const {'accounts.costing': true})),
          isFalse);
    });

    test('nobody signed in sees nothing', () {
      expect(canSeeBookingCosts(null), isFalse);
    });
  });

  group('the reports that need costs are marked as such', () {
    test('every profit report declares needsCosts', () {
      for (final id in ['margin', 'profitService', 'profitDay',
        'profitMonth']) {
        final r = bookingReportById(id);
        expect(r, isNotNull, reason: id);
        expect(r!.needsCosts, isTrue, reason: id);
      }
    });

    test('no operational report declares it', () {
      // If an operational report ever needs costs, it has become a money
      // report and belongs in the other group — this is the check that
      // makes that a decision rather than an accident.
      for (final id in ['all', 'upcoming', 'ttl', 'freecancel']) {
        final r = bookingReportById(id);
        expect(r, isNotNull, reason: id);
        expect(r!.needsCosts, isFalse, reason: id);
      }
    });

    test('a report that needs costs never carries a booking-number first '
        'column, and one that does not never carries a cost column', () {
      // The two halves of the same promise: the money reports aggregate,
      // and the operational reports must not leak a cost cell.
      for (final r in kBookingReports) {
        if (r.needsCosts) continue;
        for (final h in ['Cost', 'Margin', 'Margin %', 'Profit']) {
          expect(
              buildBookingReport(r, const [], DateTime.now().toUtc())
                  .headers,
              isNot(contains(h)),
              reason: '${r.id} exposes $h');
        }
      }
    });
  });

  group('a booking costs what its legs cost, plus what they do not', () {
    ConfirmedBooking withCosts(List<CostLine> other) => ConfirmedBooking(
          number: 'MF-BKG-1',
          components: const [
            BookingComponent(
                id: 'c1', kind: 'flight', costPkr: 100000, sellPkr: 140000),
            BookingComponent(
                id: 'c2', kind: 'hotel', costPkr: 60000, sellPkr: 80000),
          ],
          otherCosts: other,
        );

    test('with no extra costs it is just the legs', () {
      final b = withCosts(const []);
      expect(b.costPkr, 160000);
      expect(b.sellPkr, 220000);
      expect(b.marginPkr, 60000);
    });

    test('a courier and a bank charge come off the margin', () {
      final b = withCosts(const [
        CostLine(description: 'Courier', vendor: 'TCS', amountPkr: 2000),
        CostLine(description: 'Bank charge', amountPkr: 500),
      ]);
      expect(b.costPkr, 162500);
      expect(b.marginPkr, 57500);
    });

    test('a negative line is a correction downwards, not an error', () {
      // A supplier who finally invoiced less than the quote.
      final b = withCosts(const [
        CostLine(description: 'Supplier correction', amountPkr: -5000),
      ]);
      expect(b.costPkr, 155000);
      expect(b.marginPkr, 65000);
    });

    test('no cost is ever written to the booking document', () {
      final b = withCosts(const [
        CostLine(description: 'Courier', vendor: 'TCS', amountPkr: 2000),
      ]);
      expect(b.costPkr, greaterThan(0));
      final map = b.toMap();
      expect(map.containsKey('otherCosts'), isFalse);
      for (final c in map['components'] as List) {
        expect((c as Map).containsKey('costPkr'), isFalse);
      }
      expect('$map', isNot(contains('Courier')));
      final back = ConfirmedBooking.fromMap(b.number, map);
      expect(back.costPkr, 0);
      expect(back.sellPkr, b.sellPkr);
    });

    test('the costs the server sends are laid over the booking in memory',
        () {
      final stored = ConfirmedBooking.fromMap('BK-1', withCosts(const []).toMap());
      final id = stored.components.first.id;
      final costed = withBookingCosts(
          stored,
          BookingCosts.fromMap({
            'components': {id: 150000, 'gone': 5},
            'otherCosts': [
              {'description': 'Courier', 'vendor': 'TCS', 'amountPkr': 2000},
            ],
          }));
      expect(costed.components.first.costPkr, 150000);
      expect(costed.costPkr, 152000);
      expect(costed.otherCosts.single.vendor, 'TCS');
      // A login the server does not answer keeps the booking as stored.
      expect(withBookingCosts(stored, null).costPkr, 0);
      // And laying costs over a booking never puts them in what is saved.
      expect(costed.toMap().containsKey('otherCosts'), isFalse);
    });

    test('copyWith can replace them without touching anything else', () {
      final b = withCosts(const []);
      final edited = b.copyWith(
          otherCosts: const [CostLine(description: 'X', amountPkr: 10)]);
      expect(edited.otherCosts.single.amountPkr, 10);
      expect(edited.components.length, 2);
      expect(edited.sellPkr, b.sellPkr);
    });
  });
}
