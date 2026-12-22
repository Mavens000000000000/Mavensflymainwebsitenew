// "Post to account" (release 23 review, major 2): its first sentence named
// every account the ticked rows belong to, and that part of the window
// does not scroll, so the rows lost their room and with 25 to 30 accounts
// Post and Cancel stood below the screen. Now the sentence names at most
// three accounts and "N more", and the head gives way before the rows do:
// the rows keep at least about 90 px and the buttons stay in reach, also
// after a refused posting and with 201 rows of long names.
//
// Measured in the console's own look and type at 1366 x 650, the laptop
// the reviewer used. Made-up agents and travellers only.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/posting_dialog.dart';

import 'support/console_look.dart';
import 'support/test_output.dart';

const _screen = Size(1366, 650);

/// The least the rows keep, whatever the head holds.
const _rowsLeast = 90.0;

const _names = [
  'ZZ Al Noor Travels',
  'ZZ Karwan-e-Madina Travel & Tours',
  'ZZ Bilal Aviation',
  'ZZ Rehman Brothers Travel Services',
  'ZZ Safa Marwa Umrah Services',
  'ZZ Gill Travels',
];
const _longName =
    'ZZ Noor-ul-Haramain International Travels and Tours (Private) Limited';

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(
        File(
          'assets/google_fonts/$file',
        ).readAsBytes().then((b) => ByteData.view(b.buffer)),
      );
    await loader.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

List<PostingAgent> _agents(int n, {bool long = false}) => [
  for (var i = 0; i < n; i++)
    PostingAgent(
      'AG$i',
      long
          ? '$_longName ${i + 1}'
          : '${_names[i % _names.length]}'
                '${i < _names.length ? '' : ' ${i ~/ _names.length + 1}'}',
      code: 'AG-${'$i'.padLeft(4, '0')}',
    ),
];

PostingRow _row(int i, PostingAgent agent, {bool long = false}) => PostingRow(
  id: '$i',
  line: i,
  fields: {
    'name': long
        ? 'ZZ Muhammad Abdul Rehman Siddiqui Qureshi Traveller $i'
        : 'ZZ Traveller Person $i',
    'passportNumber': 'ZZ${1000000 + i}',
    'visaType': 'Umrah',
    'gender': 'Male',
    'salePkr': 45000,
  },
  errors: const [],
  state: 'imported',
  agentId: agent.id,
  agentName: agent.name,
  importedAt: '',
  source: 'visas.xlsx',
  postingRef: '',
  invoice: '',
  postedBy: '',
  postedAt: '',
  paidPkr: 0,
  importStatus: 'Imported',
  allocation: 'Allocated',
  posting: 'Unposted',
  payment: '',
  block: '',
);

/// [rows] rows spread over [accounts] agents, on a visa board that may post.
(PostingBoard, List<PostingRow>) _board(
  int accounts,
  int rows, {
  bool long = false,
}) {
  final agents = _agents(accounts, long: long);
  final list = [
    for (var i = 1; i <= rows; i++) _row(i, agents[i % accounts], long: long),
  ];
  return (
    PostingBoard(
      service: 'visa',
      fields: const [
        PostingField('name', 'Passenger name', 'text', true),
        PostingField('passportNumber', 'Passport number', 'passport', true),
        PostingField('visaType', 'Visa type', 'text', true),
      ],
      template: const [
        ['Passenger name'],
        [''],
      ],
      rows: list,
      agents: agents,
      customers: const [],
      vendors: const [PostingAgent('VN1', 'ZZ Visa Desk', code: 'VN-0007')],
      batches: const [],
      services: const ['visa'],
      canImport: true,
      canPost: true,
    ),
    list,
  );
}

const _refusal =
    'Invoice MF-INV-20261222-0001 could not be made: the month '
    'December 2026 is closed. Ask the CEO to reopen it.';

