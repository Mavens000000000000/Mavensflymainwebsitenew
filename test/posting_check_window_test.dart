// The check of a sheet before it is imported (design part B.3): which
// account each agent name means, what was not read, how the dates were
// read, what looks wrong, and every row. Nothing is saved before
// "Import", and a sheet that is refused says why until it is read.
//
// Every guest, hotel and account is made up.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/posting_check_window.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;

import 'support/fake_import_server.dart';
import 'support/test_output.dart';

const _laptop = Size(1280, 800);
const _phones = [Size(390, 844), Size(360, 780)];

Finder _key(String k) => find.byKey(ValueKey(k));
String _text(WidgetTester t, String k) {
  final w = t.widget<Text>(_key(k));
  return w.data ?? w.textSpan!.toPlainText();
}

/// Every line of row [line] of the check, top to bottom.
List<String> _row(WidgetTester t, int line) => [
      for (final w in t.widgetList<Text>(find.descendant(
          of: _key('posting-check-row-$line'), matching: find.byType(Text))))
        w.data ?? w.textSpan!.toPlainText(),
    ];

Future<void> _tap(WidgetTester t, String k) async {
  await t.ensureVisible(_key(k).last);
  await t.pumpAndSettle();
  await t.tap(_key(k).last);
  await t.pumpAndSettle();
}

/// The hotel screen, and the sheet that is chosen when Import is pressed.
Future<FakeImportServer> _open(WidgetTester t,
    {Size size = _laptop, FakeImportServer? server}) async {
  await t.runAsync(loadConsoleFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final s = server ?? FakeImportServer();
  final sheet = buildXlsx(XlsxSheet(
      name: 'Hotel',
      headers: const ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Agent'],
      rows: [
        for (var i = 0; i < 16; i++)
          ['Traveller', 'Sample Tower Makkah', '10/01/2027', '14/01/2027', 'x'],
      ]));
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(s),
      visaTravelApiProvider.overrideWithValue(s),
      travellerFilePickerProvider
          .overrideWithValue(() async => (name: 'hotel-group.xlsx', bytes: sheet)),
    ],
    child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: const Scaffold(body: ServicePostingScreen())),
  ));
  await t.pumpAndSettle();
  await _tap(t, 'posting-service-hotel');
  return s;
}

Future<FakeImportServer> _check(WidgetTester t,
    {Size size = _laptop, FakeImportServer? server}) async {
  final s = await _open(t, size: size, server: server);
  await _tap(t, 'posting-import');
  return s;
}

/// Chooses [id] in the picker that is open.
Future<void> _pick(WidgetTester t, String id) async {
  await t.tap(_key('picker-option-$id'));
  await t.pumpAndSettle();
}

/// Shows row [line] of the list, which is drawn as it is scrolled to.
Future<void> _to(WidgetTester t, int line) async {
  await t.scrollUntilVisible(_key('posting-check-row-$line'), 160,
      scrollable: find
          .descendant(
              of: _key('posting-check-list'), matching: find.byType(Scrollable))
          .first);
  await t.pumpAndSettle();
}

