// The console's own windows and the server's own routes, held to one
// conversation (22 December: test/support/posting_wire.dart says how). The
// windows are driven as a clerk drives them, with the api classes the live
// console uses; every rupee here was worked out by hand.
//
// Every guest, hotel, account and price is made up.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/data/admin_api.dart' show syncPostingInvoice;
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;
import 'package:mavensfly/features/admin/widgets/posting_price_block.dart'
    show LastHotelBasis;
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';

import 'support/fake_full_import_server.dart';
import 'support/full_import_page.dart';
import 'support/posting_desk.dart';
import 'support/posting_wire.dart';
import 'support/test_output.dart';

/// The Posting Center as the live console opens it, with only the file that
/// is chosen, the login and the live lists of the database given here.
class WireDesk extends Desk {
  WireDesk(super.t, super.size, this.wire);
  final PostingWire wire;
  ({String name, Uint8List bytes})? file;
  int _opened = 0;

  Future<void> _show(Widget page, Size size) async {
    await t.runAsync(loadConsoleFonts);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(KeyedSubtree(key: ValueKey(++_opened), child: page));
    await t.pumpAndSettle();
  }

  Widget _app(Widget home) => MaterialApp(
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: rootMessengerKey,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: SafeArea(child: home)),
      );

  Future<void> open(String who) async {
    wire.who = who;
    await _show(
        ProviderScope(overrides: [
          travellerFilePickerProvider.overrideWithValue(() async => file),
          profitVisibleProvider.overrideWithValue(who == kWireCeo),
        ], child: _app(const ServicePostingScreen())),
        size);
  }

  /// The rows as the server listed them last.
  List<PostingRow> get rows => HttpServicePostingApi.boardOf(
          'hotel', wire.answered('/admin/posting/rows'))
      .rows;
  PostingRow row(String guest) =>
      rows.firstWhere((r) => r.text('name') == 'Traveller $guest');
  String id(String guest) => row(guest).id;

  /// The same, a line each: who, for how many rupees, on which invoice, and
  /// what the vendor gets.
  List<String> get books => [
        for (final r in rows)
          '${r.text('name').split(' ').last} ${r.salePkr}'
              '${r.posted ? ' on ${r.invoice.split('-').last}' : ''}'
              ', cost ${r.costPkr}',
      ];

  /// Every word on the screen.
  String get words => [
        for (final e in find.byType(RichText).evaluate())
          (e.widget as RichText).text.toPlainText(includePlaceholders: false),
      ].join('\n').replaceAll('\u00A0', ' ');

  /// Opens [doc] in the invoice editor and saves it as it stands: the save
  /// writes the document, and the Posting Center is told.
  Future<InvoiceDoc> saveUnchanged(InvoiceDoc doc) async {
    final books = _Books();
    final container = ProviderContainer(overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_accounts)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
      packagesProvider.overrideWith((ref) => Stream.value(const [])),
      adminRepoProvider.overrideWithValue(books),
    ]);
    addTearDown(container.dispose);
    container.listen(staffSelfProvider, (_, _) {});
    container.listen(packagesProvider, (_, _) {});
    await _show(
        UncontrolledProviderScope(
            container: container,
            child: _app(Builder(
                builder: (context) => TextButton(
                    onPressed: () => showInvoiceEditor(context, container,
                        existing: doc, partyType: doc.partyType),
                    child: const Text('Open the invoice'))))),
        const Size(1280, 4000));
    await press('Open the invoice');
    await tap('invoice-save');
    await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Save invoice')));
    await t.pumpAndSettle();
    return books.saved.single;
  }
}

/// The save of the invoice editor, kept instead of written.
class _Books implements AdminRepo {
  final saved = <InvoiceDoc>[];

  @override
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId, num? paidWhenOpened, InvoiceDoc? opened}) async {
    saved.add(doc);
    return InvoiceSaveResult(id: existingId ?? '', ledgerPosted: true);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _accounts = StaffMember(
  email: kWireAccounts,
  name: 'Test Accounts',
  department: Department.accounts,
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
    'accounts.view': true,
    'accounts.post': true,
  },
  permsConfigured: true,
);

