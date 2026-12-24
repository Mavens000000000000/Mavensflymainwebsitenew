// The booking writes the boards depend on (design 3.9.3, 3.9.5): the
// editor's save and add run in a transaction on the FRESH booking, every
// whole-booking write goes through one derivation, and the six changes
// that used to save a booking captured before a dialog are pure
// functions of the fresh booking that leave every line and its driver
// alone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';

const _repoPath = 'lib/features/admin/booking_repo.dart';

/// The text between the `{` that opens the body of [signature] (the
/// first [opener] after it) and its matching `}`.
String _body(String src, String signature, {String opener = 'async {'}) {
  final at = src.indexOf(signature);
  expect(at, greaterThanOrEqualTo(0), reason: 'missing: $signature');
  final open = src.indexOf(opener, at) + opener.length - 1;
  var depth = 0;
  for (var i = open; i < src.length; i++) {
    final ch = src[i];
    if (ch == '{') depth++;
    if (ch == '}') {
      depth--;
      if (depth == 0) return src.substring(open, i + 1);
    }
  }
  fail('the body of $signature never closes');
}

final _now = DateTime.utc(2026, 8, 22, 12);

BookingComponent _flight({
  DateTime? start,
  ComponentStatus status = ComponentStatus.confirmed,
  List<BookingDeadline> deadlines = const [],
}) =>
    BookingComponent(
      id: 'c1',
      kind: 'flight',
      status: status,
      supplierRef: 'ABC123',
      startAt: start ?? _now.add(const Duration(days: 30)),
      sellPkr: 200000,
      costPkr: 170000,
      deadlines: deadlines,
    );

/// What `save()` derived before this release, written out by hand
/// (booking_repo.dart at the branch point), with the clock fixed.
ConfirmedBooking _todaysSave(ConfirmedBooking b, DateTime now) => b
    .copyWith(
      tasks: recomputeDueDates(b.tasks, b.components,
          createdAt: b.createdAt ?? now),
    )
    .rollUp(now: now);

/// A booking as the boards leave it: a transport line with its driver
/// and board state, a hotel line, two tasks and one cost.
ConfirmedBooking _fresh({
  BookingStage stage = BookingStage.confirmed,
  BookingCancellation cancellation = const BookingCancellation(),
  List<CostLine> otherCosts = const [
    CostLine(description: 'Ziyarat guide', vendor: 'Al Noor', amountPkr: 9000),
  ],
}) =>
    ConfirmedBooking(
      number: 'MF-BKG-261208-123470',
      stage: stage,
      customerName: 'Muhammad Abdullah Khan',
      dept: 'umrah',
      assignedTo: 'ops.editor@example.test',
      components: [
        BookingComponent(
          id: 'c1',
          kind: 'transport',
          status: ComponentStatus.confirmed,
          supplierName: 'Haramain Transport',
          startAt: DateTime.utc(2026, 12, 8, 13),
          fields: const {
            'route': 'Jeddah Airport › Makkah hotel',
            'serviceDate': '2026-12-08',
            'pickupTime': '16:00',
            'driverName': 'Naveed Akhtar',
            'driverContact': '+92 312 0000000',
          },
        ),
        BookingComponent(
          id: 'c2',
          kind: 'hotel',
          status: ComponentStatus.confirmed,
          supplierName: 'Swissotel Al Maqam Makkah',
          startAt: DateTime.utc(2026, 12, 8, 12),
          endAt: DateTime.utc(2026, 12, 12, 9),
        ),
      ],
      tasks: const [
        BookingTask(
            code: 'c1:confirm', title: 'Confirm with supplier', componentId: 'c1'),
        BookingTask(code: 'pay', title: 'Collect payment', blocking: true),
      ],
      otherCosts: otherCosts,
      cancellation: cancellation,
      createdAt: DateTime.utc(2026, 12, 1, 9),
      updatedAt: DateTime.utc(2026, 12, 8, 10),
      ops: const {
        'c1': {
          'status': 'onTheWay',
          'statusAt': '2026-12-08T10:00:00.000Z',
          'day': '2026-12-08',
        },
      },
    );

