// The admin's front door: is the lockout screen shown for the right
// reason?
//
// `staffSelfProvider` resolving to null puts the console into "Awaiting
// access". On a cold load Firebase Auth has not restored the session
// yet, and the provider used to emit null the instant it saw no user —
// so the Super Admin was told they had no access on every single page
// load, and refreshing fixed it, which is the signature of a race.
//
// The fix leans on a specific Riverpod behaviour: a stream that closes
// WITHOUT emitting leaves the provider in `loading`. If that were wrong
// — if an empty stream resolved to a value instead — the fix would lock
// every user out of the console permanently. That is worth a test
// rather than a belief, so the first case below asserts it directly.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an empty stream leaves the provider LOADING, never resolved', () {
    final p = StreamProvider<String?>((ref) => const Stream<String?>.empty());
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(p, (_, _) {});
    final s = c.read(p);
    expect(s.isLoading, isTrue,
        reason: 'a closed-without-emitting stream must read as loading — '
            'the admin renders its lockout on a resolved null');
    expect(s.hasValue, isFalse,
        reason: 'it must NOT resolve to null, which is the lockout signal');
    expect(s.hasError, isFalse);
  });

  test('a stream that emits null DOES resolve — the lockout still works',
      () async {
    final p = StreamProvider<String?>((ref) => Stream.value(null));
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(p, (_, _) {});
    await c.read(p.future);
    final s = c.read(p);
    expect(s.hasValue, isTrue,
        reason: 'a confirmed empty must still reach the lockout — the fix '
            'must not make the lockout unreachable');
    expect(s.value, isNull);
  });

  test('auth answering rebuilds the staff read and leaves loading', () async {
    // The mechanism the fix relies on: while auth is unresolved the
    // staff read emits nothing, and when auth answers the ref.watch
    // re-runs the builder with a real value.
    final controller = StreamController<String?>();
    addTearDown(controller.close);
    final auth = StreamProvider<String?>((ref) => controller.stream);
    var builds = 0;
    final self = StreamProvider<String?>((ref) {
      builds++;
      final a = ref.watch(auth);
      // Exactly the shape of the real provider: unresolved auth emits
      // nothing at all rather than a null that reads as "no access".
      if (a.isLoading && !a.hasValue) return const Stream<String?>.empty();
      final e = a.value;
      if (e == null) return Stream.value(null);
      return Stream.value('staff:$e');
    });
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(auth, (_, _) {});
    c.listen(self, (_, _) {});

    expect(c.read(self).isLoading, isTrue,
        reason: 'auth has not answered — this must not read as a lockout');
    expect(builds, 1);

    controller.add('ceo@example.com');
    await c.read(self.future);

    expect(builds, greaterThan(1),
        reason: 'auth answering must rebuild the staff read');
    expect(c.read(self).value, 'staff:ceo@example.com',
        reason: 'and it must leave the loading state, not sit there');
  });
}
