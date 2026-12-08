/// The one table, held to the three claims its own doc comment makes.
///
/// These BUILD the widget. The grey-box incident on 23 August — a
/// `Spacer` inside `AlertDialog.actions`, which is an OverflowBar and
/// not a Flex, so `Expanded` threw at LAYOUT time and release web
/// painted a grey rectangle — was invisible to the compiler, to the
/// analyzer and to every test that read source. A table is the highest
/// traffic surface in the console; it gets tests that pump frames.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/tokens.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

class _Row {
  const _Row(this.id, this.name, this.service, this.amount);
  final String id;
  final String name;
  final String service;
  final int amount;
}

const _rows = [
  _Row('a', 'Ayesha Khan', 'Hotel', 120000),
  _Row('b', 'Bilal Ahmed', 'Air ticket', 45000),
  _Row('c', 'Cehan Khan', 'Hotel', 9000),
  _Row('d', 'Danish Malik', 'Visa', 300000),
];

List<AppColumn<_Row>> _columns() => [
      AppColumn(id: 'name', label: 'Customer', text: (r) => r.name),
      AppColumn(id: 'service', label: 'Service', text: (r) => r.service),
      AppColumn(
        id: 'amount',
        label: 'Selling (PKR)',
        numeric: true,
        text: (r) => '${r.amount}',
        sortKey: (r) => r.amount,
      ),
      AppColumn(
        id: 'note',
        label: 'Note',
        text: (r) => 'internal note ref-${r.id}',
        hiddenByDefault: true,
      ),
    ];

Widget _host(Widget child, {Size size = const Size(1400, 900)}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: Scaffold(
          body: SingleChildScrollView(child: child),
        ),
      ),
    );

/// The table's search is debounced, so a test that types and then
/// settles sees the OLD list. Waiting past the debounce is what a
/// person does without thinking about it.
Future<void> _settleSearch(WidgetTester t) async {
  await t.pump(const Duration(milliseconds: 300));
  await t.pumpAndSettle();
}