Future<void> _open(
  WidgetTester t,
  PostingBoard board,
  List<PostingRow> rows, {
  Future<PostingOutcome> Function(PostingRequest ask)? post,
}) async {
  t.view.physicalSize = _screen;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        builder: consoleLookBuilder,
        home: Scaffold(
          body: Builder(
            builder: (c) => Center(
              child: TextButton(
                key: const ValueKey('open'),
                onPressed: () => showDialog<Object?>(
                  context: c,
                  barrierDismissible: false,
                  builder: (_) => PostToAccountDialog(
                    board: board,
                    rows: rows,
                    showProfit: true,
                    post: post,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.byKey(const ValueKey('open')));
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
    if (!t.binding.hasScheduledFrame) break;
  }
}

Finder get _list => find.byType(ListView).first;
Finder get _post => find.byKey(const ValueKey('post-confirm'));
Finder get _cancel => find.widgetWithText(TextButton, 'Cancel');

/// The rows' height, and that Post and Cancel can be pressed on screen.
double _measure(WidgetTester t, String when) {
  final rows = t.getSize(_list).height;
  expect(
    rows,
    greaterThanOrEqualTo(_rowsLeast),
    reason: '$when: the rows have $rows px',
  );
  for (final (name, f) in [('Post', _post), ('Cancel', _cancel)]) {
    expect(
      f.hitTestable(),
      findsOneWidget,
      reason: '$when: $name cannot be pressed',
    );
    final box = t.getRect(f);
    expect(
      box.bottom,
      lessThanOrEqualTo(_screen.height),
      reason: '$when: $name stands below the screen',
    );
    expect(box.top, greaterThanOrEqualTo(0), reason: '$when: $name is above');
  }
  expect(t.takeException(), isNull, reason: '$when: a layout fault');
  return rows;
}

void main() {
  setUpAll(_loadFonts);

  for (final accounts in [1, 2, 4, 10, 15, 20, 25, 30]) {
    testWidgets('the rows keep their room and the buttons stay in reach with '
        '$accounts accounts, also after a refusal', (t) async {
      final (board, rows) = _board(accounts, accounts * 5);
      await _open(
        t,
        board,
        rows,
        post: (ask) async => throw const PostingFailure(_refusal),
      );
      final before = _measure(t, '$accounts accounts');
      // The refusal is told in the window and takes nothing away.
      await t.tap(_post);
      await _settle(t);
      expect(find.byKey(const ValueKey('post-refused')), findsOneWidget);
      final after = _measure(t, '$accounts accounts after a refusal');
      // ignore: avoid_print
      print(
        'post-to-account $accounts accounts, ${rows.length} rows: '
        'rows ${before.round()} px, after a refusal ${after.round()} px',
      );
    });
  }

  testWidgets('201 rows of 30 accounts with long names: everything in reach', (
    t,
  ) async {
    final (board, rows) = _board(30, 201, long: true);
    await _open(
      t,
      board,
      rows,
      post: (ask) async => throw const PostingFailure(_refusal),
    );
    final rowsPx = _measure(t, '201 long rows');
    // Too many for one posting: said at the opening, in the window.
    expect(find.byKey(const ValueKey('post-most')), findsOneWidget);
    expect(
      find.textContaining('At most 200 rows go in one posting'),
      findsOneWidget,
    );
    // ignore: avoid_print
    print(
      'post-to-account 30 accounts, 201 long rows: rows '
      '${rowsPx.round()} px',
    );
  });

  testWidgets('the sentence names at most three accounts, then "and N more"', (
    t,
  ) async {
    final (board, rows) = _board(30, 60);
    await _open(t, board, rows);
    // Rows 1..60 over 30 agents: the first three seen are AG1, AG2, AG3,
    // two rows each.
    expect(
      find.textContaining(
        '30 accounts, 30 invoices: ZZ Karwan-e-Madina Travel & Tours (2), '
        'ZZ Bilal Aviation (2), ZZ Rehman Brothers Travel Services (2) '
        'and 27 more; each with a line per entry',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('ZZ Gill Travels'),
      findsNothing,
      reason: 'the fourth account is not named in the sentence',
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('three accounts are all named, one account is said as one', (
    t,
  ) async {
    final (board, rows) = _board(3, 9);
    await _open(t, board, rows);
    expect(
      find.textContaining(
        '3 accounts, 3 invoices: '
        'ZZ Karwan-e-Madina Travel & Tours (3), ZZ Bilal Aviation (3), '
        'ZZ Al Noor Travels (3); each with a line per entry',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('more; each'), findsNothing);
    await t.tap(_cancel);
    await _settle(t);

    final (one, oneRows) = _board(1, 4);
    await _open(t, one, oneRows);
    expect(
      find.textContaining('One invoice is raised for ZZ Al Noor Travels'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'a refused posting is told in the window, in its own words, and what '
    'was typed is still there',
    (t) async {
      final (board, rows) = _board(2, 4);
      var asked = 0;
      await _open(
        t,
        board,
        rows,
        post: (ask) async {
          asked++;
          throw const PostingFailure(_refusal);
        },
      );
      await t.enterText(find.byKey(const ValueKey('post-rate-1')), '50000');
      await _settle(t);
      await t.tap(_post);
      await _settle(t);
      expect(asked, 1);
      final said = t.widget<Text>(find.byKey(const ValueKey('post-refused')));
      expect(said.data, '$_refusal Everything typed is still here.');
      expect(said.style?.color, cc.error);
      expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('post-rate-1')))
            .controller!
            .text,
        '50000',
      );
      // The window is still open and Post can be pressed again.
      expect(find.byType(PostToAccountDialog), findsOneWidget);
      expect(t.widget<FilledButton>(_post).enabled, isTrue);
      expect(t.takeException(), isNull);
    },
  );
}
