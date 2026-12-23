// What the Posting Center's lists show of a row (design parts A.2, B.2):
// the columns are the server's, a hotel stay says its nights, and what a
// sheet said that could not be read stands in amber and holds nothing
// back. A server from before the column lists shows today's columns.
//
// Every guest, hotel and account is made up.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/hotel_pricing.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show dayOf;
import 'package:mavensfly/features/admin/widgets/posting_price_block.dart'
    show savedSumWords;

import 'support/fake_import_server.dart';
import 'support/test_output.dart';

const _laptop = Size(1280, 800);

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester t, String k) async {
  await t.ensureVisible(_key(k).last);
  await t.pumpAndSettle();
  await t.tap(_key(k).last);
  await t.pumpAndSettle();
}

Future<FakeImportServer> _open(WidgetTester t,
    {Size size = _laptop, FakeImportServer? server}) async {
  await t.runAsync(loadConsoleFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final s = server ?? FakeImportServer();
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(s),
      visaTravelApiProvider.overrideWithValue(s),
    ],
    child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: const Scaffold(body: ServicePostingScreen())),
  ));
  await t.pumpAndSettle();
  await _tap(t, 'posting-service-hotel');
  return s;
}

/// The rows of the screen with these ids: a laptop draws the first few.
List<Json> _rows(List<String> ids) => [
      for (final r in hotelScreenRows())
        if (ids.contains(r['id'])) r,
    ];

/// The texts of a row, or of the heading, from left to right.
List<String> _texts(WidgetTester t, Finder row) {
  final found = find.descendant(of: row, matching: find.byType(Text));
  return [for (final w in t.widgetList<Text>(found)) w.data ?? ''];
}

/// The headings of the list on top, without what its rows hold.
List<String> _heads(WidgetTester t) => _texts(
    t,
    find
        .ancestor(of: _key('posting-tick-all').last, matching: find.byType(Row))
        .first);

/// A row of the list on top.
List<String> _row(WidgetTester t, String id) =>
    _texts(t, _key('posting-row-$id').last);

/// True when the text [f] is not drawn to its end.
bool _cut(WidgetTester t, Finder f) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: f, matching: find.byType(RichText)));
  return p.didExceedMaxLines ||
      !p.softWrap &&
          p.size.width < p.getMaxIntrinsicWidth(double.infinity).floor();
}

/// Everything the entry's window says, one text after the other.
List<String> _window(WidgetTester t) => [
      for (final w in t.widgetList<Text>(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(Text))))
        w.data ?? w.textSpan!.toPlainText(),
    ];

/// The value the entry's window shows for [label].
String _said(WidgetTester t, String label) {
  final all = _window(t);
  return all[all.indexOf(label) + 1];
}

