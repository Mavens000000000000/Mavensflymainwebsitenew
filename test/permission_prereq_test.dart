/// A permission that cannot be exercised must not be grantable.
///
/// Found on production: `ashumr161@gmail.com` held `bookings.cancel`
/// and NOT `bookings.view` — a right to press a button on a screen he
/// could not open. The editor saved it happily and said nothing, and the
/// permission map read as though he could cancel bookings.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/permissions.dart';

void main() {
  group('the exact record that was found', () {
    test('cancel without view cannot survive a save', () {
      final saved = withPermPrerequisites(const {'bookings.cancel': true});
      expect(saved['bookings.cancel'], isTrue);
      expect(saved['bookings.view'], isTrue,
          reason: 'cancel without view is a button on a screen you '
              'cannot open');
    });

    test('and it is the save that enforces it, not the editor', () {
      // The function is pure and callable from anywhere, precisely so
      // that a future caller cannot walk past a widget's validation.
      expect(withPermPrerequisites(const {'bookings.approve': true})
          ['bookings.view'], isTrue);
      expect(withPermPrerequisites(const {'bookings.update': true})
          ['bookings.view'], isTrue);
    });
  });

  group('the rule is mechanical, not a special case for bookings', () {
    test('every non-view action in a module that HAS a view action '
        'declares its prerequisite', () {
      // This is the test that stops the next module shipping the same
      // hole. If somebody adds `reports.export` beside `reports.view`
      // and forgets, this fails.
      final missing = <String>[];
      for (final m in kPermCatalog) {
        final ids = [for (final (a, _) in m.actions) a];
        if (!ids.contains('view')) continue;
        for (final a in ids) {
          if (a == 'view') continue;
          final perm = '${m.id}.$a';
          if (permRequires(perm) != '${m.id}.view') missing.add(perm);
        }
      }
      expect(missing, isEmpty,
          reason: 'these can be granted while inert: $missing');
    });

    test('every prerequisite named is a permission that exists', () {
      final real = <String>{
        for (final m in kPermCatalog)
          for (final (a, _) in m.actions) '${m.id}.$a',
      };
      for (final e in kPermRequires.entries) {
        expect(real, contains(e.key), reason: '${e.key} is not real');
        expect(real, contains(e.value), reason: '${e.value} is not real');
      }
    });

    test('no prerequisite chains or loops', () {
      // Every prerequisite is itself a `.view`, which nothing requires.
      // One hop, always — a chain would need the resolver to iterate,
      // and it does not.
      for (final v in kPermRequires.values) {
        expect(permRequires(v), isNull,
            reason: '$v is both a prerequisite and has one');
      }
    });
  });

  group('what it does not do', () {
    test('a view on its own is left exactly as it is', () {
      final saved = withPermPrerequisites(const {'crm.view': true});
      expect(saved.keys.toSet(), {'crm.view'});
    });

    test('an empty map stays empty', () {
      // "Configured to hold nothing" is a real, deliberate state in this
      // system and must not be turned into "holds a view".
      expect(withPermPrerequisites(const {}), isEmpty);
    });

    test('a permission explicitly set false does not pull its '
        'prerequisite in', () {
      final saved =
          withPermPrerequisites(const {'bookings.cancel': false});
      expect(saved['bookings.view'], isNot(isTrue));
    });

    test('it does not reach across modules', () {
      final saved = withPermPrerequisites(const {'invoices.create': true});
      expect(saved['invoices.view'], isTrue);
      expect(saved.containsKey('crm.view'), isFalse);
    });
  });

  test('dependents are the inverse of prerequisites', () {
    // The editor un-ticks these when a view is removed, so the two
    // directions have to agree or the map keeps unusable rights.
    for (final d in permDependents('bookings.view')) {
      expect(permRequires(d), 'bookings.view');
    }
    expect(permDependents('bookings.view'),
        containsAll(['bookings.update', 'bookings.approve',
          'bookings.cancel']));
  });
}
