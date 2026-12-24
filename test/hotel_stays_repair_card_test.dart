// Settings, the owner's login only: the one-time repair of older hotel
// bookings (D17). A check lists what would change and writes nothing; the
// button sends the invoices in groups of fifty and says how far it is.
//
// The owner address is read from kSuperAdminEmails at run time and is
// never written out here.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/hotel_stays_repair_card.dart';

final _check = find.byKey(const ValueKey('hotel-stays-check'));
final _apply = find.byKey(const ValueKey('hotel-stays-apply'));

/// The server's answer to a check (functions/stay-repair.js, planOldStays)
/// for [bookings] bookings.
Map<String, dynamic> _answer({
  int bookings = 212,
  int unmarked = 9,
  int show = 41,
  int cancel = 7,
  int flag = 3,
  int left = 18,
}) {
  Map<String, dynamic> list(int count, Map<String, dynamic> row) => {
        'count': count,
        'rows': [if (count > 0) row],
      };
  Map<String, dynamic> row(String what) => {
        'invoice': 'MF-INV-260901-100011',
        'booking': 'MF-BKG-260901-100011',
        'name': 'Adeel Sample',
        'hotel': 'Sample Towers',
        'checkIn': '2027-01-10',
        'checkOut': '2027-01-15',
        'what': what,
      };
  return {
    'ok': true,
    'read': {'invoices': 612, 'bookings': 540},
    'show': list(show, row('new on the board')),
    'cancel': list(cancel, row('taken off the invoice')),
    'flag': list(flag, row('the invoice says rooms 3')),
    'left': list(left, {
      'invoice': 'MF-INV-260801-100022',
      'booking': '',
      'name': 'Sana Sample',
      'why': 'August test number',
    }),
    'bookings': bookings,
    'made': 4,
    'unmarked': unmarked,
    'todo': [for (var i = 0; i < bookings; i++) 'MF-INV-260901-$i'],
  };
}

typedef _Calls = ({List<List<String>> applied, List<int> checks});

Future<_Calls> _pump(
  WidgetTester t, {
  Department dept = Department.superAdmin,
  String? email,
  Map<String, dynamic>? answer,
  Object? checkError,
  Future<StayRepairDone> Function(int call, List<String> numbers)? apply,
  double width = 1200,
}) async {
  final calls = (applied: <List<String>>[], checks: <int>[]);
  t.view.physicalSize = Size(width, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(StaffMember(
          email: email ?? kSuperAdminEmails.first,
          name: 'Owner',
          department: dept))),
      stayRepairApiProvider.overrideWithValue((
        check: () async {
          calls.checks.add(1);
          if (checkError != null) throw checkError;
          return StayRepairPlan.fromMap(answer ?? _answer());
        },
        apply: (numbers) async {
          calls.applied.add(numbers);
          return apply == null
              ? (changed: numbers.length, failed: 0, stopped: false)
              : await apply(calls.applied.length, numbers);
        },
      )),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: const Scaffold(
          body: SingleChildScrollView(child: HotelStaysRepairCard())),
    ),
  ));
  await t.pumpAndSettle();
  return calls;
}

