// "Post to account" (release 23 review, major 2): its first sentence named
// every account the ticked rows belong to, and that part of the window
// did not scroll, so the rows lost their room and with 25 to 30 accounts
// Post and Cancel stood below the screen. Now the head and the rows are one
// page over a bar that stays, the sentence says how many accounts there
// are, and each is named over its own rows. Whatever their number, the page
// keeps its room, every row can be brought into it and the buttons stay in
// reach, also after a refused posting and with 201 rows of long names.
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
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/posting_dialog.dart';

import 'support/console_look.dart';
import 'support/fake_posting_server.dart';
import 'support/posting_desk.dart';
import 'support/test_output.dart';

const _screen = Size(1366, 650);

/// The least the page of boxes and rows keeps, whatever the bar says.
const _pageLeast = 300.0;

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
  PostingSender? send,
}) async {
  t.view.physicalSize = _screen;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        fxApiProvider.overrideWithValue(FakeFxApi()),
        fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
      ],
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
                    send: send,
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

Finder get _page => find.byKey(const ValueKey('post-page'));
Finder get _post => find.byKey(const ValueKey('post-confirm'));
Finder get _cancel => find.widgetWithText(TextButton, 'Cancel');

/// The page's height, that the rate of the first row and of [last], the
/// lowest one, can be typed in it, and that Post and Cancel can be pressed on
/// screen meanwhile.
Future<double> _measure(
  WidgetTester t,
  String when, {
  required int last,
}) async {
  final desk = Desk(t, _screen);
  final page = t
      .state<ScrollableState>(
        find.descendant(of: _page, matching: find.byType(Scrollable)).first,
      )
      .position;
  Future<void> whole(int row) async {
    await desk.see('post-rate-$row');
    final (around, box) = (
      t.getRect(_page),
      t.getRect(desk.key('post-rate-$row')),
    );
    expect(
      box.top >= around.top && box.bottom <= around.bottom,
      isTrue,
      reason: '$when: row $row stands at $box, the page at $around',
    );
  }

  page.jumpTo(0);
  await t.pump();
  await whole(1);
  // The rows are built as they are reached, so where the page ends is a
  // guess until it is there.
  while (page.pixels < page.maxScrollExtent) {
    page.jumpTo(page.maxScrollExtent);
    await t.pump();
  }
  await whole(last);
  final room = t.getSize(_page).height;
  expect(
    room,
    greaterThanOrEqualTo(_pageLeast),
    reason: '$when: the page has $room px',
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
  return room;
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
        send: (ask) async => throw const PostingFailure(_refusal),
      );
      // The rows stand by account: the last one belongs to the last of them.
      final last = rows.length;
      final before = await _measure(t, '$accounts accounts', last: last);
      // The refusal is told in the window and takes nothing away.
      await t.tap(_post);
      await _settle(t);
      expect(find.byKey(const ValueKey('post-refused')), findsOneWidget);
      final after = await _measure(
        t,
        '$accounts accounts after a refusal',
        last: last,
      );
      // ignore: avoid_print
      print(
        'post-to-account $accounts accounts, ${rows.length} rows: '
        'page ${before.round()} px, after a refusal ${after.round()} px',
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
      send: (ask) async => throw const PostingFailure(_refusal),
    );
    // The lowest row is the last of the account that comes last.
    final page = await _measure(t, '201 long rows', last: 180);
    // Too many for one posting: said at the opening, in the window.
    expect(find.byKey(const ValueKey('post-most')), findsOneWidget);
    expect(
      find.textContaining('At most 200 rows go in one posting'),
      findsOneWidget,
    );
    // ignore: avoid_print
    print(
      'post-to-account 30 accounts, 201 long rows: page '
      '${page.round()} px',
    );
  });

  testWidgets('30 accounts: the sentence says how many, and each is named over '
      'its own rows with the sum of its invoice', (t) async {
    final (board, rows) = _board(30, 60);
    await _open(t, board, rows);
    expect(find.text('Post to 30 accounts'), findsOneWidget);
    expect(
      find.textContaining(
        'One invoice is raised for each of the 30 accounts with a line per '
        'entry',
      ),
      findsOneWidget,
    );
    // Rows 1..60 over 30 agents: AG1 is seen first and AG0 last, with two
    // rows of 45,000 each.
    final desk = Desk(t, _screen);
    for (final n in [for (var i = 1; i < 30; i++) i, 0]) {
      await desk.see('post-account-AG$n');
      expect(
        desk.say('post-account-AG$n'),
        '${board.agents[n].name} · 2 rows · PKR 90,000 · own invoice',
      );
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('three accounts are all named', (t) async {
    final (board, rows) = _board(3, 9);
    await _open(t, board, rows);
    final desk = Desk(t, _screen);
    for (final (n, name) in [
      (1, 'ZZ Karwan-e-Madina Travel & Tours'),
      (2, 'ZZ Bilal Aviation'),
      (0, 'ZZ Al Noor Travels'),
    ]) {
      await desk.see('post-account-AG$n');
      expect(
        desk.say('post-account-AG$n'),
        '$name · 3 rows · PKR 135,000 · own invoice',
      );
    }
    await t.tap(_cancel);
    await _settle(t);
    expect(find.byType(PostToAccountDialog), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('one account is said as one', (t) async {
    final (board, rows) = _board(1, 4);
    await _open(t, board, rows);
    expect(
      find.textContaining(
        'One invoice is raised for ZZ Al Noor Travels with a line per entry',
      ),
      findsOneWidget,
    );
    expect(
      Desk(t, _screen).has('post-account-AG0'),
      isFalse,
      reason: 'named at the top',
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
        send: (ask) async {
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
