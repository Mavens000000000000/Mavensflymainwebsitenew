// The CEO's Full detail import on screen (owner, 22 Dec: one sheet with
// every working in it, few clicks, and only the agent and the vendor
// account chosen by hand).
//
// Every name, passport and account is made up.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';

import 'support/excel_workbook.dart';
import 'support/fake_full_import_server.dart';
import 'support/full_import_page.dart';

/// The browser's downloads.
class _Downloads extends FileHandOver {
  _Downloads({this.phone = false});

  /// An iPhone: a file can only be had from a tap of its own.
  final bool phone;
  final files = <String, Uint8List>{};
  @override
  bool get needsFreshTap => phone;
  @override
  bool get isHomeScreenApp => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      files[name] = bytes;
}

final _december =
    fullDetailWorkbook(hotels: designHotels(), visas: designVisas());

/// Twenty hotels and nothing to ask about.
Uint8List _clean([int rows = 20]) => fullDetailWorkbook(hotels: [
      for (var i = 1; i <= rows; i++) hotelLine(i, 'Guest $i'),
    ]);

/// The rows of a tab as they stand on the page, from the top.
List<int> _rowsOf(WidgetTester t, String tab) => [
      for (final e in find
          .byWidgetPredicate((w) => switch (w.key) {
                ValueKey<String>(:final value) =>
                  value.startsWith('full-import-row-$tab-'),
                _ => false,
              })
          .evaluate())
        int.parse((e.widget.key! as ValueKey<String>).value.split('-').last),
    ];

/// Whether a button can be pressed.
bool _live(WidgetTester t, Finder f) =>
    t.widget<ButtonStyleButton>(f).onPressed != null;

/// What is written on a button.
String _label(WidgetTester t, Finder f) => t
    .widget<Text>(find.descendant(of: f, matching: find.byType(Text)))
    .data!;

/// These guests, each with a hotel booking that is ready.
Uint8List _guests(List<String> names) => fullDetailWorkbook(hotels: [
      for (final (i, n) in names.indexed) hotelLine(i + 1, n),
    ], examples: false);

/// The booking of [guest] in [line] of a sheet of the team.
FakeTwin _twin(String id, int line, String guest,
        {String invoice = '',
        String source = 'hotel-dec.xlsx',
        List<(String, String)> adds = const [('Room type', 'Double')]}) =>
    (id: id, line: line, source: source, invoice: invoice, adds: adds,
        what: '$guest, Sample Tower Makkah, 10 Jan 2027');

