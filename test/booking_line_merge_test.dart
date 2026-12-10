// The three-way merge of one service line (design 3.8): what the editor
// did not change comes from the database, what it changed wins, the
// date group moves as one unit (S2), a cancel made meanwhile is never
// undone by accident (data C8), and the next line id.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_line_merge.dart';

/// A transport line as `BookingComponent.toMap()` writes it.
Map<String, dynamic> _transport({
  ComponentStatus status = ComponentStatus.requested,
  String supplierId = 'sup_haramain',
  String supplierRef = '',
  int pax = 4,
  int costPkr = 18000,
  int sellPkr = 24000,
  String tzLabel = 'AST',
  DateTime? startAt,
  DateTime? endAt,
  List<BookingDeadline> deadlines = const [],
  Map<String, dynamic>? fields,
}) =>
    BookingComponent(
      id: 'c2',
      kind: 'transport',
      status: status,
      supplierId: supplierId,
      supplierName: 'Haramain Transport',
      supplierRef: supplierRef,
      startAt: startAt ?? DateTime.utc(2026, 12, 8, 13),
      endAt: endAt ?? DateTime.utc(2026, 12, 8, 14, 30),
      tzLabel: tzLabel,
      pax: pax,
      costPkr: costPkr,
      sellPkr: sellPkr,
      deadlines: deadlines,
      fields: fields ??
          const {
            'route': 'Jeddah Airport › Makkah hotel',
            'vehicle': 'Toyota HiAce',
            'serviceDate': '2026-12-08',
            'pickupTime': '16:00',
            'dropoffTime': '17:30',
          },
    ).toMap();

/// Copies a line map and changes it, as the editor or another save would.
Map<String, dynamic> _edit(
  Map<String, dynamic> line, {
  Map<String, Object?> top = const {},
  Map<String, Object?> fields = const {},
  List<String> dropTop = const [],
  List<String> dropFields = const [],
}) {
  final out = Map<String, dynamic>.from(line);
  final f = Map<String, dynamic>.from(out['fields'] as Map);
  top.forEach((k, v) => out[k] = v);
  fields.forEach((k, v) => f[k] = v);
  for (final k in dropTop) {
    out.remove(k);
  }
  for (final k in dropFields) {
    f.remove(k);
  }
  out['fields'] = f;
  return out;
}

Map<String, dynamic> _fieldsOf(LineMerge m) =>
    Map<String, dynamic>.from(m.merged['fields'] as Map);

const _refusalPlain = 'This service was cancelled while you were editing. '
    'Nothing was saved. Close the editor and open the service again to see it.';
const _refusalNamed = 'This service was cancelled while you were editing'
    ' — Sana K. · 14:12. '
    'Nothing was saved. Close the editor and open the service again to see it.';