void main() {
  group('the accounts card', () {
    testWidgets('says which account each name means, how it was found and who '
        'chose it; a name no account matches is red', (t) async {
      final s = await _check(t);
      expect(_text(t, 'posting-check-title'), 'Check hotel-group.xlsx');
      expect(find.text('Sheet says: Sample Tours · 13 rows'), findsOneWidget);
      expect(_text(t, 'posting-account-is-sample tours'),
          'Test Tours One · AG-0007');
      expect(_text(t, 'posting-account-how-sample tours'),
          '(remembered: chosen by Hotel Desk, 22 Dec)');
      expect(find.text('Sheet says: Demo Travels · 3 rows'), findsOneWidget);
      final red = find.text('No account matches this name. Choose one; it '
          'will be remembered.');
      expect(red, findsOneWidget);
      expect(find.text(kAllocateLater), findsOneWidget);
      expect(find.text('Choose an account'), findsWidgets);
      // The card stands over the counts and the rows.
      expect(t.getRect(_key('posting-check-accounts')).bottom,
          lessThan(t.getRect(_key('posting-preview-count')).top));
      // Only checked: nothing is stored, and the list was not touched.
      expect(s.calls, ['check hotel-group.xlsx, 16 rows']);
      expect(s.stored, isEmpty);
    });

    testWidgets('every way an account is found has its words', (t) async {
      Json name(String sheet, String how, {String by = '', String at = ''}) => {
            'sheet': sheet, 'key': sheet.toLowerCase(), 'rows': 1,
            'agentId': 'AG7', 'agentName': 'Test Tours One',
            'code': 'AG-0007', 'how': how, 'by': by, 'at': at,
          };
      await _check(t,
          server: FakeImportServer(answer: {
            ...hotelCheckAnswer(),
            'accounts': [
              name('AG-0007', 'code'),
              name('Test Tours One', 'name'),
              name('Sample One', 'remembered', by: 'CEO', at: '2025-11-03'),
              name('Sample Two', 'remembered'),
            ],
          }));
      expect(_text(t, 'posting-account-how-ag-0007'), '(found by its code)');
      expect(_text(t, 'posting-account-how-test tours one'),
          '(the account has this name)');
      expect(_text(t, 'posting-account-how-sample one'),
          '(remembered: chosen by CEO, 3 Nov 2025)');
      expect(_text(t, 'posting-account-how-sample two'),
          '(remembered from an earlier import)');
      // A code is found first on the next sheet too, whatever was chosen
      // on this one.
      await _tap(t, 'posting-account-change-ag-0007');
      await _pick(t, 'AG8');
      expect(_text(t, 'posting-account-how-ag-0007'),
          '(chosen now, for this sheet only)');
    });

    testWidgets('an account chosen here shows on its rows at once, without '
        'asking the server, and only the choice goes with the import',
        (t) async {
      final s = await _check(t);
      await _to(t, 5);
      expect(_row(t, 5).first, endsWith('› Demo Travels: no account yet'));
      await t.drag(_key('posting-check-list'), const Offset(0, 2000));
      await t.pumpAndSettle();
      await _tap(t, 'posting-account-demo travels');
      expect(find.text('Account for "Demo Travels"'), findsOneWidget);
      // Nothing is ticked yet, "No account" neither.
      expect(
          find.descendant(
              of: _key('picker-option-'), matching: find.byIcon(Icons.check_circle)),
          findsNothing);
      // The search finds an account by its code.
      await t.enterText(_key('picker-search'), 'AG-0008');
      await t.pumpAndSettle();
      await _pick(t, 'AG8');
      expect(_text(t, 'posting-account-is-demo travels'),
          'Test Tours Two · AG-0008');
      expect(_text(t, 'posting-account-how-demo travels'),
          '(chosen now; it will be remembered)');
      expect(find.textContaining('No account matches'), findsNothing);
      await _to(t, 5);
      expect(_row(t, 5).first, endsWith('4 nights › Test Tours Two'));
      expect(s.calls, ['check hotel-group.xlsx, 16 rows'],
          reason: 'the window knows what changes');
      expect(s.stored, isEmpty);
      await _tap(t, 'posting-preview-import');
      expect(_key('posting-check-window'), findsNothing);
      expect(s.stored, [
        {'demo travels': 'AG8'},
      ], reason: 'what the server found itself is nobody\'s choice');
      expect(
          find.text('13 imported, 2 failed, 1 already imported.'),
          findsOneWidget);
    });

    testWidgets('"No account — allocate later" is a choice too; what is left '
        'without an account is said after the import', (t) async {
      final s = await _check(t);
      await _tap(t, 'posting-account-later-demo travels');
      expect(_text(t, 'posting-account-is-demo travels'), kAllocateLater);
      expect(find.textContaining('No account matches'), findsNothing);
      await _to(t, 5);
      expect(_row(t, 5).first, endsWith('› Demo Travels: allocate later'));
      await _tap(t, 'posting-preview-import');
      expect(s.stored, [
        {'demo travels': ''},
      ]);
      expect(
          find.text('13 imported, 2 failed, 1 already imported. 2 without an '
              'account yet: allocate them in Step 3.'),
          findsOneWidget);
    });

    testWidgets('a name that is red may be imported as it is, as before',
        (t) async {
      final s = await _check(t);
      await _tap(t, 'posting-preview-import');
      expect(s.calls, [
        'check hotel-group.xlsx, 16 rows',
        'store hotel-group.xlsx, 16 rows',
      ]);
      expect(find.textContaining('2 without an account yet'), findsOneWidget);
    });

    testWidgets('a remembered account can be changed; put back, it is no '
        'choice of this clerk', (t) async {
      final s = await _check(t);
      await _tap(t, 'posting-account-change-sample tours');
      expect(find.text('Account for "Sample Tours"'), findsOneWidget);
      await _pick(t, 'AG8');
      expect(_text(t, 'posting-account-is-sample tours'),
          'Test Tours Two · AG-0008');
      // It may be the CEO's choice, which only the CEO changes for good.
      expect(_text(t, 'posting-account-how-sample tours'),
          '(chosen now, in place of the remembered one)');
      await _tap(t, 'posting-account-change-sample tours');
      await _pick(t, 'AG7');
      expect(_text(t, 'posting-account-how-sample tours'),
          '(remembered: chosen by Hotel Desk, 22 Dec)');
      await _tap(t, 'posting-preview-import');
      expect(s.stored, [<String, String>{}]);
    });

    testWidgets('put back after the server was asked about another name, it '
        'shows what will be stored', (t) async {
      final answer = hotelCheckAnswer();
      for (final r in answer['rows'] as List) {
        final fields = (r as Json)['fields'] as Json;
        if (fields['agent'] == 'Demo Travels') fields['agent'] = 'Demo  Travels';
      }
      final s = await _check(t, server: FakeImportServer(answer: answer));
      await _tap(t, 'posting-account-change-sample tours');
      await _pick(t, 'AG8');
      await _tap(t, 'posting-account-demo travels');
      await _pick(t, 'AG8');
      expect(s.calls.last, contains('demo travels: AG8'));
      await _tap(t, 'posting-account-change-sample tours');
      await _pick(t, 'AG7');
      expect(_text(t, 'posting-account-is-sample tours'),
          'Test Tours One · AG-0007');
      expect(_text(t, 'posting-account-how-sample tours'),
          '(remembered: chosen by Hotel Desk, 22 Dec)');
      expect(_row(t, 2).single, endsWith('› Test Tours One'));
      await _tap(t, 'posting-preview-import');
      expect(s.stored, [
        {'demo travels': 'AG8'},
      ]);
    });

    testWidgets('the server is asked again only when the rows of a name '
        'cannot be told by it, and Import waits for the answer', (t) async {
      final answer = hotelCheckAnswer();
      for (final r in answer['rows'] as List) {
        // The sheet writes the name another way in its rows.
        final fields = (r as Json)['fields'] as Json;
        if (fields['agent'] == 'Demo Travels') fields['agent'] = 'Demo  Travels';
      }
      final s = await _check(t, server: FakeImportServer(answer: answer));
      s.holdImport = Completer();
      await t.tap(_key('posting-account-demo travels'));
      await t.pumpAndSettle();
      await t.tap(_key('picker-option-AG8'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(s.calls.last, 'check hotel-group.xlsx, 16 rows, '
          '{demo travels: AG8}');
      expect(
          t.widget<FilledButton>(_key('posting-preview-import')).onPressed,
          isNull);
      s.holdImport!.complete();
      await t.pumpAndSettle();
      expect(s.stored, isEmpty);
      expect(
          t.widget<FilledButton>(_key('posting-preview-import')).onPressed,
          isNotNull);
      await _tap(t, 'posting-preview-import');
      expect(s.stored, [
        {'demo travels': 'AG8'},
      ]);
    });

    testWidgets('two accounts of one name: once the right one is chosen it '
        'is not asked for any more', (t) async {
      const twice = '2 accounts are called "Demo Travels" (AG-0008, AG-0009). '
          'Choose the right one.';
      const price = 'Sale amount is 77 on all 16 rows. Is this a price?';
      final s = await _check(t,
          server: FakeImportServer(answer: {
            ...hotelCheckAnswer(),
            'notes': const [twice, price],
          }));
      expect(_text(t, 'posting-check-note-0'), twice);
      await _tap(t, 'posting-account-demo travels');
      await _pick(t, 'AG8');
      expect(find.text(twice), findsNothing);
      expect(_text(t, 'posting-check-note-0'), price);
      expect(s.calls, hasLength(1));
    });

    testWidgets('a sheet with many names folds them; those that wait for an '
        'account stay in sight', (t) async {
      await _check(t,
          server: FakeImportServer(answer: {
            ...hotelCheckAnswer(),
            'accounts': [
              for (var i = 1; i <= 12; i++)
                {'sheet': 'Sample $i', 'key': 'sample $i', 'rows': 1,
                  'agentId': i == 12 ? '' : 'AG7',
                  'agentName': i == 12 ? '' : 'Test Tours One',
                  'code': '', 'how': i == 12 ? '' : 'name'},
            ],
          }));
      expect(_key('posting-account-sample 12'), findsOneWidget);
      expect(_key('posting-account-is-sample 11'), findsNothing);
      await _tap(t, 'posting-check-all-names');
      expect(_key('posting-account-is-sample 11'), findsOneWidget);
      expect(_key('posting-check-all-names'), findsNothing);
    });
  });

  group('what the check says', () {
    testWidgets('the columns that were not read, one line per date column, and '
        'a price that looks like none', (t) async {
      await _check(t);
      expect(_text(t, 'posting-check-unread'),
          'Columns not read: Vendor, Cost (SAR)');
      expect([for (var i = 0; i < 3; i++) _text(t, 'posting-check-note-$i')], [
        'Check-in read day-first: 10/01/2027 = 10 Jan 2027. Not right? Cancel '
            'and fix the sheet.',
        'Check-out read day-first: 14/01/2027 = 14 Jan 2027. Not right? '
            'Cancel and fix the sheet.',
        'Sale amount is 77 on all 16 rows. Is this a price?',
      ]);
      expect(_text(t, 'posting-preview-count'),
          '16 rows: 13 valid, 2 with problems, 1 already imported.');
      expect(find.text('Import 15 rows'), findsOneWidget);
    });

    testWidgets('a sheet of one row', (t) async {
      final answer = hotelCheckAnswer();
      await _check(t,
          server: FakeImportServer(answer: {
            ...answer,
            'count': {'total': 1, 'valid': 1, 'invalid': 0, 'duplicates': 0},
            'rows': [(answer['rows'] as List).first],
          }));
      expect(_text(t, 'posting-preview-count'),
          '1 row: 1 valid, 0 with problems, 0 already imported.');
      expect(find.text('Import 1 row'), findsOneWidget);
    });

    testWidgets('every row in one line: the stay with its nights in words, '
        'its account, and under it what is wrong', (t) async {
      await _check(t);
      expect(_row(t, 2), [
        'Row 2: Traveller One · Sample Tower Makkah · 10 Jan 2027 › '
            '14 Jan 2027 · 4 nights › Test Tours One',
      ]);
      await _to(t, 8);
      expect(_row(t, 4), [
        'Row 4: Sample Tours · Sample Tower Makkah · 10 Jan 2027 › '
            '14 Jan 2027 · 4 nights › Test Tours One',
        "Guest name is an agent's name. Is this the traveller?",
      ]);
      // The wrong way round is no stay of 0 nights.
      expect(_row(t, 6), [
        'Row 6: Traveller Five · Sample Tower Makkah · 14 Jan 2027 › '
            '10 Jan 2027 › Test Tours One',
        'Check-out is before check-in.',
      ]);
      expect(_row(t, 7), [
        'Row 7: Traveller Six · Sample Tower Makkah · 10 Jan 2027 › '
            '14 Jan 2027 · 4 nights',
        'Already imported and posted (MF-INV-20261222-0003).',
      ], reason: 'it stays on the account it is on');
      expect(_row(t, 8).last, 'Guests "2 adults" not read; fill in later.');
      Color ink(int line) => t
          .widget<Text>(find
              .descendant(
                  of: _key('posting-check-row-$line'),
                  matching: find.byType(Text))
              .last)
          .style!
          .color!;
      expect(ink(4), cc.warning);
      expect(ink(6), cc.error);
      expect(ink(7), cc.textSecondary);
      await _to(t, 10);
      expect(_row(t, 10).first, contains('10 Jan 2027 › after Umrah'),
          reason: 'what is no date stands as it was written');
    });

    testWidgets('a stay without a check-out says so, and has no nights',
        (t) async {
      expect(stayWords(const {'checkIn': '2027-01-10', 'checkOut': ''}),
          'check-in 10 Jan 2027, no check-out');
      expect(stayWords(const {'checkIn': '', 'checkOut': '2027-01-14'}),
          'no check-in, check-out 14 Jan 2027');
      expect(stayWords(const {'checkIn': '', 'checkOut': ''}), '');
      expect(stayWords(const {'name': 'Traveller One'}), '');
    });

    test('the other services: dates in words, counts with what they count, '
        'nothing for what was not written', () {
      const day = PostingField('date', 'Date', 'date', false);
      const pax = PostingField('passengers', 'Passengers', 'int', false);
      const nights = PostingField('nights', 'Nights', 'int', false);
      expect(checkWords(day, const {'date': '2027-10-01'}), '1 Oct 2027');
      expect(checkWords(day, const {'date': '30/02/2027'}), '30/02/2027');
      expect(checkWords(pax, const {'passengers': 4}), '4 passengers');
      expect(checkWords(pax, const {'passengers': 1}), '1 passenger');
      expect(checkWords(pax, const {'passengers': 0}), '');
      expect(checkWords(nights, const {'nights': 15}), '15 nights');
    });

    testWidgets('an older server says none of it: the check is as it was',
        (t) async {
      await _check(t,
          server: FakeImportServer(answer: {
            'ok': true, 'dryRun': true,
            'count': {'total': 1, 'valid': 1, 'invalid': 0, 'duplicates': 0},
            'rows': [
              {'line': 2, 'errors': <String>[], 'already': '',
                'agentName': 'Test Tours One',
                'fields': {'name': 'Traveller One',
                  'hotel': 'Sample Tower Makkah', 'checkIn': '2027-01-10',
                  'checkOut': '2027-01-14', 'agent': 'Test Tours One'}},
            ],
          })
            ..columns = null);
      expect(_key('posting-check-accounts'), findsNothing);
      expect(_key('posting-check-unread'), findsNothing);
      expect(_row(t, 2), [
        'Row 2: Traveller One · Sample Tower Makkah · 10 Jan 2027 › '
            '14 Jan 2027 · 4 nights › Test Tours One',
      ]);
      await _tap(t, 'posting-preview-import');
      expect(find.text('13 imported'), findsNothing);
      expect(find.textContaining('1 imported, 0 failed'), findsOneWidget);
    });
  });

  group('a row that may be a booking which is there', () {
    Future<FakeImportServer> ask(WidgetTester t,
            {Size size = _laptop, int of = 5}) =>
        _check(t, size: size, server: FakeImportServer(answer: likeCheckAnswer(of: of)));
    String button(WidgetTester t) => t
        .widget<Text>(find.descendant(
            of: _key('posting-preview-import'), matching: find.byType(Text)))
        .data!;

    for (final size in [_laptop, ..._phones]) {
      testWidgets('is a question, ${size.width.toInt()} wide: filled in, or a '
          'new one, and what was said goes with the import', (t) async {
        final s = await ask(t, size: size);
        expect(_text(t, 'posting-preview-count'), '5 rows: 1 valid, 0 with '
            'problems, 0 already imported, 4 to be answered.');
        expect(_text(t, 'posting-check-asked'), '4 rows may be bookings that '
            'are there already. Say below what each of them is; without an '
            'answer they are not imported.');
        expect(button(t), 'Import 1 row');
        // From the top: the list is drawn as it is scrolled to.
        Future<List<String>> row(int line) async {
          await t.drag(_key('posting-check-list'), const Offset(0, 4000));
          await t.pumpAndSettle();
          await _to(t, line);
          return _row(t, line);
        }

        expect(await row(3), containsAll([
          'Looks like the booking of row 4 of stays-dec.xlsx (Traveller One, '
              'Sample Tower Makkah). Fill it in, or a new one?',
          'It would get: Confirmation number HCNTEST1.',
        ]));
        await _tap(t, 'posting-like-there-4-3');
        expect(await row(3), contains('Fills in row 4 of stays-dec.xlsx.'));
        await row(4);
        await _tap(t, 'posting-like-new-4');
        expect(await row(4), contains('A new one.'));
        // Nothing to add to it: it is the same one, or it is not.
        expect(await row(6), contains('The same one'));
        await _tap(t, 'posting-like-there-12-6');
        expect(await row(6), contains('Already imported.'));
        expect(button(t), 'Import 2 rows, fill in 1');
        await _tap(t, 'posting-preview-import');
        // The one that was shown, by its id: another may have come in since.
        expect(s.storedLines, [{3: 'there-4', 4: 'new', 6: 'there-12'}]);
        expect(find.textContaining('2 imported, 0 failed, 1 already imported. '
            '1 filled in. 1 not imported: nobody said whether it is a new '
            'one.'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('the row that was answered stays where it stood when the '
        'lines above the list go', (t) async {
      await ask(t, size: _phones.first, of: 16);
      await _to(t, 4);
      final row = _key('posting-check-row-4');
      final all = find.byKey(const ValueKey('posting-like-fill-all'),
          skipOffstage: false);
      final before = t.getTopLeft(row).dy;
      expect(all, findsOneWidget);
      // One of two that can be filled in: "Fill in all 2" goes away.
      await t.tap(_key('posting-like-there-7-4'));
      await t.pumpAndSettle();
      expect(all, findsNothing);
      expect(t.getTopLeft(row).dy, moreOrLessEquals(before, epsilon: 0.5));
    });

    for (final size in [_laptop, _phones.first]) {
      testWidgets('with its head out of sight it is seen again once it is '
          'answered, ${size.width.toInt()} wide', (t) async {
        await ask(t, size: size, of: 16);
        await _to(t, 5);
        final list = find
            .descendant(
                of: _key('posting-check-list'),
                matching: find.byType(Scrollable))
            .first;
        final page = t.state<ScrollableState>(list).position;
        final row = _key('posting-check-row-5');
        // Somebody reads down to the buttons.
        page.jumpTo(page.pixels +
            t.getTopLeft(_key('posting-like-new-5')).dy -
            t.getTopLeft(list).dy - 4);
        await t.pumpAndSettle();
        expect(t.getTopLeft(row).dy, lessThan(t.getTopLeft(list).dy - 40));
        await t.tap(_key('posting-like-new-5'));
        await t.pumpAndSettle();
        expect(row, findsOneWidget);
        final seen = t.getRect(list), box = t.getRect(row);
        expect([box.top - seen.top, seen.bottom - box.bottom],
            everyElement(greaterThan(-1)), reason: '$box in $seen');
        expect(_row(t, 5), contains('A new one.'));
      });
    }

    testWidgets('an answer that comes when he has gone on moves nothing under '
        'his finger', (t) async {
      final s = await ask(t, size: _phones.first, of: 16);
      await _to(t, 5);
      final hold = s.holdImport = Completer<void>();
      await t.ensureVisible(_key('posting-like-new-5'));
      await t.pumpAndSettle();
      await t.tap(_key('posting-like-new-5'));
      await t.pump();
      await t.pump();
      final list = find
          .descendant(
              of: _key('posting-check-list'), matching: find.byType(Scrollable))
          .first;
      double top(int line) => t.getTopLeft(_key('posting-check-row-$line')).dy;
      final page = t.state<ScrollableState>(list).position;
      page.jumpTo(page.pixels + top(5) - t.getTopLeft(list).dy + 30);
      await t.pump();
      expect(top(5), lessThan(t.getTopLeft(list).dy));
      final next = top(6);
      hold.complete();
      await t.pumpAndSettle();
      expect(top(6), moreOrLessEquals(next, epsilon: 0.5));
    });

    testWidgets('of two that it may be, each has its button', (t) async {
      final s = await ask(t);
      await _to(t, 5);
      expect(_row(t, 5), containsAll([
        'Looks like the booking of row 8 of stays-dec.xlsx (Traveller One, '
            'Sample Tower Makkah) or row 9 of stays-dec.xlsx (Traveller One, '
            'Sample Plaza Madinah). Which one is it, or is it a new one?',
        'Row 8 would get: Confirmation number HCNTEST1.',
        'Row 9 would get: Room type Double.', 'Row 8', 'Row 9', 'A new one',
      ]));
      await _tap(t, 'posting-like-there-9-5');
      expect(_row(t, 5), contains('Fills in row 9 of stays-dec.xlsx.'));
      await _tap(t, 'posting-preview-import');
      expect(s.storedLines, [{5: 'there-9'}]);
    });

    testWidgets('of two in one row of two sheets of one name each is called '
        'by its place, before and after the answer', (t) async {
      final answer = likeCheckAnswer();
      final like = (answer['rows'] as List)
          .firstWhere((r) => (r as Map)['line'] == 5)['like'] as Map;
      ((like['others'] as List).single as Map)['line'] = 8;
      await _check(t, server: FakeImportServer(answer: answer));
      await _to(t, 5);
      expect(_row(t, 5), containsAll([
        'Row 8 (the first)', 'Row 8 (the second)',
        'Row 8 (the second) would get: Room type Double.', //
      ]));
      await _tap(t, 'posting-like-there-9-5');
      expect(_row(t, 5),
          contains('Fills in row 8 of stays-dec.xlsx (the second).'));
    });

    testWidgets('an answer can be taken back, and one press answers for all '
        'that only lack something', (t) async {
      final s = await ask(t);
      expect(find.text('Fill in all 2'), findsOneWidget);
      await _tap(t, 'posting-like-fill-all');
      expect(button(t), 'Import 1 row, fill in 2');
      await _to(t, 3);
      await _tap(t, 'posting-like-change-3');
      expect(_key('posting-like-new-3'), findsOneWidget);
      expect(button(t), 'Import 1 row, fill in 1');
      expect(_key('posting-like-fill-all'), findsNothing);
      await _tap(t, 'posting-preview-import');
      expect(s.storedLines, [{4: 'there-7'}]);
    });

    testWidgets('"The same one" alone is kept too, or the next sheet asks it '
        'again', (t) async {
      final a = likeCheckAnswer();
      a['rows'] = [(a['rows'] as List).last];
      a['count'] = {'total': 1, 'valid': 0, 'invalid': 0, 'duplicates': 1,
        'asked': 1};
      final s = await _check(t, server: FakeImportServer(answer: a));
      expect(t.widget<FilledButton>(_key('posting-preview-import')).enabled,
          isFalse);
      await _tap(t, 'posting-like-there-12-6');
      expect(_text(t, 'posting-preview-count'), '1 row: 0 valid, 0 with '
          'problems, 1 already imported.');
      expect(button(t), 'Keep the answer');
      await _tap(t, 'posting-preview-import');
      expect(s.storedLines, [{6: 'there-12'}]);
      expect(find.text('0 imported, 0 failed, 1 already imported.'),
          findsOneWidget);
    });

    testWidgets('the history does not say of a row nobody answered that it is '
        'imported', (t) async {
      await ask(t);
      await _tap(t, 'posting-like-fill-all');
      await _tap(t, 'posting-preview-import');
      // What was imported is said over that line for some seconds.
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      await _tap(t, 'posting-history-open');
      expect([
        for (final w in t.widgetList<Text>(find.descendant(
            of: _key('posting-import-B20261222081500EFGH'),
            matching: find.byType(Text))))
          w.data ?? w.textSpan!.toPlainText(),
      ].last, '5 rows: 1 valid, 0 failed, 2 already imported, 2 not imported, '
          'no answer');
    });

    testWidgets('a booking that was posted before the import came is named, '
        'with why it was not filled in', (t) async {
      final s = await ask(t);
      s.gone = {3: 'It was posted meanwhile (MF-INV-20261222-0009).'};
      await _tap(t, 'posting-like-fill-all');
      await _tap(t, 'posting-preview-import');
      expect(find.descendant(of: _key('posting-not-filled'),
          matching: find.text('Row 3, Traveller Two: It was posted meanwhile '
              '(MF-INV-20261222-0009).')), findsOneWidget);
      expect(find.text('1 imported, 0 failed, 0 already imported. 1 filled '
          'in. 2 not imported: nobody said whether they are new ones.'),
          findsOneWidget);
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      expect(_key('posting-not-filled'), findsNothing);
    });

    testWidgets('one that cannot be filled in is a question again, and says '
        'why', (t) async {
      final s = await ask(t);
      s.noFill = {3: 'Check-out is before check-in.'};
      await _to(t, 3);
      await _tap(t, 'posting-like-there-4-3');
      expect(_row(t, 3), contains(endsWith('It cannot be filled in: Check-out '
          'is before check-in.')));
      expect(_key('posting-like-there-4-3'), findsOneWidget);
      expect(_key('posting-check-error'), findsNothing);
      await _tap(t, 'posting-preview-import');
      expect(s.storedLines, [<int, String>{}]);
    });

    testWidgets('a server that takes no answer yet: that is said, and the row '
        'waits', (t) async {
      final s = await ask(t);
      s.deaf = true;
      await _to(t, 3);
      await _tap(t, 'posting-like-there-4-3');
      expect(_text(t, 'posting-check-error'),
          'The answer for row 3 was not taken: it is not imported.');
      expect(_key('posting-like-there-4-3'), findsOneWidget);
    });

    testWidgets('answers given while the sheet is checked go with the next '
        'check; Import waits for them', (t) async {
      final s = await ask(t);
      final hold = s.holdImport = Completer<void>();
      await _to(t, 3);
      Future<void> press(String k) async {
        await t.ensureVisible(_key(k));
        await t.pump();
        await t.tap(_key(k));
        await t.pump();
      }

      await press('posting-like-there-4-3');
      await press('posting-like-new-4');
      expect(t.widget<FilledButton>(_key('posting-preview-import')).enabled,
          isFalse);
      hold.complete();
      await t.pumpAndSettle();
      expect(button(t), 'Import 2 rows, fill in 1');
      await _tap(t, 'posting-preview-import');
      expect(s.storedLines, [{3: 'there-4', 4: 'new'}]);
    });

    test('goes to the server by the line of the sheet', () {
      expect((const HttpServicePostingApi().withAnswers(
              rows: const {5: 'new', 7: 'there-9'}) as HttpServicePostingApi)
          .answers, {'answers': {'5': 'new', '7': 'there-9'}});
    });
  });

  group('nothing is saved before Import', () {
    for (final way in ['Cancel', 'the cross', 'Escape']) {
      testWidgets('closed with $way: nothing was sent, the list is not read '
          'again', (t) async {
        final s = await _check(t);
        final read = s.boards;
        await _tap(t, 'posting-account-later-demo travels');
        if (way == 'Cancel') await t.tap(find.text('Cancel'));
        if (way == 'the cross') await t.tap(find.byTooltip('Close'));
        if (way == 'Escape') {
          await t.sendKeyEvent(LogicalKeyboardKey.escape);
        }
        await t.pumpAndSettle();
        expect(_key('posting-check-window'), findsNothing);
        expect(s.stored, isEmpty);
        expect(s.boards, read);
      });
    }

    testWidgets('a failed import leaves the window with its choices, says why, '
        'and can be pressed again', (t) async {
      final s = await _check(t);
      await _tap(t, 'posting-account-later-demo travels');
      s.failImport = const PostingFailure(
          'Could not reach the server. Check your connection and try again.',
          unanswered: true);
      await _tap(t, 'posting-preview-import');
      expect(_text(t, 'posting-check-error'),
          'Could not reach the server. Check your connection and try again. '
          'The rows may be stored all the same: press Import again, and what '
          'is stored already is skipped.');
      expect(_text(t, 'posting-account-is-demo travels'), kAllocateLater);
      s.failImport = null;
      await _tap(t, 'posting-preview-import');
      expect(s.stored, [
        {'demo travels': ''},
      ]);
      expect(_key('posting-check-window'), findsNothing);
    });

    testWidgets('closed after an import that got no answer: the list is read '
        'again, the rows may be in it', (t) async {
      final s = await _check(t);
      s.failImport = const PostingFailure('No answer.', unanswered: true);
      await _tap(t, 'posting-preview-import');
      final read = s.boards;
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(s.boards, read + 1);
    });

    testWidgets('while it is stored the window cannot be closed or pressed '
        'twice', (t) async {
      final s = await _check(t);
      s.holdImport = Completer();
      await t.tap(_key('posting-preview-import'));
      await t.pump();
      expect(find.text('Importing…'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump(const Duration(milliseconds: 400));
      expect(_key('posting-check-window'), findsOneWidget);
      await t.tap(_key('posting-preview-import'), warnIfMissed: false);
      await t.pump();
      s.holdImport!.complete();
      await t.pumpAndSettle();
      expect(s.stored, hasLength(1));
    });
  });

  group('a sheet that is refused', () {
    const ceo = 'This looks like the CEO\'s Full detail sheet. The basic '
        'import reads only the rupee Sale amount. Import it from the CEO\'s '
        'door, or remove the money columns.';

    testWidgets('the CEO\'s sheet in the basic door: the reason stands until '
        'it is read, and nothing was sent to be stored', (t) async {
      final s = await _open(t, server: FakeImportServer()..refuse = ceo);
      await _tap(t, 'posting-import');
      expect(_key('posting-check-window'), findsNothing);
      expect(find.text('This file was not imported'), findsOneWidget);
      expect(_text(t, 'posting-sheet-refused-why'), ceo);
      expect(find.text('hotel-group.xlsx'), findsOneWidget);
      expect(find.text('Nothing was saved.'), findsOneWidget);
      await t.pump(const Duration(seconds: 10));
      expect(_text(t, 'posting-sheet-refused-why'), ceo);
      expect(s.calls, ['check hotel-group.xlsx, 16 rows']);
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      expect(_key('posting-sheet-refused'), findsNothing);
      expect(s.stored, isEmpty);
    });

    testWidgets('no answer says nothing about the file: the bar says it, as '
        'before', (t) async {
      final s = await _open(t);
      s.failCheck =
          const PostingFailure('Could not reach the server.', unanswered: true);
      await _tap(t, 'posting-import');
      expect(find.text('Could not reach the server.'), findsOneWidget);
      expect(_key('posting-sheet-refused'), findsNothing);
    });
  });

  for (final size in _phones) {
    final w = '${size.width.toInt()} x ${size.height.toInt()}';
    group('on a phone $w', () {
      void inside(WidgetTester t, String k) {
        final r = t.getRect(_key(k));
        expect(r.left >= 0 && r.right <= size.width, isTrue, reason: '$k $r');
        expect(r.top >= 0 && r.bottom <= size.height, isTrue, reason: '$k $r');
      }

      testWidgets('the window fills the screen, the accounts come first and '
          'Import stays in reach', (t) async {
        await _check(t, size: size);
        expect(t.takeException(), isNull);
        final window = t.getRect(find
            .descendant(of: find.byType(Dialog), matching: find.byType(Material))
            .first);
        expect(window, Offset.zero & size);
        inside(t, 'posting-check-accounts');
        inside(t, 'posting-preview-import');
        expect(t.getSize(_key('posting-preview-import')).width,
            greaterThan(size.width * .6));
        for (final k in ['posting-preview-import',
            'posting-account-demo travels',
            'posting-account-later-demo travels',
            'posting-account-change-sample tours']) {
          expect(t.getSize(_key(k)).height, greaterThanOrEqualTo(44),
              reason: k);
        }
      });

      testWidgets('each row is a block: the name, the hotel, the stay with its '
          'nights, the account, and what is wrong', (t) async {
        await _check(t, size: size);
        await _to(t, 2);
        expect(_row(t, 2), [
          'Traveller One', 'Row 2', 'Sample Tower Makkah',
          '10 Jan 2027 › 14 Jan 2027 · 4 nights', '› Test Tours One',
        ]);
        await _to(t, 6);
        expect(_row(t, 6).last, 'Check-out is before check-in.');
        // Nothing runs over, and no line is cut.
        for (final p in t.renderObjectList<RenderParagraph>(find.descendant(
            of: _key('posting-check-list'), matching: find.byType(RichText)))) {
          expect(p.didExceedMaxLines, isFalse);
        }
        expect(t.takeException(), isNull);
        inside(t, 'posting-preview-import');
        await t.tap(find.byTooltip('Back'));
        await t.pumpAndSettle();
        expect(_key('posting-check-window'), findsNothing);
      });

      testWidgets('a refused sheet is read whole', (t) async {
        await _open(t,
            size: size,
            server: FakeImportServer()
              ..refuse = 'The heading row has no column for: Hotel. Start from '
                  'the template.');
        await _tap(t, 'posting-import');
        inside(t, 'posting-sheet-refused-why');
        inside(t, 'posting-sheet-refused-template');
        expect(t.takeException(), isNull);
      });
    });
  }
}