void main() {
  group('the button in the Posting Center', () {
    Future<FullImportCenter> open(WidgetTester t,
        {required bool ceo,
        Size size = kFullLaptop,
        FakeFullImportServer? server}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final center = FullImportCenter(ceo: ceo);
      await t.pumpWidget(
          fullImportCenter(center, server: server, file: _december));
      await t.pumpAndSettle();
      return center;
    }

    final button = find.byKey(const ValueKey('posting-full-import'));

    testWidgets('nobody but the CEO has it; the others keep what they had',
        (t) async {
      for (final size in const [kFullLaptop, kFullPhone, kFullSmallPhone]) {
        await open(t, ceo: false, size: size);
        expect(button, findsNothing);
        expect(find.byKey(const ValueKey('posting-import')), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the CEO has it beside the import, on every width', (t) async {
      for (final size in const [kFullLaptop, kFullPhone, kFullSmallPhone]) {
        await open(t, ceo: true, size: size);
        expect(button, findsOneWidget);
        expect(find.byKey(const ValueKey('posting-import')), findsOneWidget);
        expect(find.text('Full detail import — all services (CEO)'),
            findsOneWidget);
        final box = t.getRect(button);
        expect(box.height, greaterThanOrEqualTo(44));
        expect(box.right, lessThanOrEqualTo(size.width));
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('what it posts shows in the list, and the result opens the '
        'service', (t) async {
      final server = FakeFullImportServer();
      final center = await open(t, ceo: true, server: server);
      expect(center.asked, ['visa']);
      Future<void> tap(String k) async {
        await t.ensureVisible(find.byKey(ValueKey(k)));
        await t.pumpAndSettle();
        await t.tap(find.byKey(ValueKey(k)));
        await t.pumpAndSettle();
      }

      await tap('posting-full-import');
      await tap('full-import-choose');
      await tap('full-import-post');
      await tap('full-import-yes');
      expect(server.calls, ['check', 'post']);
      // The list behind was read again as soon as the rows were posted.
      expect(center.asked, ['visa', 'visa']);
      await tap('full-import-open-hotel');
      expect(find.byKey(const ValueKey('full-import-page')), findsNothing);
      expect(center.asked.last, 'hotel');
      bool chosen(String k) =>
          (t.widget(find.byKey(ValueKey(k), skipOffstage: false)) as dynamic)
              .selected as bool;
      expect(chosen('posting-service-hotel'), isTrue);
      expect(chosen('posting-view-posted'), isTrue);
      expect(t.takeException(), isNull);
    });
  });

  group('few clicks', () {
    testWidgets('a clean file with known names: two presses after choosing it',
        (t) async {
      for (final size in const [kFullLaptop, kFullPhone]) {
        final p = FullImportPage(t);
        await p.open(size: size);
        await p.choose(_clean());
        // Nothing is written for the check.
        expect(p.server.calls, ['check']);
        await p.tap('full-import-post');
        expect(p.server.calls, ['check']);
        await p.tap('full-import-yes');
        expect(p.presses, 2);
        expect(p.server.calls, ['check', 'post']);
        expect(p.has('full-import-result'), isTrue);
        expect(p.words, contains('1 invoice · 20 bills · 20 rows posted'));
        await p.close();
      }
    });

    testWidgets('a name nobody knows costs two more, once: the next file '
        'knows it', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.pick('full-import-agent-demo travels', 'AG9');
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.presses, 4);
      expect(p.server.calls, ['check', 'check', 'post']);
      expect(p.words, contains('4 invoices · 40 bills · 40 rows posted'));
    });

    testWidgets('the press carries what was on the page', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      final seen = p.server.body['digest'];
      await p.tap('full-import-post');
      expect(p.words, contains('Import and post 28 rows?'));
      expect(p.words, contains('Raise 2 invoices for PKR 3,219,240 and 28 '
          'vendor bills for PKR 2,671,200, dated today, SAR at Daily ROE 77?'));
      expect(p.words,
          contains('Left out: 1 with an error, 1 already posted, 12 without an account.'));
      await p.tap('full-import-yes');
      expect(seen, '');
      expect(p.server.body['mode'], 'post');
      expect(p.server.body['digest'], isNotEmpty);
      expect(p.server.body['agents'], isEmpty);
    });

    testWidgets('No in the question posts nothing and keeps the page',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.tap('full-import-post');
      await t.tap(find.text('No, go back'));
      await t.pumpAndSettle();
      expect(p.server.calls, ['check']);
      expect(p.has('full-import-check'), isTrue);
    });
  });

  group('what the check says', () {
    testWidgets('the file, the accounts and the money, to the rupee', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      expect(p.words, contains('Read: Hotel (12 rows), Visa (30 rows)'));
      expect(p.words,
          contains('Skipped: Ticket, Transport, Umrah & Hajj, Tour (example row only)'));
      expect(p.words, contains('1 account to choose'));
      expect(p.words, contains('Test Tours One · AG-0007'));
      expect(p.words, contains('Hotel Desk, 22 Dec'));
      expect(p.words, contains('The 28 rows that will post'));
      for (final sum in const [
        'PKR 2,319,240\nSAR 30,120 at 77', 'PKR 1,971,200\nSAR 25,600 at 77',
        'PKR 900,000', 'PKR 700,000', 'PKR 3,219,240', 'PKR 2,671,200', //
      ]) {
        expect(p.words, contains(sum));
      }
      expect(p.words, contains('2 invoices · 28 vendor bills'));
      expect(p.words, contains('Left out: 14 rows (1 with an error, 1 already '
          'posted, 12 without an account)'));
      expect(p.words, contains('Import and post 28 ready'));
      expect(p.words, contains(
          'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520'));
      expect(p.words, contains(
          'Cost: SAR 400 × 2 rooms × 4 nights = SAR 3,200 at 77 = PKR 246,400'));
    });

    testWidgets('the rows with something to do come first, then the sheet\'s '
        'own order; the rest on demand', (t) async {
      final p = FullImportPage(t);
      await p.open(size: const Size(1280, 4000));
      await p.choose(_december);
      // Five has no exchange rate; Four and Twelve no account.
      expect(_rowsOf(t, 'Hotel'), [6, 5, 13, 2, 3, 4, 7, 9]);
      expect(p.words, contains('Show 4 more rows: 3 ready, 1 already posted'));
      // The visas stand folded, with their numbers.
      expect(_rowsOf(t, 'Visa'), isEmpty);
      expect(p.words, contains('10 ACCOUNT MISSING'));
      expect(p.words, contains('20 READY'));
      await p.tap('full-import-more-Hotel');
      expect(_rowsOf(t, 'Hotel'), [6, 5, 13, 2, 3, 4, 7, 9, 10, 11, 12, 8]);
      await p.tap('full-import-open-Visa');
      expect(_rowsOf(t, 'Visa'), hasLength(8));
      await p.tap('full-import-open-Hotel');
      expect(_rowsOf(t, 'Hotel'), isEmpty);
    });

    testWidgets('every kind of row has its name and its reason', (t) async {
      final p = FullImportPage(t);
      p.server.stored['Guest Aside'] = (state: 'rejected', invoice: '',
          by: 'Hotel Desk', account: '', day: '20 Dec');
      await p.open(size: const Size(1280, 4000));
      await p.choose(fullDetailWorkbook(hotels: [
        hotelLine(1, 'Guest Ready'),
        hotelLine(8, 'Guest Wrong', rate: ''),
        hotelLine(2, 'Guest Waiting', rooms: '0'),
        hotelLine(3, 'Guest Held', roe: '78'),
        hotelLine(4, 'Guest Unknown', agent: 'Nobody Travels'),
        hotelLine(5, 'Guest Aside'),
        hotelLine(6, 'Traveller Seven'),
        hotelLine(7, 'Guest Twice'),
        hotelLine(7, 'Guest Twice'),
      ]));
      final words = p.words;
      for (final (label, why) in const [
        ('READY', 'The 2 rows that will post'),
        ('ERROR', 'Selling rate is missing.'),
        ('HELD BACK', 'Rooms not stated — needed to price per room per night'),
        ('HELD BACK', "Say why the rate was changed: SAR 78, today's Daily ROE is 77."),
        ('ACCOUNT MISSING', 'No agent account is chosen for "Nobody Travels".'),
        ('SET ASIDE', 'Set aside on 20 Dec by Hotel Desk.'),
        ('ALREADY POSTED', 'MF-INV-20261222-0003'),
        ('TWICE IN THE FILE', 'This row is in the file twice.'),
      ]) {
        expect(words, contains(label));
        expect(words, contains(why));
      }
      expect(words, contains('Left out: 7 rows (1 with an error, 2 held back, '
          '1 already posted, 1 without an account, 1 set aside earlier, 1 in '
          'the file twice)'));
      // Without its rooms a stay has a rate and no sum yet.
      expect(words, contains('SAR 470 per room per night at 77\n'
          'Cost: SAR 400 per room per night at 77'));
      expect(words, isNot(contains('0 rooms')));
    });

    testWidgets('columns not read, hidden tabs and strange tabs are named',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      Uint8List book(List<String> headings) => buildXlsxBook([
            XlsxSheet(name: 'Hotel', headers: headings, rows: [
              [
                ...hotelLine(1, 'Guest 1'),
                if (headings.length > hotelHeadings.length) '99',
              ],
            ]),
            const XlsxSheet(name: 'Rough work', headers: ['A'], rows: [['1']]),
          ]);
      await p.choose(book([...hotelHeadings, 'Rate']));
      expect(p.words, contains('One column was not read'));
      expect(p.words, contains('Hotel: column "Rate" was not read.\n'),
          reason: 'the selling rate has a column of its own there');
      expect(p.words, contains('Skipped: Rough work (its name is no service)'));
      await p.choose(book([
        for (final h in hotelHeadings) h == 'Selling rate' ? 'Rate' : h,
      ]));
      expect(p.words, contains(
          'Hotel: column "Rate" was not read. Did you mean "Selling rate"?'));
    });

    testWidgets('260 rows for one account: the page says first that they make '
        'two invoices', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_clean(260));
      expect(p.words, contains('2 invoices · 260 vendor bills'));
      expect(p.words, contains('Too many rows for one invoice, so they are '
          'split: Hotel for Test Tours One, 260 rows.'));
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('2 invoices · 260 bills · 260 rows posted'));
      expect(p.words, contains('Hotel · Test Tours One · 200 rows'));
      expect(p.words, contains('Hotel · Test Tours One · 60 rows'));
      // One account, one invoice: nothing is said.
      await p.choose(_clean());
      expect(p.has('full-import-split'), isFalse);
    });

    testWidgets('rows priced at the total on the sheet are counted, also when '
        'they are folded away', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(fullDetailWorkbook(hotels: [
        for (var i = 1; i <= 20; i++)
          hotelLine(i, 'Guest $i', total: i > 17 ? '3800' : ''),
      ]));
      expect(p.words, contains(
          '3 rows are priced at the total on the sheet, not at the working.'));
      expect(p.words,
          contains('Show 12 more rows: 12 ready (3 with a note)'));
      expect(p.words, isNot(contains("Priced at the sheet's total")));
      await p.tap('full-import-strict-Hotel');
      expect(p.has('full-import-amber-Hotel'), isFalse);
    });

    testWidgets('rows a filter hides in the file are read, and said', (t) async {
      final p = FullImportPage(t);
      await p.open();
      final file = _clean(20);
      await p.choose(hideRows(file, {3, 19}));
      expect(p.words, contains('Import and post 20 ready'));
      expect(p.words, contains(
          '2 rows are hidden in the file, by a filter for example, and read '
          'all the same.'));
      expect('Hidden in the file'.allMatches(p.words), hasLength(1));
      expect(p.words, contains('12 ready (1 with a note)'));
      await p.choose(file);
      expect(p.has('full-import-amber-Hotel'), isFalse);
    });

    testWidgets('no profit is printed on any page of it', (t) async {
      final p = FullImportPage(t);
      Future<void> look() async {
        expect(p.words.toLowerCase(),
            allOf(isNot(contains('profit')), isNot(contains('margin'))));
      }

      await p.open(size: const Size(1280, 6000));
      await look();
      await p.choose(_december);
      await p.tap('full-import-open-Visa');
      await look();
      await p.tap('full-import-post');
      await look();
      await p.tap('full-import-yes');
      await look();
    });
  });

  group('a row that may be a booking which is there already', () {
    const asks = 'Looks like the booking of row 4 of hotel-dec.xlsx (Guest '
        'Two, Sample Tower Makkah, 10 Jan 2027). Fill it in, or a new one?';
    const three = ['Guest One', 'Guest Two', 'Guest Three'];

    Future<FullImportPage> asked(WidgetTester t, List<FakeTwin> two,
        {Size size = const Size(1280, 2000)}) async {
      final p = FullImportPage(t);
      p.server.twins['Guest Two'] = two;
      await p.open(size: size);
      await p.choose(_guests(three));
      return p;
    }

    testWidgets('waits for one of two answers, and nothing else waits for it',
        (t) async {
      final p = await asked(t, [_twin('st2', 4, 'Guest Two')]);
      expect(asks.allMatches(p.words), hasLength(1), reason: 'said once');
      expect(p.words, contains('It would get: Room type Double.'));
      expect(p.words, contains('1 row may be a booking that is there already'));
      expect(_label(t, p.key('full-import-same-Hotel-3')), 'Fill it in');
      expect(_label(t, p.key('full-import-new-Hotel-3')), 'It is a new one');
      expect(p.has('full-import-unsay-Hotel-3'), isFalse);
      expect(_rowsOf(t, 'Hotel'), [3, 2, 4], reason: 'it stands first');
      expect(p.words, contains('Left out: 1 row (1 to be answered)'));
      expect(p.words, contains('Import and post 2 ready'));

      await p.tap('full-import-post');
      expect(p.words, contains('Left out: 1 to be answered.'));
      await p.tap('full-import-yes');
      expect(p.server.body, isNot(contains('answers')));
      expect(p.words, contains('1 invoice · 2 bills · 2 rows posted'));
      expect(p.words, contains('Left out: 1 row'));
      expect(p.words, contains(asks));
      expect(p.words, contains('It waits for your answer. Choose the same '
          'file again and say what it is; nothing is posted twice.'));

      // So it is: the others are posted, and it asks again.
      await p.choose(_guests(three));
      expect(p.words, contains('Nothing is ready to post'));
      expect(p.words, contains('Left out: 3 rows (1 to be answered, 2 already '
          'posted)'));
      await p.tap('full-import-new-Hotel-3');
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('1 invoice · 1 bill · 1 row posted'));
      expect(p.words, isNot(contains('your answer')));
    });

    testWidgets('"Fill it in" completes that booking; one press takes it back',
        (t) async {
      final p = await asked(t, [_twin('st2', 4, 'Guest Two')]);
      await p.tap('full-import-same-Hotel-3');
      // By its id: another row may be the better guess by then.
      expect(p.server.body['answers'], {
        'Hotel': {'3': 'st2'},
      });
      expect(p.words, isNot(contains('Fill it in')));
      expect(p.words,
          contains('Completes a row imported on 22 Dec by Hotel Desk.'));
      expect(p.has('full-import-asked-Hotel'), isFalse);
      expect(_rowsOf(t, 'Hotel'), [3, 2, 4], reason: 'it stays where it was');
      expect(p.words, contains('Import and post 3 ready'));

      expect(_label(t, p.key('full-import-unsay-Hotel-3')), 'Change');
      await p.tap('full-import-unsay-Hotel-3');
      expect(p.server.body, isNot(contains('answers')));
      expect(p.words, contains(asks));
      expect(p.words, contains('Import and post 2 ready'));
    });

    testWidgets('"It is a new one" takes it as a booking of its own, and the '
        'press sends what the check had', (t) async {
      final p = await asked(t, [_twin('st2', 4, 'Guest Two')]);
      await p.tap('full-import-new-Hotel-3');
      expect(p.words, contains('A new one.'));
      expect(p.words, isNot(contains('Looks like')));
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.server.body['mode'], 'post');
      expect(p.server.body['answers'], {
        'Hotel': {'3': 'new'},
      });
      expect(p.words, contains('1 invoice · 3 bills · 3 rows posted'));
    });

    testWidgets('one that is posted already: "The same one" leaves it out',
        (t) async {
      final p = await asked(t, [
        _twin('st2', 4, 'Guest Two',
            invoice: 'MF-INV-20261222-0003', adds: const []),
      ]);
      expect(_label(t, p.key('full-import-same-Hotel-3')), 'The same one');
      expect(p.words, isNot(contains('would get')));
      expect(p.words, contains('10 Jan 2027), posted on\n'
          'MF-INV-20261222-0003. The same one, or a new one?'),
          reason: 'the number stands in one piece, however narrow it is');
      await p.tap('full-import-same-Hotel-3');
      expect(p.words, contains('The same as row 4 of hotel-dec.xlsx.'));
      expect(p.words, contains('Already imported and posted'));
      expect(p.words, contains('Left out: 1 row (1 already posted)'));
      expect(p.words, contains('Import and post 2 ready'));
    });

    testWidgets('twice in this file, only a person can say it: "The same one" '
        'takes it once', (t) async {
      final p = await asked(t, [
        _twin('r2', 2, 'Guest One', source: 'full-detail-dec.xlsx',
            adds: const []),
      ]);
      await p.tap('full-import-same-Hotel-3');
      expect(p.words, contains('This row is in the file twice.'));
      expect(p.words, contains('Import and post 2 ready'));
      await p.tap('full-import-unsay-Hotel-3');
      await p.tap('full-import-new-Hotel-3');
      expect(p.words, contains('Import and post 3 ready'));
    });

    testWidgets('several may be it: a button for each, with its sheet where '
        'they come from two', (t) async {
      final p = await asked(t, [
        _twin('st2', 4, 'Guest Two'),
        _twin('st9', 9, 'Guest Two', adds: const []),
      ]);
      expect(_label(t, p.key('full-import-same-Hotel-3')), 'Row 4');
      expect(_label(t, p.key('full-import-same-Hotel-3-st9')), 'Row 9');
      expect(_label(t, p.key('full-import-new-Hotel-3')), 'It is a new one');
      expect(p.words, contains('Row 4 would get: Room type Double.'));
      expect(p.words, isNot(contains('Row 9 would get')));
      await p.tap('full-import-same-Hotel-3-st9');
      expect(p.server.body['answers'], {
        'Hotel': {'3': 'st9'},
      });
      // Which one it was, too: both came in on one day, from one desk.
      expect(p.words, contains('The same as row 9 of hotel-dec.xlsx.'));
      expect(p.words, contains('Completes a row imported'));

      p.server.twins['Guest Two'] = [
        _twin('st2', 4, 'Guest Two'),
        _twin('st9', 9, 'Guest Two', source: 'hotel-old.xlsx'),
      ];
      await p.tap('full-import-unsay-Hotel-3');
      expect(_label(t, p.key('full-import-same-Hotel-3')),
          'Row 4 of hotel-dec.xlsx');
      expect(_label(t, p.key('full-import-same-Hotel-3-st9')),
          'Row 9 of hotel-old.xlsx');
      expect(p.words,
          contains('Row 9 of hotel-old.xlsx would get: Room type Double.'));
    });

    testWidgets('one booking said of two rows: the second is in the file '
        'twice, and what was said can still be changed', (t) async {
      final p = FullImportPage(t);
      for (final n in ['Guest Two', 'Guest Three']) {
        p.server.twins[n] = [
          _twin('st4', 4, 'Guest Two'), _twin('st9', 9, 'Guest Two'), //
        ];
      }
      await p.open(size: const Size(1280, 2000));
      await p.choose(_guests(three));
      await p.tap('full-import-same-Hotel-3');
      await p.tap('full-import-same-Hotel-4');
      // The server asks nothing about that one any more.
      expect(p.words, contains('This row is in the file twice.'));
      expect(p.words, contains('The same as row 4 of hotel-dec.xlsx.'));
      expect(p.words, contains('Import and post 2 ready'));
      expect(_rowsOf(t, 'Hotel'), [3, 4, 2], reason: 'they stay where they are');
      expect(_label(t, p.key('full-import-unsay-Hotel-4')), 'Change');
      await p.tap('full-import-unsay-Hotel-4');
      expect(p.words, contains('1 row may be a booking that is there already'));
      await p.tap('full-import-same-Hotel-4-st9');
      expect(p.server.body['answers'], {
        'Hotel': {'3': 'st4', '4': 'st9'},
      });
      expect(p.words, contains('Import and post 3 ready'));
    });

    for (final late in ['at the press', 'before the press']) {
      testWidgets('"It is a new one" is not said of a booking that came in '
          'since, $late: it is asked again, and both are named', (t) async {
        const again = 'You said it is a new one. Another booking came in '
            'since. Look again.';
        final p = await asked(t, [_twin('st2', 4, 'Guest Two')],
            size: const Size(1366, 650));
        await p.tap('full-import-new-Hotel-3');
        expect(p.words, contains('Import and post 3 ready'));
        p.server.twins['Guest Two'] = [
          _twin('st2', 4, 'Guest Two'), _twin('st5', 5, 'Guest Two'), //
        ];
        if (late == 'at the press') {
          await p.tap('full-import-post');
          await p.tap('full-import-yes');
          final said = t.getRect(p.key('full-import-problem'));
          expect([said.top > 0, said.bottom < 650], [true, true],
              reason: 'he sees it without a hand on the page: $said');
          expect(p.words, contains('Something changed since the check.'));
          expect(p.words, contains('Nothing was posted.'));
          expect(p.words, contains('You saw 3 rows'));
          expect(p.words, contains('Now it is 2 rows'));
        } else {
          await p.tap('full-import-strict-Hotel');
        }
        expect(p.has('full-import-result'), isFalse);
        expect(p.words, contains(again));
        expect(p.words, contains('row 5 of hotel-dec.xlsx'));
        expect(p.words, contains('Import and post 2 ready'));
        expect(p.server.body, isNot(contains('answers')));

        // Said of both of them it holds.
        await p.tap('full-import-new-Hotel-3');
        expect(p.words, isNot(contains(again)));
        await p.tap('full-import-post');
        await p.tap('full-import-yes');
        expect(p.words, contains('3 rows posted'));
      });
    }

    testWidgets('"that one" still means that one when another came in since',
        (t) async {
      final p = await asked(t, [_twin('st2', 4, 'Guest Two')]);
      await p.tap('full-import-same-Hotel-3');
      p.server.twins['Guest Two'] = [
        _twin('st5', 5, 'Guest Two'), _twin('st2', 4, 'Guest Two'), //
      ];
      await p.tap('full-import-strict-Hotel');
      expect(p.server.body['answers'], {
        'Hotel': {'3': 'st2'},
      });
      expect(p.has('full-import-asked-Hotel'), isFalse);
      expect(p.words, contains('Import and post 3 ready'));
    });

    testWidgets('one the server is sure of is asked about nowhere, and can '
        'be called a new one all the same', (t) async {
      final p = FullImportPage(t);
      p.server.saysWhich = true;
      await p.open(size: const Size(1280, 2000));
      await p.choose(_guests(['Guest One', 'Traveller Six']));
      const completes = 'Completes a row imported on 22 Dec by Hotel Desk';
      expect(p.words, contains(completes));
      expect(p.has('full-import-asked-Hotel'), isFalse);
      expect(p.has('full-import-unsay-Hotel-3'), isFalse);
      expect(p.words, contains('Import and post 2 ready'));
      await p.tap('full-import-new-Hotel-3');
      expect(p.server.body['answers'], {
        'Hotel': {'3': 'new'},
      });
      expect(p.words, isNot(contains(completes)));
      expect(p.words, contains('A new one.'));
      expect(_rowsOf(t, 'Hotel'), [2, 3], reason: 'it stays where it was');
      await p.tap('full-import-unsay-Hotel-3');
      expect(p.words, contains(completes));
      expect(p.server.body, isNot(contains('answers')));
    });

    testWidgets('a mistake on the row is said beside the question', (t) async {
      final p = FullImportPage(t);
      p.server.twins['Guest Two'] = [_twin('st2', 4, 'Guest Two')];
      await p.open(size: const Size(1280, 2000));
      await p.choose(fullDetailWorkbook(hotels: [
        hotelLine(1, 'Guest One'),
        hotelLine(2, 'Guest Two', rate: ''),
      ]));
      expect(p.words, contains('Selling rate is missing.'));
      expect(p.words, contains(asks));
      expect(p.words, contains('Left out: 1 row (1 with an error)'));
      await p.tap('full-import-same-Hotel-3');
      expect(p.words, contains('Selling rate is missing.'));
      expect(p.words, contains('The same as row 4 of hotel-dec.xlsx.'));
    });

    for (final size in const [Size(1366, 650), kFullPhone]) {
      testWidgets('answered, it stays where it was looked at, whatever comes '
          'and goes above it, ${size.width.toInt()} wide', (t) async {
        final p = FullImportPage(t);
        final names = [for (var i = 1; i <= 6; i++) 'Guest $i'];
        for (final (i, n) in names.indexed) {
          p.server.twins[n] = [_twin('st$i', i + 2, n)];
        }
        await p.open(size: size);
        await p.choose(fullDetailWorkbook(hotels: [
          for (final (i, n) in names.indexed) hotelLine(i + 1, n),
          // Something below them, so that the page can hold them still.
          for (var i = 7; i <= 18; i++) hotelLine(i, 'Guest $i', rate: ''),
        ]));
        await p.tap('full-import-more-Hotel');
        expect(p.words, contains('Nothing is ready to post yet'));
        double top(int line) =>
            t.getTopLeft(p.key('full-import-row-Hotel-$line')).dy;
        // From the last to the first: with the last answer the box above the
        // rows goes away, with the first one the totals come.
        for (final line in [7, 6, 5, 4, 3, 2]) {
          await p.reveal('full-import-same-Hotel-$line');
          // In the middle, where somebody looks at it, with its head in sight.
          final page =
              t.state<ScrollableState>(find.byType(Scrollable).first).position;
          page.jumpTo(page.pixels - size.height / 3);
          await t.pump();
          final at = top(line);
          // The answer comes after a while, or before the next picture.
          final out = line.isOdd ? Completer<void>() : null;
          p.server.hold = out;
          await t.tap(p.key('full-import-same-Hotel-$line'));
          await p.pumps(2);
          expect(top(line), moreOrLessEquals(at, epsilon: 1), reason: '$line');
          out?.complete();
          p.server.hold = null;
          await t.pumpAndSettle();
          expect(top(line), moreOrLessEquals(at, epsilon: 1), reason: '$line');
        }
        expect(p.words, contains('Import and post 6 ready'));
      });
    }

    for (final size in const [Size(1366, 650), kFullPhone]) {
      testWidgets('a long question whose head is out of sight: once answered '
          'the row is seen again, ${size.width.toInt()} wide', (t) async {
        final p = FullImportPage(t);
        p.server.twins['Guest Two'] = [
          for (final line in [4, 5, 9, 12]) _twin('st$line', line, 'Guest Two'),
        ];
        await p.open(size: size);
        await p.choose(fullDetailWorkbook(hotels: [
          for (final (i, n) in three.indexed) hotelLine(i + 1, n),
          for (var i = 4; i <= 18; i++) hotelLine(i, 'Guest $i', rate: ''),
        ]));
        await p.tap('full-import-more-Hotel');
        await p.reveal('full-import-new-Hotel-3');
        final body = find.byType(Scrollable).first;
        final page = t.state<ScrollableState>(body).position;
        final sky = t.getTopLeft(body).dy;
        double top() => t.getTopLeft(p.key('full-import-row-Hotel-3')).dy;
        // He reads down to the buttons.
        page.jumpTo(page.pixels +
            t.getTopLeft(p.key('full-import-new-Hotel-3')).dy - sky - 12);
        await t.pump();
        expect(top(), lessThan(sky - 100));
        await t.tap(p.key('full-import-new-Hotel-3'));
        await p.pumps(2);
        expect(top(), moreOrLessEquals(sky, epsilon: 1));
        await t.pumpAndSettle();
        expect(top(), moreOrLessEquals(sky, epsilon: 1));
        expect(t.getRect(p.key('full-import-unsay-Hotel-3')).bottom,
            lessThan(size.height));
      });
    }

    testWidgets('two answers one after the other count both, and show at once',
        (t) async {
      final p = FullImportPage(t);
      for (final n in ['Guest One', 'Guest Two']) {
        p.server.twins[n] = [_twin('of $n', 4, n)];
      }
      await p.open(size: const Size(1280, 2000));
      await p.choose(_guests(three));
      final first = p.server.hold = Completer<void>();
      await p.tap('full-import-new-Hotel-2', settle: false);
      expect(p.words, contains('A new one.'));
      expect(_live(t, p.key('full-import-post')), isFalse);
      final second = p.server.hold = Completer<void>();
      await p.tap('full-import-same-Hotel-3', settle: false);
      expect(p.words, contains('The same as row 4 of hotel-dec.xlsx.'));
      second.complete();
      p.server.hold = null;
      await p.pumps();
      first.complete();
      await t.pumpAndSettle();
      expect(p.server.body['answers'], {
        'Hotel': {'2': 'new', '3': 'of Guest Two'},
      });
      expect(p.words, contains('Import and post 3 ready'));
    });

    testWidgets('an answer that was not taken is asked for again, and said',
        (t) async {
      final p = await asked(t, [_twin('st2', 4, 'Guest Two')]);
      // Somebody deleted that row meanwhile, and another one may be it.
      p.server.twins['Guest Two'] = [_twin('st5', 5, 'Guest Two')];
      await p.tap('full-import-same-Hotel-3');
      expect(p.words, contains('Your answer was not taken.'));
      expect(p.words, contains('row 5 of hotel-dec.xlsx'));
      expect(p.words, contains('Import and post 2 ready'));
      await p.tap('full-import-same-Hotel-3');
      expect(p.server.body['answers'], {
        'Hotel': {'3': 'st5'},
      });
      expect(p.words, isNot(contains('Your answer was not taken.')));
      expect(p.words, contains('Import and post 3 ready'));
    });

    testWidgets('such rows stand first and are never folded away', (t) async {
      final p = FullImportPage(t);
      final names = [
        for (var i = 1; i <= 3; i++) 'Guest Ready $i',
        for (var i = 1; i <= 12; i++) 'Guest $i',
      ];
      for (final n in names.skip(3)) {
        p.server.twins[n] = [_twin('of $n', 4, n)];
      }
      await p.open(size: const Size(1280, 6000));
      await p.choose(fullDetailWorkbook(hotels: [
        for (final (i, n) in names.indexed) hotelLine(i + 1, n),
        hotelLine(16, 'Guest Wrong', rate: ''),
      ]));
      expect(p.words, contains('12 rows may be bookings that are there '
          'already'));
      expect(_rowsOf(t, 'Hotel'), [for (var line = 5; line <= 16; line++) line]);
      expect(p.words, contains('Show 4 more rows: 1 with an error, 3 ready'));
    });

    testWidgets('they are not stored without an answer: a file of such rows '
        'alone has nothing to import', (t) async {
      final p = FullImportPage(t);
      p.server.twins['Guest One'] = [_twin('st1', 4, 'Guest One')];
      p.server.twins['Guest Two'] = [_twin('st2', 5, 'Guest Two')];
      await p.open(size: const Size(1280, 2000));
      await p.choose(_guests(['Guest One', 'Guest Two']));
      expect(_live(t, p.key('full-import-only')), isFalse);
      expect(p.words, contains('Nothing is ready to post'));
      await p.tap('full-import-new-Hotel-2');
      await p.tap('full-import-only');
      expect(p.server.body['mode'], 'import');
      expect(p.server.body['answers'], {
        'Hotel': {'2': 'new'},
      });
      expect(p.words, contains('1 row imported, nothing posted'));
      expect(p.words, contains('Left out: 1 row'));
    });

    testWidgets('leaving asks first once something was answered, and no '
        'answer goes over to another file', (t) async {
      final p = await asked(t, [_twin('st2', 4, 'Guest Two')]);
      await p.tap('full-import-new-Hotel-3');
      await p.tap('full-import-back');
      expect(p.words, contains('Leave without importing?'));
      await t.tap(find.text('Stay'));
      await t.pumpAndSettle();
      await p.choose(_guests(three), name: 'january.xlsx');
      expect(p.server.body, isNot(contains('answers')));
      expect(p.words, contains(asks));
    });

    testWidgets('a check that did not come keeps the answer for the next',
        (t) async {
      final p = await asked(t, [_twin('st2', 4, 'Guest Two')]);
      p.server.refuse = 'Could not reach the server.';
      await p.tap('full-import-new-Hotel-3');
      expect(p.words, contains('Press Check again before you go on.'));
      expect(p.words, contains('A new one.'));
      p.server.refuse = null;
      await p.tap('full-import-again');
      expect(p.server.body['answers'], {
        'Hotel': {'3': 'new'},
      });
      expect(p.words, contains('Import and post 3 ready'));
    });

    testWidgets('a server that does not ask changes nothing', (t) async {
      final p = FullImportPage(t);
      await p.open(size: const Size(1280, 6000));
      await p.choose(_december);
      expect(p.words, contains('Completes a row imported on 22 Dec by Hotel '
          'Desk'));
      for (final part in ['asked', 'same', 'new', 'unsay']) {
        expect(
            find.byWidgetPredicate((w) => switch (w.key) {
                  ValueKey<String>(:final value) =>
                    value.startsWith('full-import-$part-'),
                  _ => false,
                }),
            findsNothing);
      }
      expect(p.server.body, isNot(contains('answers')));
    });

    testWidgets('nothing runs over on any screen, and a finger hits every '
        'button of a phone', (t) async {
      for (final (size, letters) in const [
        (Size(360, 640), 1.3), (Size(390, 844), 1.0), (Size(700, 900), 1.0),
        (Size(820, 1180), 1.3), (Size(1080, 800), 1.0), (Size(1366, 650), 1.0),
        (Size(1920, 1080), 1.3), //
      ]) {
        t.platformDispatcher.textScaleFactorTestValue = letters;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final p = FullImportPage(t);
        p.server.saysWhich = true;
        p.server.twins['Guest One'] = [
          _twin('st2', 4, 'Guest One', source: 'A long name of a sheet of the '
              'hotel desk for December 2026.xlsx', adds: const [
            ('Room type', 'Double'), ('Check-out', '14 Jan 2027'),
            ('Confirmation number', 'HCN00001'), //
          ]),
          _twin('st9', 1009, 'Guest One', invoice: 'MF-INV-20261222-0003'),
        ];
        p.server.twins['Guest Two'] = [_twin('st5', 5, 'Guest Two')];
        await p.open(size: size);
        await p.choose(_guests([...three, 'Traveller Six']));
        const buttons = [
          'full-import-same-Hotel-2', 'full-import-same-Hotel-2-st9',
          'full-import-new-Hotel-2', 'full-import-same-Hotel-3',
          'full-import-new-Hotel-3', 'full-import-new-Hotel-5', //
        ];
        for (final k in buttons) {
          await p.reveal(k);
          final box = t.getRect(p.key(k));
          expect(box.right, lessThanOrEqualTo(size.width), reason: k);
          if (size.width < 700) {
            expect(box.height, greaterThanOrEqualTo(44), reason: k);
          }
        }
        await p.tap('full-import-same-Hotel-2-st9');
        await p.tap('full-import-new-Hotel-3');
        await p.reveal('full-import-unsay-Hotel-2');
        if (size.width < 700) {
          expect(t.getSize(p.key('full-import-unsay-Hotel-2')).height,
              greaterThanOrEqualTo(44));
        }
        expect(t.takeException(), isNull, reason: '$size, letters $letters');
        await p.close();
      }
    });
  });

  group('the accounts', () {
    testWidgets('one choice serves every row of that name, on every tab',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.pick('full-import-agent-demo travels', 'AG9');
      expect(p.server.calls, ['check', 'check']);
      expect(p.server.body['agents'], {'demo travels': 'AG9'});
      expect(p.words, contains('Test Travels Two · AG-0009'));
      expect(p.words, contains('chosen now'));
      expect(p.words, contains('the only choice made by hand'));
      expect(p.words, contains('Import and post 40 ready'));
      // Two agents now, and all of it under them.
      expect(p.words, contains('All of it'));
      expect(p.words, contains('4 invoices · 40 vendor bills'));
    });

    testWidgets('a direct customer can be chosen for a name too', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.pick('full-import-agent-demo travels', 'CU1');
      expect(p.server.body['agents'], {'demo travels': 'CU1'});
      expect(p.words, contains('Test Customer One · CU-0001'));
    });

    testWidgets('No account leaves the rows out and asks no more', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      // Before anybody chose, nothing in the card is ticked, and Enter
      // over an empty search chooses nothing.
      await p.tap('full-import-agent-demo travels');
      expect(p.words, contains('For Demo Travels'));
      expect(
          find.descendant(
              of: p.key('picker-option-'),
              matching: find.byIcon(Icons.check_circle)),
          findsNothing);
      await t.showKeyboard(p.key('picker-search'));
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(p.server.calls, ['check']);
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      await p.pick('full-import-agent-demo travels', '');
      expect(p.server.body['agents'], {'demo travels': ''});
      expect(p.words, contains('left out'));
      expect(p.words, contains('No account: these rows stay out'));
      expect(p.words, isNot(contains('to choose')));
      expect(p.words, contains('Import and post 28 ready'));
    });

    testWidgets('a remembered account can be changed', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.pick('full-import-vendor-sample hotels group', 'VN9');
      expect(p.server.body['vendors'], {'sample hotels group': 'VN9'});
      expect(p.words, isNot(contains('Test Vendor One')));
    });

    testWidgets('Add new agent: the name is there, one Save, and it is chosen',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.tap('full-import-add-agent-demo travels');
      expect(t.widget<TextField>(p.key('add-party-name')).controller!.text,
          'Demo Travels');
      await p.tap('add-party-save');
      expect(p.server.added, [
        {'type': 'agent', 'name': 'Demo Travels', 'phone': '', 'city': ''},
      ]);
      expect(p.server.body['agents'], {'demo travels': 'P12'});
      expect(p.words, contains('Demo Travels · AG-0012'));
      expect(p.words, contains('Import and post 40 ready'));
      // Add, Save, Import and post, Yes.
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.presses, 4);
    });

    testWidgets('the new account can be a customer, or a vendor with its town',
        (t) async {
      final p = FullImportPage(t);
      p.server.memory.remove('sample hotels group');
      await p.open();
      await p.choose(_december);
      await p.tap('full-import-add-agent-demo travels');
      await t.tap(find.text('Customer'));
      await t.pumpAndSettle();
      expect(p.words, contains('Customer name *'));
      await p.tap('add-party-save');
      expect(p.server.added.last['type'], 'customer');
      // The way through the list of accounts leads to the same window.
      await p.pick('full-import-vendor-sample hotels group', '__add__');
      expect(p.words, contains('Add new vendor'));
      await t.enterText(p.key('add-party-phone'), '0300 0000000');
      await p.tap('add-party-save');
      expect(p.server.added.last, {
        'type': 'vendor', 'name': 'Sample Hotels Group',
        'phone': '0300 0000000', 'city': '', //
      });
      expect(p.server.body['vendors'], {'sample hotels group': 'P12'});
    });

    testWidgets('an account the server refuses keeps the window and says why',
        (t) async {
      final p = FullImportPage(t);
      p.server.refuseParty = 'An agent of this name is there already: AG-0044.';
      await p.open();
      await p.choose(_december);
      await p.tap('full-import-add-agent-demo travels');
      await p.tap('add-party-save');
      expect(p.has('full-import-add'), isTrue);
      expect(p.words, contains('AG-0044'));
      await t.enterText(p.key('add-party-name'), 'x');
      await p.tap('add-party-save');
      expect(p.words, contains('Write the name.'));
      expect(p.server.added, hasLength(1));
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(p.server.calls, ['check']);
    });

    testWidgets('while an account is being made its window stays', (t) async {
      final p = FullImportPage(t);
      p.server.holdParty = Completer<void>();
      await p.open();
      await p.choose(_december);
      await p.tap('full-import-add-agent-demo travels');
      await p.tap('add-party-save', settle: false);
      // A second press, a tap beside it, the browser's Back.
      expect(_live(t, p.key('add-party-save')), isFalse);
      await t.tapAt(const Offset(8, 400));
      await rootNavigatorKey.currentState!.maybePop();
      await p.pumps();
      expect(p.has('full-import-add'), isTrue);
      p.server.holdParty!.complete();
      await t.pumpAndSettle();
      expect(p.has('full-import-add'), isFalse);
      expect(p.server.added, hasLength(1));
      expect(p.words, contains('Demo Travels · AG-0012'));
    });

    testWidgets('rows that name nobody take one account for their tab',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(fullDetailWorkbook(hotels: [
        for (var i = 1; i <= 3; i++)
          hotelLine(i, 'Guest $i', agent: '', vendor: ''),
      ]));
      expect(p.words, contains('Without a name · 3 rows\nHotel tab'));
      expect(p.words, contains('2 accounts to choose'));
      await p.pick('full-import-tab-agent-Hotel', 'AG9');
      await p.pick('full-import-tab-vendor-Hotel', 'VN3');
      expect(p.server.body['tabAgent']['Hotel'], 'AG9');
      expect(p.server.body['tabVendor']['Hotel'], 'VN3');
      expect(p.words, contains('Import and post 3 ready'));
    });

    testWidgets('a long list shows what is to be chosen, the rest folded',
        (t) async {
      final p = FullImportPage(t);
      for (var i = 1; i <= 30; i++) {
        p.server.memory['known $i'] = ('AG7', 'CEO', '2026-12-20');
      }
      await p.open();
      await p.choose(fullDetailWorkbook(hotels: [
        for (var i = 1; i <= 30; i++) hotelLine(i, 'Guest $i', agent: 'Known $i'),
        hotelLine(31, 'Guest 31', agent: 'New One'),
      ]));
      expect(p.has('full-import-agent-new one'), isTrue);
      expect(p.has('full-import-agent-known 3'), isTrue);
      expect(p.has('full-import-agent-known 4'), isFalse);
      await p.tap('full-import-names-more');
      expect(p.has('full-import-agent-known 30'), isTrue);
      expect(p.has('full-import-names-more'), isFalse);
    });
  });

  group('how a tab is read', () {
    testWidgets('rates without a currency are asked about before anything '
        'can be stored', (t) async {
      final p = FullImportPage(t);
      await p.open(size: kFullPhone);
      await p.choose(fullDetailWorkbook(hotels: [
        for (var i = 1; i <= 5; i++) hotelLine(i, 'Guest $i', currency: ''),
      ]));
      expect(p.words, contains('Say first which currency the Hotel rates are in.'));
      expect(p.has('full-import-post'), isFalse);
      expect(_live(t, p.key('full-import-only')), isFalse);
      // The button leads to the question, which stands further down.
      await p.tap('full-import-to-question');
      final ask = p.key('full-import-currency-Hotel-SAR');
      expect(t.getRect(ask).bottom, lessThan(kFullPhone.height - 100));
      await p.tap('full-import-currency-Hotel-SAR');
      expect(p.server.body['settings']['Hotel']['currency'], 'SAR');
      expect(p.words, contains('SAR 470 × 2 rooms'));
      expect(p.words, contains('Import and post 5 ready'));
      expect(p.words, isNot(contains('Say first')));
    });

    testWidgets('the currency is an answer also when it is rupees', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(fullDetailWorkbook(hotels: [
        hotelLine(1, 'Guest 1', currency: ''),
      ]));
      expect(p.words, contains('PKR, they are rupees'));
      await p.tap('full-import-currency-Hotel-PKR');
      expect(p.server.body['settings']['Hotel']['currency'], 'PKR');
      expect(p.words, contains('PKR (chosen here)'));
      expect(_live(t, p.key('full-import-post')), isTrue);
    });

    testWidgets('the currency can be chosen for a tab at any time', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.tap('full-import-currency-Hotel');
      await t.tap(find.widgetWithText(PopupMenuItem<String>, 'SAR'));
      await t.pumpAndSettle();
      expect(p.server.body['settings']['Hotel']['currency'], 'SAR');
      expect(p.words, contains('SAR (chosen here)'));
    });

    testWidgets('a changed exchange rate is explained once for all its rows',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(fullDetailWorkbook(hotels: [
        for (var i = 1; i <= 4; i++) hotelLine(i, 'Guest $i', roe: '78'),
        hotelLine(5, 'Guest 5'),
      ]));
      expect(p.words, contains('Import and post 1 ready'));
      expect(p.words, contains("SAR 78 on 4 rows; today's Daily ROE is 77."));
      final box = p.key('full-import-reason-SAR|78');
      await p.reveal('full-import-reason-SAR|78');
      for (final text in const ['Ag', 'Agreed', 'Agreed with the agent']) {
        await t.enterText(box, text);
        await t.pump(const Duration(milliseconds: 200));
      }
      // Nothing can be posted while the page is behind what was typed.
      expect(_live(t, p.key('full-import-post')), isFalse);
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      // Once for the sentence, not once for a letter.
      expect(p.server.calls, ['check', 'check']);
      expect(p.server.body['roeReasons'], {'SAR|78': 'Agreed with the agent'});
      expect(t.widget<TextField>(box).controller!.text, 'Agreed with the agent');
      expect(p.words, contains('Import and post 5 ready'));
      await p.tap('full-import-post');
      expect(p.words, contains('SAR at 78 and Daily ROE 77'));
    });

    testWidgets('the two switches', (t) async {
      final p = FullImportPage(t);
      p.server.stored['Guest 2'] = (state: 'rejected', invoice: '',
          by: 'Hotel Desk', account: '', day: '20 Dec');
      await p.open();
      await p.choose(fullDetailWorkbook(hotels: [
        hotelLine(1, 'Guest 1', total: '3800'),
        hotelLine(2, 'Guest 2'),
        hotelLine(3, 'Guest 3'),
      ]));
      expect(p.words, contains(
          "Priced at the sheet's total SAR 3,800 (the working gives SAR 3,760)"));
      expect(p.words, contains('Import and post 2 ready'));
      await p.tap('full-import-aside-Hotel');
      expect(p.server.body['settings']['Hotel']['includeSetAside'], isTrue);
      expect(p.words, contains('Import and post 3 ready'));
      await p.tap('full-import-strict-Hotel');
      expect(p.server.body['settings']['Hotel'],
          {'currency': '', 'strictTotals': true, 'includeSetAside': true});
      expect(p.words, contains('Import and post 2 ready'));
      expect(p.words, contains('Selling total on the sheet is SAR 3,800, and '
          'the working gives SAR 3,760.'));
      await p.tap('full-import-strict-Hotel');
      expect(p.words, contains('Import and post 3 ready'));
    });

    testWidgets('on a phone they stand behind one button of the tab',
        (t) async {
      final p = FullImportPage(t);
      await p.open(size: kFullPhone);
      await p.choose(_december);
      expect(p.has('full-import-strict-Hotel'), isFalse);
      await p.tap('full-import-tune-Hotel');
      await p.tap('full-import-strict-Hotel');
      expect(p.server.body['settings']['Hotel']['strictTotals'], isTrue);
      expect(p.has('full-import-currency-Hotel'), isTrue);
    });
  });

  group('slow, refused, changed, broken', () {
    testWidgets('while the answer is out the page says so and nothing can '
        'be pressed', (t) async {
      final p = FullImportPage(t);
      p.server.hold = Completer<void>();
      await p.open();
      await p.choose(_december, settle: false);
      expect(p.words, contains('Checking full-detail-dec.xlsx…'));
      expect(p.has('full-import-post'), isFalse);
      p.server.hold!.complete();
      p.server.hold = Completer<void>();
      await t.pumpAndSettle();
      expect(_live(t, p.key('full-import-post')), isTrue);
      // Again, over a page that is there already.
      await p.tap('full-import-strict-Hotel', settle: false);
      expect(p.words, contains('Checking…'));
      expect(_live(t, p.key('full-import-post')), isFalse);
      expect(_live(t, p.key('full-import-only')), isFalse);
      expect(p.words, contains('The 28 rows that will post'));
      p.server.hold!.complete();
      p.server.hold = null;
      await t.pumpAndSettle();
      expect(_live(t, p.key('full-import-post')), isTrue);
    });

    testWidgets('two choices in a row: the last answer counts, whenever the '
        'first arrives', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      final first = p.server.hold = Completer<void>();
      await p.tap('full-import-strict-Hotel', settle: false);
      final second = p.server.hold = Completer<void>();
      await p.tap('full-import-strict-Hotel', settle: false);
      second.complete();
      await p.pumps();
      expect(p.words, contains('Import and post 28 ready'));
      first.complete();
      await t.pumpAndSettle();
      expect(p.words, contains('Import and post 28 ready'));
      expect(_live(t, p.key('full-import-post')), isTrue);
      expect(p.server.body['settings']['Hotel']['strictTotals'], isFalse);
    });

    testWidgets('a CSV is told what to do instead, and nothing is sent',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(Uint8List.fromList('Guest name,Hotel\nA,B\n'.codeUnits),
          name: 'hotels.csv');
      expect(p.words, contains('A CSV file holds one list only'));
      expect(p.words, contains('Excel Workbook (.xlsx)'));
      expect(p.server.calls, isEmpty);
      // The next file takes the line away.
      await p.choose(_december);
      expect(p.has('full-import-problem'), isFalse);
      expect(p.has('full-import-check'), isTrue);
    });

    testWidgets('a file the server refuses, and trying it again', (t) async {
      final p = FullImportPage(t);
      p.server.refuse = 'This file has 6,000 rows. 2,000 at a time.';
      await p.open();
      await p.choose(_december);
      expect(p.words, contains('This file has 6,000 rows. 2,000 at a time.'));
      expect(p.has('full-import-post'), isFalse);
      p.server.refuse = null;
      await p.tap('full-import-again');
      expect(p.has('full-import-problem'), isFalse);
      expect(p.words, contains('Import and post 28 ready'));
    });

    testWidgets('a check that fails later leaves nothing to press but '
        '"Check again"', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.server.refuse = 'Could not reach the server.';
      await p.pick('full-import-agent-demo travels', 'AG9');
      expect(p.words, contains('Could not reach the server.'));
      expect(p.words, contains('Press Check again before you go on.'));
      expect(_live(t, p.key('full-import-post')), isFalse);
      expect(_live(t, p.key('full-import-only')), isFalse);
      p.server.refuse = null;
      await p.tap('full-import-again');
      // The choice made before was not lost.
      expect(p.words, contains('Import and post 40 ready'));
    });

    testWidgets('something changed since the check: both sums, nothing '
        'posted, and one more press', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.server.daily['SAR'] = 78;
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('Something changed since the check. Look again.'));
      expect(p.words, contains('Nothing was posted.'));
      expect(p.words, contains(
          'You saw 28 rows, selling PKR 3,219,240, cost PKR 2,671,200.'));
      expect(p.words, contains(
          'Now it is 28 rows, selling PKR 3,249,360, cost PKR 2,696,800.'));
      expect(p.stored, 0);
      // The page already shows the new state: the same two presses post it.
      await p.tap('full-import-post');
      expect(p.words, contains('PKR 3,249,360'));
      expect(p.words, contains('SAR at Daily ROE 78'));
      await p.tap('full-import-yes');
      expect(p.has('full-import-result'), isTrue);
      expect(p.server.calls, ['check', 'post', 'post']);
    });

    testWidgets('no answer to a press: check first, and nothing is posted '
        'twice', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.server.loseAnswer = true;
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('No answer came. Some rows may have been posted.'));
      expect(_live(t, p.key('full-import-post')), isFalse);
      expect(_live(t, p.key('full-import-only')), isFalse);
      // The list behind is read again: it may have been done.
      expect(p.stored, 1);
      p.server.loseAnswer = false;
      await p.tap('full-import-again');
      expect(p.words, contains('Nothing is ready to post'));
      expect(p.words, contains('29 already posted'));
      expect(_live(t, p.key('full-import-post')), isFalse);
      expect(p.server.calls, ['check', 'post', 'check']);
    });

    testWidgets('a server that breaks off counts as no answer', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.server.breakRun = true;
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('Some rows may have been posted.'));
      p.server.breakRun = false;
      await p.tap('full-import-again');
      expect(p.words, contains('Import and post 28 ready'));
    });

    testWidgets('one that stopped before it posted says so in the server\'s '
        'words, and the same file goes on from there', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.server.stopRun = true;
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('The import stopped halfway, and nothing was '
          'posted. Import the same file again: no row comes in twice.'));
      expect(p.words, isNot(contains('may have been posted')));
      expect(_live(t, p.key('full-import-post')), isFalse,
          reason: 'the rows are stored by now, so it is checked again first');
      expect(p.stored, 1, reason: 'the list behind is read again');
      p.server.stopRun = false;
      await p.tap('full-import-again');
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('28 rows posted'));
    });

    testWidgets('one service that could not post is named; the other stands',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.server.fails['visa'] = 'December 2026 is closed.';
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('1 invoice · 8 bills · 8 rows posted'));
      expect(p.words, contains('Not posted: Visa for Test Tours One, 20 rows'));
      expect(p.words, contains('December 2026 is closed.'));
      expect(p.has('full-import-open-visa'), isFalse);
      // The same file again finishes it.
      p.server.fails.clear();
      await p.choose(_december);
      expect(p.words, contains('Import and post 20 ready'));
    });
  });

  group('after the press', () {
    testWidgets('Import only stores and posts nothing, without a question',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.tap('full-import-only');
      expect(p.presses, 1);
      expect(p.server.calls, ['check', 'import']);
      expect(p.words, contains('40 rows imported, nothing posted'));
      expect(p.words, contains('Nothing was posted. The rows wait with their '
          'prices in the Unposted entries of each service.'));
      expect(p.has('full-import-invoices'), isFalse);
      expect(p.stored, 1);
      await p.tap('full-import-open-hotel');
      expect(p.opened, (service: 'hotel', view: 'unposted'));
    });

    testWidgets('the numbers, what was left out, and the way to the list',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      expect(p.words, contains('2 invoices · 28 bills · 28 rows posted'));
      expect(p.words, contains('Import B20261222081500K7QD'));
      expect(p.words, contains('1 waiting row completed'));
      expect(p.words, contains('MF-INV-20261222-0011'));
      expect(p.words, contains('8 vendor bills PKR 1,971,200'));
      expect(p.words, contains('Left out: 14 rows'));
      expect(p.words, contains('Traveller Five  Hotel, row 6'));
      await p.tap('full-import-left-more');
      expect(p.words, contains('Test Visitor 30  Visa, row 31'));
      expect(p.stored, 1);
      await p.tap('full-import-open-visa');
      expect(p.opened, (service: 'visa', view: 'posted'));
    });

    testWidgets('the result and the template are real workbooks', (t) async {
      final downloads = _Downloads();
      fileHandOver = downloads;
      addTearDown(() => fileHandOver = const FileHandOver());
      final p = FullImportPage(t);
      await p.open();
      await p.tap('full-import-template');
      expect(downloads.files.keys, ['Full detail template.xlsx']);
      expect([
        for (final tab in readXlsxTabs(downloads.files.values.single)) tab.name,
      ], ['Visa', 'Ticket', 'Hotel', 'Transport', 'Umrah & Hajj', 'Tour']);
      await p.choose(_december);
      // "Download started" is still in sight, above the two buttons.
      final message = find.descendant(
          of: p.key('full-import-page-body'), matching: find.byType(SnackBar));
      expect(t.getRect(message).bottom,
          lessThanOrEqualTo(t.getRect(p.key('full-import-post')).top));
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      await p.tap('full-import-download');
      expect(downloads.files.keys.last,
          'full-detail-import-B20261222081500K7QD.xlsx');
      final tabs = readXlsxTabs(downloads.files.values.last);
      expect([for (final tab in tabs) tab.name],
          ['Invoices', 'Rows posted', 'Left out']);
      expect(tabs[1].rows.length, 1 + 28);
      expect(p.words, contains('Download started'));
    });

    testWidgets('on an iPhone the result waits in the "file is ready" sheet, '
        'over the page', (t) async {
      fileHandOver = _Downloads(phone: true);
      addTearDown(() => fileHandOver = const FileHandOver());
      final p = FullImportPage(t);
      await p.open(size: kFullPhone);
      await p.choose(_clean());
      await p.tap('full-import-post');
      await p.tap('full-import-yes');
      await p.tap('full-import-download');
      expect(p.has('file-ready-sheet'), isTrue);
      expect(p.words, contains('full-detail-import-B20261222081500K7QD.xlsx'));
      expect(p.words, isNot(contains('Download started')));
    });

    testWidgets('a template that does not come says so', (t) async {
      final p = FullImportPage(t);
      p.server.refuseTemplate = 'Could not reach the server.';
      await p.open();
      await p.tap('full-import-template');
      expect(p.words, contains('Could not reach the server.'));
      expect(_live(t, p.key('full-import-template')), isTrue);
      // There is no file to check again.
      expect(p.has('full-import-again'), isFalse);
    });

    testWidgets('another file keeps the accounts and asks the rest afresh',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.pick('full-import-agent-demo travels', 'AG9');
      await p.tap('full-import-strict-Hotel');
      await p.choose(fullDetailWorkbook(hotels: [
        hotelLine(1, 'Guest 1', agent: 'Demo Travels'),
      ]), name: 'january.xlsx');
      expect(p.server.body['agents'], {'demo travels': 'AG9'});
      expect(p.server.body['settings']['Hotel']['strictTotals'], isFalse);
      expect(p.server.body['source'], 'january.xlsx');
      expect(p.words, contains('Import and post 1 ready'));
    });

    testWidgets('a file window closed without a file changes nothing',
        (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.file = null;
      await p.tap('full-import-other');
      expect(p.words, contains('Import and post 28 ready'));
      expect(p.server.calls, ['check']);
    });
  });

  group('leaving halfway', () {
    testWidgets('before anything is chosen there is nothing to ask', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.tap('full-import-back');
      expect(p.closed, isTrue);
      expect(p.opened, isNull);
    });

    testWidgets('during a check: the late answer troubles nobody', (t) async {
      final p = FullImportPage(t);
      p.server.hold = Completer<void>();
      await p.open();
      await p.choose(_december, settle: false);
      await t.tap(p.key('full-import-back'));
      await t.pumpAndSettle();
      expect(p.closed, isTrue);
      p.server.hold!.complete();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(p.stored, 0);
    });

    testWidgets('with accounts chosen it asks; Stay keeps them', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      await p.pick('full-import-agent-demo travels', 'AG9');
      // The browser's own Back asks the same.
      await rootNavigatorKey.currentState!.maybePop();
      await t.pumpAndSettle();
      expect(p.words, contains('Leave without importing?'));
      await t.tap(find.text('Stay'));
      await t.pumpAndSettle();
      expect(p.closed, isFalse);
      expect(p.words, contains('Import and post 40 ready'));
      await p.tap('full-import-back');
      await p.tap('full-import-leave-yes');
      expect(p.closed, isTrue);
      expect(p.server.calls, ['check', 'check']);
    });

    testWidgets('while it posts: it goes on, and the console says how it '
        'ended', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.server.holdRun = Completer<void>();
      await p.tap('full-import-post');
      await p.tap('full-import-yes', settle: false);
      expect(p.words, contains('Posting 28 rows…'));
      expect(p.words, contains('2 invoices and 28 vendor bills.'));
      await t.tap(p.key('full-import-back'));
      await p.pumps();
      expect(p.words, contains('It is still running'));
      await t.tap(p.key('full-import-leave-yes'));
      await p.pumps(12);
      expect(p.closed, isTrue);
      expect(p.stored, 0);
      p.server.holdRun!.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(p.words, contains('Full detail import: 2 invoices · 28 bills · '
          '28 rows posted.'));
      // The list behind is read again although the page is gone.
      expect(p.stored, 1);
      await t.pumpAndSettle(const Duration(seconds: 10));
      expect(t.takeException(), isNull);
    });

    testWidgets('left while it posts, and something had changed', (t) async {
      final p = FullImportPage(t);
      await p.open();
      await p.choose(_december);
      p.server.holdRun = Completer<void>();
      p.server.daily['SAR'] = 78;
      await p.tap('full-import-post');
      await p.tap('full-import-yes', settle: false);
      await t.tap(p.key('full-import-back'));
      await p.pumps();
      await t.tap(p.key('full-import-leave-yes'));
      await p.pumps(12);
      p.server.holdRun!.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(p.words, contains('Nothing was posted.'));
      expect(p.stored, 0);
      await t.pumpAndSettle(const Duration(seconds: 10));
    });
  });

  group('on every size', () {
    // An overflow is an exception here, so walking through is the test.
    testWidgets('nothing runs over, from a small phone to a wide screen, also '
        'with large letters', (t) async {
      for (final (size, letters) in const [
        (Size(360, 780), 1.0), (Size(360, 640), 1.3), (Size(390, 844), 1.0),
        (Size(700, 900), 1.0), (Size(820, 1180), 1.3), (Size(1080, 800), 1.0),
        (Size(1280, 800), 1.0), (Size(1920, 1080), 1.3), //
      ]) {
        t.platformDispatcher.textScaleFactorTestValue = letters;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final p = FullImportPage(t);
        p.server.memory['a very long name of a travel and tours company'] =
            ('AG7', 'A Colleague With A Long Name', '2026-12-20');
        p.server.fails['visa'] = 'December 2026 is closed.';
        await p.open(size: size);
        await p.choose(fullDetailWorkbook(hotels: [
          ...designHotels(),
          hotelLine(20, 'A Guest With Four Long Names And A Title',
              agent: 'A very long name of a travel and tours company',
              hotel: 'Sample Grand Residence and Convention Centre Makkah',
              roe: '77.125',
              rate: '12345.75'),
        ], visas: designVisas()));
        if (size.width < 700) await p.tap('full-import-tune-Hotel');
        await p.tap('full-import-more-Hotel');
        for (var i = 0; i < 12; i++) {
          await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
          await t.pump();
        }
        await p.tap('full-import-add-agent-demo travels');
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        await p.tap('full-import-post');
        await p.tap('full-import-yes');
        expect(p.has('full-import-result'), isTrue,
            reason: '$size, letters $letters');
        await p.tap('full-import-left-more');
        for (var i = 0; i < 8; i++) {
          await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
          await t.pump();
        }
        expect(t.takeException(), isNull, reason: '$size, letters $letters');
        await p.close();
      }
    });

    testWidgets('a finger hits every button on a phone', (t) async {
      final p = FullImportPage(t);
      await p.open(size: kFullSmallPhone);
      Future<void> big(List<String> keys) async {
        for (final k in keys) {
          await p.reveal(k);
          expect(t.getSize(p.key(k).last).height, greaterThanOrEqualTo(44),
              reason: k);
        }
      }

      await big(['full-import-back', 'full-import-choose', 'full-import-template']);
      await p.choose(_december);
      await p.tap('full-import-tune-Hotel');
      await big([
        'full-import-only', 'full-import-post', 'full-import-other',
        'full-import-add-agent-demo travels', 'full-import-tune-Hotel',
        'full-import-open-Hotel', 'full-import-currency-Hotel',
        'full-import-strict-Hotel', 'full-import-aside-Hotel',
        'full-import-more-Hotel', //
      ]);
      // The two that end it stay in sight wherever the page stands.
      expect(t.getRect(p.key('full-import-post')).bottom,
          lessThanOrEqualTo(kFullSmallPhone.height));
      await p.tap('full-import-post');
      await big(['full-import-yes']);
      await p.tap('full-import-yes');
      await big(['full-import-download', 'full-import-open-hotel', 'full-import-other']);
    });

    testWidgets('200 rows on a phone: only what is in sight is built',
        (t) async {
      final p = FullImportPage(t);
      await p.open(size: kFullPhone);
      await p.choose(_clean(200));
      expect(p.words, contains('Import and post 200 ready'));
      await p.tap('full-import-more-Hotel');
      final list = find.byType(Scrollable).first;
      t.state<ScrollableState>(list).position.jumpTo(0);
      await t.pump();
      var most = 0;
      final seen = <int>{};
      final clock = Stopwatch()..start();
      var frames = 0;
      for (var i = 0; i < 400 && !seen.contains(201); i++) {
        await t.drag(list, const Offset(0, -600));
        await t.pump();
        frames++;
        final now = _rowsOf(t, 'Hotel');
        seen.addAll(now);
        if (now.length > most) most = now.length;
      }
      debugPrint('200 rows: ${clock.elapsedMilliseconds} ms for $frames '
          'steps, at most $most rows at once');
      expect(seen, {for (var n = 2; n <= 201; n++) n});
      expect(most, lessThan(16));
      // One thumb press away, wherever the list stands.
      await p.tap('full-import-post');
      expect(p.words, contains('Import and post 200 rows?'));
    });
  });
}