void main() {
  group('the main table', () {
    testWidgets('takes its columns from the server; a hotel says its nights '
        'under the check-out', (t) async {
      await _open(t,
          server: FakeImportServer(stays: _rows(['h2', 'h3', 'h6'])));
      expect(_heads(t), [
        'Row', 'Guest name', 'Hotel', 'Check-in', 'Check-out',
        'Confirmation number', 'Agent', 'Sale (PKR)',
        'Reason for not posting', 'Status', 'Posting reference',
      ]);
      expect(_row(t, 'h2').take(7), [
        '2', 'Traveller One', 'Sample Tower Makkah', '2027-01-10',
        '2027-01-14', '4 nights', 'HCN00002',
      ]);
      final out = t.getRect(find
          .descendant(of: _key('posting-row-h2'), matching: find.text('2027-01-14')));
      final nights = t.getRect(_key('posting-nights-h2'));
      expect(nights.top, greaterThanOrEqualTo(out.bottom - 1));
      expect(nights.left, out.left);
      expect(t.widget<Text>(_key('posting-nights-h3')).data, '6 nights');
      // The wrong way round is an error of the row, not a stay of 0
      // nights; what is wrong stands in red beside it.
      expect(_key('posting-nights-h6'), findsNothing);
      expect(_row(t, 'h6'), contains('Check-out is before check-in.'));
    });

    test('a night, a day use, dates that are missing or are none', () {
      int? of(String from, String to) =>
          stayNights({'checkIn': from, 'checkOut': to, 'nights': 9});
      expect(of('2027-01-10', '2027-01-11'), 1);
      expect(of('2027-01-10', '2027-01-10'), 0);
      expect(of('2027-01-10', '2027-01-09'), isNull);
      expect(of('2027-01-10', ''), isNull);
      expect(of('', '2027-01-10'), isNull);
      expect(of('2027-01-10', 'after Umrah'), isNull);
      // Over a change of the clocks, and over the end of a year.
      expect(of('2027-03-27', '2027-03-29'), 2);
      expect(of('2026-12-30', '2027-01-02'), 3);
      expect(stayNights(const {'nights': 14}), isNull,
          reason: 'an umrah package\'s nights are typed');
      expect(nightsWords(1), '1 night');
      expect(nightsWords(0), '0 nights');
    });

    testWidgets('what the sheet said and could not be read is an amber badge; '
        'the whole sentence is in its tooltip, and it holds nothing back',
        (t) async {
      final ready = stay(9, 'Traveller Eight', sale: 45000, guests: 0,
          notes: const ['Guests "2 adults" not read; fill in later.']);
      await _open(t,
          server: FakeImportServer(stays: [..._rows(['h2', 'h4']), ready]));
      final badge = find.descendant(
          of: _key('posting-row-h4'), matching: find.text('NOT READ: GUESTS'));
      expect(badge, findsOneWidget);
      expect(t.widget<Text>(badge).style!.color, cc.warning);
      expect(
          t.widget<Tooltip>(find
              .ancestor(of: badge, matching: find.byType(Tooltip))
              .first)
              .message,
          'Rate required\nGuests "2 adults" not read; fill in later.');
      // Beside today's badges, which stay.
      expect(
          find.descendant(
              of: _key('posting-row-h2'),
              matching: find.text('TO FILL IN LATER: CITY')),
          findsOneWidget);
      // A row with a price and an account is ready, note or not.
      expect(
          find.descendant(
              of: _key('posting-row-h9'),
              matching: find.text('READY FOR POSTING')),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('posting-row-h9'),
              matching: find.text('NOT READ: GUESTS')),
          findsOneWidget);
    });

    test('a note is done once somebody filled in what it asks for', () {
      const fields = [
        PostingField('name', 'Guest name', 'text', true),
        PostingField('guests', 'Guests', 'int', false),
        PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
      ];
      const asked = 'Guests "2 adults" not read; fill in later.';
      const sale = 'Sale 470 not taken: the Currency column says SAR.';
      const who = "Guest name is an agent's name. Is this the traveller?";
      List<String> open({int guests = 0, num rupees = 0}) => PostingRow.fromJson({
            'id': 'h4', 'line': 4, 'state': 'imported',
            'notes': [asked, sale, who],
            'fields': {'name': 'Traveller Three', 'guests': guests,
              'salePkr': rupees},
          }).openNotes(fields);
      expect(open(), [asked, sale, who]);
      expect(open(guests: 2), [sale, who]);
      expect(open(guests: 2, rupees: 36190), [who],
          reason: 'a name stands there either way: that note stays');
      const nights = 'Nights 4 in the sheet, but check-in or check-out is '
          'missing; fill in the dates.';
      List<String> stayed(String out) => PostingRow.fromJson({
            'id': 'h5', 'line': 5, 'state': 'imported', 'notes': [nights],
            'fields': {'checkIn': '2027-01-10', 'checkOut': out},
          }).openNotes(fields);
      expect(stayed(''), [nights]);
      expect(stayed('2027-01-14'), isEmpty);
      // The nights of an umrah package are typed, like any other count.
      List<String> umrah(int n) => PostingRow.fromJson({
            'id': 'u2', 'line': 2, 'state': 'imported',
            'notes': ['Nights "ten" not read; fill in later.'],
            'fields': {'name': 'Traveller One', 'nights': n},
          }).openNotes(const [PostingField('nights', 'Nights', 'int', false)]);
      expect(umrah(0), hasLength(1));
      expect(umrah(10), isEmpty);
    });

    test('a badge for each kind of note', () {
      expect(noteBadges(const []), isEmpty);
      expect(
          noteBadges(const [
            'Guests "2 adults" not read; fill in later.',
            'Rooms "one" not read; fill in later.',
          ]),
          ['Not read: Guests, Rooms']);
      expect(
          noteBadges(const [
            'Sale 470 not taken: the Currency column says SAR.',
            "Guest name is an agent's name. Is this the traveller?",
            'Return date 5 Jan 2027 is before the travel date, so it was not '
                'taken; fill in later.',
          ]),
          [
            'Sale 470 not taken',
            "Guest name is an agent's name",
            'Return date 5 Jan 2027 is before the travel date',
          ]);
    });

    test('what may be somebody else\'s asks in a badge that is read whole on '
        'a laptop', () {
      expect(
          noteBadges(const [
            'Same passport as MF-INV-20261222-0001, travel 10 Jan 2027.',
          ]),
          ['Same passport']);
      expect(
          noteBadges(const [
            'This passport is on another row already (Economy Umrah, no travel '
                'date). Is this a second trip?',
          ]),
          ['Same passport']);
      expect(
          noteBadges(const [
            'Confirmation number HCNTEST1 is on another row already (Test '
                'Guest One, posted on MF-INV-20261222-0001). Is this another '
                'guest?',
          ]),
          ['Same confirmation']);
    });

    testWidgets('on a laptop names, dates and the invoice are read whole, on '
        'two lines where they must', (t) async {
      for (final width in [1280.0, 1366.0, 1536.0]) {
        await _open(t,
            size: Size(width, 800),
            server: FakeImportServer(stays: _rows(['h2', 'h3', 'h8'])));
        for (final id in ['h2', 'h3', 'h8']) {
          final cells = t.widgetList<Text>(find.descendant(
              of: _key('posting-row-$id'), matching: find.byType(Text)));
          for (final w in cells.take(9)) {
            final p = t.renderObject<RenderParagraph>(find.descendant(
                of: find.byWidget(w), matching: find.byType(RichText)));
            expect(p.didExceedMaxLines, isFalse, reason: '$width: ${w.data}');
          }
        }
        final invoice = t.renderObject<RenderParagraph>(find.descendant(
            of: find.text('MF-INV-20261222-0003'),
            matching: find.byType(RichText)));
        expect(invoice.didExceedMaxLines, isFalse, reason: '$width');
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('on a laptop the badges of a row are read whole, on two '
        'lines', (t) async {
      // High enough for all five of them.
      await _open(t,
          size: const Size(1280, 900),
          server: FakeImportServer(
              stays: _rows(['h2', 'h4', 'h5', 'h6', 'h7'])));
      final cell = (
        t.getRect(find.text('Reason for not posting')).left,
        t.getRect(find.text('Status')).left,
        t.getRect(find.text('Posting reference')).left,
      );
      void lines(String id, List<String> reason, List<String> status) {
        for (final (all, left, right) in [
          (reason, cell.$1, cell.$2),
          (status, cell.$2, cell.$3),
        ]) {
          var over = double.negativeInfinity;
          for (final words in all) {
            final f = find.descendant(
                of: _key('posting-row-$id'), matching: find.text(words));
            expect(f.hitTestable(), findsOneWidget, reason: '$id: $words');
            expect(_cut(t, f), isFalse, reason: '$id: $words');
            final at = t.getRect(f);
            expect(at.left, greaterThanOrEqualTo(left - 1), reason: words);
            expect(at.right, lessThan(right), reason: words);
            expect(at.top, greaterThan(over), reason: '$words has its line');
            over = at.bottom;
          }
        }
      }

      lines('h2', ['RATE REQUIRED', 'TO FILL IN LATER: CITY'], ['ALLOCATED']);
      lines('h4', ['RATE REQUIRED', 'NOT READ: GUESTS'], ['ALLOCATED']);
      lines('h5', ['READY FOR POSTING'], ['ALLOCATED']);
      lines('h6', ['VALIDATION REQUIRED'], ['FAILED']);
      lines('h7', ['AGENT NOT SELECTED', 'RATE REQUIRED'], ['NOT ALLOCATED']);
      // What is wrong with a failed row stands in red under its badge.
      final wrong = find.text('Check-out is before check-in.');
      expect(t.widget<Text>(wrong).style!.color, cc.error);
      expect(t.getRect(wrong).left, cell.$1);
      // A row is as high as before.
      expect(t.getSize(_key('posting-row-h2')).height, 46);
    });

    testWidgets('what finds no room on two lines is counted, and named in the '
        'tooltip', (t) async {
      final much = stay(9, 'Traveller Eight', city: '', agent: ('', ''),
          guests: 0, notes: const ['Guests "2 adults" not read; fill in later.']);
      await _open(t, server: FakeImportServer(stays: [much, ..._rows(['h2'])]));
      Finder said(String words) => find
          .descendant(of: _key('posting-row-h9'), matching: find.text(words))
          .hitTestable();
      expect(said('AGENT NOT SELECTED'), findsOneWidget);
      expect(said('RATE REQUIRED'), findsOneWidget);
      expect(said('TO FILL IN LATER: CITY'), findsNothing);
      expect(said('NOT READ: GUESTS'), findsNothing);
      expect(said('+2'), findsOneWidget);
      expect(said('+1'), findsNothing);
      expect(
          t.widget<Tooltip>(find
              .ancestor(of: said('+2'), matching: find.byType(Tooltip))
              .first)
              .message,
          'Agent not selected\nRate required\nTo fill in later: City\n'
          'Guests "2 adults" not read; fill in later.');
      // The row beside it needs no count.
      expect(
          find.descendant(
              of: _key('posting-row-h2'),
              matching: find.textContaining('+')).hitTestable(),
          findsNothing);
    });

    testWidgets('a hotel stay that cannot be priced yet says what is missing, '
        'in amber', (t) async {
      Json held(int line, String why) => {
            ...stay(line, 'Traveller $line', pricing: perRoomNight(470)),
            'reasons': [why], 'block': why,
          };
      const all = {
        'Rooms not stated — needed to price per room per night':
            'ROOMS NOT STATED',
        'Guests not stated — needed to price per person': 'GUESTS NOT STATED',
        'Dates missing — needed to price per night': 'DATES MISSING',
        'Same-day stay: 0 nights — price it as a total': 'SAME-DAY STAY',
      };
      await _open(t, server: FakeImportServer(stays: [
        for (final (i, why) in all.keys.indexed) held(20 + i, why),
      ]));
      for (final e in all.entries) {
        final badge = find.text(e.value);
        expect(badge.hitTestable(), findsOneWidget);
        expect(t.widget<Text>(badge).style!.color, cc.warning);
        expect(
            t.widget<Tooltip>(find
                .ancestor(of: badge, matching: find.byType(Tooltip))
                .first)
                .message,
            e.key);
      }
      expect(find.text('READY FOR POSTING'), findsNothing);
    });

    testWidgets('an amount and the row of the sheet are never cut short',
        (t) async {
      for (final size in const [_laptop, Size(390, 844)]) {
        await _open(t,
            size: size,
            server: FakeImportServer(stays: [
              stay(1999, 'Traveller One', pricing: perRoomNight(4444)),
              stay(3, 'Traveller Two', sale: 12444444),
            ]));
        for (final v in ['1999', '2,737,504', '12,444,444']) {
          expect(_cut(t, find.text(v)), isFalse, reason: '$v at ${size.width}');
        }
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a list of what is posted gives its room to the status',
        (t) async {
      await _open(t, server: FakeImportServer(stays: _rows(['h8'])));
      for (final words in ['POSTED TO AGENT ACCOUNT', 'PAYMENT PENDING']) {
        expect(find.text(words).hitTestable(), findsOneWidget);
        expect(_cut(t, find.text(words)), isFalse, reason: words);
      }
    });

    testWidgets('a very long name gives way: the pencil stays on a laptop\'s '
        'screen', (t) async {
      await _open(t,
          server: FakeImportServer(stays: [
            ..._rows(['h2']),
            stay(10, 'Muhammad Abdullah Traveller Bin Sample',
                hotel: 'Sample Grand Plaza Tower Madinah Al Munawwarah'),
          ]));
      expect(t.getRect(_key('posting-edit-h10')).right,
          lessThanOrEqualTo(_laptop.width - 16));
    });

    testWidgets('a server from before the lists: the template\'s first five '
        'columns, as today, and the nights all the same', (t) async {
      const old = [
        ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Confirmation number'],
        ['', '', '', '', ''],
      ];
      final rows = hotelScreenRows()
        ..forEach((r) => (r['fields'] as Json).remove('nights'));
      await _open(t,
          server: FakeImportServer(stays: rows)
            ..columns = null
            ..template = old);
      expect(_heads(t).take(6), [
        'Row', 'Guest name', 'Hotel', 'Check-in', 'Check-out',
        'Confirmation number',
      ]);
      expect(t.widget<Text>(_key('posting-nights-h2')).data, '4 nights');
      await _tap(t, 'posting-view-more');
      expect(_heads(t).take(6), [
        'Row', 'Guest name', 'Hotel', 'Check-in', 'Check-out',
        'Confirmation number',
      ]);
      expect(_key('posting-nights-h2'), findsNWidgets(2));
    });

    test('what a save leaves of the board: its columns, and the CEO\'s Delete',
        () {
      const board = PostingBoard(
          service: 'hotel',
          fields: [],
          template: [],
          rows: [],
          agents: [],
          batches: [],
          services: [],
          canImport: true,
          canPost: true,
          canDelete: true,
          columns: PostingColumns(
              table: [PostingField('name', 'Guest name', 'text', false)]));
      final after = board.withRows(const []);
      expect(after.columns.table.single.label, 'Guest name');
      expect(after.canDelete, isTrue);
    });
  });

  group('View More', () {
    testWidgets('has the nights, the rooms, the guests and the city in columns '
        'of their own', (t) async {
      await _open(t);
      await _tap(t, 'posting-view-more');
      expect(_heads(t).take(11), [
        'Row', 'Guest name', 'Hotel', 'City', 'Check-in', 'Check-out',
        'Nights', 'Rooms', 'Guests', 'Room type', 'Confirmation number',
      ]);
      expect(_row(t, 'h3').take(11), [
        '3', 'Traveller Two', 'Sample Plaza Madinah', 'Madinah', '2027-01-14',
        '2027-01-20', '6', '2', '4', 'Double', 'HCN00003',
      ]);
      // A count nobody wrote is no 0, and wrong dates are no nights.
      expect(_row(t, 'h4')[8], '—');
      expect(_row(t, 'h6')[6], '—');
      // In the list behind only.
      expect(_key('posting-nights-h3'), findsOneWidget);
      // The adjust buttons of the page are all there.
      for (final k in ['posting-full-search', 'posting-full-picked',
          'posting-full-agent', 'posting-full-allocate', 'posting-full-post',
          'posting-full-download']) {
        expect(_key(k), findsOneWidget, reason: k);
      }
    });
  });

  group('the view of one entry', () {
    testWidgets('says the nights and the sum behind the price', (t) async {
      await _open(t);
      await _tap(t, 'posting-view-h5');
      expect(_said(t, 'Check-out'), '2027-01-14');
      expect(_said(t, 'Nights'), '4');
      expect(_window(t).indexOf('Nights'), _window(t).indexOf('Check-out') + 2);
      expect(_said(t, 'Selling rate'),
          'PKR 289,520 · SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77');
    });

    testWidgets('and the note of the sheet, in whole', (t) async {
      await _open(t);
      await _tap(t, 'posting-view-h4');
      expect(find.text('Guests "2 adults" not read; fill in later.'),
          findsOneWidget);
      expect(_said(t, 'Guests'), '—', reason: 'nobody wrote 0 guests');
    });

    test('the sum behind the rupees, never the rupees twice', () {
      String behind(num pkr, {HotelRateMode? by, num rate = 0,
          String currency = 'PKR', num roe = 1}) {
        final row = PostingRow.fromJson(stay(2, 'Traveller One'));
        return savedSumWords(row, by == null ? null : HotelPricing(
            basis: by, rate: rate, currency: currency, roe: roe), pkr);
      }

      expect(behind(45000), '');
      expect(behind(50000, by: HotelRateMode.perRoomNight, rate: 6250),
          'PKR 6,250 × 2 rooms × 4 nights');
      expect(
          behind(144760, by: HotelRateMode.perPersonStay, rate: 470,
              currency: 'SAR', roe: 77),
          'SAR 470 per person for the stay × 4 persons = SAR 1,880 at 77 '
              '(2 rooms, 4 nights)');
      expect(behind(50000, by: HotelRateMode.perPersonStay, rate: 12500),
          'PKR 12,500 per person for the stay × 4 persons (2 rooms, 4 nights)');
      expect(behind(50000, by: HotelRateMode.total, rate: 50000),
          'total for the stay');
      expect(behind(49000, by: HotelRateMode.perRoomNight, rate: 6250), '',
          reason: 'a sum that does not come to them is not theirs');
    });
  });

  group('the import history', () {
    testWidgets('"Last import" opens the list of the last imports', (t) async {
      final s = FakeImportServer()
        ..imports = [
          for (var i = 50; i > 0; i--)
            {'id': 'B2026122207${'$i'.padLeft(2, '0')}00ABCD',
              'service': 'hotel', 'source': 'hotel-group-$i.xlsx',
              'by': 'hotel.desk@example.test', 'byName': 'Hotel Desk',
              'at': '2026-12-22T07:${'$i'.padLeft(2, '0')}:00.000Z',
              'total': i + 3, 'valid': i, 'invalid': 1, 'duplicates': 2},
        ];
      await _open(t, server: s);
      final day = dayOf(DateTime.parse('2026-12-22T07:50:00.000Z').toLocal());
      expect(t.widget<Text>(_key('posting-history')).data,
          startsWith('Last import: hotel-group-50.xlsx, '));
      await _tap(t, 'posting-history-open');
      expect(find.text('Imports of Hotel sheets'), findsOneWidget);
      expect(find.text('The last 50 imports.'), findsOneWidget);
      final first = _key('posting-import-B20261222075000ABCD');
      final said = [
        for (final w in t.widgetList<Text>(
            find.descendant(of: first, matching: find.byType(Text))))
          w.data ?? w.textSpan!.toPlainText(),
      ];
      expect(said[0], 'hotel-group-50.xlsx');
      expect(said[1], startsWith('$day, '));
      expect(said[1], endsWith('by Hotel Desk · import B20261222075000ABCD'));
      expect(said[2], '53 rows: 50 valid, 1 failed, 2 already imported');
      await t.scrollUntilVisible(
          _key('posting-import-B20261222070100ABCD'), 300,
          scrollable: find
              .descendant(
                  of: _key('posting-history-list'),
                  matching: find.byType(Scrollable))
              .first);
      await t.tap(find.text('Close').last);
      await t.pumpAndSettle();
      expect(_key('posting-history-dialog'), findsNothing);
    });

    testWidgets('no import yet: no line, nothing to open', (t) async {
      await _open(t, server: FakeImportServer()..imports = []);
      expect(_key('posting-history'), findsNothing);
      expect(_key('posting-history-open'), findsNothing);
    });
  });

  for (final size in const [Size(390, 844), Size(360, 780)]) {
    testWidgets('on a phone ${size.width.toInt()} wide the facts of a row are '
        'read whole, and the page does not run over', (t) async {
      await _open(t, size: size);
      expect(t.takeException(), isNull);
      for (final id in ['h2', 'h3']) {
        final facts = t
            .renderObjectList<RenderParagraph>(find.descendant(
                of: _key('posting-row-$id'), matching: find.byType(RichText)))
            .take(7);
        for (final p in facts) {
          expect(p.didExceedMaxLines, isFalse,
              reason: '$id ${p.text.toPlainText()}');
        }
      }
      await _tap(t, 'posting-more');
      for (final k in ['posting-next-step', 'posting-import', 'posting-post',
          'posting-view-more', 'posting-download', 'posting-history-open']) {
        await t.ensureVisible(_key(k));
        await t.pumpAndSettle();
        final r = t.getRect(_key(k));
        expect(r.left >= 0 && r.right <= size.width, isTrue, reason: '$k $r');
        expect(r.height, greaterThanOrEqualTo(44), reason: k);
        expect(_cut(t, find.descendant(of: _key(k), matching: find.byType(Text))),
            isFalse, reason: '$k is read whole');
      }
      await _tap(t, 'posting-history-open');
      expect(t.getRect(_key('posting-history-list')).width, size.width);
      expect(t.takeException(), isNull);
    });
  }
}