/// The sheet of a hotel desk: the template's own headings, and two columns
/// nobody reads.
const _headings = [
  'Guest name', 'Hotel', 'City', 'Check-in', 'Check-out', 'Rooms', 'Guests',
  'Room type', 'Confirmation number', 'Agent', 'Vendor', 'Cost (SAR)', //
];
List<String> _stay(int n, String guest,
        {bool madinah = false,
        String from = '10/01/2027',
        String to = '14/01/2027',
        String rooms = '2',
        String guests = '4',
        String agent = 'Demo Travels'}) =>
    [
      'Traveller $guest',
      ...madinah
          ? ['Sample Plaza Madinah', 'Madinah']
          : ['Sample Tower Makkah', 'Makkah'],
      from, to, rooms, guests, 'Double', 'HCN0000$n', agent,
      'Sample Hotels Group', '400', //
    ];
final _sheet = buildXlsx(XlsxSheet(name: 'Hotel', headers: _headings, rows: [
  _stay(1, 'One'),
  _stay(2, 'Two', madinah: true, from: '14/01/2027', to: '20/01/2027',
      rooms: '1', guests: '2'),
  _stay(3, 'Three', rooms: '3', guests: '6'),
  _stay(4, 'Four', rooms: '1'),
  _stay(5, 'Five', madinah: true, from: '14/01/2027', to: '17/01/2027'),
  _stay(6, 'Six'),
  _stay(7, 'Seven', rooms: ''),
  _stay(8, 'Eight', agent: 'AG-0002'),
]));