void main() {
  setUp(resetTableMemory);

  group('the three claims the doc comment makes', () {
    test('1 · export takes the FILTERED rows and the VISIBLE columns', () {
      // The claim that matters commercially: an export that quietly
      // dumps everything is how a supplier receives a spreadsheet of
      // every customer the company has.
      final cols = _columns();
      final visible = [for (final c in cols) if (c.id != 'note') c];
      final filtered = appTableFilter(_rows, cols, 'khan');

      final csv = appTableCsvRows(visible, filtered);
      expect(csv.length, 2, reason: 'only the two Khans matched');
      expect(csv.first.length, 3, reason: 'the hidden Note is not exported');
      expect(csv.first, ['Ayesha Khan', 'Hotel', '120000']);
      expect(csv.expand((r) => r).join(' '), isNot(contains('internal note')));
    });

    test('2 · search is AND across terms, not OR', () {
      // "khan hotel" means the row that is both. An OR search returns
      // three of four rows and looks broken.
      final cols = _columns();
      expect(appTableFilter(_rows, cols, 'khan hotel').length, 2);
      expect(appTableFilter(_rows, cols, 'khan visa'), isEmpty);
      expect(appTableFilter(_rows, cols, '  ').length, 4,
          reason: 'blank search hides nothing');
    });

    test('3 · a hidden column is still searchable', () {
      // Hiding a column is a layout choice, not a claim the data is
      // gone. Searching its content must still find the row.
      //
      // A single-letter term matches anywhere — "d" is inside "ahmed".
      // Search is substring, which is what a search box is expected to
      // do, so the query has to be one only one row holds.
      final found = appTableFilter(_rows, _columns(), 'note ref-d');
      expect(found.single.id, 'd');
      expect(appTableFilter(_rows, _columns(), 'internal').length, 4,
          reason: 'the hidden column is searched for every row, not none');
    });
  });

  group('sorting', () {
    test('a numeric column sorts by VALUE, not by its rendered text', () {
      // 9000 sorts before 45000 numerically and after it as text. This
      // is the defect the sortKey exists for.
      final amount = _columns().firstWhere((c) => c.id == 'amount');
      final asc = appTableSort(_rows, amount, true);
      expect([for (final r in asc) r.amount], [9000, 45000, 120000, 300000]);
      final desc = appTableSort(_rows, amount, false);
      expect(desc.first.amount, 300000);
    });

    test('sorting does not mutate the caller\'s list', () {
      final original = [..._rows];
      appTableSort(_rows, _columns().first, false);
      expect(_rows, original);
    });

    test('no sort column leaves the order exactly as given', () {
      expect(appTableSort(_rows, null, true), _rows);
    });
  });

  group('it builds, and it renders rows', () {
    testWidgets('every row and the header reach the screen', (t) async {
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
      )));
      expect(find.text('Customer'), findsOneWidget);
      expect(find.text('Ayesha Khan'), findsOneWidget);
      expect(find.text('Danish Malik'), findsOneWidget);
      expect(find.text('4 rows'), findsOneWidget);
      // The hidden-by-default column is not painted.
      expect(find.text('Note'), findsNothing);
    });

    testWidgets('typing in the search narrows the table and says so',
        (t) async {
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
      )));
      await t.enterText(find.byType(TextField).first, 'khan');
      await _settleSearch(t);
      expect(find.text('Ayesha Khan'), findsOneWidget);
      expect(find.text('Bilal Ahmed'), findsNothing);
      expect(find.text('2 of 4'), findsOneWidget);
    });

    testWidgets('a search matching nothing explains itself rather than '
        'looking broken', (t) async {
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
      )));
      await t.enterText(find.byType(TextField).first, 'zzzz');
      await _settleSearch(t);
      expect(find.textContaining('Nothing matches'), findsOneWidget);
      // An empty table that does not say WHY reads as data loss.
      expect(find.textContaining('4 rows are loaded'), findsOneWidget);
      expect(find.text('Clear the search'), findsOneWidget);
    });

    testWidgets('the search is DEBOUNCED, so typing does not re-filter '
        'on every keystroke', (t) async {
      // The Leads screen learned this before the shared table existed:
      // un-debounced, filtering re-sorted the list and rebuilt every
      // row per keystroke — "ten full-screen rebuilds in a second"
      // while typing a phone number. Moving that screen onto this table
      // without bringing the debounce would have reintroduced the
      // defect AND spread it to every other adopter.
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
      )));
      await t.enterText(find.byType(TextField).first, 'khan');

      // Immediately after typing, the list is still the old one.
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('4 rows'), findsOneWidget,
          reason: 'the filter has not run yet');
      expect(find.text('Bilal Ahmed'), findsOneWidget);

      // Once the pause elapses, it has.
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(find.text('2 of 4'), findsOneWidget);
      expect(find.text('Bilal Ahmed'), findsNothing);
    });

    testWidgets('clearing the search is immediate — a click is not typing',
        (t) async {
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
      )));
      await t.enterText(find.byType(TextField).first, 'khan');
      await _settleSearch(t);
      expect(find.text('2 of 4'), findsOneWidget);

      await t.tap(find.byTooltip('Clear search'));
      await t.pump();
      expect(find.text('4 rows'), findsOneWidget,
          reason: 'no reason to make somebody wait for a button press');
    });

    testWidgets('an empty dataset is a different message from an empty '
        'search', (t) async {
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: const <_Row>[],
        columns: _columns(),
        rowId: (r) => r.id,
        emptyTitle: 'No bookings yet',
        emptyHint: 'They appear here as they are confirmed.',
      )));
      expect(find.text('No bookings yet'), findsOneWidget);
      expect(find.textContaining('Nothing matches'), findsNothing);
    });
  });

  group('selection', () {
    testWidgets('select-all takes the FILTERED set, never everything',
        (t) async {
      var acted = <_Row>[];
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
        bulkActions: [
          AppBulkAction(
            label: 'Tag',
            icon: Icons.label_outline,
            onRun: (rows) async => acted = rows,
          ),
        ],
      )));
      await t.enterText(find.byType(TextField).first, 'khan');
      await _settleSearch(t);
      // The header checkbox is the first one on screen.
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget,
          reason: 'two matched, not all four');

      await t.tap(find.widgetWithText(FilledButton, 'Tag'));
      await t.pumpAndSettle();
      expect(acted.length, 2);
      expect([for (final r in acted) r.id], ['a', 'c']);
    });

    testWidgets('a selection the filter later hides is declared, not '
        'silently dropped', (t) async {
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
        bulkActions: [
          AppBulkAction(
              label: 'Tag',
              icon: Icons.label_outline,
              onRun: (rows) async {}),
        ],
      )));
      // Select everything, then filter down to two.
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      expect(find.text('4 selected'), findsOneWidget);

      await t.enterText(find.byType(TextField).first, 'khan');
      await _settleSearch(t);
      // Acting on rows you cannot see is legitimate — you selected
      // them — but it must never be silent.
      expect(find.text('4 selected (2 not shown by this filter)'),
          findsOneWidget);
    });

    testWidgets('a destructive bulk action confirms before it runs',
        (t) async {
      var ran = false;
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
        bulkActions: [
          AppBulkAction(
            label: 'Delete',
            icon: Icons.delete_outline,
            destructive: true,
            onRun: (rows) async => ran = true,
          ),
        ],
      )));
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(OutlinedButton, 'Delete'));
      await t.pumpAndSettle();
      expect(find.textContaining('Delete 4 rows?'), findsOneWidget);
      expect(ran, isFalse, reason: 'nothing runs before the confirm');

      await t.tap(find.widgetWithText(TextButton, 'Cancel'));
      await t.pumpAndSettle();
      expect(ran, isFalse);
    });
  });

  group('pagination', () {
    testWidgets('a long list pages, and the pager counts honestly',
        (t) async {
      final many = [
        for (var i = 0; i < 25; i++)
          _Row('r$i', 'Person $i', 'Hotel', i * 100),
      ];
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: many,
        columns: _columns(),
        rowId: (r) => r.id,
        pageSize: 10,
      )));
      // The pager since the 4 December redesign (ac4ba578): the count
      // reads "Showing X–Y of Z", and "1 / 3" became one numbered
      // button per page with the open page filled in the heading ink.
      // The promise is the same: which rows, of how many, on which
      // page of how many.
      Color? fill(String page) => t
          .widget<Material>(find
              .ancestor(
                  of: find.widgetWithText(InkWell, page),
                  matching: find.byType(Material))
              .first)
          .color;
      expect(find.text('Showing 1–10 of 25'), findsOneWidget);
      for (final page in ['1', '2', '3']) {
        expect(find.widgetWithText(InkWell, page), findsOneWidget);
      }
      expect(find.widgetWithText(InkWell, '4'), findsNothing,
          reason: '25 rows at 10 a page is three pages, not four');
      expect(fill('1'), AppColors.ink800);
      expect(fill('2'), AppColors.surface);
      expect(fill('3'), AppColors.surface);
      expect(find.text('Person 0'), findsOneWidget);
      expect(find.text('Person 10'), findsNothing);

      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(find.text('Showing 11–20 of 25'), findsOneWidget);
      expect(fill('1'), AppColors.surface);
      expect(fill('2'), AppColors.ink800);
      expect(find.text('Person 10'), findsOneWidget);
      expect(find.text('Person 0'), findsNothing);

      // A numbered button goes straight to its page, and the last
      // page counts the five rows it has, not ten.
      await t.tap(find.widgetWithText(InkWell, '3'));
      await t.pumpAndSettle();
      expect(find.text('Showing 21–25 of 25'), findsOneWidget);
      expect(fill('3'), AppColors.ink800);
      expect(find.text('Person 24'), findsOneWidget);
      expect(find.text('Person 20'), findsOneWidget);
      expect(find.text('Person 10'), findsNothing);
    });

    testWidgets('filtering onto a page that no longer exists does not '
        'show an empty table over real results', (t) async {
      // Page 3 of 3, then a search that leaves four rows: without the
      // clamp the operator sees "nothing here" on a search that matched.
      final many = [
        for (var i = 0; i < 25; i++)
          _Row('r$i', 'Person $i', i == 24 ? 'Visa' : 'Hotel', i),
      ];
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: many,
        columns: _columns(),
        rowId: (r) => r.id,
        pageSize: 10,
      )));
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      // "Showing" leads the count since the 4 December pager redesign
      // (ac4ba578); the page reached is the same.
      expect(find.text('Showing 21–25 of 25'), findsOneWidget);

      await t.enterText(find.byType(TextField).first, 'visa');
      await _settleSearch(t);
      expect(find.text('Person 24'), findsOneWidget,
          reason: 'the match is on screen, not stranded on a dead page');
      expect(find.text('1 of 25'), findsOneWidget);
      expect(find.text('Nothing here yet'), findsNothing);
      expect(find.textContaining('Nothing matches'), findsNothing);
    });

    testWidgets('and the same when the screen\'s own filter shrinks the '
        'list under the open page', (t) async {
      // Leads and the Booking CRM filter ABOVE the table and hand it
      // fewer rows; the table is still on page 3 when they arrive.
      Widget table(int n) => _host(AppTable<_Row>(
            rows: [
              for (var i = 0; i < n; i++)
                _Row('r$i', 'Person $i', 'Hotel', i * 100),
            ],
            columns: _columns(),
            rowId: (r) => r.id,
            pageSize: 10,
          ));
      await t.pumpWidget(table(25));
      await t.tap(find.widgetWithText(InkWell, '3'));
      await t.pumpAndSettle();
      expect(find.text('Showing 21–25 of 25'), findsOneWidget);

      await t.pumpWidget(table(4));
      await t.pumpAndSettle();
      expect(find.text('Person 0'), findsOneWidget);
      expect(find.text('Person 3'), findsOneWidget);
      expect(find.text('Nothing here yet'), findsNothing);
    });
  });

  group('state outlives the screen', () {
    testWidgets('search and sort come back when you return to the section',
        (t) async {
      Widget table() => _host(AppTable<_Row>(
            rows: _rows,
            columns: _columns(),
            rowId: (r) => r.id,
            stateKey: 'test/bookings',
          ));
      await t.pumpWidget(table());
      await t.enterText(find.byType(TextField).first, 'khan');
      await _settleSearch(t);
      expect(find.text('2 of 4'), findsOneWidget);

      // Leave the section entirely, then come back.
      await t.pumpWidget(_host(const Text('somewhere else')));
      await t.pumpAndSettle();
      await t.pumpWidget(table());
      await t.pumpAndSettle();

      expect(find.text('2 of 4'), findsOneWidget,
          reason: 'you return to the desk you left, not the front door');
      expect(find.text('Bilal Ahmed'), findsNothing);
    });

    testWidgets('a table with no stateKey remembers nothing', (t) async {
      Widget table() => _host(AppTable<_Row>(
            rows: _rows,
            columns: _columns(),
            rowId: (r) => r.id,
          ));
      await t.pumpWidget(table());
      await t.enterText(find.byType(TextField).first, 'khan');
      await _settleSearch(t);
      await t.pumpWidget(_host(const Text('elsewhere')));
      await t.pumpAndSettle();
      await t.pumpWidget(table());
      await t.pumpAndSettle();
      expect(find.text('4 rows'), findsOneWidget);
    });
  });

  group('quick view', () {
    testWidgets('a row opens a peek beside the table without navigating',
        (t) async {
      var opened = 0;
      await t.pumpWidget(_host(AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
        onOpen: (r) => opened++,
        quickView: (context, r) => Text('peek at ${r.name}'),
      )));
      await t.tap(find.text('Ayesha Khan'));
      await t.pumpAndSettle();
      expect(find.text('peek at Ayesha Khan'), findsOneWidget);
      expect(opened, 0, reason: 'reading a row costs no navigation');

      await t.tap(find.widgetWithText(FilledButton, 'Open'));
      await t.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets('on a narrow window the peek is a sheet, not a squeezed '
        'column', (t) async {
      await t.pumpWidget(_host(
        AppTable<_Row>(
          rows: _rows,
          columns: _columns(),
          rowId: (r) => r.id,
          quickView: (context, r) => Text('peek at ${r.name}'),
        ),
        size: const Size(700, 900),
      ));
      await t.tap(find.text('Ayesha Khan'));
      await t.pumpAndSettle();
      expect(find.text('peek at Ayesha Khan'), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
    });
  });

  testWidgets('it lays out at laptop height without overflowing',
      (t) async {
    // The grey-box class of defect: a layout that throws only when it
    // is actually laid out. Any overflow fails this test.
    await t.pumpWidget(_host(
      AppTable<_Row>(
        rows: _rows,
        columns: _columns(),
        rowId: (r) => r.id,
        bulkActions: [
          AppBulkAction(
              label: 'Tag', icon: Icons.label_outline, onRun: (r) async {}),
        ],
        rowActions: (context, r) => [const Icon(Icons.circle, size: 8)],
        quickView: (context, r) => const Text('peek'),
        exportName: 'test',
      ),
      size: const Size(1280, 720),
    ));
    // An overflow or a Flex-outside-Flex surfaces here as a caught
    // exception; a green pump with nothing taken is the real assertion.
    expect(t.takeException(), isNull);
  });
}
