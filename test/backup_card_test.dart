import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/backup_card.dart';
import 'package:mavensfly/features/admin/safeguards.dart';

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

/// A backup file as functions/backup-file.js writes it: a line to a record.
String _file(Map<String, Map<String, Object>> data, [Map<String, int>? counts]) {
  final b = StringBuffer('{"meta":{"format":"mavensfly-backup-1"},"data":{\n');
  var first = true;
  for (final c in data.entries) {
    b.write('${first ? '' : ',\n'}${json.encode(c.key)}:{\n');
    first = false;
    b.write([
      for (final r in c.value.entries)
        '${json.encode(r.key)}:${json.encode(r.value)}'
    ].join(',\n'));
    b.write(c.value.isEmpty ? '}' : '\n}');
  }
  final n = counts ?? {for (final c in data.entries) c.key: c.value.length};
  return '$b\n},"counts":${json.encode(n)}}';
}

const _some = <String, Map<String, Object>>{
  'invoices': {
    'a': {'note': 'one\ntwo },"counts":{"invoices":9}}'},
    'b': {}
  },
  'finTxns': {'t': {}},
  'nested.notes': {},
};

void main() {
  testWidgets('only the CEO has the backup', (t) async {
    await _pump(t, Department.accounts, '{}');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('backup-download')), findsNothing);
  });

  testWidgets('a file is read back and counted before it is called saved',
      (t) async {
    await _pump(t, Department.superAdmin, _file(_some));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('backup-download')));
    await t.pumpAndSettle();
    expect(find.textContaining('3 records in 3 collections'), findsOneWidget);
    expect(find.text('invoices 2 · finTxns 1'), findsOneWidget);
  });

  for (final (what, body) in [
    ('whose counts disagree', _file(_some, {'invoices': 3, 'finTxns': 1})),
    ('with a record missing', _file(_some).replaceFirst(',\n"b":{}', '')),
    ('that was cut short', _file(_some).substring(0, 90)),
    ('that is an error page', '<html>Bad gateway</html>'),
    ('that is empty', ''),
  ]) {
    testWidgets('a file $what is refused', (t) async {
      await _pump(t, Department.superAdmin, body);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('backup-download')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('backup-done')), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  test('the counts are found past a long end', () {
    final many = {
      for (var i = 0; i < 900; i++)
        'invoices': {for (var n = 0; n < 900; n++) 'I$n': {'x': 'é' * 40}}
    };
    expect(readBackupCounts(utf8.encode(_file(many))), {'invoices': 900});
  });

  group('the automatic copy, as the CEO reads it', () {
    const drive = {
      'connected': true,
      'folder': 'MavensFLY backups (private)',
      'at': '2026-12-21T21:20:00.000Z',
      'records': 12345,
      'bytes': 3250585,
      'error': '',
    };
    List<String> lines(Map<String, dynamic> b) =>
        [for (final l in backupLines(b)) l.text];

    test('nothing is set up: what to do about it', () {
      final l = lines({'configured': false, 'drive': {'connected': false}});
      expect(l, hasLength(1));
      expect(l.single, startsWith('Not set up: the company Google Drive'));
      expect(l.single, contains('Connect it in Documents'));
    });

    test('a good copy: when, how many records, how large, where', () {
      final l = lines({'configured': false, 'drive': drive});
      expect(l, hasLength(1));
      expect(l.single, contains('“MavensFLY backups (private)”'));
      expect(l.single, contains('12,345 records, 3.1 MB.'));
      expect(l.single, contains('2026'));
    });

    test('connected, no copy yet', () {
      expect(lines({'drive': {...drive, 'at': ''}}).single,
          contains('The first copy has not been made yet.'));
    });

    test('a failed night is said, and the last good copy still shown', () {
      final l = backupLines(
          {'drive': {...drive, 'error': 'The company Google Drive is full.'}});
      expect(l, hasLength(2));
      expect(l.first.bad, isFalse);
      expect(l.last.bad, isTrue);
      expect(l.last.text,
          'The last try made no copy. The company Google Drive is full.');
    });

    test('an older server that knows no Drive still shows its folder', () {
      expect(lines({'configured': true}).single,
          startsWith('Every night at 2:10 am.'));
    });
  });
}
