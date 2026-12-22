import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;
import 'package:mavensfly/features/admin/widgets/admin_responsive.dart';

import 'support/test_output.dart';

PostingRow _row(int i) => PostingRow(
  id: '$i',
  missing: const [],
  line: i,
  fields: {
    'name': 'Traveller $i',
    'passportNumber': 'AB${1000000 + i}',
    'visaType': 'Umrah',
    'gender': i.isEven ? 'Male' : 'Female',
    'salePkr': 45000,
  },
  errors: const [],
  state: 'imported',
  agentId: '',
  agentName: '',
  importedAt: '2026-12-19T08:00:00Z',
  source: 'group.xlsx',
  postingRef: '',
  invoice: '',
  postedBy: '',
  postedAt: '',
  paidPkr: 0,
  importStatus: 'Imported',
  allocation: 'Not Allocated',
  posting: 'Not Posted to Agent Account',
  payment: '',
  block: 'No agent is allocated.',
);

class _Api implements ServicePostingApi {
  @override
  Future<({int done, int skipped, int posted})> delete(List<String> ids) async =>
      (done: ids.length, skipped: 0, posted: 0);

  _Api(this.rows);
  final List<PostingRow> rows;
  final calls = <String>[];

  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
    service: service,
    fields: const [
      PostingField('name', 'Passenger name', 'text', true),
      PostingField('passportNumber', 'Passport number', 'passport', true),
      PostingField('visaType', 'Visa type', 'text', true),
      PostingField('gender', 'Gender', 'text', true),
    ],
    template: const [
      ['Passenger name', 'Passport number', 'Visa type', 'Gender'],
      ['', '', '', ''],
    ],
    rows: rows,
    agents: const [PostingAgent('AG1', 'Al Noor Travels')],
    customers: const [PostingAgent('CU1', 'Walk-in Customer')],
    batches: const [],
    services: const ['visa', 'ticket', 'hotel', 'transport'],
    canImport: true,
    canPost: true,
  );

  @override
  Future<ImportResult> import(
    String service,
    String source,
    List<List<String>> table, {
    required bool dryRun,
    Map<String, String> accounts = const {},
  }) async {
    calls.add('import dry=$dryRun rows=${table.length - 1}');
    return ImportResult(table.length - 1, table.length - 1, 0, 0, [
      for (var i = 1; i < table.length; i++)
        PreviewRow(i + 1, {'name': table[i].first}, const [], '', ''),
    ]);
  }

  @override
  Future<List<String>> update(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description}) async =>
      const [];

  @override
  Future<({int done, int skipped})> allocate(
    List<String> ids,
    String agentId, {
    bool reject = false,
  }) async => (done: ids.length, skipped: 0);

  @override
  Future<int> reverse(String invoice, String reason) async => 0;

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String service) async =>
      (stuck: const <StuckRow>[], manual: const <StuckRow>[]);

  @override
  Future<int> reconcileStuck(List<String> ids) async => 0;

  @override
  Future<ManualResolved> manualResolve(String id, String action,
          {String invoice = '',
          bool notOnInvoice = false,
          StuckLine? line}) async =>
      (name: '', agentName: '', invoice: '', amountPkr: 0, wasPkr: 0);

  @override
  Future<PostedEdit> editPosted(String id,
          {required String agentId,
          required Map<String, String> fields,
          ({String vendorId, num costPkr})? cost,
          PostingFx? costFx,
          bool clearCost = false,
          String reason = '',
          TravelSeen? travelSeen}) async =>
      (invoice: '', agentName: '', amountPkr: 0, moved: false,
          bill: '', billPkr: 0, vendorName: '', voidedBill: '');

  @override
  Future<PostingSummary> summary() async => PostingSummary(
    all: PostingCount(total: rows.length, unposted: rows.length),
    services: {'visa': PostingCount(unposted: rows.length)},
    labels: const {'visa': 'Visa'},
  );

  @override
  Future<PostingOutcome> post(
    List<String> ids, {
    String agentId = '',
    Map<String, num> rates = const {},
    Map<String, ({String vendorId, num costPkr})> costs = const {},
    Map<String, PostingFx> rateFx = const {},
    Map<String, PostingFx> costFx = const {},
    String departure = '',
    String returnDate = '',
    List<String> datesOver = const [],
    String description = '',
  }) async => const PostingOutcome(postings: [], already: 0);
}

