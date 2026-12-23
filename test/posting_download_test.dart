// "Download this view" (design part B.7): an Excel of the rows on the
// screen, as they are filtered. The file is read back here as somebody
// opens it. Vendor, cost and bill stand beside the sale, and that is
// profit: they are in it only for a login that is shown profit.
//
// Every guest, hotel and account is made up.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/share_outcome.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/posting_download.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show dayOf;
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';

import 'support/fake_import_server.dart';
import 'support/test_output.dart';

/// Stands in for the browser and keeps what it was given.
class _Browser extends FileHandOver {
  _Browser({this.iPhone = false});
  final bool iPhone;
  final files = <(String, Uint8List)>[];
  final shared = <String>[];

  @override
  bool get needsFreshTap => iPhone;
  @override
  bool get isHomeScreenApp => false;
  @override
  Future<void> download(Uint8List bytes, String name, String mime) async =>
      files.add((name, bytes));
  @override
  Future<ShareOutcome> share(
      Uint8List bytes, String name, String mime, String? text) async {
    shared.add(name);
    files.add((name, bytes));
    return ShareOutcome.shared;
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester t, String k) async {
  await t.ensureVisible(_key(k).last);
  await t.pumpAndSettle();
  await t.tap(_key(k).last);
  await t.pumpAndSettle();
}

Future<_Browser> _open(WidgetTester t,
    {bool profit = false,
    bool iPhone = false,
    Size size = const Size(1280, 800),
    FakeImportServer? server}) async {
  await t.runAsync(loadConsoleFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final browser = _Browser(iPhone: iPhone);
  fileHandOver = browser;
  addTearDown(() => fileHandOver = const FileHandOver());
  final s = server ?? FakeImportServer();
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(s),
      visaTravelApiProvider.overrideWithValue(s),
      profitVisibleProvider.overrideWithValue(profit),
    ],
    child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        scaffoldMessengerKey: rootMessengerKey,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: const Scaffold(body: ServicePostingScreen())),
  ));
  await t.pumpAndSettle();
  await _tap(t, 'posting-service-hotel');
  return browser;
}

/// The file as it is opened: its first line, and its rows by heading.
({String title, List<String> heads, List<Map<String, String>> rows}) _read(
    _Browser b) {
  final all = readXlsxRows(b.files.single.$2);
  final heads = all[1];
  return (
    title: all.first.first,
    heads: heads,
    rows: [
      for (final r in all.skip(2))
        {for (final (i, h) in heads.indexed) h: i < r.length ? r[i] : ''},
    ],
  );
}

String _date(String serial) => ymdOf(DateTime.utc(1899, 12, 30)
    .add(Duration(days: double.parse(serial).round())));

const _cost = ['Vendor', 'Cost (PKR)', 'Cost priced at', 'Vendor bill'];
const _hotel = [
  'Sheet row', 'Guest name', 'Hotel', 'City', 'Check-in', 'Check-out',
  'Nights', 'Rooms', 'Guests', 'Room type', 'Confirmation number', 'Note',
  'Agent', 'Sale amount (PKR)', 'Priced at',
];
const _rest = [
  'Reason for not posting', 'To fill in later', 'Not read from the sheet',
  'Status', 'Posting reference', 'Invoice', 'Imported by', 'Imported on',
  'Imported from',
];

