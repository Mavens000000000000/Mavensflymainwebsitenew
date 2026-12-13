import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/department_records_card.dart';

Future<List<bool>> _pump(WidgetTester t, Department dept,
    {int set = 2, int left = 1}) async {
  final calls = <bool>[];
  t.view.physicalSize = const Size(1200, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(StaffMember(
          email: 'a@x.com', name: 'A', department: dept, enabled: true))),
      stampRecordDepartmentsProvider
          .overrideWithValue(({required bool apply}) async {
        calls.add(apply);
        return DeptRecordsReport.fromMap({
          'stamped': apply ? set : 0,
          'setCount': apply ? 0 : set,
          'leftCount': left,
          'set': apply || set == 0
              ? []
              : [
                  {
                    'collection': 'invoices',
                    'number': 'MF-INV-1',
                    'name': 'Bilal',
                    'dept': 'umrah',
                    'from': 'its sale entry in the ledger'
                  },
                  {
                    'collection': 'confirmedBookings',
                    'number': 'MF-BKG-2',
                    'name': '',
                    'dept': 'transport',
                    'from': 'the one service booked'
                  },
                ],
          'left': left == 0
              ? []
              : [
                  {'collection': 'invoices', 'number': 'MF-INV-9', 'name': 'Sana'}
                ],
        });
      }),
    ],
    child: const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(child: DepartmentRecordsCard()))),
  ));
  await t.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('only the CEO has the card', (t) async {
    await _pump(t, Department.accounts);
    expect(find.byKey(const ValueKey('dept-records-check')), findsNothing);
  });

  testWidgets('Check lists first; nothing is written until asked', (t) async {
    final calls = await _pump(t, Department.superAdmin);
    expect(find.byKey(const ValueKey('dept-records-apply')), findsNothing);
    await t.tap(find.byKey(const ValueKey('dept-records-check')));
    await t.pumpAndSettle();
    expect(calls, [false]);
    expect(find.textContaining('Invoice MF-INV-1 · Bilal'), findsOneWidget);
    expect(find.textContaining('Umrah Packages (from its sale entry'),
        findsOneWidget);
    expect(find.textContaining('Booking MF-BKG-2'), findsOneWidget);
    expect(find.textContaining('1 could not be placed'), findsOneWidget);
    expect(find.textContaining('Invoice MF-INV-9 · Sana'), findsOneWidget);
    expect(find.text('Give 2 records their department'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('dept-records-apply')));
    await t.pumpAndSettle();
    expect(calls, [false, true]);
    expect(find.text('2 records given their department.'), findsOneWidget);
    expect(find.byKey(const ValueKey('dept-records-apply')), findsNothing);
    expect(find.textContaining('Invoice MF-INV-9 · Sana'), findsOneWidget);
  });

  testWidgets('nothing missing says so', (t) async {
    await _pump(t, Department.superAdmin, set: 0, left: 0);
    await t.tap(find.byKey(const ValueKey('dept-records-check')));
    await t.pumpAndSettle();
    expect(find.text('Every invoice and booking has its department.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('dept-records-apply')), findsNothing);
  });
}