void main() {
  // The same test as the CEO door and the Board (isOwnerLogin): the server
  // takes the owner's addresses only, so nobody else is shown a card whose
  // every press it would refuse. Every other test here is the owner's.
  for (final (name, dept, email) in [
    ('another department', Department.accounts, null),
    (
      'a Super Admin record with another address',
      Department.superAdmin,
      'ali.raza@example.test'
    ),
  ]) {
    testWidgets('only the owner has the card: not $name', (t) async {
      await _pump(t, dept: dept, email: email);
      expect(_check, findsNothing);
      expect(
          find.text('Older bookings for Hotel check-ins and Transport '
              'dispatch'),
          findsNothing);
    });
  }

  testWidgets('refused by the server as not the owner\'s login: it says '
      'whose login can, not to check the connection', (t) async {
    await _pump(t, checkError: const StayRepairRefused(403));
    await t.tap(_check);
    await t.pumpAndSettle();
    expect(find.text('Only the owner\'s login can run this check.'),
        findsOneWidget);
    expect(find.textContaining('Check your connection'), findsNothing);
    expect(_apply, findsNothing);
  });

  testWidgets('the same when putting right is refused', (t) async {
    await _pump(t,
        apply: (call, numbers) async => throw const StayRepairRefused(403));
    await t.tap(_check);
    await t.pumpAndSettle();
    await t.tap(_apply);
    await t.pumpAndSettle();
    expect(find.text('Only the owner\'s login can put bookings right.'),
        findsOneWidget);
    expect(find.textContaining('Some bookings may not have been written'),
        findsNothing);
    expect(_apply, findsNothing);
  });

  testWidgets('any other refusal keeps the general words', (t) async {
    await _pump(t, checkError: const StayRepairRefused(500));
    await t.tap(_check);
    await t.pumpAndSettle();
    expect(
        find.text('Could not read the bookings. Check your connection and '
            'try again.'),
        findsOneWidget);
  });

  testWidgets('Check lists what would change and writes nothing', (t) async {
    final calls = await _pump(t);
    expect(
        find.text('Invoices saved before this update may have hotel stays '
            'and transfers that the two boards do not show, or show with old '
            'dates. Check lists them; nothing is written until you ask. Only '
            'bookings are written. Invoices, payments, the ledger and the '
            'desk\'s marks on the boards are never touched. August test '
            'numbers (MF-BKG-2608…) and anything marked TEST are left '
            'alone.'),
        findsOneWidget);
    expect(find.text('Older bookings for Hotel check-ins and Transport '
        'dispatch'), findsOneWidget);
    expect(_apply, findsNothing);
    await t.tap(_check);
    await t.pumpAndSettle();
    expect(calls.checks, hasLength(1));
    expect(calls.applied, isEmpty);
    for (final words in [
      'Put 212 bookings right',
      '41 services will appear or get what is missing',
      '7 services will be cancelled, because their invoice no longer has '
          'them',
      '3 services will only be flagged, because somebody has worked on them',
      '18 left alone',
      'MF-INV-260901-100011 · Adeel Sample · Sample Towers  ›  10 Jan 2027 '
          'to 15 Jan 2027 (new on the board)',
      'MF-INV-260901-100011 · Adeel Sample · Sample Towers  ›  10 Jan 2027 '
          'to 15 Jan 2027 (the invoice says rooms 3)',
      'MF-INV-260801-100022 · Sana Sample  ›  August test number',
      'and 40 more',
      'This read 612 invoices and 540 bookings. 9 hotel stays began in the '
          'last 15 days. Hotel check-ins will ask for their mark, because '
          'nobody could mark them before.',
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
  });

  testWidgets('a transfer says its way and its day, or that it has none',
      (t) async {
    StayRepairRow row(String day, String what) => StayRepairRow.fromMap({
          'invoice': 'MF-INV-260901-100011',
          'booking': 'MF-BKG-260901-100011',
          'name': 'Adeel Sample',
          'hotel': 'Jeddah Airport › Makkah hotel',
          'checkIn': day,
          'checkOut': '',
          'what': what,
        });
    expect(
        row('2027-01-10', 'gets its day').words,
        'MF-INV-260901-100011 · Adeel Sample · Jeddah Airport › Makkah hotel'
        '  ›  10 Jan 2027 (gets its day)');
    expect(
        row('', 'new, without a day').words,
        'MF-INV-260901-100011 · Adeel Sample · Jeddah Airport › Makkah hotel'
        '  ›  new, without a day');
  });

  testWidgets('one booking, one service: said in the singular', (t) async {
    await _pump(t,
        answer: _answer(
            bookings: 1, unmarked: 1, show: 1, cancel: 1, flag: 1, left: 0));
    await t.tap(_check);
    await t.pumpAndSettle();
    for (final words in [
      'Put 1 booking right',
      '1 service will appear or get what is missing',
      '1 service will be cancelled, because its invoice no longer has it',
      '1 service will only be flagged, because somebody has worked on it',
      'This read 612 invoices and 540 bookings. 1 hotel stay began in the '
          'last 15 days. Hotel check-ins will ask for its mark, because '
          'nobody could mark it before.',
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
    expect(find.textContaining('left alone'), findsOneWidget,
        reason: 'only the card\'s own sentence');
  });

  testWidgets('212 bookings go in five groups, with the progress on the '
      'button, and the total at the end', (t) async {
    final gates = <Completer<StayRepairDone>>[];
    final calls = await _pump(t, apply: (_, numbers) {
      gates.add(Completer());
      return gates.last.future;
    });
    await t.tap(_check);
    await t.pumpAndSettle();
    await t.tap(_apply);
    await t.pump();
    expect(find.text('Done 0 of 212…'), findsOneWidget);
    // Nothing can be pressed twice meanwhile.
    expect(t.widget<ButtonStyleButton>(_apply).onPressed, isNull);
    expect(t.widget<ButtonStyleButton>(_check).onPressed, isNull);
    for (final (i, words) in [
      'Done 50 of 212…',
      'Done 100 of 212…',
      'Done 150 of 212…',
      'Done 200 of 212…',
    ].indexed) {
      gates[i].complete((changed: 50, failed: 0, stopped: false));
      await t.pump();
      await t.pump();
      expect(find.text(words), findsOneWidget);
    }
    gates[4].complete((changed: 12, failed: 0, stopped: false));
    await t.pumpAndSettle();
    expect([for (final c in calls.applied) c.length], [50, 50, 50, 50, 12]);
    expect({for (final c in calls.applied) ...c}, hasLength(212),
        reason: 'every invoice once');
    expect(find.text('212 bookings put right.'), findsOneWidget);
    expect(_apply, findsNothing);
    expect(find.textContaining('may not have been written'), findsNothing);
  });

  testWidgets('nothing to do says so', (t) async {
    await _pump(t,
        answer: _answer(
            bookings: 0, unmarked: 0, show: 0, cancel: 0, flag: 0, left: 0));
    await t.tap(_check);
    await t.pumpAndSettle();
    expect(
        find.text('Every hotel stay and transfer on an invoice is on its '
            'board.'),
        findsOneWidget);
    expect(find.text('This read 612 invoices and 540 bookings.'),
        findsOneWidget);
    expect(_apply, findsNothing);
  });

  testWidgets('one that could not be written, or a call that broke, says '
      'to check again', (t) async {
    await _pump(t, apply: (call, numbers) async {
      if (call == 2) throw Exception('lost');
      return (changed: 49, failed: 1, stopped: false);
    });
    await t.tap(_check);
    await t.pumpAndSettle();
    await t.tap(_apply);
    await t.pumpAndSettle();
    expect(find.text('49 bookings put right.'), findsOneWidget);
    expect(
        find.text('Some bookings may not have been written. Press Check again '
            'to see what is left.'),
        findsOneWidget);
    expect(_apply, findsNothing, reason: 'the old list is not what is left');
    expect(t.widget<ButtonStyleButton>(_check).onPressed, isNotNull);
  });

  testWidgets('the allowance used up: it stops and says how far it got',
      (t) async {
    final calls = await _pump(t, apply: (call, numbers) async =>
        (changed: call == 1 ? 50 : 20, failed: 0, stopped: call == 2));
    await t.tap(_check);
    await t.pumpAndSettle();
    await t.tap(_apply);
    await t.pumpAndSettle();
    expect(calls.applied, hasLength(2), reason: 'the rest is not tried');
    expect(
        find.text('70 bookings put right. The database\'s allowance for today '
            'is used up, so the rest was not tried. Press Check again '
            'tomorrow.'),
        findsOneWidget);
  });

  testWidgets('a check that failed', (t) async {
    await _pump(t, checkError: Exception('offline'));
    await t.tap(_check);
    await t.pumpAndSettle();
    expect(
        find.text('Could not read the bookings. Check your connection and '
            'try again.'),
        findsOneWidget);
    expect(_apply, findsNothing);
  });

  testWidgets('leaving Settings while it runs breaks nothing, and the rest '
      'is still sent', (t) async {
    final first = Completer<StayRepairDone>();
    final calls = await _pump(t,
        answer: _answer(bookings: 60),
        apply: (call, numbers) async => call == 1
            ? first.future
            : (changed: numbers.length, failed: 0, stopped: false));
    await t.tap(_check);
    await t.pumpAndSettle();
    await t.tap(_apply);
    await t.pump();
    await t.pumpWidget(const SizedBox.shrink());
    first.complete((changed: 50, failed: 0, stopped: false));
    await t.pump();
    await t.pump();
    expect([for (final c in calls.applied) c.length], [50, 10]);
    expect(t.takeException(), isNull);
  });

  testWidgets('on a phone: nothing past the edge, buttons 44 high', (t) async {
    await _pump(t, width: 390);
    await t.tap(_check);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getSize(_check).height, greaterThanOrEqualTo(44));
    expect(t.getSize(_apply).height, greaterThanOrEqualTo(44));
    expect(t.getRect(_apply).right, lessThanOrEqualTo(390));
  });

  test('an answer of an odd shape reads as nothing to do', () {
    final p = StayRepairPlan.fromMap(const {
      'show': 'x', 'todo': 7, 'read': null, 'bookings': '3',
      'left': {'count': 1, 'rows': ['x']},
    });
    expect(p.todo, isEmpty);
    expect(p.show.count, 0);
    expect(p.bookings, 0);
    expect(p.left.rows, isEmpty);
  });
}