void main() {
  group('The nine cases of 3.8', () {
    test('an untouched editor keeps cost, status, driver, reference and '
        'deadlines from the fresh line', () {
      final base = _transport();
      final mine = _transport();
      final deadline = BookingDeadline(
          kind: DeadlineKind.supplierPrepay,
          at: DateTime.utc(2026, 12, 6, 12));
      final theirs = _transport(
        status: ComponentStatus.confirmed,
        supplierRef: 'HT-55120',
        costPkr: 19500,
        deadlines: [deadline],
        fields: const {
          'route': 'Jeddah Airport › Makkah hotel',
          'vehicle': 'Toyota HiAce',
          'serviceDate': '2026-12-08',
          'pickupTime': '16:00',
          'dropoffTime': '17:30',
          'driverName': 'Naveed Akhtar',
          'driverContact': '+92 312 0000000',
        },
      );
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.conflicts, isEmpty);
      expect(m.refusal, isNull);
      expect(m.merged['status'], 'confirmed');
      expect(m.merged['supplierRef'], 'HT-55120');
      // What the line cost is not on the line: the server keeps it.
      expect(m.merged.containsKey('costPkr'), isFalse);
      expect(m.merged['deadlines'], [deadline.toMap()]);
      expect(_fieldsOf(m)['driverName'], 'Naveed Akhtar');
      expect(_fieldsOf(m)['driverContact'], '+92 312 0000000');
      // Nothing else moved: the merge of an untouched editor IS the fresh line.
      expect(m.merged, theirs);
    });

    test('a change by the editor wins', () {
      final base = _transport();
      final mine = _edit(base, top: {'sellPkr': 26000, 'pax': 5});
      final theirs = _transport();
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.merged['sellPkr'], 26000);
      expect(m.merged['pax'], 5);
      expect(m.conflicts, isEmpty);
    });

    test('both changed differently: the editor\'s value and a conflict', () {
      final base = _transport();
      final mine = _edit(base, top: {'sellPkr': 26500});
      final theirs = _edit(base, top: {'sellPkr': 27500});
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.merged['sellPkr'], 26500);
      expect(m.conflicts, ['sellPkr']);

      // Both changed it to the same value: no conflict.
      final same = mergeLine(
          base: base, mine: mine, theirs: _edit(base, top: {'sellPkr': 26500}));
      expect(same.merged['sellPkr'], 26500);
      expect(same.conflicts, isEmpty);
    });

    test('a removed field key stays removed', () {
      final base = _transport();
      // The editor emptied and removed the vehicle.
      final mine = _edit(base, dropFields: ['vehicle']);
      final m = mergeLine(base: base, mine: mine, theirs: _transport());
      expect(_fieldsOf(m).containsKey('vehicle'), isFalse);
      expect(m.conflicts, isEmpty);

      // Someone else removed it meanwhile and the editor did not touch it.
      final theirs = _edit(_transport(), dropFields: ['vehicle']);
      final m2 = mergeLine(base: base, mine: _transport(), theirs: theirs);
      expect(_fieldsOf(m2).containsKey('vehicle'), isFalse);

      // A removed top-level key stays removed as well.
      final withAt = _edit(base, top: {'confirmedAt': '2026-12-07T10:00:00.000Z'});
      final m3 = mergeLine(
          base: withAt,
          mine: _edit(withAt, dropTop: ['confirmedAt']),
          theirs: withAt);
      expect(m3.merged.containsKey('confirmedAt'), isFalse);
    });

    test('a key added meanwhile is kept', () {
      final base = _transport();
      final theirs = _edit(_transport(), top: {
        'confirmedAt': '2026-12-07T10:00:00.000Z',
      }, fields: {
        'driverName': 'Naveed Akhtar',
        'driverContact': '+92 312 0000000',
      });
      final mine = _edit(base, fields: {'vehicle': 'GMC Yukon'});
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.merged['confirmedAt'], '2026-12-07T10:00:00.000Z');
      expect(_fieldsOf(m)['driverName'], 'Naveed Akhtar');
      expect(_fieldsOf(m)['driverContact'], '+92 312 0000000');
      expect(_fieldsOf(m)['vehicle'], 'GMC Yukon');
      expect(m.conflicts, isEmpty);
    });

    test('fields are merged key by key', () {
      final base = _transport();
      final mine = _edit(base, fields: {
        'vehicle': 'GMC Yukon',
        'route': 'Jeddah Airport › Swissotel Al Maqam Makkah',
      });
      final theirs = _edit(_transport(), fields: {
        'vehicle': 'Hyundai H1',
        'driverName': 'Imran Yousaf',
        'driverContact': '+92 300 0000000',
      });
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      final f = _fieldsOf(m);
      expect(f['vehicle'], 'GMC Yukon');
      expect(f['route'], 'Jeddah Airport › Swissotel Al Maqam Makkah');
      expect(f['driverName'], 'Imran Yousaf');
      expect(f['driverContact'], '+92 300 0000000');
      expect(m.conflicts, ['fields.vehicle']);
    });

    test('3 equals 3.0', () {
      final base = _edit(_transport(), top: {'pax': 3}, fields: {'bags': 3});
      final mine = _edit(base, top: {'pax': 3.0}, fields: {'bags': 3.0});
      final theirs = _edit(_transport(), top: {'pax': 4}, fields: {'bags': 5});
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      // Not a change by the editor, so the fresh values stay.
      expect(m.merged['pax'], 4);
      expect(_fieldsOf(m)['bags'], 5);
      expect(m.conflicts, isEmpty);
    });

    test('untouched clock text keeps the fresh text letter for letter', () {
      final base = _transport();
      final mine = _edit(base, fields: {'vehicle': 'GMC Yukon'});
      // Another save wrote the same times in another spelling.
      final theirs = _edit(_transport(), fields: {
        'pickupTime': '4:00 pm',
        'dropoffTime': '5:30 pm',
      });
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      final f = _fieldsOf(m);
      expect(f['pickupTime'], '4:00 pm');
      expect(f['dropoffTime'], '5:30 pm');
      expect(f['serviceDate'], '2026-12-08');
      expect(f['vehicle'], 'GMC Yukon');
      expect(m.conflicts, isEmpty);
    });

    test('the editor\'s artefacts are written as today (meal plan, supplier '
        'id, time zone label)', () {
      final base = BookingComponent(
        id: 'c1',
        kind: 'hotel',
        status: ComponentStatus.confirmed,
        supplierId: 'sup_swissotel',
        supplierName: 'Swissotel Al Maqam Makkah',
        tzLabel: 'AST',
        startAt: DateTime.utc(2026, 12, 8, 12),
        endAt: DateTime.utc(2026, 12, 12, 9),
        fields: const {'roomType': 'Quad'},
      ).toMap();
      // The editor pre-fills the first choice of the empty meal plan,
      // drops the supplier id and resets the time zone label.
      final mine = _edit(base,
          top: {'supplierId': '', 'tzLabel': 'PKT'},
          fields: {'mealPlan': 'Room only'});
      final m = mergeLine(base: base, mine: mine, theirs: base);
      expect(_fieldsOf(m)['mealPlan'], 'Room only');
      expect(m.merged['supplierId'], '');
      expect(m.merged['tzLabel'], 'PKT');
      expect(m.merged, mine);
    });
  });

  group('The date group moves as one unit (S2)', () {
    test('the editor changed only the pick-up hour while the fresh line '
        'moved the date: the whole group is the editor\'s, one conflict', () {
      final base = _transport();
      final mine = _edit(base,
          top: {'startAt': '2026-12-08T14:00:00.000Z'},
          fields: {'pickupTime': '17:00'});
      final theirs = _transport(
        startAt: DateTime.utc(2026, 12, 9, 13),
        endAt: DateTime.utc(2026, 12, 9, 14, 30),
        fields: const {
          'route': 'Jeddah Airport › Makkah hotel',
          'vehicle': 'Toyota HiAce',
          'serviceDate': '2026-12-09',
          'pickupTime': '16:00',
          'dropoffTime': '17:30',
        },
      );
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.conflicts, ['dates']);
      final f = _fieldsOf(m);
      expect(m.merged['startAt'], '2026-12-08T14:00:00.000Z');
      expect(m.merged['endAt'], base['endAt']);
      expect(f['serviceDate'], '2026-12-08');
      expect(f['pickupTime'], '17:00');
      expect(f['dropoffTime'], '17:30');
      // startAt, serviceDate and pickupTime agree (Saudi time, UTC+3).
      final saudi = DateTime.parse(m.merged['startAt'] as String)
          .add(const Duration(hours: 3));
      expect(saudi.toIso8601String().substring(0, 10), f['serviceDate']);
      expect(saudi.toIso8601String().substring(11, 16), f['pickupTime']);
    });

    test('the editor changed nothing in the group: the whole group is the '
        'fresh one, absences included', () {
      final base = _transport();
      final mine = _edit(base, fields: {'vehicle': 'GMC Yukon'});
      final theirs = _edit(
        _transport(
          startAt: DateTime.utc(2026, 12, 9, 13),
          endAt: DateTime.utc(2026, 12, 9, 14, 30),
        ),
        fields: {'serviceDate': '2026-12-09'},
        dropFields: ['dropoffTime'],
      );
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.conflicts, isEmpty);
      final f = _fieldsOf(m);
      expect(m.merged['startAt'], '2026-12-09T13:00:00.000Z');
      expect(m.merged['endAt'], '2026-12-09T14:30:00.000Z');
      expect(f['serviceDate'], '2026-12-09');
      expect(f['pickupTime'], '16:00');
      expect(f.containsKey('dropoffTime'), isFalse);
      expect(f['vehicle'], 'GMC Yukon');
    });

    test('a group the editor emptied is written empty', () {
      final base = _transport();
      final mine = _edit(base,
          dropTop: ['endAt'], dropFields: ['dropoffTime']);
      final m = mergeLine(base: base, mine: mine, theirs: _transport());
      expect(m.merged.containsKey('endAt'), isFalse);
      expect(_fieldsOf(m).containsKey('dropoffTime'), isFalse);
      expect(m.merged['startAt'], base['startAt']);
      expect(m.conflicts, isEmpty);
    });

    test('a group ticket keeps its four clock keys together', () {
      final base = BookingComponent(
        id: 'c3',
        kind: 'groupTicket',
        startAt: DateTime.utc(2026, 12, 10, 4),
        endAt: DateTime.utc(2026, 12, 24, 20),
        fields: const {
          'departDate': '2026-12-10',
          'departTime': '09:00',
          'returnDepartDate': '2026-12-24',
          'returnDepartTime': '23:00',
          'pnr': 'ABC123',
        },
      ).toMap();
      final mine = _edit(base, fields: {'returnDepartTime': '22:00'},
          top: {'endAt': '2026-12-24T19:00:00.000Z'});
      final theirs = _edit(base, fields: {'departTime': '10:00', 'pnr': 'XYZ789'},
          top: {'startAt': '2026-12-10T05:00:00.000Z'});
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      final f = _fieldsOf(m);
      expect(m.conflicts, ['dates']);
      expect(f['departTime'], '09:00');
      expect(m.merged['startAt'], '2026-12-10T04:00:00.000Z');
      expect(f['returnDepartTime'], '22:00');
      expect(m.merged['endAt'], '2026-12-24T19:00:00.000Z');
      // Outside the group, key by key as usual.
      expect(f['pnr'], 'XYZ789');
    });

    test('any other kind has only startAt and endAt in its group', () {
      final base = BookingComponent(
        id: 'c1',
        kind: 'hotel',
        startAt: DateTime.utc(2026, 12, 8, 12),
        endAt: DateTime.utc(2026, 12, 12, 9),
        fields: const {'pickupTime': '16:00'},
      ).toMap();
      final mine = _edit(base, top: {'endAt': '2026-12-13T09:00:00.000Z'});
      final theirs = _edit(base, fields: {'pickupTime': '18:00'});
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.merged['endAt'], '2026-12-13T09:00:00.000Z');
      // Not a clock key of a hotel: merged as an ordinary field.
      expect(_fieldsOf(m)['pickupTime'], '18:00');
      expect(m.conflicts, isEmpty);
    });
  });

  group('A cancel made meanwhile (data C8)', () {
    test('the editor changed the status of a line cancelled meanwhile: '
        'refused in exact words', () {
      final base = _transport();
      final mine = _edit(base, top: {'status': 'confirmed'});
      final theirs = _transport(status: ComponentStatus.cancelled);
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.refusal, _refusalPlain);
      final named = mergeLine(
          base: base, mine: mine, theirs: theirs, cancelledBy: 'Sana K. · 14:12');
      expect(named.refusal, _refusalNamed);
    });

    test('the editor did not touch the status: no refusal, still cancelled',
        () {
      final base = _transport();
      final mine = _edit(base, fields: {'vehicle': 'GMC Yukon'});
      final theirs = _transport(status: ComponentStatus.cancelled);
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.refusal, isNull);
      expect(m.merged['status'], 'cancelled');
      expect(_fieldsOf(m)['vehicle'], 'GMC Yukon');
    });

    test('a change TO cancelled by the editor is never refused', () {
      final base = _transport();
      final mine = _edit(base, top: {'status': 'cancelled'});
      final theirs = _transport(status: ComponentStatus.cancelled);
      final m = mergeLine(base: base, mine: mine, theirs: theirs);
      expect(m.refusal, isNull);
      expect(m.merged['status'], 'cancelled');
    });

    test('a line that was already cancelled when the editor opened it is '
        'not refused', () {
      final base = _transport(status: ComponentStatus.cancelled);
      final mine = _edit(base, top: {'status': 'requested'});
      final m = mergeLine(base: base, mine: mine, theirs: base);
      expect(m.refusal, isNull);
      expect(m.merged['status'], 'requested');
    });
  });

  test('the id is always the editor\'s', () {
    final base = _transport();
    final m = mergeLine(
        base: base, mine: base, theirs: _edit(base, top: {'id': 'c9'}));
    expect(m.merged['id'], 'c2');
  });

  group('nextComponentId', () {
    BookingComponent line(String id) =>
        BookingComponent(id: id, kind: 'transport');

    test('c1..c3 gives c4', () {
      expect(nextComponentId([line('c1'), line('c2'), line('c3')]), 'c4');
    });
    test('c1, c2, c5 gives c6', () {
      expect(nextComponentId([line('c1'), line('c2'), line('c5')]), 'c6');
    });
    test('an empty booking gives c1', () {
      expect(nextComponentId(const []), 'c1');
    });
    test('odd ids are ignored, the number of lines still counts', () {
      expect(nextComponentId([line('c1'), line('x9'), line('c2a'), line('C7')]),
          'c5');
      expect(nextComponentId([line('hotel1'), line('abc')]), 'c3');
      expect(nextComponentId([line('c10'), line('flight')]), 'c11');
    });
  });
}
