import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/dept_scope.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/permissions.dart';

void main() {
  test('who reads every department', () {
    ViewScope scope(Department d, {String role = 'staff'}) => viewScopeOf(
        StaffMember(email: 'a@x.com', name: 'A', department: d, role: role))!;
    expect(viewScopeOf(null), isNull);
    expect(scope(Department.superAdmin).all, isTrue);
    expect(scope(Department.accounts).all, isTrue);
    expect(scope(Department.umrah, role: StaffRole.systemAdmin.id).all, isTrue);
    expect(scope(Department.umrah).all, isFalse);
    expect(scope(Department.sales).all, isFalse);
    // The two desks that serve everyone's travellers read every BOOKING,
    // and nothing else.
    expect(readsEveryBooking(scope(Department.hotels)), isTrue);
    expect(readsEveryBooking(scope(Department.transport)), isTrue);
    expect(scope(Department.hotels).all, isFalse);
    expect(readsEveryBooking(scope(Department.umrah)), isFalse);
  });

  test('joined lists wait for every part, drop duplicates and sort',
      () async {
    final a = StreamController<List<int>>(), b = StreamController<List<int>>();
    final seen = <List<int>>[];
    final sub = joinLive<int>([a.stream, b.stream],
            id: (n) => '$n', sort: (x, y) => y.compareTo(x))
        .listen(seen.add);
    a.add([1, 3]);
    await Future<void>.delayed(Duration.zero);
    expect(seen, isEmpty);
    b.add([3, 2]);
    await Future<void>.delayed(Duration.zero);
    expect(seen.last, [3, 2, 1]);
    a.add([5]);
    await Future<void>.delayed(Duration.zero);
    expect(seen.last, [5, 3, 2]);
    await sub.cancel();
  });

  test('a missing index falls back to the plain question, once', () async {
    final first = StreamController<List<int>>();
    final second = StreamController<List<int>>();
    var asked = 0;
    final seen = <List<int>>[];
    final errors = <Object>[];
    final sub = orElseLive<List<int>>(first.stream, () {
      asked++;
      return second.stream;
    }).listen(seen.add, onError: errors.add);
    first.addError(StateError('failed-precondition'));
    await Future<void>.delayed(Duration.zero);
    second.add([1, 2]);
    await Future<void>.delayed(Duration.zero);
    expect(asked, 1);
    expect(seen.last, [1, 2]);
    expect(errors, isEmpty);
    second.addError(StateError('permission-denied'));
    await Future<void>.delayed(Duration.zero);
    expect(errors, hasLength(1), reason: 'the fallback failing is reported');
    await sub.cancel();
  });

  test('an answered stream is never swapped for the fallback', () async {
    final first = StreamController<List<int>>();
    var asked = 0;
    final seen = <List<int>>[];
    final errors = <Object>[];
    final sub = orElseLive<List<int>>(first.stream, () {
      asked++;
      return const Stream.empty();
    }).listen(seen.add, onError: errors.add);
    first.add([7]);
    await Future<void>.delayed(Duration.zero);
    first.addError(StateError('unavailable'));
    await Future<void>.delayed(Duration.zero);
    expect(seen.last, [7]);
    expect(asked, 0);
    expect(errors, hasLength(1));
    await sub.cancel();
  });

  test('an activity entry carries its day', () {
    final m = ActivityEntry(
            byEmail: 'a@x.com',
            dept: 'umrah',
            action: 'x',
            summary: 's',
            at: DateTime.utc(2026, 12, 12, 23, 30))
        .toMap();
    expect(m['day'], '2026-12-12');
    expect(activityDay(DateTime.utc(2026, 12, 12, 23, 30)), '2026-12-12');
  });
}