/// [r] is a booking to write, and every line, its driver and the board
/// state are exactly the fresh booking's.
ConfirmedBooking _keepsLines(FreshChange r, ConfirmedBooking fresh) {
  expect(r, isA<FreshNext>());
  final next = (r as FreshNext).next;
  expect([for (final c in next.components) c.toMap()],
      [for (final c in fresh.components) c.toMap()]);
  expect(next.components.first.fields['driverName'], 'Naveed Akhtar');
  expect(next.components.first.fields['driverContact'], '+92 312 0000000');
  expect(next.ops, fresh.ops);
  expect(next.number, fresh.number);
  return next;
}

/// [b]'s document as `save()` writes it, without the two stamps
/// `toMap()` takes from the clock at the moment it runs (`updatedAt`
/// always, `createdAt` when the booking has none).
Map<String, dynamic> _written(ConfirmedBooking b) {
  final m = b.toMap();
  expect(m.containsKey('updatedAt'), isTrue);
  m.remove('updatedAt');
  if (b.createdAt == null) m.remove('createdAt');
  return m;
}

String _refusal(FreshChange r) {
  expect(r, isA<FreshRefused>());
  return (r as FreshRefused).message;
}

void main() {
  group('Source guards on booking_repo.dart (3.9.3)', () {
    final src = File(_repoPath).readAsStringSync();

    test('the editor\'s save merges three ways inside a transaction', () {
      final body =
          _body(src, 'Future<ConfirmedBooking> updateComponent(');
      expect(body, contains('await _db.runTransaction<TxOutcome>('));
      expect(body, contains('mergeLine('));
      expect(body, contains('return _settle(outcome,'));
      expect(body, isNot(contains('save(')));
    });

    test('adding a line takes the next free id inside a transaction', () {
      final body = _body(src, 'Future<ConfirmedBooking> addComponent(');
      expect(body, contains('await _db.runTransaction<TxOutcome>('));
      expect(body, contains('nextComponentId('));
      expect(body, contains('return _settle(outcome,'));
      expect(body, isNot(contains('save(')));
    });

    test('saveFresh reads and writes the fresh booking inside a '
        'transaction', () {
      final body = _body(src, 'Future<ConfirmedBooking> saveFresh(');
      expect(body, contains('await _db.runTransaction<TxOutcome>('));
      expect(body, contains('rederiveBooking('));
      expect(body, contains('return _settle(outcome,'));
    });

    test('save() derives through rederiveBooking and nothing else', () {
      final body =
          _body(src, 'Future<ConfirmedBooking> save(ConfirmedBooking b,');
      expect(body, contains('rederiveBooking('));
      expect(body, isNot(contains('recomputeDueDates(')));
      expect(body, isNot(contains('.rollUp(')));
    });

    test('no ledger call in the booking writes', () {
      for (final f in [
        _repoPath,
        'lib/features/admin/booking_line_merge.dart',
      ]) {
        final text = File(f).readAsStringSync();
        for (final banned in [
          'autoPost(',
          'FinTxn(',
          "collection('finTxns')",
          'partyIdFor(',
        ]) {
          expect(text.contains(banned), isFalse, reason: '$f: $banned');
        }
      }
    });
  });

  group('rederiveBooking is today\'s save() derivation', () {
    final cases = <String, ConfirmedBooking>{
      'one flight': ConfirmedBooking(
        number: 'MF-BKG-260822-000010',
        customerName: 'Ayesha Khan',
        dept: 'ticketing',
        components: [_flight()],
        createdAt: _now,
      ),
      'flight and hotel': ConfirmedBooking(
        number: 'B1',
        components: [
          _flight(start: _now.add(const Duration(days: 40))),
          BookingComponent(
              id: 'c2',
              kind: 'hotel',
              startAt: _now.add(const Duration(days: 41)),
              endAt: _now.add(const Duration(days: 48))),
        ],
        createdAt: _now,
      ),
      'a cancelled component': ConfirmedBooking(
        number: 'B1',
        components: [
          _flight(
              start: _now.add(const Duration(days: 3)),
              status: ComponentStatus.cancelled),
          BookingComponent(
              id: 'c2',
              kind: 'hotel',
              startAt: _now.add(const Duration(days: 40))),
        ],
        createdAt: _now,
      ),
      'no components left': ConfirmedBooking(
        number: 'B1',
        travelStartAt: _now,
        travelEndAt: _now,
        createdAt: _now,
      ),
      'deadlines past and future': ConfirmedBooking(
        number: 'B1',
        components: [
          _flight(deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: _now.subtract(const Duration(days: 5))),
            BookingDeadline(
                kind: DeadlineKind.serviceStart,
                at: _now.add(const Duration(days: 9))),
          ]),
        ],
        createdAt: _now,
      ),
      'tasks of a flight that moved': ConfirmedBooking(
        number: 'B1',
        components: [_flight(start: DateTime.utc(2026, 10, 4))],
        tasks: tasksForComponent(_flight(start: DateTime.utc(2026, 10, 1)),
            createdAt: _now),
        createdAt: _now,
      ),
      'a due date a human typed': ConfirmedBooking(
        number: 'B1',
        components: [_flight(start: DateTime.utc(2026, 12, 1))],
        tasks: [
          for (final t in tasksForComponent(
              _flight(start: DateTime.utc(2026, 10, 1)),
              createdAt: _now))
            t.copyWith(dueAt: DateTime.utc(2026, 9, 1), dueOverridden: true),
        ],
        createdAt: _now,
      ),
      'no creation date': ConfirmedBooking(
        number: 'B1',
        components: [_flight(start: DateTime.utc(2026, 10, 1))],
        tasks: tasksForComponent(_flight(start: DateTime.utc(2026, 10, 1)),
            createdAt: _now),
      ),
      'a booking from the boards': _fresh(),
      'a cancelled booking owing a refund': _fresh(
        stage: BookingStage.cancelled,
        cancellation: BookingCancellation(
            at: _now, by: 'ops.editor@example.test', refundDuePkr: 5000),
      ),
    };

    for (final MapEntry(key: name, value: b) in cases.entries) {
      test(name, () {
        final mine = rederiveBooking(b, now: _now);
        final today = _todaysSave(b, _now);
        expect(_written(mine), _written(today));
        expect(mine.createdAt, today.createdAt);
        expect(mine.travelStartAt, today.travelStartAt);
        expect(mine.travelEndAt, today.travelEndAt);
        expect(mine.nextDeadlineAt, today.nextDeadlineAt);
        expect([for (final t in mine.tasks) t.dueAt],
            [for (final t in today.tasks) t.dueAt]);
        // The board state rides along untouched; toMap never writes it.
        expect(mine.ops, b.ops);
        expect(mine.toMap().containsKey('ops'), isFalse);
      });
    }
  });

  for (final (key, of) in <(String, Map<String, dynamic> Function(ConfirmedBooking))>[
    ('invoiceStays', (b) => b.invoiceStays),
    ('invoiceTransfers', (b) => b.invoiceTransfers),
  ]) {
    group('What the server keeps beside a service an invoice lists: $key', () {
      const kept = {
        'header': {'customerName': 'Sample Agency'},
        'inv1': {'invoice': 'MF-INV-270101-1001', 'by': 'sync'},
      };
      ConfirmedBooking stored(Object? raw) => ConfirmedBooking.fromMap('B1', {
            'number': 'B1',
            'customerName': 'Sample Agency',
            key: ?raw,
          });

      test('it is read, and carried by every copy and derivation', () {
        final b = stored(kept);
        expect(of(b), kept);
        expect(of(b.copyWith(notes: 'Late arrival')), kept);
        expect(of(rederiveBooking(b, now: _now)), kept);
        expect(
            of((withStage(b, BookingStage.travelling) as FreshNext).next),
            kept);
      });

      test('no save of the console ever writes it', () {
        final b = stored(kept);
        expect(b.toMap().containsKey(key), isFalse);
        expect(
            rederiveBooking(b, now: _now).toMap().containsKey(key), isFalse);
      });

      test('a booking without it, or with something else in its place, still '
          'opens', () {
        for (final odd in [null, 'MF-INV-1', 7, const ['inv1'], true]) {
          final b = stored(odd);
          expect(of(b), isEmpty, reason: '$odd');
          expect(b.customerName, 'Sample Agency', reason: '$odd');
        }
      });
    });
  }

  group('A history entry names the service it is about (D17)', () {
    test('an entry about nothing in particular reads as it always did', () {
      final e = bookingTimelineEvent('Cancelled', 'ops.editor@example.test',
          detail: 'Customer asked');
      expect(e.keys.toList(), ['what', 'detail', 'by', 'at']);
      expect(e['what'], 'Cancelled');
      expect(e['detail'], 'Customer asked');
      expect(DateTime.parse(e['at'] as String).isUtc, isTrue);
    });

    test('the service and its changes are two keys more', () {
      const changes = [
        {
          'componentId': 'c1',
          'field': 'checkOut',
          'from': '2027-01-15',
          'to': '2027-01-17',
        },
      ];
      final e = bookingTimelineEvent('Updated Hotel', 'ops.editor@example.test',
          componentIds: const ['c1'], changes: changes);
      expect(e['componentIds'], ['c1']);
      expect(e['changes'], changes);
    });

    test('adding and changing a service both name it, and a hotel or a '
        'transfer says what changed on the line as it stood in the database',
        () {
      final src = File(_repoPath).readAsStringSync();
      final add = _body(src, 'Future<ConfirmedBooking> addComponent(');
      expect(add, contains('componentIds: [line.id]'));
      final update = _body(src, 'Future<ConfirmedBooking> updateComponent(');
      expect(update, contains('componentIds: [line.id]'));
      expect(update.replaceAll(RegExp(r'\s+'), ' '),
          contains('changes: lineChanges(theirs, line)'));
    });
  });

  group('The six changes of 3.9.5, applied to the FRESH booking', () {
    const first = BookingCancellation(
      by: 'omar.farooq@example.test',
      reason: 'Customer asked',
      penaltyPkr: 2000,
      refundDuePkr: 48000,
    );

    test('withCancellation cancels with the given record', () {
      final fresh = _fresh();
      final c = BookingCancellation(
          at: DateTime.utc(2026, 12, 8, 9),
          by: 'omar.farooq@example.test',
          reason: 'Customer asked',
          refundDuePkr: 48000);
      final next = _keepsLines(withCancellation(fresh, c), fresh);
      expect(next.stage, BookingStage.cancelled);
      expect(next.cancellation.toMap(), c.toMap());
      expect(next.tasks, fresh.tasks);
      expect(next.otherCosts, fresh.otherCosts);
    });

    test('withCancellation refuses a second cancel and keeps the first '
        'one\'s reason', () {
      final once = (withCancellation(
        _fresh(),
        BookingCancellation(
            at: DateTime.utc(2026, 12, 7, 10),
            by: first.by,
            reason: first.reason,
            penaltyPkr: first.penaltyPkr,
            refundDuePkr: first.refundDuePkr),
      ) as FreshNext)
          .next;
      final second = BookingCancellation(
          at: DateTime.utc(2026, 12, 8, 9),
          by: 'sana.khalid@example.test',
          reason: 'Duplicate booking');
      expect(_refusal(withCancellation(once, second)),
          'This booking was already cancelled by omar.farooq on 7 Dec. '
          'Nothing was saved.');
      expect(once.cancellation.reason, 'Customer asked');
      expect(once.cancellation.refundDuePkr, 48000);

      // The date is the Pakistan date of the first cancel.
      final lateNight = _fresh(
        stage: BookingStage.cancelled,
        cancellation: BookingCancellation(
            at: DateTime.utc(2026, 12, 7, 20), by: first.by),
      );
      expect(_refusal(withCancellation(lateNight, second)),
          'This booking was already cancelled by omar.farooq on 8 Dec. '
          'Nothing was saved.');

      // No date known: none said.
      final undated = _fresh(
          stage: BookingStage.cancelled,
          cancellation: const BookingCancellation(by: 'omar.farooq@example.test'));
      expect(_refusal(withCancellation(undated, second)),
          'This booking was already cancelled by omar.farooq. '
          'Nothing was saved.');
    });

    test('withTaskState changes the task with that code, as today', () {
      final fresh = _fresh();
      final at = DateTime.utc(2026, 12, 8, 9, 30);
      final done = _keepsLines(
          withTaskState(fresh, 'c1:confirm', TaskState.done,
              by: 'ops.editor@example.test', now: at),
          fresh);
      final t = done.tasks.firstWhere((t) => t.code == 'c1:confirm');
      expect(t.state, TaskState.done);
      expect(t.doneAt, at);
      expect(t.doneBy, 'ops.editor@example.test');
      expect(t.waivedReason, '');
      expect(done.tasks.firstWhere((t) => t.code == 'pay').state,
          TaskState.pending);

      final waived = _keepsLines(
          withTaskState(fresh, 'pay', TaskState.waived,
              by: 'ops.editor@example.test',
              now: at,
              waivedReason: 'Paid at the branch'),
          fresh);
      final w = waived.tasks.firstWhere((t) => t.code == 'pay');
      expect(w.state, TaskState.waived);
      expect(w.waivedReason, 'Paid at the branch');
      expect(w.doneBy, '');

      // A reason only travels with a waiver.
      final blocked = _keepsLines(
          withTaskState(fresh, 'pay', TaskState.blocked,
              by: 'ops.editor@example.test',
              now: at,
              waivedReason: 'ignored'),
          fresh);
      expect(blocked.tasks.firstWhere((t) => t.code == 'pay').waivedReason,
          '');
    });

    test('withTaskState is refused for a code no longer on the booking', () {
      expect(
          _refusal(withTaskState(_fresh(), 'c9:voucher', TaskState.done,
              by: 'ops.editor@example.test', now: _now)),
          'This task is no longer on the booking. Nothing was saved.');
    });

    test('withStage moves the stage, and is refused on a booking cancelled '
        'meanwhile', () {
      final fresh = _fresh();
      final next = _keepsLines(withStage(fresh, BookingStage.ready), fresh);
      expect(next.stage, BookingStage.ready);

      final cancelled = _fresh(
          stage: BookingStage.cancelled,
          cancellation: BookingCancellation(at: _now, by: first.by));
      expect(_refusal(withStage(cancelled, BookingStage.confirmed)),
          'This booking was cancelled meanwhile. Nothing was saved.');
      // Cancelled to cancelled un-cancels nothing.
      expect(withStage(cancelled, BookingStage.cancelled), isA<FreshNext>());
    });

    test('withRefundPaid marks the refund paid, and is refused when nothing '
        'is owed', () {
      final at = DateTime.utc(2026, 12, 8, 9, 45);
      final owing = _fresh(
          stage: BookingStage.cancelled,
          cancellation: BookingCancellation(
              at: _now, by: first.by, refundDuePkr: 48000));
      final next = _keepsLines(withRefundPaid(owing, at), owing);
      expect(next.cancellation.refundPaidAt, at);
      expect(next.cancellation.refundOutstanding, isFalse);
      expect(next.cancellation.refundDuePkr, 48000);

      const refusal = 'The refund is already marked paid. Nothing was saved.';
      expect(_refusal(withRefundPaid(next, at)), refusal);
      final nothingOwed = _fresh(
          stage: BookingStage.cancelled,
          cancellation: BookingCancellation(at: _now, by: first.by));
      expect(_refusal(withRefundPaid(nothingOwed, at)), refusal);
      expect(_refusal(withRefundPaid(_fresh(), at)), refusal);
    });
  });
}