/// The Posting Center shell exactly as the owner reaches the sheet:
/// header + tabs in a TablePageColumn, the import screen in the
/// second tab.
Widget _postingCenter({int initial = 0}) => DefaultTabController(
  length: 2,
  initialIndex: initial,
  child: TablePageColumn(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: const [
      Padding(padding: EdgeInsets.all(16), child: Text('Posting Center')),
      TabBar(
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: [
          Tab(key: ValueKey('posting-tab-single'), text: 'Bookings & payments'),
          Tab(
            key: ValueKey('posting-tab-bulk'),
            text: 'Sheet import (B2B & B2C)',
          ),
        ],
      ),
      Expanded(
        child: TabBarView(
          physics: NeverScrollableScrollPhysics(),
          children: [
            Center(child: Text('Bookings')),
            ServicePostingScreen(embedded: true),
          ],
        ),
      ),
    ],
  ),
);

Future<_Api> _pump(
  WidgetTester t,
  Size size,
  int rows, {
  int initial = 0,
  String csv =
      'Passenger name,Passport number,Visa type,Gender\n'
      'Ali Raza,AB1234567,Umrah,Male\n',
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _Api([for (var i = 1; i <= rows; i++) _row(i)]);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(api),
        travellerFilePickerProvider.overrideWithValue(
          () async => (
            name: 'travellers.csv',
            bytes: Uint8List.fromList(utf8.encode(csv)),
          ),
        ),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, ThemeData.light()),
          home: Scaffold(body: _postingCenter(initial: initial)),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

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

Future<void> _shot(WidgetTester t, String name) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('shot')),
  );
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile(
      'costing-single-mechanism-2026-12-20/screenshots/$name',
    ).writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets(
    'sheet import tab opens on a short laptop with 2000 imported rows',
    (t) async {
      await _pump(t, const Size(1366, 768), 2000);
      await t.tap(find.byKey(const ValueKey('posting-tab-bulk')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('posting-import')), findsOneWidget);
      expect(find.text('Traveller 1'), findsOneWidget);
      await t.runAsync(_loadFonts);
      await t.pump();
      await _shot(t, '14-import-sheet-2000-rows-laptop.png');
    },
  );

  testWidgets('sheet import tab opens on a phone with 2000 rows', (t) async {
    await _pump(t, const Size(390, 844), 2000, initial: 1);
    expect(t.takeException(), isNull);
    // The import button sits below the step cards on a phone; the
    // page scrolls to it instead of dying.
    await t.drag(find.byType(NestedScrollView), const Offset(0, -700));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.runAsync(_loadFonts);
    await t.pump();
    await _shot(t, '15-import-sheet-phone.png');
    expect(find.byKey(const ValueKey('posting-import')), findsOneWidget);
  });

  testWidgets('import preview of a large sheet opens and imports', (t) async {
    final csv = StringBuffer(
      'Passenger name,Passport number,Visa type,Gender\n',
    );
    for (var i = 1; i <= 1500; i++) {
      csv.writeln('Traveller $i,AB${1000000 + i},Umrah,Male');
    }
    final api = await _pump(t, const Size(1366, 768), 10, csv: csv.toString());
    await t.tap(find.byKey(const ValueKey('posting-tab-bulk')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-import')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('posting-preview-count')), findsOneWidget);
    expect(find.textContaining('1500 rows:'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-preview-import')));
    await t.pumpAndSettle();
    expect(api.calls, [
      'import dry=true rows=1500',
      'import dry=false rows=1500',
    ]);
  });
}