void main() {
  setUpAll(PostingWire.signIn);

  testWidgets('clerks: a hotel sheet imported, priced in riyals, posted, '
      'corrected, reversed and posted again', (t) async {
    final wire = PostingWire('clerks');
    LastHotelBasis.forget();
    final d = WireDesk(t, const Size(1280, 1000), wire)
      ..file = (name: 'hotel-group.xlsx', bytes: _sheet);
    await wire.run(() async {
      // The hotel desk brings the sheet in, and says once whose rows these
      // are: nobody knows "Demo Travels", and AG-0002 is an account's code.
      await d.open(kWireHotelDesk);
      await d.tap('posting-service-hotel');
      await d.tap('posting-import');
      expect(d.words, contains('Vendor, Cost (SAR)'));
      await d.tap('posting-account-demo travels');
      await d.tap('picker-option-AG1');
      await d.tap('posting-preview-import');
      expect({for (final r in d.rows) r.text('name').split(' ').last: r.agentName}, {
        for (final guest in ['One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven'])
          guest: 'Test Agent One',
        'Eight': 'Test Agent Two',
      });

      // Accounts price them: SAR 470 at 77 is PKR 36,190 a room and night,
      // and SAR 400 of the vendor's PKR 30,800.
      await d.open(kWireAccounts);
      await d.tap('posting-service-hotel');
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470, cost: 400);
      await d.tap('post-apply-all');
      final five = d.id('Five'), six = d.id('Six'), seven = d.id('Seven');
      await d.tap('post-sum-basis-$six');
      await d.press('Total for the stay');
      await d.tap('post-rate-switch-$six');
      await d.text('post-rate-$six', '150000');
      await d.tap('post-vendor-$five');
      await d.press('No vendor yet');
      await d.text('post-cost-$five', '');
      await d.see('post-why-$seven');
      expect(d.say('post-why-$seven'), startsWith(
          'Rooms not stated — needed to price per room per night'));
      expect((d.say('post-total'), d.say('post-vendor-cost'), d.say('post-held')),
          ('PKR 1,742,360', 'PKR 1,416,800', '1'));
      await d.tap('post-confirm');
      expect(d.books, [
        'One 289520 on 0001, cost 246400',
        'Two 217140 on 0001, cost 184800',
        'Three 434280 on 0001, cost 369600',
        'Four 144760 on 0001, cost 123200',
        'Five 217140 on 0001, cost 0',
        'Six 150000 on 0001, cost 246400',
        'Seven 0, cost 0',
        'Eight 289520 on 0002, cost 246400',
      ]);
      expect((d.row('One').saleWords, d.row('One').costWords), (
        'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520',
        'SAR 400 × 2 rooms × 4 nights = SAR 3,200 at 77 = PKR 246,400',
      ));
      expect(d.row('Six').saleWords, startsWith('Total for the stay: PKR 150,000'));

      // The invoice, opened and saved as it stands: nothing comes back.
      final number = d.row('One').invoice;
      final doc = InvoiceDoc.fromMap(number, wire.read('invoices/$number'));
      expect(doc.totalPkr, 1452840);
      final saved = await d.saveUnchanged(doc);
      expect(jsonEncode(saved.toMap()['items']), jsonEncode(doc.toMap()['items']));
      wire.put('invoices/$number', saved.toMap());
      await syncPostingInvoice(number);
      final told = wire.answered('/admin/posting/sync-invoice');
      expect(told['kept'], 6);
      for (final k in ['unposted', 'amountSynced', 'manual', 'accounts']) {
        expect(told[k], isEmpty, reason: k);
      }

      // A third room for a stay that is posted.
      await d.open(kWireAccounts);
      await d.tap('posting-service-hotel');
      await d.tap('posting-view-${d.id('One')}');
      await d.tap('posting-entry-edit');
      await d.text('posting-entry-rooms', '3');
      await d.tap('posting-entry-save');
      expect(d.books.first, 'One 434280 on 0001, cost 369600');
      expect(wire.answered('/admin/posting/edit-posted'), containsPair('newTotalPkr', 1597600));

      // The whole posting taken back: the prices stay on the rows.
      await d.tap('posting-reverse-${d.id('One')}');
      await d.text('posting-reverse-reason', 'Wrong rates');
      await d.tap('posting-reverse-confirm');
      expect(d.books, [
        'One 434280, cost 369600',
        'Two 217140, cost 184800',
        'Three 434280, cost 369600',
        'Four 144760, cost 123200',
        'Five 217140, cost 0',
        'Six 150000, cost 246400',
        'Seven 0, cost 0',
        'Eight 289520 on 0002, cost 246400',
      ]);

      // Posted again: two stays at 77.5, PKR 36,425 a room and night, with
      // the reason; and no vendor any more for the second.
      await d.post();
      final one = d.id('One'), two = d.id('Two');
      await d.choose('post-rate-currency', 'SAR');
      await d.text('post-rate-roe', '77.5');
      expect(d.say('post-rate-at-$one'), 'at 77 (stored)');
      await d.tap('post-rate-use-$one');
      await d.tap('post-rate-use-$two');
      await d.text('post-reason-SAR|77.5', 'Agreed with the agent');
      await d.tap('post-vendor-$two');
      await d.press('No vendor yet');
      await d.text('post-cost-$two', '');
      expect((d.say('post-total'), d.say('post-vendor-cost'), d.say('post-held')),
          ('PKR 1,601,830', 'PKR 1,108,800', '1'));
      await d.tap('post-confirm');
      expect(d.books, [
        'One 437100 on 0003, cost 369600',
        'Two 218550 on 0003, cost 0',
        'Three 434280 on 0003, cost 369600',
        'Four 144760 on 0003, cost 123200',
        'Five 217140 on 0003, cost 0',
        'Six 150000 on 0003, cost 246400',
        'Seven 0, cost 0',
        'Eight 289520 on 0002, cost 246400',
      ]);

      // The one that was held: its rooms and its price with the pencil, and
      // posted from its own window.
      await d.tap('posting-view-all');
      await d.tap('posting-edit-$seven');
      await d.text('posting-edit-rooms', '2');
      await d.choose('posting-edit-price-basis', 'Per room per night');
      await d.choose('posting-edit-price-currency', 'SAR');
      await d.text('posting-edit-salePkr', '470');
      expect(d.say('post-sum-posting-edit-price'),
          'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520');
      await d.tap('posting-edit-save');
      expect(d.books[6], 'Seven 289520, cost 0');
      await d.tap('posting-view-$seven');
      await d.tap('posting-entry-edit');
      await d.tap('posting-entry-save');
      expect(d.books[6], 'Seven 289520 on 0004, cost 0');
      expect(d.words, contains('Saved — Traveller Seven posted into Test Agent '
          'One account (invoice MF-INV-20261222-0004, PKR 289,520).'));
    });
  });

  testWidgets('ceo: every service from one workbook, refused once because the '
      'rate of the day moved', (t) async {
    final wire = PostingWire('ceo');
    final d = WireDesk(t, const Size(1280, 900), wire);
    final page = FullImportPage(t);
    Future<void> choose(String name, Uint8List bytes) async {
      d.file = (name: name, bytes: bytes);
      await page.tap(page.has('full-import-choose')
          ? 'full-import-choose'
          : 'full-import-other');
    }

    await wire.run(() async {
      // The team was there first: one stay waits, one is posted, one was
      // set aside.
      const api = HttpServicePostingApi();
      wire.who = kWireHotelDesk;
      await api.import('hotel', 'hotel-group.xlsx', [
        const ['Guest name', 'Hotel', 'Check-in', 'Check-out', 'Rooms',
          'Confirmation number'],
        for (final (n, guest) in const [
          (6, 'Traveller Six'), (7, 'Traveller Seven'), (29, 'Guest Aside'), //
        ])
          [guest, 'Sample Tower Makkah', '2027-01-10', '2027-01-14', '2',
            'HCN${'$n'.padLeft(5, '0')}'],
      ], dryRun: false);
      final ids = {
        for (final r in (await api.board('hotel')).rows) r.text('name'): r.id,
      };
      await api.allocate([ids['Traveller Six']!], 'AG9');
      await api.allocate([ids['Guest Aside']!], '', reject: true);
      wire.who = kWireAccounts;
      final seven = ids['Traveller Seven']!;
      await api.post([seven], agentId: 'AG7', rates: {seven: 289520});

      await d.open(kWireCeo);
      await d.tap('posting-service-hotel');
      await d.tap('posting-full-import');
      await choose('full-detail-dec.xlsx',
          fullDetailWorkbook(hotels: designHotels(), visas: designVisas()));
      say('CHECK\n${page.words.split('Post to account').last}');
      await page.pick('full-import-agent-demo travels', 'AG9');
      say('CHOSEN\n${page.words.split('Post to account').last}');
      wire.put('fxDailyRates/2026-12-22_SAR_PKR', {
        'date': '2026-12-22', 'from': 'SAR', 'to': 'PKR', 'rate': '78',
        'status': 'approved', //
      });
      await page.tap('full-import-post');
      say('ASK\n${page.words.split('Post to account').last}');
      await page.tap('full-import-yes');
      say('REFUSED\n${page.words.split('Post to account').last}');
      await page.tap('full-import-post');
      await page.tap('full-import-yes');
      say('POSTED\n${page.words.split('Post to account').last}');

      await choose('full-detail-odd.xlsx', _oddWorkbook());
      say('ODD\n${page.words.split('Post to account').last}');
      await page.tap('full-import-currency-Visa-SAR');
      await page.reveal('full-import-reason-SAR|79');
      await t.enterText(
          page.key('full-import-reason-SAR|79'), 'Agreed with the agent');
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      await page.pick('full-import-tab-agent-Hotel', 'AG9');
      await page.pick('full-import-tab-vendor-Hotel', 'VN3');
      await page.tap('full-import-aside-Hotel');
      await page.tap('full-import-strict-Hotel');
      say('STRICT\n${page.words.split('Post to account').last}');
      await page.tap('full-import-only');
      say('ONLY\n${page.words.split('Post to account').last}');
      say(d.books);
    });
  });
}

