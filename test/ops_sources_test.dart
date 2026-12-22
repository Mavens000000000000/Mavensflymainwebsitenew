// Where the boards' bookings come from and what each login sees (design
// 3.10, C3, C4, C11): one range key for today, tomorrow and every later
// day of both boards; the window and the range merged by number with
// the fresher copy winning; the previous range kept on screen while a
// new one loads; each desk sees its own board in full.
//
// The owner address is read from kSuperAdminEmails at run time and is
// never written or printed here.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/stay_list_logic.dart';

import 'support/ops_sample_days.dart';

ConfirmedBooking _b(
  String number, {
  String dept = 'sales',
  String assignedTo = '',
  String customer = 'Ayesha Khan',
  DateTime? updatedAt,
  Map<String, dynamic> ops = const {},
}) =>
    ConfirmedBooking(
      number: number,
      dept: dept,
      assignedTo: assignedTo,
      customerName: customer,
      updatedAt: updatedAt,
      ops: ops,
    );

List<String> _numbers(Iterable<ConfirmedBooking> bs) =>
    [for (final b in bs) b.number];

/// Lets the providers' streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// One booking of each kind of owner: every department the boards care
/// about, and one umrah booking assigned to the sales editor.
final _all = [
  _b('MF-BKG-261208-123450', dept: 'sales'),
  _b('MF-BKG-261208-123451', dept: 'umrah'),
  _b('MF-BKG-261208-123452', dept: 'transport'),
  _b('MF-BKG-261208-123453', dept: 'hotels'),
  _b('MF-BKG-261208-123454', dept: 'umrah', assignedTo: opsEditor.email),
];

