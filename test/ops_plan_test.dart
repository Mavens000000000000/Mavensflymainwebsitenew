// Every board press, row by row (design 2.2, 2.4, 2.6, 3.9.1): the exact
// writes of T1-T16 and H1-H11, every refusal in its exact words, the
// invariants over all of them, and that planOps never throws for any
// command against any booking (M1: it runs inside a transaction body).
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_plan.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/stay_logic.dart';
import 'package:mavensfly/features/admin/ops/trip_logic.dart';

import 'support/fake_ops_writer.dart';

const _actor = OpsActor('sana.khalid@example.test', 'Sana Khalid');

/// 14:15:02.120 Saudi time, 16:15 Lahore, on 8 Dec.
final _now = DateTime.utc(2026, 12, 8, 11, 15, 2, 120);
const _iso = '2026-12-08T11:15:02.120Z';
const _number = 'MF-BKG-261208-123456';

const _naveed = DriverChoice(
    name: 'Naveed Akhtar', phone: '+92 312 0000000', vehicle: 'Toyota HiAce');
const _asif = DriverChoice(
    name: 'Asif Javed',
    phone: '+92 321 0000000',
    vehicle: 'Toyota HiAce',
    source: DriverSource.saved,
    savedId: 'd_1');

Map<String, dynamic> _stamp([String day = '2026-12-08']) => {
      'statusAt': _iso,
      'statusBy': _actor.email,
      'statusByName': _actor.name,
      'day': day,
    };

Map<String, dynamic> _hist(String action, String from, String to,
        [Map<String, dynamic> extra = const {}]) =>
    {
      'action': action,
      'from': from,
      'to': to,
      'at': _iso,
      'by': _actor.email,
      'byName': _actor.name,
      ...extra,
    };

Map<String, dynamic> _entryAt(String action, String from, String to,
        DateTime at, [Map<String, dynamic> extra = const {}]) =>
    {
      'action': action,
      'from': from,
      'to': to,
      'at': at.toIso8601String(),
      'by': _actor.email,
      'byName': _actor.name,
      ...extra,
    };

/// A booking with two trips (c1 a bystander, c2 the one pressed), a stay
/// (c3) and everything a press must leave alone.
ConfirmedBooking _booking({
  Map<String, dynamic> trip = const {},
  ComponentStatus tripStatus = ComponentStatus.confirmed,
  ComponentStatus stayStatus = ComponentStatus.confirmed,
  String stayIn = '2026-12-08',
  String stayOut = '2026-12-12',
  Map<String, dynamic> ops = const {},
  BookingStage stage = BookingStage.confirmed,
  DateTime? updatedAt,
}) {
  final b = ConfirmedBooking(
    number: _number,
    stage: stage,
    customerName: 'Imtiaz Rana',
    dept: 'sales',
    invoiceNumber: 'MF-INV-261208-123450',
    createdBy: 'omar.farooq@example.test',
    createdAt: DateTime.utc(2026, 12, 1, 9),
    updatedAt: updatedAt ?? DateTime.utc(2026, 12, 7, 9),
    cancellation: const BookingCancellation(reason: 'kept'),
    otherCosts: const [CostLine(description: 'Courier', amountPkr: 1500)],
    vouchers: const {
      'c1': {'number': 'MF-VOU-1', 'issuedAt': '2026-12-07T10:00:00.000Z'},
    },
    components: [
      BookingComponent(
        id: 'c1',
        kind: 'transport',
        status: ComponentStatus.confirmed,
        supplierRef: 'ART-5521',
        costPkr: 9000,
        sellPkr: 12000,
        startAt: DateTime.utc(2026, 12, 20, 5),
        fields: const {
          'serviceDate': '2026-12-20',
          'pickupTime': '10:00',
          'driverName': 'Imran Yousaf',
          'driverContact': '+92 301 0000000',
        },
      ),
      BookingComponent(
        id: 'c2',
        kind: 'transport',
        status: tripStatus,
        supplierName: 'Al Rayyan Transport',
        startAt: DateTime.utc(2026, 12, 8, 9, 50),
        endAt: DateTime.utc(2026, 12, 25, 9),
        fields: {
          'vehicle': 'GMC Yukon XL',
          'route': 'Makkah - JED Airport',
          'pickupPoint': 'Makkah · Rawdat Al Khair',
          'dropPoint': 'Jeddah Airport',
          'serviceDate': '2026-12-08',
          'pickupTime': '14:50',
          ...trip,
        },
      ),
      BookingComponent(
        id: 'c3',
        kind: 'hotel',
        status: stayStatus,
        supplierName: 'Dar Al Noor',
        supplierRef: 'DAN-000002',
        startAt: OpsDay.tryParse(stayIn)!.startUtc(5),
        endAt: OpsDay.tryParse(stayOut)?.startUtc(5),
        fields: const {'hotelName': 'Dar Al Noor', 'city': 'Makkah'},
      ),
    ],
    ops: {
      'c1': const {
        'status': 'completed',
        'day': '2026-12-20',
        'history': [],
      },
      ...ops,
    },
    tasks: const [
      BookingTask(code: 'c2:confirm', title: 'Transport confirmed',
          componentId: 'c2', blocking: true),
      BookingTask(code: 'c3:voucher', title: 'Voucher issued',
          componentId: 'c3'),
    ],
  );
  // As a save leaves it: due dates and roll-ups derived.
  return rederiveBooking(b, now: DateTime.utc(2026, 12, 7, 9));
}

TripView _tv(ConfirmedBooking b) => tripViewOf(b, b.components[1]);

StayView _sv(ConfirmedBooking b) =>
    allStays([b]).firstWhere((s) => s.line.id == 'c3');

OpsPlan _planned(ConfirmedBooking b, OpsCommand cmd) {
  final r = planOps(b, cmd, actor: _actor, now: _now);
  if (r is Refused) fail('refused: ${r.message}');
  return (r as Planned).plan;
}

String _refused(ConfirmedBooking b, OpsCommand cmd) {
  final r = planOps(b, cmd, actor: _actor, now: _now);
  if (r is Planned) fail('planned: ${r.plan.timeline}');
  return (r as Refused).message;
}

/// What every plan must keep: the other lines, the tasks, the costs, the
/// cancellation, the vouchers, the invoice and the other lines' ops.
void _keepsTheRest(ConfirmedBooking fresh, OpsPlan p) {
  final next = p.nextBooking!;
  for (final c in fresh.components) {
    if (c.id == p.cid) continue;
    final n = next.components.firstWhere((x) => x.id == c.id);
    expect(n.toMap(), c.toMap(), reason: 'line ${c.id} untouched');
  }
  expect([for (final c in next.components) c.id],
      [for (final c in fresh.components) c.id]);
  expect([for (final t in next.tasks) t.toMap()],
      [for (final t in fresh.tasks) t.toMap()]);
  expect([for (final c in next.otherCosts) c.toMap()],
      [for (final c in fresh.otherCosts) c.toMap()]);
  expect(next.cancellation.toMap(), fresh.cancellation.toMap());
  expect(next.vouchers, fresh.vouchers);
  expect(next.invoiceNumber, fresh.invoiceNumber);
  expect(next.ops, fresh.ops, reason: 'ops travel as field paths only');
  expect(next.stage, fresh.stage);
}

BookingComponent _line(OpsPlan p) =>
    p.nextBooking!.components.firstWhere((c) => c.id == p.cid);

/// L2: a line press never sets `ops.status`, and deletes it only when it
/// was marked on another day; then always, for a stay with the moments
/// that went with it, and nothing else besides the reason. A stored value
/// is read as both sides read it (L4): any string counts, one the board
/// does not know included, and anything else is ignored.
/// Returns whether the stored step was one of another day.
bool _linePressStatusRule(ConfirmedBooking fresh, OpsCommand cmd, OpsPlan p) {
  expect(p.opsSet.containsKey('status'), isFalse,
      reason: 'a line press never sets ops.status');
  final ops = LineOps.of(fresh, cmd.cid);
  final stamped = OpsDay.tryParse(p.opsSet['day'] as String?);
  // Read from the stored document itself, not through LineOps, so the
  // rule checks the reading too.
  final raw = fresh.ops[cmd.cid];
  final stored = raw is Map && raw['status'] is String
      ? raw['status'] as String
      : '';
  final stale =
      stamped != null && stored.isNotEmpty && !ops.markedOn(stamped);
  final isStay =
      fresh.components.firstWhere((c) => c.id == cmd.cid).kind == 'hotel';
  expect(
      p.opsDelete.difference({'reason'}),
      stale
          ? {
              'status',
              if (isStay) ...['checkedInAt', 'checkedOutAt', 'leftOn'],
            }
          : isEmpty,
      reason: 'stored ${fresh.ops[cmd.cid]}, stamped $stamped');
  return stale;
}

