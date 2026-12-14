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

  group('Digital Marketing', () {
    final me = who(Department.digitalMarketing);

    test('the department exists at all — before this a marketing hire '
        'was filed as sales or handed super admin', () {
      expect(Department.values.map((d) => d.id), contains('digitalMarketing'));
      expect(kDepartmentDefaults[Department.digitalMarketing], isNotNull);
    });

    test('gets the content it publishes and the rates Sales sells from',
        () {
      for (final p in [
        'content.view', 'content.edit',
        'marketing.view', 'marketing.manage',
        'rates.manage', 'rates.publish', 'packages.publish',
        'notifications.view',
      ]) {
        expect(staffCan(me, p), isTrue, reason: p);
      }
    });

    test('but not the right to publish either of them', () {
      // A published post is now prerendered into the site for crawlers,
      // and a published campaign is an ad's landing page. Both are
      // decisions to grant a PERSON, not a birthright of the department —
      // the same reasoning that withholds accounts.approve from Accounts.
      expect(staffCan(me, 'content.publish'), isFalse);
      expect(staffCan(me, 'marketing.publish'), isFalse);
      // …and both are grantable, so the split is usable rather than
      // decorative.
      final trusted = who(Department.digitalMarketing,
          perms: const {'content.publish': true, 'marketing.publish': true});
      expect(staffCan(trusted, 'content.publish'), isTrue);
      expect(staffCan(trusted, 'marketing.publish'), isTrue);
    });

    test('website enquiries are Sales\', not this department\'s', () {
      expect(staffCan(me, 'crm.view'), isFalse);
      expect(staffCan(me, 'crm.edit'), isFalse);
      expect(staffCan(me, 'crm.delete'), isFalse);
    });

    test('marketing does not reach money, vendors or staff', () {
      for (final p in [
        'accounts.view', 'accounts.post', 'invoices.create',
        'procurement.view', 'procurement.manage', 'procurement.vendors',
        'users.view', 'users.edit',
      ]) {
        expect(staffCan(me, p), isFalse, reason: p);
      }
    });
  });

  group('the permission catalog has no dead keys', () {
    // Two keys were defined, shown as tickable in the staff editor, and
    // checked by nothing: `content.view` (the Website Content section was
    // super-admin-only, while firestore.rules already honoured
    // content.edit) and `marketing.view`. A tick box that changes nothing
    // is worse than a missing one.
    test('content and marketing both carry a publish action', () {
      final content = kPermCatalog.firstWhere((m) => m.id == 'content');
      final marketing = kPermCatalog.firstWhere((m) => m.id == 'marketing');
      expect(content.actions.map((a) => a.$1), contains('publish'));
      expect(marketing.actions.map((a) => a.$1), contains('publish'));
    });

    test('every action in the catalog is a well-formed permission key', () {
      for (final m in kPermCatalog) {
        for (final (action, label) in m.actions) {
          expect(action, isNotEmpty);
          expect(label, isNotEmpty);
          expect('${m.id}.$action', matches(RegExp(r'^[a-zA-Z]+\.[a-zA-Z]+$')));
        }
      }
    });

    test('every permission any department is given actually exists in the '
        'catalog', () {
      final known = {
        for (final m in kPermCatalog)
          for (final (a, _) in m.actions) '${m.id}.$a',
      };
      for (final entry in kDepartmentDefaults.entries) {
        for (final p in entry.value) {
          expect(known, contains(p),
              reason: '${entry.key.id} is granted $p, which no module '
                  'defines — it can never be ticked or revoked');
        }
      }
    });
  });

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
        // No other department is exempt. An earlier edit skipped a
        // `Department.unknown` sentinel here; the enum never gained one
        // (an unrecognised id is still filed as Umrah by
        // `Department.byId`), so the skip named a constant that does not
        // exist and this whole file stopped compiling.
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
        // Every other department, with no exception — see the note in
        // the test above.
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

  group('an account saved with an empty map (M17, 2026-12-06)', () {
    // M17: the create-user editor can save perms {} with
    // permsConfigured: true when no profile was picked. An empty map
    // now falls back to department defaults (owner decision: new
    // users get their department's access by default — nobody should
    // have to ask). It is NOT blanket-all, and locking a user out is
    // done by disabling the account (enabled: false).
    final emptyMap = StaffMember(
      email: 'x@mavensfly.dev',
      name: 'New joiner',
      department: Department.sales,
      enabled: true,
      perms: const {},
      permsConfigured: true,
    );

    test('holds its department defaults', () {
      for (final p in kDepartmentDefaults[Department.sales]!) {
        expect(staffCan(emptyMap, p), isTrue, reason: '$p is a sales default');
      }
    });

    test('and nothing beyond them', () {
      for (final p in ['accounts.view', 'procurement.view', 'users.view']) {
        expect(staffCan(emptyMap, p), isFalse,
            reason: '$p is not a sales default');
      }
    });

    test('a disabled account holds nothing', () {
      final disabled = StaffMember(
        email: 'x@mavensfly.dev',
        name: 'Departing',
        department: Department.sales,
        enabled: false,
        perms: const {},
        permsConfigured: true,
      );
      for (final p in kDepartmentDefaults[Department.sales]!) {
        expect(staffCan(disabled, p), isFalse, reason: '$p must be denied');
      }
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

  group('a permission that is enforced must be grantable', () {
    test('every desk that may UPDATE a booking may also cancel one', () {
      // `bookings.cancel` sat in the catalogue, unenforced, for months —
      // so in practice anybody with `bookings.update` could cancel. Now
      // that the console and the rules both check it, leaving it out of
      // the defaults would take the capability away from every desk
      // overnight and hand it to admins only. It is separable, not
      // withdrawn: the owner un-ticks it per user.
      for (final entry in kDepartmentDefaults.entries) {
        final perms = entry.value;
        if (!perms.contains('bookings.update')) continue;
        expect(perms, contains('bookings.cancel'),
            reason: '${entry.key.id} may edit a booking but not end one');
      }
    });

    test('and a read-only desk gets neither', () {
      for (final entry in kDepartmentDefaults.entries) {
        final perms = entry.value;
        if (perms.contains('bookings.update')) continue;
        expect(perms.contains('bookings.cancel'), isFalse,
            reason: '${entry.key.id} could cancel what it cannot edit');
      }
    });
  });
}