void main() {
  group('rangeKey (C4)', () {
    test('today, tomorrow and a later day of either board share one key, '
        'all day long and across both midnights', () {
      // Every 10 minutes of 8 Dec UTC: before and after Pakistan
      // midnight (19:00 UTC) and Saudi midnight (21:00 UTC).
      for (var m = 0; m < 24 * 60; m += 10) {
        final now = DateTime.utc(2026, 12, 8).add(Duration(minutes: m));
        final pk = pakistanToday(now);
        final sa = saudiToday(now);
        final shared = rangeKey(pk, pk);
        expect(shared, pk.addDays(-1 - kOpsRangeLookbackDays).iso);
        for (final day in [
          sa, sa.addDays(1), sa.addDays(10), // the Transport board
          pk, pk.addDays(1), pk.addDays(30), // the Hotel board
        ]) {
          expect(rangeKey(day, pk), shared, reason: '$now ${day.iso}');
        }
      }
    });

    test('after Pakistan midnight and before Saudi midnight the two '
        'boards show different todays and still share the key', () {
      final now = DateTime.utc(2026, 12, 8, 20);
      final pk = pakistanToday(now);
      final sa = saudiToday(now);
      expect(pk.iso, '2026-12-09');
      expect(sa.iso, '2026-12-08');
      expect(rangeKey(sa, pk), '2026-11-23');
      expect(rangeKey(pk, pk), '2026-11-23');
    });

    test('a past day opens its own key', () {
      final pk = OpsDay.tryParse('2026-12-08')!;
      final shared = rangeKey(pk, pk);
      expect(shared, '2026-11-22');
      expect(rangeKey(pk.addDays(-2), pk), '2026-11-21');
      expect(rangeKey(pk.addDays(-30), pk), '2026-10-24');
      expect(rangeKey(pk.addDays(-2), pk), isNot(shared));
    });

    test('rangeLowerBoundIso is 00:00 Pakistan time of the key\'s day', () {
      expect(rangeLowerBoundIso('2026-11-23'), '2026-11-22T19:00:00.000Z');
      expect(rangeLowerBoundIso('2027-01-01'), '2026-12-31T19:00:00.000Z');
      // A key that is not a date reads everything rather than throwing.
      expect(rangeLowerBoundIso('not a day'), '1970-01-01T00:00:00.000Z');
    });

    test('a key with two days ends with the second one, both days whole '
        '(D17)', () {
      const key = '2026-10-17|2027-01-29';
      expect(rangeLowerBoundIso(key), rangeLowerBoundIso('2026-10-17'));
      expect(rangeUpperBoundIso(key), '2027-01-29T19:00:00.000Z');
      // The board's own key has no end, and neither has a broken one.
      expect(rangeUpperBoundIso('2026-10-17'), isNull);
      expect(rangeUpperBoundIso('2026-10-17|soon'), isNull);
    });
  });

  group('mergeBookingSources (C3)', () {
    final ten = DateTime.utc(2026, 12, 8, 10);
    final nine = DateTime.utc(2026, 12, 8, 9);

    test('window only and range only', () {
      final w = _b('MF-BKG-261208-123451');
      final r = _b('MF-BKG-261208-123452');
      expect(_numbers(mergeBookingSources([w], const [])), [w.number]);
      expect(_numbers(mergeBookingSources(const [], [r])), [r.number]);
      expect(mergeBookingSources(const [], const []), isEmpty);
    });

    test('one list by number, sorted', () {
      final out = mergeBookingSources([
        _b('MF-BKG-261208-123453'),
        _b('MF-BKG-261208-123450'),
      ], [
        _b('MF-BKG-261208-123452'),
        _b('MF-BKG-261208-123450'),
      ]);
      expect(_numbers(out), [
        'MF-BKG-261208-123450',
        'MF-BKG-261208-123452',
        'MF-BKG-261208-123453',
      ]);
    });

    test('the newer updatedAt wins, from either side', () {
      const n = 'MF-BKG-261208-123450';
      final out1 = mergeBookingSources(
          [_b(n, customer: 'window', updatedAt: ten)],
          [_b(n, customer: 'range', updatedAt: nine)]);
      expect(out1.single.customerName, 'window');
      final out2 = mergeBookingSources(
          [_b(n, customer: 'window', updatedAt: nine)],
          [_b(n, customer: 'range', updatedAt: ten)]);
      expect(out2.single.customerName, 'range');
    });

    test('equal updatedAt: the fresher board state wins', () {
      // A board press does not move updatedAt.
      const n = 'MF-BKG-261208-123450';
      final pressed = {
        'c1': {
          'status': 'onTheWay',
          'statusAt': '2026-12-08T10:30:00.000Z',
          'history': [
            {'action': 'markOnTheWay', 'to': 'onTheWay', 'at': '2026-12-08T10:30:00.000Z'},
          ],
        },
      };
      final out1 = mergeBookingSources(
          [_b(n, customer: 'window', updatedAt: ten, ops: pressed)],
          [_b(n, customer: 'range', updatedAt: ten)]);
      expect(out1.single.customerName, 'window');
      // A note counts as well.
      final noted = {
        'c1': {
          'notes': [
            {'text': 'Flight delayed', 'at': '2026-12-08T10:40:00.000Z'},
          ],
        },
      };
      final out2 = mergeBookingSources(
          [_b(n, customer: 'window', updatedAt: ten, ops: pressed)],
          [_b(n, customer: 'range', updatedAt: ten, ops: noted)]);
      expect(out2.single.customerName, 'range');
    });

    test('an exact tie goes to the range', () {
      const n = 'MF-BKG-261208-123450';
      expect(
          mergeBookingSources([_b(n, customer: 'window', updatedAt: ten)],
                  [_b(n, customer: 'range', updatedAt: ten)])
              .single
              .customerName,
          'range');
      // Neither side stamped at all is a tie too.
      expect(
          mergeBookingSources([_b(n, customer: 'window')],
                  [_b(n, customer: 'range')])
              .single
              .customerName,
          'range');
    });

    test('unparseable stamps are ignored', () {
      const n = 'MF-BKG-261208-123450';
      final junk = {
        'c1': {'statusAt': 'yesterday', 'history': 'x', 'notes': [3]},
      };
      expect(opsFreshness(_b(n, updatedAt: nine, ops: junk)), nine);
      expect(opsFreshness(_b(n, ops: junk)), isNull);
      final out = mergeBookingSources(
          [_b(n, customer: 'window', updatedAt: ten)],
          [_b(n, customer: 'range', updatedAt: nine, ops: junk)]);
      expect(out.single.customerName, 'window');
    });
  });

  group('Who sees what (C11, L12)', () {
    test('seesAllBookings: an owner department, a System Admin and '
        'Accounts', () {
      expect(seesAllBookings(opsOwner), isTrue);
      expect(seesAllBookings(superDeptNotOwner), isTrue);
      expect(seesAllBookings(opsSystemAdmin), isTrue);
      expect(seesAllBookings(opsAccounts), isTrue);
      expect(seesAllBookings(opsEditor), isFalse);
      expect(seesAllBookings(opsViewer), isFalse);
      expect(seesAllBookings(transportDesk), isFalse);
      expect(seesAllBookings(hotelsDesk), isFalse);
      expect(seesAllBookings(null), isFalse);
    });

    test('isOwnerLogin needs the department AND an owner address', () {
      expect(isOwnerLogin(opsOwner), isTrue);
      // The department alone is not an owner.
      expect(isOwnerLogin(superDeptNotOwner), isFalse);
      // Nor is the address alone (the value is never printed).
      final addressOnly = StaffMember(
        email: kSuperAdminEmails.first,
        name: 'Somebody Else',
        department: Department.sales,
      );
      expect(isOwnerLogin(addressOnly), isFalse,
          reason: 'an owner address in another department');
      expect(isOwnerLogin(opsSystemAdmin), isFalse);
      expect(isOwnerLogin(opsAccounts), isFalse);
      expect(isOwnerLogin(null), isFalse);
    });

    test('a desk sees its own board in full and is scoped on the other', () {
      expect(
          _numbers(opsVisibleBookings(_all, transportDesk,
              desk: Department.transport)),
          _numbers(_all));
      expect(
          _numbers(
              opsVisibleBookings(_all, transportDesk, desk: Department.hotels)),
          ['MF-BKG-261208-123452']);
      expect(
          _numbers(
              opsVisibleBookings(_all, hotelsDesk, desk: Department.hotels)),
          _numbers(_all));
      expect(
          _numbers(opsVisibleBookings(_all, hotelsDesk,
              desk: Department.transport)),
          ['MF-BKG-261208-123453']);
    });

    test('a Sales login is scoped on both boards, exactly as the CRM', () {
      for (final desk in [Department.transport, Department.hotels]) {
        final seen = opsVisibleBookings(_all, opsEditor, desk: desk);
        expect(_numbers(seen),
            ['MF-BKG-261208-123450', 'MF-BKG-261208-123454']);
        expect(_numbers(seen), _numbers(visibleBookings(_all, opsEditor, salesOwnOnly: false)));
      }
    });

    test('an owner, a System Admin and Accounts see everything on both '
        'boards; nobody signed in sees nothing', () {
      for (final me in [opsOwner, superDeptNotOwner, opsSystemAdmin, opsAccounts]) {
        for (final desk in [Department.transport, Department.hotels]) {
          expect(_numbers(opsVisibleBookings(_all, me, desk: desk)),
              _numbers(_all),
              reason: '${me.name} on ${desk.id}');
        }
      }
      expect(opsVisibleBookings(_all, null, desk: Department.transport),
          isEmpty);
    });
  });

  group('opsBookingsProvider', () {
    late Map<String, StreamController<OpsRangeResult>> ranges;

    StreamController<OpsRangeResult> range(String key) =>
        ranges.putIfAbsent(key, StreamController<OpsRangeResult>.broadcast);

    /// The providers a board reads, with the range listener replaced by
    /// one controller per key that records each result as the real one
    /// does.
    ProviderContainer container(StaffMember? me,
        {List<ConfirmedBooking>? window}) {
      final c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          confirmedBookingsProvider
              .overrideWith((ref) => Stream.value(window ?? _all)),
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          opsRangeBookingsProvider.overrideWith((ref, key) =>
              range(key).stream.map((r) {
                ref.read(lastOpsRangeProvider.notifier).record(r);
                return r;
              })),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() => ranges = {});
    tearDown(() async {
      for (final r in ranges.values) {
        await r.close();
      }
    });

    test('loading until the range answers, then the merged bookings with '
        'rangeFull and rangeLastEnd', () async {
      final c = container(opsEditor, window: [_all.first]);
      final p = opsBookingsProvider(('2026-11-23', Department.transport));
      c.listen(p, (_, _) {});
      await _settle();
      expect(c.read(p).isLoading, isTrue);

      final lastEnd = DateTime.utc(2027, 2, 14, 21);
      range('2026-11-23').add(OpsRangeResult(
          [_all[1], _all[4]], full: true, lastEnd: lastEnd));
      await _settle();
      final v = c.read(p).value!;
      expect(_numbers(v.all), [
        'MF-BKG-261208-123450',
        'MF-BKG-261208-123451',
        'MF-BKG-261208-123454',
      ]);
      // Scoped as the CRM: the sales booking and the one assigned to me.
      expect(_numbers(v.bookings),
          ['MF-BKG-261208-123450', 'MF-BKG-261208-123454']);
      expect(v.rangeFull, isTrue);
      expect(v.rangeLastEnd, lastEnd);
      expect(v.rangeError, isNull);
      expect(v.scoped, isTrue);
    });

    test('a new key keeps the previous range on screen while it loads, '
        'never loading once loaded', () async {
      final c = container(opsEditor, window: const []);
      final today = opsBookingsProvider(('2026-11-23', Department.transport));
      c.listen(today, (_, _) {});
      await _settle();
      range('2026-11-23').add(OpsRangeResult([_all.first],
          full: true, lastEnd: DateTime.utc(2027, 1, 9)));
      await _settle();
      expect(_numbers(c.read(today).value!.all), ['MF-BKG-261208-123450']);

      // The operator picks a day in the past: another key.
      final past = opsBookingsProvider(('2026-11-01', Department.transport));
      final states = <AsyncValue<OpsBookings>>[];
      c.listen(past, (_, next) => states.add(next), fireImmediately: true);
      await _settle();
      expect(states, isNotEmpty);
      expect(states.any((s) => s.isLoading), isFalse);
      final kept = c.read(past).value!;
      expect(_numbers(kept.all), ['MF-BKG-261208-123450']);
      expect(kept.rangeFull, isTrue);
      expect(kept.rangeLastEnd, DateTime.utc(2027, 1, 9));

      range('2026-11-01').add(OpsRangeResult([_all[4]]));
      await _settle();
      final loaded = c.read(past).value!;
      expect(_numbers(loaded.all), ['MF-BKG-261208-123454']);
      expect(loaded.rangeFull, isFalse);
      expect(loaded.rangeLastEnd, isNull);
      expect(states.any((s) => s.isLoading), isFalse);
    });

    test('the List is told when the stays it shows are not its own dates\' '
        'yet (D17)', () async {
      final c = container(opsEditor, window: const []);
      final board = opsBookingsProvider(('2026-11-23', Department.hotels));
      c.listen(board, (_, _) {});
      await _settle();
      range('2026-11-23').add(OpsRangeResult([_all.first]));
      await _settle();
      expect(c.read(board).value!.rangeLoading, isFalse);

      const older = '2026-08-17|2026-11-30';
      final list = opsBookingsProvider((older, Department.hotels));
      c.listen(list, (_, _) {});
      await _settle();
      expect(c.read(list).value!.rangeLoading, isTrue);
      expect(c.read(board).value!.rangeLoading, isFalse);

      range(older).add(const OpsRangeResult([]));
      await _settle();
      expect(c.read(list).value!.rangeLoading, isFalse);
      expect(c.read(list).value!.all, isEmpty);
      // The board still has its own bookings.
      expect(_numbers(c.read(board).value!.all), ['MF-BKG-261208-123450']);
    });

    test('a failed range shows the window alone and says so', () async {
      final c = container(opsEditor, window: [_all.first]);
      final p = opsBookingsProvider(('2026-11-23', Department.transport));
      c.listen(p, (_, _) {});
      await _settle();
      range('2026-11-23').addError(StateError('permission-denied'));
      await _settle();
      final v = c.read(p).value!;
      expect(_numbers(v.all), ['MF-BKG-261208-123450']);
      expect(v.rangeError, isA<StateError>());
      expect(v.rangeFull, isFalse);
    });

    test('scoped follows C11: false for the desk on its own board and for '
        'the logins that see everything', () async {
      final cases = <(StaffMember, Department, bool)>[
        (transportDesk, Department.transport, false),
        (transportDesk, Department.hotels, true),
        (hotelsDesk, Department.hotels, false),
        (hotelsDesk, Department.transport, true),
        (opsEditor, Department.transport, true),
        (opsEditor, Department.hotels, true),
        (opsViewer, Department.hotels, true),
        (opsOwner, Department.transport, false),
        (superDeptNotOwner, Department.hotels, false),
        (opsSystemAdmin, Department.transport, false),
        (opsAccounts, Department.hotels, false),
      ];
      for (final (i, (me, desk, scoped)) in cases.indexed) {
        // One key per case, so no other container hears this range.
        final key = 'case-$i';
        final c = container(me);
        final p = opsBookingsProvider((key, desk));
        c.listen(p, (_, _) {});
        await _settle();
        range(key).add(const OpsRangeResult([]));
        await _settle();
        final v = c.read(p).value!;
        expect(v.scoped, scoped, reason: '${me.name} on ${desk.id}');
        expect(_numbers(v.bookings),
            _numbers(opsVisibleBookings(_all, me, desk: desk)),
            reason: '${me.name} on ${desk.id}');
        expect(_numbers(v.all), _numbers(_all));
      }
    });
  });

  group('Without Firebase (tests, a console that never connected)', () {
    test('the providers give empty lists, never an exception', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final p = opsBookingsProvider(('2026-11-23', Department.transport));
      c.listen(p, (_, _) {});
      c.listen(transportDriversProvider, (_, _) {});
      final first = c.read(p);
      expect(first.hasError, isFalse);
      await _settle();
      final v = c.read(p).value!;
      expect(v.bookings, isEmpty);
      expect(v.all, isEmpty);
      expect(v.rangeFull, isFalse);
      expect(c.read(transportDriversProvider).value, isEmpty);
      // The real range listener records what it delivered.
      expect(c.read(lastOpsRangeProvider)?.bookings, isEmpty);
      expect(c.read(opsClockProvider)().isUtc, isTrue);
    });
  });

  test('the List\'s older dates are never what a board shows while its own '
      'days load', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(opsRangeBookingsProvider('2026-08-17|2026-11-30'), (_, _) {});
    await _settle();
    expect(c.read(lastOpsRangeProvider), isNull);
    c.listen(opsRangeBookingsProvider('2026-11-22'), (_, _) {});
    await _settle();
    expect(c.read(lastOpsRangeProvider), isNotNull);
  });

  group('The Hotel board\'s three views (D17)', () {
    test('it opens on the Board, and the List on Upcoming check-ins', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(hotelViewProvider), HotelView.board);
      expect(c.read(hotelListQueryProvider), const StayQuery());
    });
    test('both are kept for the session', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      // Nothing listens: a screen that was left keeps its choice.
      c.read(hotelViewProvider.notifier).show(HotelView.list);
      const q = StayQuery(view: StayListView.inHouse, hotel: 'Sample Towers');
      c.read(hotelListQueryProvider.notifier).show(q);
      expect(c.read(hotelViewProvider), HotelView.list);
      expect(c.read(hotelListQueryProvider), q);
      expect(c.read(transportViewProvider), TransportView.board);
    });
  });

  group('The day buttons', () {
    test('pick maps today and tomorrow to their buttons', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final today = OpsDay.tryParse('2026-12-08')!;
      final n = c.read(transportDayProvider.notifier);
      expect(c.read(transportDayProvider), const OpsDayPick.today());

      n.pick(today.addDays(1), today);
      expect(c.read(transportDayProvider), const OpsDayPick.tomorrow());
      n.pick(today, today);
      expect(c.read(transportDayProvider), const OpsDayPick.today());
      n.pick(today.addDays(5), today);
      expect(c.read(transportDayProvider), OpsDayPick.picked(today.addDays(5)));
      expect(c.read(transportDayProvider).resolve(today), today.addDays(5));
      n.pick(today.addDays(-1), today);
      expect(c.read(transportDayProvider).kind, OpsDayKind.picked);

      n.showTomorrow();
      expect(c.read(transportDayProvider).resolve(today), today.addDays(1));
      n.showToday();
      expect(c.read(transportDayProvider).resolve(today), today);

      // Each board keeps its own day.
      expect(c.read(hotelDayProvider), const OpsDayPick.today());
    });
  });
}
