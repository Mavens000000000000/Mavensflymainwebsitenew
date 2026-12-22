import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/safeguards_api.dart' show SafeguardRefused;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/backup_card.dart';
import 'package:mavensfly/features/admin/safeguards.dart';

Future<void> _pump(WidgetTester t, Department d, String body,
        {Object? refused, Map<String, dynamic>? copies, Object? unknown}) =>
    t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(StaffMember(
            email: 'a@x.com', name: 'A', department: d, enabled: true))),
        backupFetchProvider.overrideWithValue(
            () async => refused == null ? utf8.encode(body) : throw refused),
        backupSaveProvider.overrideWithValue((name, bytes) async {}),
        backupStateProvider.overrideWith((ref) async => unknown == null
            ? copies ?? const <String, dynamic>{}
            : throw unknown),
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
  return '$b\n},"counts":${json.encode(n)},"oneMoment":true}';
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
    expect(find.textContaining('3 records in 2 collections'), findsOneWidget);
    expect(find.text('invoices 2 · finTxns 1'), findsOneWidget);
  });

  test('records inside others are one plain item, never a technical name', () {
    final c = backupContents(const {
      'invoices': 2,
      'staff': 1,
      'parties': 0,
      'nested.timeline': 12,
      'nested.blob': 3,
      'nested.notes': 0,
    });
    expect(c.total, '18 records in 2 collections.');
    expect(c.parts,
        'invoices 2 · staff 1 · notes, files and history inside them 15');
  });

  testWidgets('it says that files kept in Documents are not in the backup',
      (t) async {
    await _pump(t, Department.superAdmin, '');
    await t.pumpAndSettle();
    expect(
        find.textContaining('Files kept in Documents stay in Google Drive: '
            'the backup has only their description.'),
        findsOneWidget);
  });

  for (final (what, refused, text) in [
    (
      'the login is not the CEO\'s',
      const BackupRefused(403),
      'Only the CEO login can take one. Sign out and sign in again as the CEO.'
    ),
    (
      'the server fails',
      const BackupRefused(503),
      'The server answered with an error (503). Try again in ten minutes, '
          'before you change anything.'
    ),
    (
      'the line is lost',
      StateError('XMLHttpRequest error'),
      'The server could not be reached or took too long. Try again before you '
          'change anything.'
    ),
    (
      'the file is not whole',
      null,
      'The file did not arrive whole. Download it again before you change '
          'anything.'
    ),
  ]) {
    testWidgets('when $what: what happened and one next step', (t) async {
      await _pump(t, Department.superAdmin, '{}', refused: refused);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('backup-download')));
      await t.pumpAndSettle();
      expect(
          t.widget<Text>(find.byKey(const ValueKey('backup-error'))).data,
          'No backup was saved. $text');
    });
  }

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
    const server = {
      'configured': true,
      'files': [
        {'name': 'x', 'at': '2026-12-20T21:20:00.000Z', 'bytes': 2097152},
        {'name': 'y', 'at': '2026-12-19T21:20:00.000Z', 'bytes': 10},
      ],
    };
    // The date as the screen shows it, on whatever clock the test runs.
    String when(String iso) =>
        DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(iso).toLocal());
    final driveDate = when('2026-12-21T21:20:00.000Z');
    final serverDate = when('2026-12-20T21:20:00.000Z');
    List<String> lines(Map<String, dynamic> b) =>
        [for (final l in backupLines(b)) l.text];

    test('nothing is set up: what to do about it', () {
      final l = lines({'configured': false, 'drive': {'connected': false}});
      expect(l, hasLength(1));
      expect(l.single, startsWith('Not set up: the company Google Drive'));
      expect(l.single, contains('Connect it in Documents'));
    });

    test('a good copy: when, how many records, how large, where', () {
      final l = backupLines({'configured': false, 'drive': drive});
      expect(l, hasLength(1));
      expect(l.single.bad, isFalse);
      expect(l.single.text, contains('“MavensFLY backups (private)”'));
      expect(l.single.text,
          contains('Last copy: $driveDate, 12,345 records, 3.1 MB.'));
    });

    test('connected, no copy yet', () {
      expect(lines({'drive': {...drive, 'at': ''}}).single,
          contains('The first copy has not been made yet.'));
    });

    for (final (what, connected, error) in [
      (
        'the Google sign-in has expired',
        false,
        'The Google Drive sign-in has expired. Connect it again in Documents.'
      ),
      (
        'the Drive is full',
        true,
        'The company Google Drive is full. Free some space in it.'
      ),
      (
        'a try stopped half-way',
        true,
        'The last try stopped half-way. Press “Back up now” under Invoices & '
            'Receipts › Month-end.'
      ),
      (
        'no copy was made for more than 48 hours',
        true,
        'No copy was made since then. Press “Back up now” under Invoices & '
            'Receipts › Month-end.'
      ),
    ]) {
      test('$what: red, with the last good copy and the next step', () {
        final b = {
          'configured': false,
          'drive': {...drive, 'connected': connected, 'error': error}
        };
        final l = backupLines(b).single;
        expect(l.bad, isTrue);
        expect(l.text,
            'The last good copy in Google Drive is from $driveDate. $error');
        final never = backupLines({
          'configured': false,
          'drive': {...drive, 'connected': connected, 'at': '', 'error': error}
        }).single;
        expect(never.bad, isTrue);
        expect(never.text, 'There is no copy in Google Drive yet. $error');
      });
    }

    test('Google Drive and the server folder are reported on their own', () {
      var l = backupLines({...server, 'drive': drive});
      expect([for (final x in l) x.bad], [false, false]);
      expect(l.last.text,
          endsWith('the last 30 of them. Last copy: $serverDate, 2.0 MB.'));

      const full = 'The company Google Drive is full. Free some space in it.';
      l = backupLines({...server, 'drive': {...drive, 'error': full}});
      expect([for (final x in l) x.bad], [true, false]);
      expect(l.first.text, contains(full));

      const lost = 'The server could not write the file. Tell the developer.';
      l = backupLines({...server, 'error': lost, 'drive': drive});
      expect([for (final x in l) x.bad], [false, true]);
      expect(l.last.text,
          'The last good copy on the server is from $serverDate. $lost');
      l = backupLines(
          {'configured': true, 'files': [], 'error': lost, 'drive': drive});
      expect(l.last.text, 'There is no copy on the server yet. $lost');
    });

    test('a copy on the server only: Google Drive is not passed over', () {
      final l = lines({...server, 'drive': {'connected': false, 'at': '', 'error': ''}});
      expect(l, hasLength(2));
      expect(l.first, startsWith('No copy goes to Google Drive'));
      expect(l.first, contains('Connect it in Documents'));
    });

    test('an older server that knows no Drive still shows its folder', () {
      expect(lines({'configured': true}).single,
          startsWith('Every night a full copy is kept on the server'));
    });

    testWidgets('the card in Settings shows the same lines, a fault in red',
        (t) async {
      const full = 'The company Google Drive is full. Free some space in it.';
      await _pump(t, Department.superAdmin, '',
          copies: {...server, 'drive': {...drive, 'error': full}});
      await t.pumpAndSettle();
      final first =
          t.widget<Text>(find.byKey(const ValueKey('backup-copies-0')));
      expect(first.data,
          'The last good copy in Google Drive is from $driveDate. $full');
      expect(first.style?.color, cc.error);
      final second =
          t.widget<Text>(find.byKey(const ValueKey('backup-copies-1')));
      expect(second.data, startsWith('Every night a full copy is kept'));
      expect(second.style?.color, isNot(cc.error));
    });

    testWidgets('when the server cannot say, the card says that', (t) async {
      for (final (unknown, text) in [
        (
          const SafeguardRefused('The server refused (500).', 500),
          'The server refused (500). Reload this page to see how the '
              'automatic copies stand.'
        ),
        (
          StateError('[core/no-app] no app'),
          'The server could not be reached. Reload this page to see how the '
              'automatic copies stand.'
        ),
      ]) {
        await _pump(t, Department.superAdmin, '', unknown: unknown);
        await t.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a server that fails is asked once, not again and again',
        (t) async {
      // Every time it is asked, the server asks Google.
      var asked = 0;
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(
              const StaffMember(
                  email: 'a@example.test',
                  name: 'A',
                  department: Department.superAdmin,
                  enabled: true))),
          backupStateProvider.overrideWith((ref) async {
            asked++;
            throw const SafeguardRefused('The server refused (500).', 500);
          }),
        ],
        child: const MaterialApp(home: Scaffold(body: BackupCard())),
      ));
      for (var s = 0; s < 30; s++) {
        await t.pump(const Duration(seconds: 2));
      }
      expect(asked, 1);
      expect(find.textContaining('Reload this page'), findsOneWidget);
    });

    testWidgets('nobody but the CEO asks for them', (t) async {
      await _pump(t, Department.accounts, '',
          unknown: StateError('asked for by somebody else'));
      await t.pumpAndSettle();
      expect(find.text('Automatic copies'), findsNothing);
    });
  });
}
