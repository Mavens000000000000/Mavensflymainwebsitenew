import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/permissions.dart';

/// Who can open what.
///
/// This existed as configuration and as prose, and nowhere as an
/// assertion — which is how an Accounts & Finance login came to hold a
/// Procurement Desk, a Group Tickets tab and the full sales pipeline. The
/// console gated on department predicates, one of which (`_any`) was
/// literally `=> true`, and never consulted the permission system at all.
///
/// The rules below are the owner's decision, so they belong in a test
/// rather than in a comment somebody will contradict later.
void main() {
  StaffMember who(Department d, {Map<String, bool> perms = const {}}) =>
      StaffMember(
        email: 'x@mavensfly.dev',
        name: 'Test',
        department: d,
        enabled: true,
        perms: perms,
      );

  group('Accounts & Finance', () {
    final me = who(Department.accounts);

    test('gets accounting and invoicing', () {
      for (final p in [
        'accounts.view', 'accounts.post', 'accounts.reports',
        'invoices.view', 'invoices.create', 'invoices.export',
      ]) {
        expect(staffCan(me, p), isTrue, reason: '$p should be granted');
      }
    });

    test('can READ leads — needed to raise an invoice against a customer',
        () {
      expect(staffCan(me, 'crm.view'), isTrue);
    });

    test('cannot change, assign or delete anyone else\'s leads', () {
      for (final p in ['crm.create', 'crm.edit', 'crm.assign', 'crm.delete']) {
        expect(staffCan(me, p), isFalse, reason: '$p must not be granted');
      }
    });

    test('has no procurement desk, no group tickets, no packages', () {
      for (final p in [
        'procurement.view', 'procurement.manage', 'procurement.vendors',
        'groupTickets.view', 'groupTickets.create',
        'packages.view', 'packages.edit',
      ]) {
        expect(staffCan(me, p), isFalse, reason: '$p must not be granted');
      }
    });

    test('cannot administer users', () {
      for (final p in ['users.view', 'users.create', 'users.delete']) {
        expect(staffCan(me, p), isFalse);
      }
    });
  });

  group('the fail-open that was there before', () {
    test('an empty permission map no longer grants everything', () {
      // The old check ended `if (me.perms.isEmpty) return true;`, so an
      // account created without a profile held users.delete and
      // accounts.approve. This is the regression that must never return.
      for (final d in Department.values) {
        if (d == Department.superAdmin) continue;
        final me = who(d);
        expect(staffCan(me, 'users.delete'), isFalse,
            reason: '${d.id} must not be able to delete users by default');
        expect(staffCan(me, 'accounts.approve'), isFalse,
            reason: '${d.id} must not approve postings by default');
      }
    });

    test('but nobody is locked out — every department keeps a usable set',
        () {
      for (final d in Department.values) {
        if (d == Department.superAdmin) continue;
        final granted = kDepartmentDefaults[d] ?? const <String>[];
        expect(granted, isNotEmpty,
            reason: '${d.id} would open the console to an empty sidebar');
        expect(staffCan(who(d), 'notifications.view'), isTrue,
            reason: '${d.id} should at least see its notifications');
      }
    });
  });

  group('explicit maps win over the department fallback', () {
    test('a granted permission is honoured', () {
      final me = who(Department.accounts, perms: {'procurement.view': true});
      expect(staffCan(me, 'procurement.view'), isTrue);
    });

    test('an explicit map REPLACES the defaults, it does not add to them',
        () {
      // Otherwise revoking anything would be impossible: the department
      // fallback would keep handing it back.
      final me = who(Department.accounts, perms: {'procurement.view': true});
      expect(staffCan(me, 'accounts.view'), isFalse,
          reason: 'an explicit map is the whole grant');
    });
  });

  group('an account locked down to nothing', () {
    // Found by audit: admin_staff writes `{for (e in entries) if (e.value)
    // e.key: true}`, so un-ticking every chip writes {} — and both layers
    // read an empty map as "never configured" and allowed everything.
    // Parking a departing employee promoted them instead.
    final locked = StaffMember(
      email: 'x@mavensfly.dev',
      name: 'Departing',
      department: Department.sales,
      enabled: true,
      perms: const {},
      permsConfigured: true,
    );

    test('holds nothing at all', () {
      for (final p in [
        'crm.view', 'invoices.view', 'accounts.view', 'procurement.view',
        'groupTickets.view', 'users.view', 'notifications.view',
      ]) {
        expect(staffCan(locked, p), isFalse, reason: '$p must be denied');
      }
    });

    test('and does NOT fall back to its department defaults', () {
      expect(kDepartmentDefaults[Department.sales], contains('crm.view'));
      expect(staffCan(locked, 'crm.view'), isFalse,
          reason: 'configured-to-nothing is not the same as unconfigured');
    });
  });

  group('always-true paths', () {
    test('super admin holds everything', () {
      expect(staffCan(who(Department.superAdmin), 'users.delete'), isTrue);
    });

    test('a disabled account holds nothing at all', () {
      final me = StaffMember(
        email: 'x@mavensfly.dev',
        name: 'Test',
        department: Department.superAdmin,
        enabled: false,
      );
      expect(staffCan(me, 'crm.view'), isFalse);
    });

    test('HR administers people and cannot read customer contact details',
        () {
      final hr = who(Department.hr);
      expect(staffCan(hr, 'users.create'), isTrue);
      expect(staffCan(hr, 'crm.view'), isFalse);
    });
  });
}