/// A workbook with a row of every kind that does not simply post.
Uint8List _oddWorkbook() {
  final stays = [
    hotelLine(21, 'Guest Ready'),
    hotelLine(22, 'Guest Wrong', rooms: '0'),
    hotelLine(23, 'Guest Held', roe: '79'),
    hotelLine(24, 'Guest Unknown', agent: 'Nobody Travels'),
    hotelLine(25, 'Guest Total', total: '3800'),
    hotelLine(7, 'Traveller Seven'),
    hotelLine(26, 'Guest Twice'),
    hotelLine(26, 'Guest Twice'),
    hotelLine(27, 'Guest Nobody', agent: '', vendor: ''),
    hotelLine(29, 'Guest Aside'),
  ];
  return buildXlsxBook([
    XlsxSheet(name: 'Hotel', headers: [...hotelHeadings, 'Rate'], rows: [
      for (final (i, r) in stays.indexed) [...r, if (i == 0) '470' else ''],
    ]),
    XlsxSheet(name: 'Visa', headers: visaHeadings, rows: [
      for (final n in [31, 32]) visaLine(n, currency: '', rate: '600'),
    ]),
    const XlsxSheet(name: 'Rough work', headers: ['Note'], rows: [
      ['Call them'],
    ]),
  ]);
}

// ignore: avoid_print
void say(Object? what) => print('>> $what');