void main() {
  group('Transport rows (2.2)', () {
    test('T1 Assign driver', () {
      final b = _booking();
      final p = _planned(
          b, tripCommand(_tv(b), TripAction.assignDriver, driver: _asif));
      expect(p.opsSet, _stamp());
      expect(p.opsDelete, {'reason'});
      expect(p.historyEntry, _hist('assignDriver', 'requested', 'driverAssigned', {
        'driverName': 'Asif Javed',
        'driverContact': '+92 321 0000000',
        'driverVehicle': 'Toyota HiAce',
        'prevDriverName': '',
        'prevDriverContact': '',
      }));
      expect(p.noteEntry, isNull);
      expect(_line(p).fields['driverName'], 'Asif Javed');
      expect(_line(p).fields['driverContact'], '+92 321 0000000');
      expect(_line(p).status, ComponentStatus.confirmed);
      _keepsTheRest(b, p);
      expect(p.atIso, _iso);
      expect(p.timeline, {
        'what': 'Trip c2 › Driver assigned',
        'detail': 'Asif Javed · +92 321 0000000 · Makkah · Rawdat Al Khair › '
            'Jeddah Airport · 8 Dec 14:50',
        'by': _actor.email,
        'at': _iso,
        'componentId': 'c2',
      });
      expect(p.successText, 'Driver assigned · Asif Javed');
    });

    test('T1 keeps a junk contact in the history and replaces it', () {
      final b = _booking(trip: {'driverContact': 'N/A'});
      final p = _planned(
          b, tripCommand(_tv(b), TripAction.assignDriver, driver: _naveed));
      expect(p.historyEntry!['prevDriverContact'], 'N/A');
      expect(_line(p).fields['driverContact'], '+92 312 0000000');
    });

    test('T2 Change driver', () {
      final b = _booking(trip: {
        'driverName': 'Naveed Akhtar',
        'driverContact': '+92 312 0000000',
      });
      final p = _planned(
          b, tripCommand(_tv(b), TripAction.changeDriver, driver: _asif));
      expect(p.opsSet, _stamp());
      expect(p.opsDelete, {'reason'});
      expect(p.historyEntry, _hist('changeDriver', 'driverAssigned', 'driverAssigned', {
        'driverName': 'Asif Javed',
        'driverContact': '+92 321 0000000',
        'driverVehicle': 'Toyota HiAce',
        'prevDriverName': 'Naveed Akhtar',
        'prevDriverContact': '+92 312 0000000',
      }));
      expect(_line(p).fields['driverName'], 'Asif Javed');
      _keepsTheRest(b, p);
      expect(p.timeline['what'], 'Trip c2 › Driver changed');
      expect(p.timeline['detail'],
          'Asif Javed (was Naveed Akhtar) · +92 321 0000000 · Makkah · Rawdat '
          'Al Khair › Jeddah Airport · 8 Dec 14:50');
      expect(p.successText, 'Driver changed · Asif Javed');
    });

    test('T2 from On the way keeps the step', () {
      final b = _booking(
          trip: {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'},
          ops: {'c2': {'status': 'onTheWay', 'day': '2026-12-08'}});
      final p = _planned(
          b, tripCommand(_tv(b), TripAction.changeDriver, driver: _asif));
      expect(p.historyEntry!['from'], 'onTheWay');
      expect(p.historyEntry!['to'], 'onTheWay');
      expect(p.opsSet.containsKey('status'), isFalse);
    });

    test('T2 on a phone-only trip saves the name (C9)', () {
      final b = _booking(trip: {'driverContact': '+92 312 0000000'});
      final t = _tv(b);
      expect(t.step, TripStep.driverAssigned);
      final p = _planned(b, tripCommand(t, TripAction.changeDriver,
          driver: _naveed));
      expect(p.successText, 'Driver name saved · Naveed Akhtar');
      expect(p.timeline['detail'],
          'Naveed Akhtar · +92 312 0000000 · Makkah · Rawdat Al Khair › '
          'Jeddah Airport · 8 Dec 14:50');
      expect(p.historyEntry!['prevDriverName'], '');
      expect(p.historyEntry!['prevDriverContact'], '+92 312 0000000');
      expect(_line(p).fields['driverName'], 'Naveed Akhtar');
    });

    test('T2 refusals: the driver changed, the same driver, no phone', () {
      final b = _booking(trip: {
        'driverName': 'Naveed Akhtar',
        'driverContact': '+92 312 0000000',
      });
      final shown = _tv(_booking(trip: {
        'driverName': 'Imran Yousaf',
        'driverContact': '+92 301 0000000',
      }));
      expect(_refused(b, tripCommand(shown, TripAction.changeDriver, driver: _asif)),
          'The driver on this trip changed while you were looking. It is now '
          'Naveed Akhtar. Nothing was saved.');
      // Name and phone digits are compared, not the spelling.
      const same = DriverChoice(name: 'naveed  AKHTAR', phone: '+92-312-0000000');
      expect(_refused(b, tripCommand(_tv(b), TripAction.changeDriver, driver: same)),
          'That driver is already on this trip.');
      const noPhone = DriverChoice(name: 'Asif Javed', phone: 'N/A');
      expect(
          _refused(b, tripCommand(_tv(b), TripAction.changeDriver, driver: noPhone)),
          'Write a phone number with at least 7 digits.');
      expect(_refused(b, tripCommand(_tv(b), TripAction.changeDriver)),
          'Write a phone number with at least 7 digits.');
      const sixDigits = DriverChoice(name: 'Asif Javed', phone: '0300-12');
      expect(
          _refused(
              b, tripCommand(_tv(b), TripAction.changeDriver, driver: sixDigits)),
          'Write a phone number with at least 7 digits.');
      // The phone rule is the one of 2.6 and C9, at least 7 digits, so a
      // contact already stored on a line can be chosen as it is (A-2).
      const twoNumbers =
          DriverChoice(name: 'Asif Javed', phone: '0300-0000000 / 0321-0000000');
      expect(
          _planned(b, tripCommand(_tv(b), TripAction.changeDriver,
                  driver: twoNumbers))
              .historyEntry!['driverContact'],
          '0300-0000000 / 0321-0000000');
      const noName = DriverChoice(name: 'A', phone: '+92 321 0000000');
      expect(
          _refused(b, tripCommand(_tv(b), TripAction.changeDriver, driver: noName)),
          "Write the driver's name.");
      // Same step, another driver shown: the driver is compared next.
      final phoneShown = _tv(_booking(trip: {'driverContact': '+92 300 0000000'}));
      expect(
          _refused(b, tripCommand(phoneShown, TripAction.changeDriver,
              driver: _asif)),
          'The driver on this trip changed while you were looking. It is now '
          'Naveed Akhtar. Nothing was saved.');
      final none = _booking();
      expect(
          _refused(none, tripCommand(_tv(b), TripAction.removeDriver,
              reason: 'Driver unwell')),
          'This trip changed while you were looking. It is now Requested. '
          'Nothing was saved.');
    });

    test('T3 Remove driver', () {
      final b = _booking(trip: {
        'driverName': 'Naveed Akhtar',
        'driverContact': '+92 312 0000000',
      });
      final p = _planned(b, tripCommand(_tv(b), TripAction.removeDriver,
          reason: 'Driver unwell'));
      expect(_line(p).fields.containsKey('driverName'), isFalse);
      expect(_line(p).fields.containsKey('driverContact'), isFalse);
      expect(_line(p).fields['vehicle'], 'GMC Yukon XL');
      expect(p.opsSet, _stamp());
      expect(p.opsDelete, {'reason'});
      expect(p.historyEntry, _hist('unassignDriver', 'driverAssigned', 'requested', {
        'reason': 'Driver unwell',
        'prevDriverName': 'Naveed Akhtar',
        'prevDriverContact': '+92 312 0000000',
      }));
      _keepsTheRest(b, p);
      expect(p.timeline['what'], 'Trip c2 › Back to Requested');
      expect(p.timeline['detail'],
          'Driver Naveed Akhtar removed · Reason: Driver unwell');
      expect(p.successText, 'Driver removed');
    });

    test('T3 on a phone-only trip names the phone', () {
      final b = _booking(trip: {'driverContact': '+92 300 0000000'});
      final p = _planned(b,
          tripCommand(_tv(b), TripAction.removeDriver, reason: 'Wrong phone'));
      expect(p.timeline['detail'],
          'Driver +92 300 0000000 removed · Reason: Wrong phone');
      expect(p.historyEntry!['prevDriverName'], '');
    });

    for (final (action, from, to, label, success) in [
      (TripAction.markOnTheWay, 'driverAssigned', 'onTheWay', 'On the way',
          'Marked on the way · 14:15'),
      (TripAction.markPickedUp, 'onTheWay', 'pickedUp', 'Picked up',
          'Marked picked up · 14:15'),
      (TripAction.markDropped, 'pickedUp', 'dropped', 'Dropped',
          'Marked dropped · 14:15'),
      (TripAction.markCompleted, 'dropped', 'completed', 'Completed',
          'Marked completed · 14:15'),
    ]) {
      test('T4-T7 $label', () {
        final b = _booking(
            trip: {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'},
            ops: {
              if (from != 'driverAssigned')
                'c2': {'status': from, 'day': '2026-12-08', 'reason': 'stale'},
            });
        final p = _planned(b, tripCommand(_tv(b), action));
        expect(p.nextBooking, isNull, reason: 'ops-only');
        expect(p.opsSet, {'status': to, ..._stamp()});
        expect(p.opsDelete, {'reason'});
        expect(p.historyEntry, _hist('advance', from, to));
        expect(p.timeline, {
          'what': 'Trip c2 › $label',
          'detail': 'Makkah · Rawdat Al Khair › Jeddah Airport · 8 Dec 14:50',
          'by': _actor.email,
          'at': _iso,
          'componentId': 'c2',
        });
        expect(p.successText, success);
      });
    }

    test('T8 Back to Driver assigned', () {
      final b = _booking(
          trip: {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'},
          ops: {'c2': {'status': 'onTheWay', 'day': '2026-12-08'}});
      final p = _planned(b, tripCommand(_tv(b), TripAction.backToDriverAssigned,
          reason: 'Pressed by mistake'));
      expect(p.nextBooking, isNull);
      expect(p.opsSet, _stamp());
      expect(p.opsDelete, {'status', 'reason'});
      expect(p.historyEntry,
          _hist('back', 'onTheWay', 'driverAssigned', {'reason': 'Pressed by mistake'}));
      expect(p.timeline['what'], 'Trip c2 › Back to Driver assigned');
      expect(p.timeline['detail'], 'Reason: Pressed by mistake');
      expect(p.successText, 'Moved back to Driver assigned');
    });

    for (final (action, from, to, label) in [
      (TripAction.backToOnTheWay, 'pickedUp', 'onTheWay', 'On the way'),
      (TripAction.backToPickedUp, 'dropped', 'pickedUp', 'Picked up'),
      (TripAction.backToDropped, 'completed', 'dropped', 'Dropped'),
    ]) {
      test('T9-T11 Back to $label', () {
        final b = _booking(
            trip: {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'},
            ops: {'c2': {'status': from, 'day': '2026-12-08'}});
        final p = _planned(b, tripCommand(_tv(b), action, reason: 'Wrong press'));
        expect(p.opsSet, {'status': to, ..._stamp()});
        expect(p.opsDelete, {'reason'});
        expect(p.historyEntry, _hist('back', from, to, {'reason': 'Wrong press'}));
        expect(p.timeline['what'], 'Trip c2 › Back to $label');
        expect(p.successText, 'Moved back to $label');
      });
    }

    test('T12 Mark no-show', () {
      final b = _booking(
          trip: {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'},
          ops: {'c2': {'status': 'onTheWay', 'day': '2026-12-08'}});
      final p = _planned(b, tripCommand(_tv(b), TripAction.noShow,
          reason: 'Nobody at the gate'));
      expect(p.opsSet,
          {'status': 'noShow', 'reason': 'Nobody at the gate', ..._stamp()});
      expect(p.opsDelete, isEmpty);
      expect(p.historyEntry,
          _hist('noShow', 'onTheWay', 'noShow', {'reason': 'Nobody at the gate'}));
      expect(p.timeline['what'], 'Trip c2 › No-show');
      expect(p.timeline['detail'], 'Reason: Nobody at the gate');
      expect(p.successText, 'Marked no-show');
    });

    test('T13 Undo no-show goes back to the step it was marked from', () {
      final at = DateTime.utc(2026, 12, 8, 10);
      ConfirmedBooking marked(String from) => _booking(
          trip: {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'},
          ops: {
            'c2': {
              'status': 'noShow',
              'day': '2026-12-08',
              'reason': 'x y z',
              'history': [_entryAt('noShow', from, 'noShow', at)],
            },
          });
      final fromRoad = _planned(marked('onTheWay'),
          tripCommand(_tv(marked('onTheWay')), TripAction.undoNoShow,
              reason: 'They came after all'));
      expect(fromRoad.opsSet, {'status': 'onTheWay', ..._stamp()});
      expect(fromRoad.opsDelete, {'reason'});
      expect(fromRoad.historyEntry,
          _hist('undo', 'noShow', 'onTheWay', {'reason': 'They came after all'}));
      expect(fromRoad.timeline['what'], 'Trip c2 › No-show undone');
      expect(fromRoad.timeline['detail'],
          'Back to On the way · Reason: They came after all');
      expect(fromRoad.successText, 'No-show undone');

      final fromAssigned = _planned(marked('driverAssigned'),
          tripCommand(_tv(marked('driverAssigned')), TripAction.undoNoShow,
              reason: 'They came'));
      expect(fromAssigned.opsSet, _stamp());
      expect(fromAssigned.opsDelete, {'status', 'reason'});
      expect(fromAssigned.historyEntry!['to'], 'driverAssigned');

      final noEntry = _booking(
          ops: {'c2': {'status': 'noShow', 'day': '2026-12-08'}});
      final fallback = _planned(noEntry,
          tripCommand(_tv(noEntry), TripAction.undoNoShow, reason: 'Nobody knows'));
      expect(fallback.opsDelete, {'status', 'reason'});
      expect(fallback.historyEntry!['to'], 'requested',
          reason: 'no driver: the step falls back to Requested');
    });

    test('T14 Cancel trip', () {
      final b = _booking(trip: {
        'driverName': 'Naveed Akhtar',
        'driverContact': '+92 312 0000000',
      });
      expect(b.travelEndAt, DateTime.utc(2026, 12, 25, 9));
      final p = _planned(b, tripCommand(_tv(b), TripAction.cancel,
          reason: 'Customer moved the trip'));
      expect(_line(p).status, ComponentStatus.cancelled);
      expect(_line(p).fields, b.components[1].fields);
      expect(p.opsSet, {'reason': 'Customer moved the trip', ..._stamp()});
      expect(p.opsDelete, isEmpty);
      expect(p.historyEntry, _hist('cancel', 'driverAssigned', 'cancelled', {
        'reason': 'Customer moved the trip',
        'prevLineStatus': 'confirmed',
      }));
      _keepsTheRest(b, p);
      expect(p.nextBooking!.travelEndAt, DateTime.utc(2026, 12, 20, 5),
          reason: 'the roll-up no longer counts the cancelled line');
      expect(p.timeline['what'], 'Trip c2 › Cancelled');
      expect(p.timeline['detail'],
          'Reason: Customer moved the trip · Was Confirmed with the supplier');
      expect(p.successText, 'Trip cancelled');
    });

    group('T15 Undo cancel (data C2)', () {
      final at = DateTime.utc(2026, 12, 8, 7, 40, 12, 500);
      ConfirmedBooking cancelled({DateTime? updatedAt, String prev = 'requested',
              bool entry = true}) =>
          _booking(
            tripStatus: ComponentStatus.cancelled,
            updatedAt: updatedAt ?? at,
            ops: {
              'c2': {
                'reason': 'Customer moved the trip',
                'day': '2026-12-08',
                'history': [
                  if (entry)
                    _entryAt('cancel', 'requested', 'cancelled', at, {
                      'reason': 'Customer moved the trip',
                      'prevLineStatus': prev,
                    }),
                ],
              },
            },
          );
      test('planned while updatedAt is the cancel\'s at', () {
        final b = cancelled();
        final p = _planned(
            b, tripCommand(_tv(b), TripAction.undoCancel, reason: 'Back on'));
        expect(_line(p).status, ComponentStatus.requested);
        expect(p.opsSet, _stamp());
        expect(p.opsDelete, {'reason'});
        expect(p.historyEntry, _hist('undoCancel', 'cancelled', 'requested', {
          'reason': 'Back on',
          'restoredLineStatus': 'requested',
        }));
        _keepsTheRest(b, p);
        expect(p.timeline['what'], 'Trip c2 › Cancel undone');
        expect(p.timeline['detail'], 'Back to On request · Reason: Back on');
        expect(p.successText, 'Cancel undone');
      });
      test('refused after any later save', () {
        final b = cancelled(updatedAt: at.add(const Duration(milliseconds: 1)));
        expect(
            _refused(b, tripCommand(_tv(b), TripAction.undoCancel, reason: 'Back on')),
            'The booking was changed after this cancel, so the board cannot '
            'undo it safely. Change it on the booking.');
      });
      test('refused for a cancel made on the booking itself', () {
        for (final b in [
          cancelled(entry: false),
          cancelled(prev: 'declined'),
          cancelled(prev: 'cancelled'),
          cancelled(prev: 'nonsense'),
        ]) {
          expect(
              _refused(
                  b, tripCommand(_tv(b), TripAction.undoCancel, reason: 'Back on')),
              'This trip was cancelled on the booking itself, so the board '
              'cannot tell what it was before. Change it on the booking.');
        }
      });
      test('each restorable status', () {
        for (final s in ['draft', 'requested', 'confirmed', 'waitlisted']) {
          final b = cancelled(prev: s);
          final p = _planned(
              b, tripCommand(_tv(b), TripAction.undoCancel, reason: 'Back on'));
          expect(_line(p).status.id, s);
        }
      });
    });

    test('T16 Add a note: any step, even a cancelled booking', () {
      final b = _booking(stage: BookingStage.cancelled);
      final p = _planned(b, tripCommand(_tv(b), TripAction.addNote,
          headline: '  Flight delayed ', text: ' Now arrives 15:35. '));
      expect(p.nextBooking, isNull);
      expect(p.opsSet, isEmpty);
      expect(p.opsDelete, isEmpty);
      expect(p.historyEntry, isNull);
      expect(p.noteEntry, {
        'at': _iso,
        'by': _actor.email,
        'byName': _actor.name,
        'headline': 'Flight delayed',
        'text': 'Now arrives 15:35.',
      });
      expect(p.timeline['what'], 'Trip c2 › Note');
      expect(p.timeline['detail'], 'Flight delayed — Now arrives 15:35.');
      expect(p.successText, 'Note added');
      final short = _planned(
          b, tripCommand(_tv(b), TripAction.addNote, headline: 'Gate 4'));
      expect(short.noteEntry!.containsKey('text'), isFalse);
      expect(short.timeline['detail'], 'Gate 4');
      expect(_refused(b, tripCommand(_tv(b), TripAction.addNote, headline: '  ')),
          'Write a headline first.');
    });
  });

  group('Hotel rows (2.4)', () {
    test('H1 Mark checked in, Reserved and Confirmed alike (C8)', () {
      final b = _booking();
      final shownReserved =
          _sv(_booking(stayStatus: ComponentStatus.requested));
      for (final s in [_sv(b), shownReserved]) {
        final p = _planned(b, stayCommand(s, StayAction.checkIn));
        expect(p.nextBooking, isNull);
        expect(p.opsSet,
            {'status': 'checkedIn', 'checkedInAt': _iso, ..._stamp()});
        expect(p.opsDelete, {'reason', 'checkedOutAt', 'leftOn'});
        expect(p.historyEntry, _hist('checkIn', 'confirmed', 'checkedIn'));
        expect(p.timeline, {
          'what': 'Stay c3 › Checked in',
          'detail': 'Dar Al Noor, Makkah · Imtiaz Rana',
          'by': _actor.email,
          'at': _iso,
          'componentId': 'c3',
        });
        expect(p.successText, 'Checked in · 16:15');
      }
    });

    test('H1 and H3 wait for the check-in day', () {
      final b = _booking(stayIn: '2026-12-09');
      expect(_refused(b, stayCommand(_sv(b), StayAction.checkIn)),
          'Check-in can be marked from Wed 9 Dec. Nothing was saved.');
      expect(
          _refused(b, stayCommand(_sv(b), StayAction.noShow, reason: 'Not here')),
          'Check-in can be marked from Wed 9 Dec. Nothing was saved.');
    });

    ConfirmedBooking marked(String status, {Map<String, dynamic> more = const {}}) =>
        _booking(ops: {
          'c3': {
            'status': status,
            'day': '2026-12-08',
            'history': [
              _entryAt(status == 'checkedIn' ? 'checkIn' : status, 'confirmed',
                  status, DateTime.utc(2026, 12, 8, 9, 10)),
            ],
            ...more,
          },
        });

    test('H2 Mark checked out', () {
      final b = marked('checkedIn');
      final p = _planned(b, stayCommand(_sv(b), StayAction.checkOut));
      expect(p.opsSet,
          {'status': 'checkedOut', 'checkedOutAt': _iso, ..._stamp()});
      expect(p.opsDelete, {'reason'});
      expect(p.historyEntry, _hist('checkOut', 'checkedIn', 'checkedOut'));
      expect(p.timeline['what'], 'Stay c3 › Checked out');
      expect(p.timeline['detail'], 'Dar Al Noor, Makkah · Imtiaz Rana');
      expect(p.successText, 'Checked out · 16:15');
    });

    test('H3 Mark no-show', () {
      final b = _booking();
      final p = _planned(
          b, stayCommand(_sv(b), StayAction.noShow, reason: 'Guest did not come'));
      expect(p.opsSet,
          {'status': 'noShow', 'reason': 'Guest did not come', ..._stamp()});
      expect(p.historyEntry, _hist('noShow', 'confirmed', 'noShow',
          {'reason': 'Guest did not come'}));
      expect(p.timeline['what'], 'Stay c3 › No-show');
      expect(p.successText, 'Marked no-show');
    });

    test('H4 Cancel stay', () {
      final b = _booking();
      final p = _planned(
          b, stayCommand(_sv(b), StayAction.cancel, reason: 'Changed hotel'));
      expect(_line(p).status, ComponentStatus.cancelled);
      expect(p.opsSet, {'reason': 'Changed hotel', ..._stamp()});
      expect(p.historyEntry, _hist('cancel', 'confirmed', 'cancelled', {
        'reason': 'Changed hotel',
        'prevLineStatus': 'confirmed',
      }));
      _keepsTheRest(b, p);
      expect(p.timeline['what'], 'Stay c3 › Cancelled');
      expect(p.timeline['detail'],
          'Reason: Changed hotel · Was Confirmed with the supplier');
      expect(p.successText, 'Stay cancelled');
    });

    test('H5 Mark left early, inside the allowed days only', () {
      final b = marked('checkedIn');
      final p = _planned(b, stayCommand(_sv(b), StayAction.leftEarly,
          reason: 'Family emergency', leftOn: const OpsDay(2026, 12, 8)));
      expect(p.opsSet, {
        'status': 'leftEarly',
        'leftOn': '2026-12-08',
        'reason': 'Family emergency',
        ..._stamp(),
      });
      expect(p.historyEntry, _hist('leftEarly', 'checkedIn', 'leftEarly',
          {'reason': 'Family emergency', 'leftOn': '2026-12-08'}));
      expect(p.timeline['what'], 'Stay c3 › Left early');
      expect(p.timeline['detail'], 'Left on 8 Dec · Reason: Family emergency');
      expect(p.successText, 'Marked left early');
      for (final bad in [const OpsDay(2026, 12, 7), const OpsDay(2026, 12, 9), null]) {
        expect(
            _refused(b, stayCommand(_sv(b), StayAction.leftEarly,
                reason: 'Family emergency', leftOn: bad)),
            'Choose a leaving date from Tue 8 Dec to Tue 8 Dec. Nothing was '
            'saved.');
      }
    });

    for (final (status, action, expectSet, expectDelete, to, what) in [
      ('checkedIn', StayAction.undoCheckIn, <String, dynamic>{},
          {'status', 'checkedInAt', 'reason'}, 'confirmed', 'Check-in undone'),
      ('checkedOut', StayAction.undoCheckOut, {'status': 'checkedIn'},
          {'checkedOutAt', 'reason'}, 'checkedIn', 'Check-out undone'),
      ('noShow', StayAction.undoNoShow, <String, dynamic>{},
          {'status', 'reason'}, 'confirmed', 'No-show undone'),
      ('leftEarly', StayAction.undoLeftEarly, {'status': 'checkedIn'},
          {'leftOn', 'reason'}, 'checkedIn', 'Left early undone'),
    ]) {
      test('H6-H9 $what', () {
        final b = marked(status);
        final p = _planned(b, stayCommand(_sv(b), action, reason: 'Wrong press'));
        expect(p.nextBooking, isNull);
        expect(p.opsSet, {...expectSet, ..._stamp()});
        expect(p.opsDelete, expectDelete);
        expect(p.historyEntry, _hist('undo', status, to, {'reason': 'Wrong press'}));
        expect(p.timeline['what'], 'Stay c3 › $what');
        expect(p.timeline['detail'], 'Reason: Wrong press');
        expect(p.successText, what);
      });
    }

    test('H6 back to Reserved when the supplier has not confirmed', () {
      final b = _booking(stayStatus: ComponentStatus.waitlisted, ops: {
        'c3': {'status': 'checkedIn', 'day': '2026-12-08'},
      });
      final p = _planned(
          b, stayCommand(_sv(b), StayAction.undoCheckIn, reason: 'Wrong press'));
      expect(p.historyEntry!['to'], 'reserved');
    });

    test('H10 Undo cancel', () {
      final at = DateTime.utc(2026, 12, 8, 6, 30);
      final b = _booking(
        stayStatus: ComponentStatus.cancelled,
        updatedAt: at,
        ops: {
          'c3': {
            'reason': 'Changed hotel',
            'history': [
              _entryAt('cancel', 'confirmed', 'cancelled', at,
                  {'prevLineStatus': 'confirmed'}),
            ],
          },
        },
      );
      final p = _planned(
          b, stayCommand(_sv(b), StayAction.undoCancel, reason: 'Kept after all'));
      expect(_line(p).status, ComponentStatus.confirmed);
      expect(p.historyEntry, _hist('undoCancel', 'cancelled', 'confirmed', {
        'reason': 'Kept after all',
        'restoredLineStatus': 'confirmed',
      }));
      expect(p.timeline['what'], 'Stay c3 › Cancel undone');
      expect(p.timeline['detail'], 'Back to Confirmed · Reason: Kept after all');
      final stale = _booking(
          stayStatus: ComponentStatus.cancelled,
          updatedAt: at.add(const Duration(minutes: 1)),
          ops: b.ops);
      expect(
          _refused(stale,
              stayCommand(_sv(stale), StayAction.undoCancel, reason: 'Kept')),
          'The booking was changed after this cancel, so the board cannot '
          'undo it safely. Change it on the booking.');
      final onBooking = _booking(
          stayStatus: ComponentStatus.cancelled, updatedAt: at);
      expect(
          _refused(onBooking,
              stayCommand(_sv(onBooking), StayAction.undoCancel, reason: 'Kept')),
          'This stay was cancelled on the booking itself, so the board cannot '
          'tell what it was before. Change it on the booking.');
    });

    test('H11 Add a note', () {
      final b = _booking();
      final p = _planned(b, stayCommand(_sv(b), StayAction.addNote,
          headline: 'Late arrival', text: 'Flight lands at 02:00.'));
      expect(p.noteEntry!['headline'], 'Late arrival');
      expect(p.timeline['what'], 'Stay c3 › Note');
      expect(p.timeline['detail'], 'Late arrival — Flight lands at 02:00.');
      expect(p.opsSet, isEmpty);
    });
  });

  group('a line press on a moved line removes the old day\'s step (L2)', () {
    // The trip was marked on 7 Dec; the booking then moved it to 8 Dec,
    // so the board ignores that step (C14) until a press stamps 8 Dec.
    final markedAt = DateTime.utc(2026, 12, 7, 9);
    Map<String, dynamic> movedTrip(String status) => {
          'c2': {
            'status': status,
            'day': '2026-12-07',
            'reason': 'Nobody at the gate',
            'statusAt': markedAt.toIso8601String(),
            'history': [
              _entryAt(status == 'noShow' ? 'noShow' : 'advance',
                  'driverAssigned', status, markedAt),
            ],
          },
        };
    const naveed = {
      'driverName': 'Naveed Akhtar',
      'driverContact': '+92 312 0000000',
    };

    /// What Firestore holds after [presses], each built from the booking
    /// as it is by then, through the fake writer.
    Future<FakeOpsWriter> pressed(ConfirmedBooking b,
        List<OpsCommand Function(ConfirmedBooking now)> presses) async {
      final fake = FakeOpsWriter([b], actor: _actor, clock: () => _now);
      for (final press in presses) {
        await fake.run(press(fake.current.single));
      }
      return fake;
    }

    Map<String, dynamic> rawOps(FakeOpsWriter fake, String cid) =>
        Map<String, dynamic>.from(
            (fake.rawDoc(_number)['ops'] as Map)[cid] as Map);

    TripView tripNow(FakeOpsWriter fake) => _tv(fake.current.single);

    test('T1 Assign driver', () async {
      final b = _booking(ops: movedTrip('noShow'));
      final t = _tv(b);
      expect(t.step, TripStep.requested);
      expect(t.rescheduledFrom?.step, TripStep.noShow);
      final p = _planned(
          b, tripCommand(t, TripAction.assignDriver, driver: _asif));
      expect(p.opsSet, _stamp());
      expect(p.opsDelete, {'reason', 'status'});
      expect(p.historyEntry!['from'], 'requested');
      expect(p.historyEntry!['to'], 'driverAssigned');
      _keepsTheRest(b, p);

      final fake = await pressed(b, [
        (now) => tripCommand(_tv(now), TripAction.assignDriver, driver: _asif),
      ]);
      expect(tripNow(fake).step, TripStep.driverAssigned);
      expect(tripNow(fake).rescheduledFrom, isNull);
      final ops = rawOps(fake, 'c2');
      expect(ops.containsKey('status'), isFalse);
      expect(ops['day'], '2026-12-08');
      expect([for (final e in ops['history'] as List) (e as Map)['to']],
          ['noShow', 'driverAssigned'],
          reason: 'the history keeps the old step');
    });

    test('T2 Change driver', () async {
      final b = _booking(trip: naveed, ops: movedTrip('onTheWay'));
      expect(_tv(b).step, TripStep.driverAssigned);
      final p = _planned(
          b, tripCommand(_tv(b), TripAction.changeDriver, driver: _asif));
      expect(p.opsSet, _stamp());
      expect(p.opsDelete, {'reason', 'status'});
      final fake = await pressed(b, [
        (now) => tripCommand(_tv(now), TripAction.changeDriver, driver: _asif),
      ]);
      expect(tripNow(fake).step, TripStep.driverAssigned);
      expect(tripNow(fake).driverName, 'Asif Javed');
      expect(rawOps(fake, 'c2').containsKey('status'), isFalse);
    });

    test('T3 Remove driver', () async {
      final b = _booking(trip: naveed, ops: movedTrip('completed'));
      expect(_tv(b).step, TripStep.driverAssigned);
      final p = _planned(b, tripCommand(_tv(b), TripAction.removeDriver,
          reason: 'Driver unwell'));
      expect(p.opsSet, _stamp());
      expect(p.opsDelete, {'reason', 'status'});
      final fake = await pressed(b, [
        (now) => tripCommand(_tv(now), TripAction.removeDriver,
            reason: 'Driver unwell'),
      ]);
      expect(tripNow(fake).step, TripStep.requested);
      expect(rawOps(fake, 'c2').containsKey('status'), isFalse);
    });

    test('T14 Cancel trip, then T15 Undo cancel', () async {
      final b = _booking(trip: naveed, ops: movedTrip('noShow'));
      expect(_tv(b).step, TripStep.driverAssigned);
      final cancel = _planned(b, tripCommand(_tv(b), TripAction.cancel,
          reason: 'Customer moved the trip'));
      expect(cancel.opsSet, {'reason': 'Customer moved the trip', ..._stamp()});
      expect(cancel.opsDelete, {'status'});
      final fake = await pressed(b, [
        (now) => tripCommand(_tv(now), TripAction.cancel,
            reason: 'Customer moved the trip'),
      ]);
      expect(tripNow(fake).step, TripStep.cancelled);
      final undo = _planned(fake.current.single,
          tripCommand(tripNow(fake), TripAction.undoCancel, reason: 'Back on'));
      expect(undo.opsDelete, {'reason'}, reason: 'nothing old is left');
      expect(undo.historyEntry!['to'], 'driverAssigned');
      await fake.run(
          tripCommand(tripNow(fake), TripAction.undoCancel, reason: 'Back on'));
      expect(tripNow(fake).step, TripStep.driverAssigned,
          reason: 'the trip starts again from its derived step (C14)');
      expect(rawOps(fake, 'c2').containsKey('status'), isFalse);
    });

    test('T15 Undo cancel removes an old day\'s step it finds', () {
      final at = DateTime.utc(2026, 12, 8, 7, 40, 12, 500);
      final b = _booking(
        trip: naveed,
        tripStatus: ComponentStatus.cancelled,
        updatedAt: at,
        ops: {
          'c2': {
            'status': 'noShow',
            'day': '2026-12-07',
            'reason': 'Customer moved the trip',
            'history': [
              _entryAt('cancel', 'driverAssigned', 'cancelled', at,
                  {'prevLineStatus': 'confirmed'}),
            ],
          },
        },
      );
      final p = _planned(
          b, tripCommand(_tv(b), TripAction.undoCancel, reason: 'Back on'));
      expect(p.opsSet, _stamp());
      expect(p.opsDelete, {'reason', 'status'});
      expect(p.historyEntry!['to'], 'driverAssigned');
    });

    test('a step marked on the line\'s own day stays (2.2 as before)', () {
      final today = _booking(
          trip: naveed, ops: {'c2': {'status': 'onTheWay', 'day': '2026-12-08'}});
      expect(
          _planned(today,
                  tripCommand(_tv(today), TripAction.changeDriver, driver: _asif))
              .opsDelete,
          {'reason'});
      expect(
          _planned(today, tripCommand(_tv(today), TripAction.cancel,
                  reason: 'Customer moved the trip'))
              .opsDelete,
          isEmpty);
      // An ops-only press sets its own status over the old day's one.
      final moved = _booking(trip: naveed, ops: movedTrip('completed'));
      final p = _planned(moved, tripCommand(_tv(moved), TripAction.markOnTheWay));
      expect(p.opsSet, {'status': 'onTheWay', ..._stamp()});
      expect(p.opsDelete, {'reason'});
    });

    test('H4 Cancel stay, then H10 Undo cancel', () async {
      final b = _booking(ops: {
        'c3': {
          'status': 'checkedOut',
          'day': '2026-12-05',
          'checkedInAt': '2026-12-05T09:00:00.000Z',
          'checkedOutAt': '2026-12-06T07:00:00.000Z',
          'history': [
            _entryAt('checkIn', 'confirmed', 'checkedIn',
                DateTime.utc(2026, 12, 5, 9)),
            _entryAt('checkOut', 'checkedIn', 'checkedOut',
                DateTime.utc(2026, 12, 6, 7)),
          ],
        },
      });
      expect(_sv(b).step, StayStep.confirmed);
      expect(_sv(b).rescheduledFrom?.step, StayStep.checkedOut);
      final cancel = _planned(
          b, stayCommand(_sv(b), StayAction.cancel, reason: 'Changed hotel'));
      expect(cancel.opsSet, {'reason': 'Changed hotel', ..._stamp()});
      expect(cancel.opsDelete,
          {'status', 'checkedInAt', 'checkedOutAt', 'leftOn'});
      final fake = await pressed(b, [
        (now) => stayCommand(_sv(now), StayAction.cancel, reason: 'Changed hotel'),
      ]);
      expect(_sv(fake.current.single).step, StayStep.cancelled);
      await fake.run(stayCommand(_sv(fake.current.single), StayAction.undoCancel,
          reason: 'Kept after all'));
      final s = _sv(fake.current.single);
      expect(s.step, StayStep.confirmed,
          reason: 'back to the step it had, not Checked out');
      expect(s.rescheduledFrom, isNull);
      final ops = rawOps(fake, 'c3');
      for (final k in ['status', 'checkedInAt', 'checkedOutAt', 'leftOn']) {
        expect(ops.containsKey(k), isFalse, reason: k);
      }
      expect(ops['day'], '2026-12-08');
      expect(ops['history'], hasLength(4), reason: 'the history keeps all');
    });

    test('H10 Undo cancel removes an old day\'s step it finds', () {
      final at = DateTime.utc(2026, 12, 8, 6, 30);
      final b = _booking(
        stayStatus: ComponentStatus.cancelled,
        updatedAt: at,
        ops: {
          'c3': {
            'status': 'leftEarly',
            'day': '2026-12-05',
            'leftOn': '2026-12-06',
            'reason': 'Changed hotel',
            'history': [
              _entryAt('cancel', 'confirmed', 'cancelled', at,
                  {'prevLineStatus': 'confirmed'}),
            ],
          },
        },
      );
      final p = _planned(b,
          stayCommand(_sv(b), StayAction.undoCancel, reason: 'Kept after all'));
      expect(p.opsSet, _stamp());
      expect(p.opsDelete,
          {'reason', 'status', 'checkedInAt', 'checkedOutAt', 'leftOn'});
      expect(p.historyEntry!['to'], 'confirmed');
    });

    test('a stored status that is not a string is ignored, so a press '
        'leaves it; a string the board does not know goes (L4)', () async {
      for (final odd in <Object>[
        const ['noShow'],
        const {'status': 'noShow'},
        3,
        true,
      ]) {
        // A trip and a stay, each marked on another day than its own.
        final b = _booking(ops: {
          'c2': {'status': odd, 'day': '2026-12-07'},
          'c3': {
            'status': odd,
            'day': '2026-12-05',
            'checkedInAt': '2026-12-05T09:00:00.000Z',
          },
        });
        expect(_tv(b).step, TripStep.requested, reason: '$odd');
        expect(_tv(b).rescheduledFrom, isNull, reason: '$odd');
        expect(_sv(b).step, StayStep.confirmed, reason: '$odd');
        final assign = _planned(
            b, tripCommand(_tv(b), TripAction.assignDriver, driver: _asif));
        expect(assign.opsSet, _stamp(), reason: '$odd');
        expect(assign.opsDelete, {'reason'}, reason: '$odd: nothing to remove');
        final cancel = _planned(
            b, stayCommand(_sv(b), StayAction.cancel, reason: 'Changed hotel'));
        expect(cancel.opsDelete, isEmpty, reason: '$odd: nothing to remove');

        // Written as Firestore would: the value stays, and nobody reads it.
        final fake = FakeOpsWriter([b], actor: _actor, clock: () => _now);
        await fake.run(
            tripCommand(_tv(b), TripAction.assignDriver, driver: _asif));
        expect(rawOps(fake, 'c2')['status'], odd);
        expect(rawOps(fake, 'c2')['day'], '2026-12-08');
        expect(tripNow(fake).step, TripStep.driverAssigned, reason: '$odd');
      }
      // A string is read, even one the board does not know: L2 removes it.
      final bogus = _booking(ops: {
        'c2': {'status': 'bogus', 'day': '2026-12-07'},
      });
      expect(
          _planned(bogus,
                  tripCommand(_tv(bogus), TripAction.assignDriver, driver: _asif))
              .opsDelete,
          {'reason', 'status'});
    });
  });

  group('every driver the Assign dialog offers is one planOps accepts (A-2)',
      () {
    ConfirmedBooking withDrivers(List<Map<String, String>> drivers) =>
        ConfirmedBooking.fromMap('MF-BKG-261207-123450', {
          'stage': 'confirmed',
          'customerName': 'Tariq Mahmood',
          'components': [
            for (final (i, d) in drivers.indexed)
              {
                'id': 'c${i + 1}',
                'kind': 'transport',
                'status': 'confirmed',
                'fields': {
                  'serviceDate': '2026-12-07',
                  'pickupTime': '10:${(10 + i).toString().padLeft(2, '0')}',
                  ...d,
                },
              },
          ],
        });

    test('recent and saved drivers, odd ones included', () {
      final others = withDrivers([
        {'driverName': 'Kamran Ali',
          'driverContact': '0300-0000000 / 0321-0000000'},
        {'driverName': 'A', 'driverContact': '+92 300 0000001'},
        {'driverName': 'x' * 61, 'driverContact': '+92 300 0000002'},
        {'driverName': 'Bilal Khan', 'driverContact': '0300-12'},
        {'driverName': 'Zubair Shah', 'driverContact': '(0300) 000-0003'},
      ]);
      const saved = [
        SavedDriver(id: 'd_1', name: 'Asif Javed', phone: '+92 321 0000000'),
        SavedDriver(id: 'd_2', name: 'B', phone: '+92 321 0000001'),
        SavedDriver(id: 'd_3', name: 'Hamid Raza', phone: 'N/A'),
        SavedDriver(
            id: 'd_4', name: 'Sajid Mir', phone: '+92 321 0000004', active: false),
      ];
      final b = _booking();
      final target = _tv(b);
      expect(target.step, TripStep.requested);
      final options = driverOptions(
          saved: saved,
          bookings: [others, b],
          dayTrips: [target],
          forTrip: target);
      // Saved first; then recent ones, latest trip first (Imran Yousaf
      // drives c1 of the same booking on 20 Dec).
      expect([for (final o in options) o.choice.name],
          ['Asif Javed', 'Imran Yousaf', 'Zubair Shah', 'Kamran Ali'],
          reason: 'only drivers planOps accepts');
      for (final o in options) {
        final r = planOps(b,
            tripCommand(target, TripAction.assignDriver, driver: o.choice),
            actor: _actor, now: _now);
        expect(r, isA<Planned>(), reason: o.choice.name);
      }
    });

    test('name mode keeps a stored phone as it is', () {
      // A phone-only trip whose stored contact holds two numbers: the
      // dialog fills the phone in, staff write the name, and it saves.
      final b = _booking(trip: {'driverContact': '0300-0000000 / 0321-0000000'});
      final t = _tv(b);
      expect(t.driverPhoneOnly, isTrue);
      final p = _planned(
          b,
          tripCommand(t, TripAction.changeDriver,
              driver: const DriverChoice(
                  name: 'Kamran Ali', phone: '0300-0000000 / 0321-0000000')));
      expect(p.successText, 'Driver name saved · Kamran Ali');
      expect(_line(p).fields['driverContact'], '0300-0000000 / 0321-0000000');
    });
  });

  group('refusals (2.6), word for word', () {
    test('the line is gone', () {
      final b = _booking();
      final cmd = OpsCommand(
          number: _number, cid: 'c9', action: OpsAction.tripAdvance,
          expected: 'driverAssigned');
      expect(_refused(b, cmd),
          'This service is no longer on booking $_number. Nothing was saved.');
    });
    test('a trip action on a hotel line is no trip', () {
      final b = _booking();
      final cmd = OpsCommand(
          number: _number, cid: 'c3', action: OpsAction.tripAdvance,
          expected: 'confirmed');
      expect(_refused(b, cmd),
          'This service is no longer on booking $_number. Nothing was saved.');
    });
    test('the booking was cancelled', () {
      final b = _booking(stage: BookingStage.cancelled);
      expect(_refused(b, tripCommand(_tv(_booking()), TripAction.assignDriver,
              driver: _asif)),
          'This booking was cancelled. Nothing was saved.');
    });
    test('the trip changed, with who and when when the board did it', () {
      final shown = _tv(_booking(trip: {
        'driverName': 'Naveed Akhtar',
        'driverContact': '+92 312 0000000',
      }));
      final b = _booking(
          trip: {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'},
          ops: {
            'c2': {
              'status': 'onTheWay',
              'day': '2026-12-08',
              'history': [
                _entryAt('advance', 'driverAssigned', 'onTheWay',
                    DateTime.utc(2026, 12, 8, 11, 12)),
              ],
            },
          });
      expect(_refused(b, tripCommand(shown, TripAction.markOnTheWay)),
          'This trip changed while you were looking. It is now On the way — '
          'Sana K. · 14:12. Nothing was saved.');
      final byForm = _booking(tripStatus: ComponentStatus.cancelled);
      expect(_refused(byForm, tripCommand(shown, TripAction.markOnTheWay)),
          'This trip changed while you were looking. It is now Cancelled. '
          'Nothing was saved.');
    });
    test('the stay changed', () {
      final shown = _sv(_booking());
      final b = _booking(ops: {
        'c3': {
          'status': 'checkedIn',
          'day': '2026-12-08',
          'history': [
            _entryAt('checkIn', 'confirmed', 'checkedIn',
                DateTime.utc(2026, 12, 8, 11, 10)),
          ],
        },
      });
      expect(_refused(b, stayCommand(shown, StayAction.checkIn)),
          'This stay changed while you were looking. It is now Checked in — '
          'Sana K. · 16:10. Nothing was saved.');
      expect(
          _refused(_booking(stayStatus: ComponentStatus.cancelled),
              stayCommand(shown, StayAction.noShow, reason: 'Not here')),
          'This stay changed while you were looking. It is now Cancelled. '
          'Nothing was saved.');
    });
    test('a reason is needed: 3 to 140 characters', () {
      final b = _booking(
          trip: {'driverName': 'Naveed Akhtar', 'driverContact': '+92 312 0000000'});
      for (final r in ['', '  ', 'ab', 'x' * 141]) {
        expect(_refused(b, tripCommand(_tv(b), TripAction.noShow, reason: r)),
            'Write a short reason first.', reason: '"$r"');
      }
      expect(
          _planned(b, tripCommand(_tv(b), TripAction.noShow, reason: 'x' * 140))
              .opsSet['reason'],
          'x' * 140);
    });
    test('an action the step does not offer is refused, not guessed', () {
      final b = _booking();
      expect(_refused(b, tripCommand(_tv(b), TripAction.markOnTheWay)),
          'This trip changed while you were looking. It is now Requested. '
          'Nothing was saved.');
    });
  });

  group('the fake writes what Firestore would hold (4.4)', () {
    test('an ops-only press leaves updatedAt; a line press writes it as at',
        () async {
      final b = _booking(trip: {
        'driverName': 'Naveed Akhtar',
        'driverContact': '+92 312 0000000',
      });
      final fake = FakeOpsWriter([b], actor: _actor, clock: () => _now);
      final before = fake.rawDoc(_number)['updatedAt'];
      expect(before, '2026-12-07T09:00:00.000Z');
      {
        await fake.run(tripCommand(_tv(b), TripAction.markOnTheWay));
        final raw = fake.rawDoc(_number);
        expect(raw['updatedAt'], before);
        expect(raw['components'], fake.rawDoc(_number)['components']);
        expect((raw['ops'] as Map)['c2']['status'], 'onTheWay');
        expect(((raw['ops'] as Map)['c1'] as Map)['status'], 'completed');
        final now = fake.current.single;
        await fake.run(tripCommand(tripViewOf(now, now.components[1]),
            TripAction.cancel, reason: 'Customer moved'));
        final after = fake.rawDoc(_number);
        expect(after['updatedAt'], _iso);
        expect(((after['ops'] as Map)['c2'] as Map)['status'], 'onTheWay',
            reason: 'a line press leaves ops.status as it was');
        expect(((after['ops'] as Map)['c2'] as Map)['history'], hasLength(2));
        expect(fake.timeline(_number), hasLength(2));
        expect(fake.timeline(_number).last['what'], 'Trip c2 › Cancelled');
        // A stale press is refused as OpsConflict, and records nothing.
        await expectLater(
            fake.run(tripCommand(_tv(b), TripAction.markOnTheWay)),
            throwsA(isA<OpsConflict>()));
        expect(fake.timeline(_number), hasLength(2));
      }
    });
  });

  group('planOps never throws, and every plan keeps the rules (M1)', () {
    test('generated bookings and commands', () {
      final rnd = Random(8122026);
      final odd = <Object?>[
        null, 'x', 3, const [1], true, '', '2026-12-08', '2026-02-30',
        {'nested': 'map'},
      ];
      Object? pick(List<Object?> xs) => xs[rnd.nextInt(xs.length)];
      const statuses = ComponentStatus.values;
      const kinds = ['transport', 'hotel', 'flight', 'other'];
      const stepIds = [
        'requested', 'driverAssigned', 'onTheWay', 'pickedUp', 'dropped',
        'completed', 'cancelled', 'noShow', 'declined', 'reserved', 'confirmed',
        'checkedIn', 'checkedOut', 'leftEarly', '', 'bogus',
      ];
      var planned = 0;
      for (var n = 0; n < 3000; n++) {
        final lines = <Map<String, dynamic>>[];
        final ops = <String, dynamic>{};
        for (var i = 1; i <= 1 + rnd.nextInt(4); i++) {
          final id = rnd.nextInt(10) == 0 ? 'x$i' : 'c$i';
          final day = const OpsDay(2026, 12, 6).addDays(rnd.nextInt(5));
          lines.add({
            'id': id,
            'kind': kinds[rnd.nextInt(kinds.length)],
            'status': statuses[rnd.nextInt(statuses.length)].id,
            if (rnd.nextBool()) 'startAt': day.startUtc(5).toIso8601String(),
            if (rnd.nextBool())
              'endAt': day.addDays(rnd.nextInt(4) - 1).startUtc(5).toIso8601String(),
            'fields': {
              if (rnd.nextBool()) 'serviceDate': pick([day.iso, 'tomorrow', 7]),
              if (rnd.nextBool()) 'pickupTime': pick(['16:00', '4pm', '', 9]),
              if (rnd.nextBool()) 'driverName': pick(['Naveed Akhtar', '  ', 3]),
              if (rnd.nextBool())
                'driverContact': pick(['+92 312 0000000', 'N/A', null]),
              if (rnd.nextBool()) 'pickupPoint': pick(['Jeddah Airport', 'LHE']),
              if (rnd.nextBool()) 'hotelName': 'Dar Al Noor',
            },
          });
          if (rnd.nextBool()) {
            ops[id] = rnd.nextInt(5) == 0
                ? pick(odd)
                : {
                    'status': pick(['onTheWay', 'noShow', 'checkedIn',
                      'leftEarly', 'bogus', 3]),
                    'day': pick(odd),
                    'reason': pick(['x y z', 4]),
                    'history': rnd.nextBool()
                        ? pick(odd)
                        : [
                            for (var h = 0; h < rnd.nextInt(3); h++)
                              {
                                'action': pick(['cancel', 'noShow', 'advance',
                                  'assignDriver', 5]),
                                'from': pick(stepIds),
                                'to': pick(stepIds),
                                'at': pick([
                                  '2026-12-08T07:40:12.500Z',
                                  'yesterday',
                                  null,
                                ]),
                                'prevLineStatus': pick(
                                    ['confirmed', 'declined', 'draft', 7]),
                                'driverName': pick(['Kamran Ali', null]),
                              },
                            if (rnd.nextInt(3) == 0) pick(odd),
                          ],
                  };
          }
        }
        final fresh = ConfirmedBooking.fromMap('MF-BKG-261208-12345$n', {
          'number': 'MF-BKG-261208-12345$n',
          'stage': pick(['confirmed', 'cancelled', 'onHold', 'bogus']),
          'updatedAt': pick(['2026-12-08T07:40:12.500Z', null, 'x']),
          'createdAt': pick(['2026-12-01T09:00:00.000Z', null]),
          'components': lines,
          'ops': rnd.nextInt(10) == 0 ? pick(odd) : ops,
        });
        final cmd = OpsCommand(
          number: fresh.number,
          cid: rnd.nextInt(8) == 0
              ? 'c9'
              : (lines[rnd.nextInt(lines.length)]['id'] as String),
          action: OpsAction.values[rnd.nextInt(OpsAction.values.length)],
          expected: stepIds[rnd.nextInt(stepIds.length)],
          expectedDriver: pick(['|', 'naveed akhtar|923120000000', '']) as String,
          reason: pick(['', 'ab', 'A good reason', 'x' * 200]) as String,
          leftOn: pick([null, const OpsDay(2026, 12, 7), const OpsDay(2026, 12, 8)])
              as OpsDay?,
          driver: pick([null, _naveed, _asif,
            const DriverChoice(name: '', phone: '')]) as DriverChoice?,
          noteHeadline: pick(['', 'Gate 4', 'x' * 100]) as String,
          noteText: pick(['', 'y' * 400]) as String,
        );
        final PlanResult r;
        try {
          r = planOps(fresh, cmd, actor: _actor, now: _now);
        } catch (e, st) {
          fail('planOps threw $e for ${fresh.toMap()} / ${cmd.action}\n$st');
        }
        if (r is! Planned) continue;
        planned++;
        final p = r.plan;
        expect(p.cid, cmd.cid);
        expect(p.atIso, _iso);
        expect(p.timeline['componentId'], cmd.cid);
        expect(p.timeline['at'], _iso);
        expect(DateTime.tryParse(p.timeline['at'] as String), isNotNull);
        expect('${p.timeline['what']}', startsWith(
            fresh.components.firstWhere((c) => c.id == cmd.cid).kind ==
                    'transport'
                ? 'Trip ${cmd.cid} › '
                : 'Stay ${cmd.cid} › '));
        if (p.historyEntry != null) expect(p.historyEntry!['at'], _iso);
        if (p.opsSet.containsKey('statusAt')) {
          expect(p.opsSet['statusAt'], _iso);
        }
        for (final v in p.opsSet.values) {
          expect(v, isA<String>(), reason: 'ops leaves are strings only');
        }
        expect((p.noteEntry?['headline'] as String?)?.length ?? 0,
            lessThanOrEqualTo(80));
        expect((p.noteEntry?['text'] as String?)?.length ?? 0,
            lessThanOrEqualTo(300));
        final next = p.nextBooking;
        if (next == null) {
          // Ops-only: an ops-only plan never returns a booking.
          continue;
        }
        _linePressStatusRule(fresh, cmd, p);
        // The only supplier statuses ever written.
        final before = fresh.components.firstWhere((c) => c.id == cmd.cid);
        final after = next.components.firstWhere((c) => c.id == cmd.cid);
        if (after.status != before.status) {
          expect(
              after.status == ComponentStatus.cancelled ||
                  kRestorableLineStatuses.contains(after.status.id),
              isTrue);
        }
        // Only the driver keys of fields ever change.
        final changed = {
          for (final k in {...before.fields.keys, ...after.fields.keys})
            if ('${before.fields[k]}' != '${after.fields[k]}' ||
                before.fields.containsKey(k) != after.fields.containsKey(k))
              k,
        };
        expect(changed.difference({'driverName', 'driverContact'}), isEmpty);
        for (final c in fresh.components) {
          if (c.id == cmd.cid) continue;
          expect(next.components.firstWhere((x) => x.id == c.id).toMap(),
              c.toMap());
        }
        expect(next.ops, fresh.ops);
        expect(next.vouchers, fresh.vouchers);
        expect(next.invoiceNumber, fresh.invoiceNumber);
        expect(next.cancellation.toMap(), fresh.cancellation.toMap());
        expect(next.stage, fresh.stage);
      }
      expect(planned, greaterThan(50), reason: 'the invariants were tried');
    });

    test('a line press removes ops.status only when it was marked on '
        'another day, and the line then shows the step its history names '
        '(L2), over every stored step and stamp', () async {
      // 'bogus' is a string, read on both sides and removed like a step;
      // the list, the map, the number and true are not strings, so both
      // sides ignore them and a press leaves them where they are (L4).
      const words = <Object>[
        '', 'onTheWay', 'pickedUp', 'dropped', 'completed', 'noShow',
        'checkedIn', 'checkedOut', 'leftEarly', 'bogus', ['noShow'],
        {'status': 'noShow'}, 3, true,
      ];
      const stamps = <Object?>[
        null, '2026-12-08', '2026-12-07', 'garbage', '', false, 0,
        {'day': '2026-12-08'}, ['2026-12-08'], ['2026-12-07'],
      ];
      const naveed = {
        'driverName': 'Naveed Akhtar',
        'driverContact': '+92 312 0000000',
      };
      final cancelAt = DateTime.utc(2026, 12, 8, 7);
      var planned = 0, stale = 0;
      for (final word in words) {
        for (final stamp in stamps) {
          Map<String, dynamic> stored(String cid, String from) => {
                cid: {
                  if (word != '') 'status': word,
                  'day': ?stamp,
                  'checkedInAt': '2026-12-05T09:00:00.000Z',
                  'history': [
                    _entryAt('cancel', from, 'cancelled', cancelAt,
                        {'prevLineStatus': 'confirmed'}),
                  ],
                },
              };
          final noDriver = _booking(ops: stored('c2', 'requested'));
          final driver = _booking(trip: naveed, ops: stored('c2', 'driverAssigned'));
          final tripOff = _booking(
              trip: naveed,
              tripStatus: ComponentStatus.cancelled,
              updatedAt: cancelAt,
              ops: stored('c2', 'driverAssigned'));
          final stay = _booking(ops: stored('c3', 'confirmed'));
          final stayOff = _booking(
              stayStatus: ComponentStatus.cancelled,
              updatedAt: cancelAt,
              ops: stored('c3', 'confirmed'));
          for (final (b, cmd) in [
            (noDriver,
                tripCommand(_tv(noDriver), TripAction.assignDriver, driver: _asif)),
            (driver,
                tripCommand(_tv(driver), TripAction.changeDriver, driver: _asif)),
            (driver,
                tripCommand(_tv(driver), TripAction.removeDriver,
                    reason: 'Driver unwell')),
            (driver,
                tripCommand(_tv(driver), TripAction.cancel,
                    reason: 'Customer moved the trip')),
            (tripOff,
                tripCommand(_tv(tripOff), TripAction.undoCancel,
                    reason: 'Back on')),
            (stay,
                stayCommand(_sv(stay), StayAction.cancel,
                    reason: 'Changed hotel')),
            (stayOff,
                stayCommand(_sv(stayOff), StayAction.undoCancel,
                    reason: 'Kept after all')),
          ]) {
            final r = planOps(b, cmd, actor: _actor, now: _now);
            if (r is! Planned) continue;
            planned++;
            // Remove driver on a trip shown On the way or later is that
            // step's Back press, ops-only; the rest are line presses.
            if (r.plan.nextBooking != null &&
                _linePressStatusRule(b, cmd, r.plan)) {
              stale++;
            }
            // Written as Firestore would, the line shows the step the
            // press recorded: never a step from another day (C14).
            final fake = FakeOpsWriter([b], actor: _actor, clock: () => _now);
            await fake.run(cmd);
            final now = fake.current.single;
            final line = now.components.firstWhere((c) => c.id == cmd.cid);
            final shown = line.kind == 'hotel'
                ? deriveStayStep(now, line, LineOps.of(now, line.id)).id
                : deriveTripStep(now, line, LineOps.of(now, line.id)).id;
            expect(shown, r.plan.historyEntry!['to'],
                reason: '$word / $stamp: ${cmd.action}');
          }
        }
      }
      expect(planned, greaterThan(200));
      expect(stale, greaterThan(50));
    });
  });
}
