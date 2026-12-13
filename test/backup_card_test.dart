import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/backup_card.dart';

Future<void> _pump(WidgetTester t, Department d, String body) =>
    t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(StaffMember(
            email: 'a@x.com', name: 'A', department: d, enabled: true))),
        backupFetchProvider.overrideWithValue(() async => utf8.encode(body)),
        backupSaveProvider.overrideWithValue((name, bytes) async {}),
      ],
      child: const MaterialApp(home: Scaffold(body: BackupCard())),
    ));

void main() {
  testWidgets('only the CEO has the backup', (t) async {
    await _pump(t, Department.accounts, '{}');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('backup-download')), findsNothing);
  });

  testWidgets('a file is read back and counted before it is called saved',
      (t) async {
    await _pump(
        t,
        Department.superAdmin,
        json.encode({
          'data': {
            'invoices': {'a': {}, 'b': {}},
            'finTxns': {'t': {}}
          },
          'counts': {'invoices': 2, 'finTxns': 1}
        }));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('backup-download')));
    await t.pumpAndSettle();
    expect(find.textContaining('3 records in 2 collections'), findsOneWidget);
    expect(find.text('invoices 2 · finTxns 1'), findsOneWidget);
  });

  testWidgets('a file whose counts disagree is refused', (t) async {
    await _pump(
        t,
        Department.superAdmin,
        json.encode({
          'data': {
            'invoices': {'a': {}}
          },
          'counts': {'invoices': 2}
        }));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('backup-download')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('backup-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('backup-done')), findsNothing);
  });
}