void main() {
  testWidgets('every row on the screen with its facts, its price, where it '
      'stands and who brought it in; no vendor and no cost', (t) async {
    final b = await _open(t);
    await _tap(t, 'posting-download');
    final f = _read(b);
    expect(b.files.single.$1,
        'mavensfly-hotel-all-imported-${ymdOf(DateTime.now())}.xlsx');
    expect(f.title, 'Hotel · All imported · 7 entries · ${dayOf(DateTime.now())}');
    expect(f.heads, [..._hotel, ..._rest]);
    expect([for (final r in f.rows) r['Guest name']], [
      'Traveller One', 'Traveller Two', 'Traveller Three', 'Traveller Four',
      'Traveller Five', 'Traveller Six', 'Traveller Seven',
    ]);
    final four = f.rows[3];
    expect(four['Hotel'], 'Sample Tower Makkah');
    expect(_date(four['Check-in']!), '2027-01-10');
    expect(_date(four['Check-out']!), '2027-01-14');
    // Numbers are numbers: somebody will sum the column.
    expect(num.parse(four['Nights']!), 4);
    expect(num.parse(four['Rooms']!), 2);
    expect(num.parse(four['Sale amount (PKR)']!), 289520);
    expect(four['Priced at'],
        'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520');
    expect(four['Agent'], 'Test Tours One');
    expect(four['Reason for not posting'], 'Ready for posting');
    expect(four['Status'], 'Allocated · Not Posted to Agent Account');
    expect(four['Imported by'], 'hotel.desk@example.test');
    expect(four['Imported from'], 'hotel-group.xlsx');
    expect(
        _date(four['Imported on']!),
        ymdOf(DateTime.parse('2026-12-22T07:05:00.000Z').toLocal()));
    expect(f.rows[0]['Reason for not posting'], 'Rate required');
    expect(f.rows[0]['Sale amount (PKR)'], '', reason: 'no price is no 0');
    expect(f.rows[0]['To fill in later'], 'City');
    expect(f.rows[2]['Guests'], '');
    expect(f.rows[2]['Not read from the sheet'],
        'Guests "2 adults" not read; fill in later.');
    // Wrong dates are no nights, and the row says what is wrong.
    expect(f.rows[4]['Nights'], '');
    expect(f.rows[4]['Status'], 'Failed');
    expect(f.rows[4]['Reason for not posting'],
        'Validation required; Check-out is before check-in.');
    expect(f.rows[5]['Agent'], '');
    final posted = f.rows[6];
    expect(posted['Posting reference'], 'MF-PST-20261222-0003');
    expect(posted['Invoice'], 'MF-INV-20261222-0003');
    expect(posted['Status'], 'Posted to Agent Account · Payment Pending');
    expect(posted['Reason for not posting'], '');
    // This login posts and is not shown profit: nothing of the cost.
    final everything = [for (final r in f.rows) ...r.values].join('\n');
    expect(everything, isNot(contains('246')));
    expect(everything, isNot(contains('Test Vendor')));
    expect(everything, isNot(contains('COST')));
  });

  testWidgets('a login that is shown profit gets the vendor, the cost with '
      'its sum and the bill', (t) async {
    final b = await _open(t, profit: true);
    await _tap(t, 'posting-download');
    final f = _read(b);
    expect(f.heads, [..._hotel, ..._cost, ..._rest]);
    final posted = f.rows[6];
    expect(posted['Vendor'], 'Test Vendor One');
    expect(num.parse(posted['Cost (PKR)']!), 246400);
    expect(posted['Cost priced at'],
        'SAR 400 × 2 rooms × 4 nights = SAR 3,200 at 77 = PKR 246,400');
    expect(posted['Vendor bill'], 'MF-INV-20261222-0003-COST-1');
    expect(f.rows[0]['Cost (PKR)'], '');
  });

  testWidgets('a price that waits for its rooms is its rate, and no amount',
      (t) async {
    final waits = perRoomNight(470, rooms: 0);
    final b = await _open(t, profit: true, server: FakeImportServer(stays: [
      stay(9, 'Traveller Eight', rooms: 0, pricing: waits, cost: {
        'vendorId': 'VN3', 'vendorName': 'Test Vendor One', 'costPkr': 0,
        'pricing': perRoomNight(400, rooms: 0),
      }),
    ]));
    await _tap(t, 'posting-download');
    final r = _read(b).rows.single;
    expect(waits['words'], contains('0 rooms'));
    expect((r['Sale amount (PKR)'], r['Priced at']),
        ('', 'SAR 470 per room per night at 77'));
    expect((r['Cost (PKR)'], r['Cost priced at']),
        ('', 'SAR 400 per room per night at 77'));
  });

  testWidgets('shown profit, but not a login that may post: no cost column, '
      'the server sends it none', (t) async {
    final b = await _open(t,
        profit: true, server: FakeImportServer()..canPost = false);
    await _tap(t, 'posting-download');
    expect(_read(b).heads, [..._hotel, ..._rest]);
  });

  testWidgets('only the rows on the screen: the view, the account and the '
      'search, and the file says so', (t) async {
    final b = await _open(t);
    await t.enterText(_key('posting-search'), 'traveller two');
    await t.pumpAndSettle();
    await _tap(t, 'posting-download');
    var f = _read(b);
    expect([for (final r in f.rows) r['Guest name']], ['Traveller Two']);
    expect(num.parse(f.rows.single['Nights']!), 6);
    expect(f.title, 'Hotel · All imported · search "traveller two" · 1 entry · '
        '${dayOf(DateTime.now())}');
    b.files.clear();
    await t.enterText(_key('posting-search'), '');
    await t.pumpAndSettle();
    await _tap(t, 'posting-view-failed');
    await _tap(t, 'posting-download');
    f = _read(b);
    expect([for (final r in f.rows) r['Guest name']], ['Traveller Five']);
    expect(b.files.single.$1, startsWith('mavensfly-hotel-failed-'));
  });

  testWidgets('from View More as well, as that page is filtered', (t) async {
    final b = await _open(t);
    await _tap(t, 'posting-view-more');
    await t.enterText(_key('posting-full-search'), 'four');
    await t.pumpAndSettle();
    await _tap(t, 'posting-full-download');
    expect([for (final r in _read(b).rows) r['Guest name']],
        ['Traveller Four']);
  });

  testWidgets('no row on the screen: nothing to download', (t) async {
    final b = await _open(t, server: FakeImportServer(stays: []));
    expect(t.widget<OutlinedButton>(_key('posting-download')).onPressed,
        isNull);
    expect(b.files, isEmpty);
  });

  testWidgets('on an iPhone the file waits in "Your file is ready" for a '
      'fresh tap', (t) async {
    final b = await _open(t, iPhone: true, size: const Size(390, 844));
    await _tap(t, 'posting-more');
    await _tap(t, 'posting-download');
    expect(_key('file-ready-sheet'), findsOneWidget);
    expect(b.files, isEmpty);
    await t.tap(_key('file-ready-share'));
    await t.pumpAndSettle();
    expect(b.shared.single, endsWith('.xlsx'));
    expect(_read(b).rows, hasLength(7));
  });

  test('a visa: the dates tracking reads, wherever they were typed, and no '
      'nights', () {
    final row = PostingRow.fromJson(const {
      'id': 'v1', 'line': 2, 'state': 'imported',
      'fields': {'name': 'Traveller One', 'visaType': 'Umrah', 'nights': '',
        'travelDate': '', 'returnDate': '', 'salePkr': 45000},
      'travel': {'departure': '2027-01-10', 'return': '2027-01-25'},
      'pricedAt': {'currency': 'SAR', 'amount': 600, 'rate': 75},
      'reasons': ['Agent not selected'],
      'status': {'import': 'Imported', 'allocation': 'Not Allocated',
        'posting': 'Not Posted to Agent Account', 'payment': ''},
    });
    final f = postingSheetFile(
        const PostingBoard(
            service: 'visa',
            fields: [
              PostingField('name', 'Passenger name', 'text', true),
              PostingField('visaType', 'Visa type', 'text', true),
              PostingField('travelDate', 'Travel date', 'date', false),
              PostingField('returnDate', 'Return date', 'date', false),
              PostingField('agent', 'Agent', 'text', false),
              PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
            ],
            template: [],
            rows: [],
            agents: [],
            batches: [],
            services: [],
            canImport: true,
            canPost: true),
        [row],
        showCost: false);
    expect(f.headers, isNot(contains('Nights')));
    String of(String h) => f.rows.single[f.headers.indexOf(h)];
    expect(of('Travel date'), '2027-01-10');
    expect(of('Return date'), '2027-01-25');
    expect(of('Priced at'), 'SAR 600 at ROE 75');
    expect(f.types[f.headers.indexOf('Travel date')], XlsxType.date);
    expect(f.headers.where((h) => h.startsWith('Sale')), hasLength(1));
  });
}
