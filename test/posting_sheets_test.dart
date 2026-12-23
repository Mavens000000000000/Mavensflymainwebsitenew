// The check window on what the real server answers. The server's own rig
// (tool/rules/postingimport.test.mjs) keeps its answers to a set of
// made-up sheets in tool/rules/fixtures/posting-sheets.json; here each of
// them is read by the console and shown, on a phone and on a laptop.
// Nothing the server says may be missing from the window.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/posting_check_window.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';

import 'support/test_output.dart';

typedef _Json = Map<String, dynamic>;

final _file = File('tool/rules/fixtures/posting-sheets.json');
final _kept = _file.existsSync()
    ? jsonDecode(_file.readAsStringSync()) as _Json
    : const <String, dynamic>{};
List<_Json> _list(Object? v) => (v as List? ?? const []).cast<_Json>();

PostingBoard _board(String service) => HttpServicePostingApi.boardOf(service, {
      ...(_kept['services'] as _Json)[service] as _Json,
      'agents': _kept['agents'],
      'canImport': true,
    });

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  // A row of its own, so that a run without the file is not taken for one
  // that proved something.
  test('the server\'s answers are here', () {
    expect(_list(_kept['sheets']), isNotEmpty);
  }, skip: _kept.isEmpty ? '${_file.path} comes with the server part' : null);
  if (_kept.isEmpty) return;

  test('the lists take the columns the server names, for every service', () {
    for (final e in (_kept['services'] as _Json).entries) {
      final b = _board(e.key);
      final sent = (e.value as _Json)['columns'] as _Json;
      List<String> keys(Object? v) => [for (final c in _list(v)) '${c['key']}'];
      expect([for (final f in tableColumns(b)) f.key], keys(sent['table']),
          reason: e.key);
      expect([for (final f in wideColumns(b)) f.key], keys(sent['wide']),
          reason: e.key);
      expect(b.template.first.last, 'Agent', reason: e.key);
    }
  });

  for (final size in const [Size(1280, 800), Size(390, 844)]) {
    for (final sheet in _list(_kept['sheets'])) {
      if (sheet['status'] != 200) continue;
      testWidgets('${sheet['name']}, ${size.width.toInt()} wide', (t) async {
        await t.runAsync(loadConsoleFonts);
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final answer = sheet['answer'] as _Json;
        final board = _board('${sheet['service']}');
        await t.pumpWidget(MaterialApp(
            theme: consoleTheme(ConsolePalette.light, AppTheme.console),
            home: Scaffold(
                body: PostingCheckWindow(
                    file: '${sheet['name']}.xlsx',
                    result: HttpServicePostingApi.importOf(answer),
                    board: board,
                    columns: checkColumns(board),
                    send: (_, {required dryRun, answers = const {}}) =>
                        throw StateError('nothing is sent by itself')))));
        await t.pumpAndSettle();
        final said = <String>{};
        void read() {
          for (final w in t.widgetList<Text>(find.byType(Text))) {
            said.add(w.data ?? w.textSpan!.toPlainText());
          }
        }

        read();
        for (final a in _list(answer['accounts'])) {
          await t.ensureVisible(find.textContaining('${a['sheet']}').first);
          await t.pumpAndSettle();
          read();
          expect(
              _key('posting-account${a['agentId'] == '' && a['how'] != 'none' ? '' : '-is'}-${a['key']}'),
              findsOneWidget,
              reason: '${a['sheet']}');
        }
        for (final r in _list(answer['rows'])) {
          await t.scrollUntilVisible(
              _key('posting-check-row-${r['line']}'), 140,
              scrollable: find
                  .descendant(
                      of: _key('posting-check-list'),
                      matching: find.byType(Scrollable))
                  .first);
          await t.pumpAndSettle();
          read();
        }
        expect(t.takeException(), isNull);
        final all = said.join('\n');
        for (final words in [
          ...answer['notes'] as List,
          ...answer['unread'] as List,
          for (final r in _list(answer['rows'])) ...[
            '${(r['fields'] as _Json)['name']}',
            if (r['already'] != '') r['already'] else ...r['errors'] as List,
            ...r['notes'] as List,
          ],
        ]) {
          expect(all, contains('$words'));
        }
      });
    }
  }
}
