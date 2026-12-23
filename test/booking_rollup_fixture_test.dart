// The dates of a booking, worked out twice.
//
// The console works them out in [rederiveBooking]; the server has its own
// twin for the bookings an invoice writes (functions/invoice-stays.js).
// tool/rules/rollup.fixtures.json holds eleven bookings and the dates the
// Dart code gives them, and the server's rig checks the same file. Either
// side drifting fails its own suite.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';

import 'support/ops_sample_days.dart';

String? _iso(DateTime? t) => t?.toUtc().toIso8601String();

void main() {
  final cases = (jsonDecode(
          File('tool/rules/rollup.fixtures.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();

  test('the file holds its eleven bookings', () => expect(cases, hasLength(11)));

  for (final c in cases) {
    test(c['name'] as String, () {
      final booking = ConfirmedBooking.fromMap('MF-BKG-1', {
        'number': 'MF-BKG-1',
        'createdAt': c['createdAt'],
        'components': c['components'],
        'tasks': c['tasks'],
      });
      final got =
          rederiveBooking(booking, now: DateTime.parse(c['now'] as String));
      final want = c['want'] as Map<String, dynamic>;
      expect(_iso(got.travelStartAt), want['travelStartAt']);
      expect(_iso(got.travelEndAt), want['travelEndAt']);
      expect(_iso(got.nextDeadlineAt), want['nextDeadlineAt']);
      expect([for (final t in got.tasks) _iso(t.dueAt)], want['dueAt']);
    });
  }

  // D17: a booking whose every stay was cancelled keeps the dates it had,
  // as the server leaves them (rollUpDates writes no date then), so a save
  // from the console does not take a cancelled stay off Hotel check-ins,
  // which finds it through the booking's travelEndAt. The fixture's own
  // case of this kind has no stored dates, and keeps none.
  group('every travel service cancelled', () {
    final now = DateTime.utc(2026, 12, 23);

    test('cancelled by the sync: toMap keeps the dates the booking had', () {
      final b = invoiceBooking('MF-BKG-270110-100011',
          checkIn: '2027-01-10',
          checkOut: '2027-01-15',
          status: ComponentStatus.cancelled,
          kept: {'gone': 'cancelled', 'by': 'sync', 'prev': 'draft'});
      final saved = rederiveBooking(b, now: now).toMap();
      expect(saved['travelStartAt'], '2027-01-09T19:00:00.000Z');
      expect(saved['travelEndAt'], '2027-01-14T19:00:00.000Z');
      expect(saved['nextDeadlineAt'], isNull);
      expect(saved.containsKey('invoiceStays'), isFalse,
          reason: 'the console never writes invoiceStays');
    });

    test('cancelled by the desk, no invoice: the same', () {
      final b = invoiceBooking('MF-BKG-270110-100022',
          checkIn: '2027-01-10',
          checkOut: '2027-01-15',
          status: ComponentStatus.cancelled);
      final got = rederiveBooking(b, now: now);
      expect(_iso(got.travelStartAt), '2027-01-09T19:00:00.000Z');
      expect(_iso(got.travelEndAt), '2027-01-14T19:00:00.000Z');
    });

    test('one stay standing beside a cancelled one: the dates of the one '
        'that stands', () {
      final b = invoiceBooking('MF-BKG-270110-100033',
          checkIn: '2027-01-10', checkOut: '2027-01-15');
      final two = b.copyWith(components: [
        ...b.components,
        BookingComponent.fromMap({
          ...b.components.single.toMap(),
          'id': 'inv2',
          'status': ComponentStatus.cancelled.id,
          'startAt': '2027-01-19T19:00:00.000Z',
          'endAt': '2027-01-24T19:00:00.000Z',
        }),
      ]);
      final got = rederiveBooking(two, now: now);
      expect(_iso(got.travelStartAt), '2027-01-09T19:00:00.000Z');
      expect(_iso(got.travelEndAt), '2027-01-14T19:00:00.000Z');
    });

    test('the last travel service removed, not cancelled: no dates, as '
        'before', () {
      final b = invoiceBooking('MF-BKG-270110-100044',
          checkIn: '2027-01-10', checkOut: '2027-01-15');
      final saved =
          rederiveBooking(b.copyWith(components: const []), now: now).toMap();
      expect(saved.containsKey('travelEndAt'), isTrue,
          reason: 'written empty: the save merges');
      expect(saved['travelStartAt'], isNull);
      expect(saved['travelEndAt'], isNull);
    });
  });
}
