import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/staff_access_problem.dart';

Stream<Map<String, dynamic>?> _refuse() => Stream.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));

const _doc = {'enabled': true, 'name': 'Sana', 'department': 'sales'};
const _fast = Duration(milliseconds: 1);

void main() {
  test('an enabled staff record opens', () async {
    final s = staffRecordStream('s@x.com',
        open: () => Stream.value(_doc), verifiedNow: () async => true);
    expect((await s.first)?.email, 's@x.com');
  });

  test('refused and the email is not verified: says so, no retries',
      () async {
    var opens = 0;
    final s = staffRecordStream('s@x.com', open: () {
      opens++;
      return _refuse();
    }, verifiedNow: () async => false);
    await expectLater(
        s.first,
        throwsA(isA<StaffAccessError>()
            .having((e) => e.kind, 'kind', 'unverified')));
    expect(opens, 1);
  });

  test('refused on an old token: renewed once, then opens', () async {
    var opens = 0;
    final s = staffRecordStream('s@x.com', open: () {
      opens++;
      return opens == 1 ? _refuse() : Stream.value(_doc);
    }, verifiedNow: () async => true);
    expect((await s.first)?.name, 'Sana');
    expect(opens, 2);
  });

  test('verified and still refused: not a staff member (null)', () async {
    final s = staffRecordStream('s@x.com',
        open: _refuse, verifiedNow: () async => true);
    expect(await s.first, isNull);
  });

  test('no answer at all ends as a timeout, not an endless wait', () async {
    final s = staffRecordStream('s@x.com',
        open: () => StreamController<Map<String, dynamic>?>().stream,
        verifiedNow: () async => true,
        firstAnswer: _fast,
        backoff: _fast);
    await expectLater(
        s.first,
        throwsA(
            isA<StaffAccessError>().having((e) => e.kind, 'kind', 'timeout')));
  });

  test('another failure carries its code', () async {
    final s = staffRecordStream('s@x.com',
        open: () => Stream.error(
            FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')),
        verifiedNow: () async => true,
        backoff: _fast);
    await expectLater(
        s.first,
        throwsA(isA<StaffAccessError>()
            .having((e) => e.detail, 'detail', 'unavailable')));
  });

  testWidgets('unverified screen: send email, check again, sign out',
      (t) async {
    var sent = 0, retried = 0, out = 0;
    await t.pumpWidget(MaterialApp(
        home: StaffAccessProblem(
      error: const StaffAccessError('unverified'),
      email: 's@x.com',
      onRetry: () => retried++,
      sendVerification: () async => sent++,
      onSignOut: () => out++,
    )));
    expect(find.text('This login is not verified yet'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('staff-access-send')));
    await t.pump();
    expect(sent, 1);
    expect(find.textContaining('Email sent to s@x.com'), findsOneWidget);
    await t.tap(find.text('Check again'));
    await t.tap(find.text('Sign out'));
    expect(retried, 1);
    expect(out, 1);
  });

  testWidgets('other failure shows its reason and no send button', (t) async {
    await t.pumpWidget(MaterialApp(
        home: StaffAccessProblem(
      error: const StaffAccessError('other', 'unavailable'),
      email: 's@x.com',
      onRetry: () {},
      onSignOut: () {},
    )));
    expect(find.text('Reason: unavailable'), findsOneWidget);
    expect(find.byKey(const ValueKey('staff-access-send')), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });
}
