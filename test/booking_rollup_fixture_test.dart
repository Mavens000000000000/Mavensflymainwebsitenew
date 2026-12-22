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
}
