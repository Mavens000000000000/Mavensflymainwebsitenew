// The board state on a booking (`ops.<cid>`) and the saved drivers are
// read tolerantly: the map is client-writable and unvalidated, and one
// odd value must never throw inside the shared booking stream (design
// 1.2-1.8, data C3).
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';

void main() {
  group('LineOps.fromMap never throws', () {
    for (final raw in <Object?>[null, 'x', 3, 2.5, true, const [1], const []]) {
      test('$raw reads as none', () {
        final ops = LineOps.fromMap(raw);
        expect(ops.status, '');
        expect(ops.day, isNull);
        expect(ops.history, isEmpty);
        expect(ops.notes, isEmpty);
        expect(ops.lastChange, isNull);
        expect(ops.freshness, isNull);
      });
    }

    test('missing keys read as empty', () {
      final ops = LineOps.fromMap(const <String, dynamic>{});
      expect(ops.status, '');
      expect(ops.statusBy, '');
      expect(ops.reason, '');
      expect(ops.statusAt, isNull);
      expect(ops.leftOn, isNull);
    });

    test('an unknown status reads as empty; the words of both boards are kept',
        () {
      expect(LineOps.fromMap({'status': 'bogus'}).status, '');
      expect(LineOps.fromMap({'status': 3}).status, '');
      expect(LineOps.fromMap({'status': 'onTheWay'}).status, 'onTheWay');
      expect(LineOps.fromMap({'status': 'leftEarly'}).status, 'leftEarly');
      // Not a string: ignored, on the board and on the server (L4).
      final listed = LineOps.fromMap({'status': ['noShow']});
      expect(listed.status, '');
      expect(listed.statusText, '');
    });

    test('bad dates read as null', () {
      final ops = LineOps.fromMap({
        'statusAt': 'yesterday',
        'checkedInAt': 17,
        'checkedOutAt': {'seconds': 1},
        'leftOn': '2026-02-30',
        'day': 'not a day',
      });
      expect(ops.statusAt, isNull);
      expect(ops.checkedInAt, isNull);
      expect(ops.checkedOutAt, isNull);
      expect(ops.leftOn, isNull);
      expect(ops.day, isNull);
    });

    test('history and note items that are not maps are skipped', () {
      final ops = LineOps.fromMap({
        'history': [
          'x',
          3,
          {'action': 'advance', 'from': 'driverAssigned', 'to': 'onTheWay',
            'at': '2026-12-08T11:15:02.120Z', 'by': 'a@example.test',
            'byName': 'Sana Khalid'},
          null,
          {'action': 7, 'at': 'nonsense'},
        ],
        'notes': [
          'x',
          {'headline': 'Flight delayed', 'at': '2026-12-08T10:50:11.000Z'},
        ],
      });
      expect(ops.history, hasLength(2));
      expect(ops.history.first.to, 'onTheWay');
      expect(ops.history.first.at, DateTime.utc(2026, 12, 8, 11, 15, 2, 120));
      expect(ops.history.last.action, '', reason: 'odd values read as ""');
      expect(ops.history.last.at, isNull);
      expect(ops.notes.single.headline, 'Flight delayed');
      expect(ops.notes.single.text, '');
    });

    test('a history that is not a list is no history', () {
      expect(LineOps.fromMap({'history': 'x', 'notes': {'a': 1}}).history,
          isEmpty);
    });
  });

  // Design 1.2, lead decision L4: the stored status is read only when it
  // is a string, here and in functions/board-alerts.js
  // (`typeof o.status === "string" ? o.status : ""`). L2's stale-step
  // deletion reads `statusText`.
  group('a stored status that is not a string is ignored (L4)', () {
    for (final (value, text) in <(Object?, String)>[
      (const ['noShow'], ''),
      (const ['onTheWay'], ''),
      (const <Object?>[], ''),
      (const {'status': 'noShow'}, ''),
      (const <String, Object>{}, ''),
      (3, ''),
      (0, ''),
      (2.5, ''),
      (true, ''),
      (false, ''),
      (null, ''),
      ('', ''),
      ('noShow', 'noShow'),
      ('checkedIn', 'checkedIn'),
      ('bogus', 'bogus'),
      ('true', 'true'),
    ]) {
      final kind = switch (value) {
        String() => "the string '$value'",
        List() => 'the list $value',
        Map() => 'the map $value',
        bool() => '$value',
        num() => 'the number $value',
        _ => 'null',
      };
      test('$kind reads as "$text"', () {
        final ops = LineOps.fromMap({'status': value, 'day': '2026-12-07'});
        expect(ops.statusText, text);
        // The board's own step is a known word or nothing.
        expect(ops.status,
            kTripOpsStatuses.contains(text) || kStayOpsStatuses.contains(text)
                ? text
                : '');
      });
    }
  });

  group('the day a step was marked (C14)', () {
    test('a real date', () {
      final ops = LineOps.fromMap({'status': 'noShow', 'day': '2026-12-07'});
      expect(ops.day, const OpsDay(2026, 12, 7));
      expect(ops.markedOn(const OpsDay(2026, 12, 7)), isTrue);
      expect(ops.markedOn(const OpsDay(2026, 12, 8)), isFalse);
      expect(ops.markedOn(null), isFalse);
    });
    test('no stamp: the step counts', () {
      final ops = LineOps.fromMap({'status': 'noShow'});
      expect(ops.markedOn(const OpsDay(2026, 12, 8)), isTrue);
      expect(ops.markedOn(null), isTrue);
    });
    test('a stamp that is not a date is another day, as the server reads it',
        () {
      expect(LineOps.fromMap({'day': 'garbage'}).markedOn(
              const OpsDay(2026, 12, 8)),
          isFalse);
      expect(LineOps.fromMap({'day': ''}).markedOn(const OpsDay(2026, 12, 8)),
          isTrue);
    });
    // The server reads the stamp as `String(day || "")` (board-alerts.js):
    // a value JavaScript counts as false is no stamp; a map, a list and
    // every other value are text, and only the line's own date matches.
    const lineDay = OpsDay(2026, 12, 8);
    for (final (i, (value, text, marked)) in <(Object?, String, bool)>[
      (null, '', true),
      (false, '', true),
      (0, '', true),
      (0.0, '', true),
      (-0.0, '', true),
      (double.nan, '', true),
      ('', '', true),
      (true, 'true', false),
      (7, '7', false),
      (2.5, '2.5', false),
      (double.infinity, 'Infinity', false),
      (const <String, Object>{}, '[object Object]', false),
      (const {'day': '2026-12-08'}, '[object Object]', false),
      (const [], '', true),
      (const [null], '', true),
      (const [''], '', true),
      (const [null, null], ',', false),
      (const ['2026-12-08'], '2026-12-08', true),
      (const ['2026-12-07'], '2026-12-07', false),
      (const ['2026-12-08', '2026-12-08'], '2026-12-08,2026-12-08', false),
      (const [0], '0', false),
      (const [false], 'false', false),
      (const [<String, Object>{}], '[object Object]', false),
    ].indexed) {
      test('day #$i ($value) reads as "$text", '
          '${marked ? 'the' : 'not the'} line\'s day', () {
        final ops = LineOps.fromMap({'status': 'noShow', 'day': value});
        expect(ops.dayText, text);
        expect(ops.markedOn(lineDay), marked);
        // ops.status is not read this way: a stored status that is not a
        // string is ignored (L4), and only '' is a string here.
        expect(LineOps.fromMap({'status': value}).statusText, '',
            reason: 'a status of $value is ignored (L4)');
      });
    }
  });

  group('lastChange, latestNote and freshness', () {
    final ops = LineOps.fromMap({
      'statusAt': '2026-12-08T09:00:00.000Z',
      'history': [
        {'action': 'advance', 'to': 'pickedUp', 'at': '2026-12-08T10:00:00.000Z'},
        {'action': 'assignDriver', 'to': 'driverAssigned',
          'at': '2026-12-07T10:00:00.000Z'},
        {'action': 'cancel', 'to': 'cancelled'},
      ],
      'notes': [
        {'headline': 'late', 'at': '2026-12-08T12:00:00.000Z'},
        {'headline': 'early', 'at': '2026-12-08T08:00:00.000Z'},
      ],
    });
    test('the greatest parseable at, not the stored order', () {
      expect(ops.lastChange!.to, 'pickedUp');
      expect(ops.latestAction('assignDriver')!.to, 'driverAssigned');
      expect(ops.latestAction('cancel'), isNull,
          reason: 'an entry with no time is never the latest');
      expect(ops.latestTo('pickedUp')!.action, 'advance');
      expect(ops.latestNote!.headline, 'late');
    });
    test('freshness is the latest of statusAt, history and notes', () {
      expect(ops.freshness, DateTime.utc(2026, 12, 8, 12));
      expect(LineOps.fromMap({'statusAt': '2026-12-08T09:00:00.000Z'}).freshness,
          DateTime.utc(2026, 12, 8, 9));
    });
  });

  group('ConfirmedBooking.ops (1.8)', () {
    Map<String, dynamic> doc(Object? ops) => {
          'number': 'MF-BKG-261208-123450',
          'customerName': 'Tariq Mahmood',
          'components': [
            {'id': 'c1', 'kind': 'transport', 'status': 'confirmed'},
          ],
          'ops': ops,
        };

    test('fromMap reads the map', () {
      final b = ConfirmedBooking.fromMap('x', doc({
        'c1': {'status': 'onTheWay'},
      }));
      expect(b.ops.keys, ['c1']);
      expect(LineOps.of(b, 'c1').status, 'onTheWay');
      expect(LineOps.of(b, 'c9'), same(LineOps.none));
    });

    for (final odd in <Object?>['x', 3, const [1], null]) {
      test('a non-map ops ($odd) reads as an empty map without throwing', () {
        final b = ConfirmedBooking.fromMap('x', doc(odd));
        expect(b.ops, isEmpty);
        expect(b.components.single.id, 'c1');
      });
    }

    test('copyWith and rollUp carry it; toMap never writes it', () {
      final b = ConfirmedBooking.fromMap('x', doc({
        'c1': {'status': 'onTheWay', 'day': '2026-12-08'},
      }));
      final copied = b.copyWith(customerName: 'Someone else', notes: 'n');
      expect(copied.ops, b.ops);
      final rolled = b.rollUp(now: DateTime.utc(2026, 12, 8));
      expect(rolled.ops, b.ops);
      expect(b.toMap().containsKey('ops'), isFalse);
      expect(rolled.toMap().containsKey('ops'), isFalse);
      // A component never carries board state either.
      expect(b.components.single.toMap().containsKey('ops'), isFalse);
    });
  });

  group('saved drivers', () {
    test('a missing document is an empty list', () {
      expect(SavedDriver.listFrom(null), isEmpty);
      expect(SavedDriver.listFrom(const {}), isEmpty);
      expect(SavedDriver.listFrom(const {'drivers': 'x'}), isEmpty);
    });
    test('bad items are skipped; the rest read tolerantly', () {
      final list = SavedDriver.listFrom({
        'drivers': [
          'x',
          3,
          {'name': 'No id'},
          {'id': ' d_1 ', 'name': ' Naveed Akhtar ', 'phone': '+92 312 0000000',
            'vehicle': 'Toyota HiAce', 'active': true},
          {'id': 'd_2', 'name': 'Imran Yousaf', 'phone': '+92 301 0000000',
            'active': false},
          {'id': 'd_3', 'name': 'Usman Tariq', 'phone': 3},
        ],
      });
      expect([for (final d in list) d.id], ['d_1', 'd_2', 'd_3']);
      expect(list.first.name, 'Naveed Akhtar');
      expect(list.first.active, isTrue);
      expect(list[1].active, isFalse);
      expect(list[1].vehicle, '');
      expect(list[2].phone, '');
      expect(list[2].active, isTrue, reason: 'no flag means active');
    });
    test('toMap round-trips', () {
      const d = SavedDriver(
          id: 'd_1', name: 'Naveed Akhtar', phone: '+92 312 0000000',
          vehicle: 'Toyota HiAce', active: false);
      final back = SavedDriver.listFrom({
        'drivers': [d.toMap()],
      }).single;
      expect(back.toMap(), d.toMap());
    });
  });

  group('undo of a board cancel (T15, H10, data C2)', () {
    final at = DateTime.utc(2026, 12, 8, 7, 40, 12, 500);
    ConfirmedBooking booking(
            {DateTime? updatedAt,
            String prev = 'confirmed',
            ComponentStatus status = ComponentStatus.cancelled,
            BookingStage stage = BookingStage.confirmed}) =>
        ConfirmedBooking(
          number: 'MF-BKG-261211-123460',
          stage: stage,
          updatedAt: updatedAt ?? at,
          components: [
            BookingComponent(id: 'c1', kind: 'transport', status: status),
          ],
          ops: {
            'c1': {
              'reason': 'Customer moved the trip.',
              'history': [
                {'action': 'cancel', 'from': 'requested', 'to': 'cancelled',
                  'at': at.toIso8601String(), 'prevLineStatus': prev},
              ],
            },
          },
        );
    bool undoable(ConfirmedBooking b) =>
        boardCancelUndoable(b, b.components.single, LineOps.of(b, 'c1'));

    test('offered while updatedAt is still the cancel\'s at', () {
      expect(undoable(booking()), isTrue);
    });
    test('not after any later save', () {
      expect(undoable(booking(updatedAt: at.add(const Duration(seconds: 1)))),
          isFalse);
    });
    test('not when the history does not say what the line was', () {
      expect(undoable(booking(prev: 'declined')), isFalse);
      expect(undoable(booking(prev: 'cancelled')), isFalse);
      expect(undoable(booking(prev: '')), isFalse);
      for (final ok in kRestorableLineStatuses) {
        expect(undoable(booking(prev: ok)), isTrue, reason: ok);
      }
    });
    test('not when the line is not cancelled, or the booking is', () {
      expect(undoable(booking(status: ComponentStatus.confirmed)), isFalse);
      expect(undoable(booking(stage: BookingStage.cancelled)), isFalse);
    });
  });
}
