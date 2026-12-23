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
        await t.pumpWidget(const SizedBox());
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
        await t.pumpWidget(const SizedBox());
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
