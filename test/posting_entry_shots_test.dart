// Owner, 21 Dec: Posting Center posted entry — View popup with the
// whole detail and Edit inside it (account move, rate, details,
// vendor cost). Screenshots for approval, production console theme.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;

import 'support/test_output.dart';

PostingRow _posted(String id, String name, String passport,
        {bool dates = true}) =>
    PostingRow(
      id: id,
      line: int.parse(id),
      fields: {
        'name': name,
        'passportNumber': passport,
        'nationality': 'Pakistan',
        'country': 'Saudi Arabia',
        'visaType': 'Umrah',
        'gender': 'Male',
        'travelDate': dates ? '2026-12-24' : '',
        'returnDate': dates ? '2027-01-08' : '',
        'salePkr': 45000,
      },
      errors: const [],
      state: 'imported',
      agentId: 'AG1',
      agentName: 'Al Noor Travels',
      importedAt: '2026-12-20T08:00:00Z',
      importedBy: 'accounts@mavensflytravel.com',
      source: 'visas-dec.xlsx',
      postingRef: 'MF-PST-20261220-0004',
      invoice: 'MF-INV-20261220-0007',
      postedBy: 'Accounts Manager',
      postedAt: '2026-12-20T11:30:00Z',
      paidPkr: 50000,
      invoiceTotalPkr: 135000,
      importStatus: 'Imported',
      allocation: 'Allocated',
      posting: 'Posted to Agent Account',
      payment: 'Partially Paid',
      block: '',
      costVendorId: 'VN1',
      costVendor: 'kashif MTTL',
      costPkr: 36190,
      allocatedBy: 'accounts@mavensflytravel.com',
      allocatedAt: '2026-12-20T09:00:00Z',
      edits: const [
        PostingEdit(
            by: 'CEO',
            at: '2026-12-21T10:15:00Z',
            reason: 'rate corrected',
            changed: ['Sale amount (PKR)'],
            fromAgent: 'Al Noor Travels',
            toAgent: 'Al Noor Travels',
            fromAmountPkr: 47000,
            toAmountPkr: 45000,
            fromInvoice: 'MF-INV-20261220-0007',
            toInvoice: 'MF-INV-20261220-0007'),
      ],
    );

class _Api implements ServicePostingApi {
  @override
  Future<({int done, int skipped, int posted})> delete(List<String> ids) async =>
      (done: ids.length, skipped: 0, posted: 0);

  final rows = [
    _posted('1', 'Ali Raza', 'AB1234567'),
    _posted('2', 'Sara Raza', 'CD7654321', dates: false),
    _posted('3', 'Bilal Khan', 'EF9876543'),
  ];

  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
        service: service,
        fields: const [
          PostingField('name', 'Passenger name', 'text', true),
          PostingField('passportNumber', 'Passport number', 'passport', true),
          PostingField('nationality', 'Nationality', 'text', false,
              need: true),
          PostingField('country', 'Visa country', 'text', false, need: true),
          PostingField('visaType', 'Visa type', 'text', true),
          PostingField('gender', 'Gender', 'gender', false, need: true),
          PostingField('travelDate', 'Travel date', 'date', false),
          PostingField('returnDate', 'Return date', 'date', false),
          PostingField('agent', 'Agent', 'text', false),
          PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
          PostingField('note', 'Note', 'text', false),
        ],
        template: const [
          ['Passenger name'],
          [''],
        ],
        rows: rows,
        agents: const [
          PostingAgent('AG1', 'Al Noor Travels', code: 'AG-0001'),
          PostingAgent('AG2', 'Gill Travel', code: 'AG-0002'),
        ],
        customers: const [
          PostingAgent('CU1', 'Walk-in Customer', code: 'CU-0001')
        ],
        vendors: const [PostingAgent('VN1', 'kashif MTTL', code: 'VN-0007')],
        batches: const [],
        services: const ['visa', 'ticket', 'hotel', 'transport'],
        canImport: true,
        canPost: true,
      );

  @override
  Future<PostingSummary> summary() async => const PostingSummary(
      all: PostingCount(total: 3, posted: 3),
      services: {'visa': PostingCount(total: 3, posted: 3)},
      labels: {'visa': 'Visa'});

  @override
  Future<PostedEdit> editPosted(String id,
          {required String agentId,
          required Map<String, String> fields,
          ({String vendorId, num costPkr})? cost,
          PostingFx? costFx,
          bool clearCost = false,
          String reason = '',
          TravelSeen? travelSeen}) async =>
      (invoice: 'MF-INV-20261220-0007',
          agentName: 'Al Noor Travels',
          amountPkr: 45000,
          moved: false,
          bill: '',
          billPkr: 0,
          vendorName: '',
          voidedBill: '');

  @override
  Future<ImportResult> import(String service, String source,
          List<List<String>> table,
          {required bool dryRun,
          Map<String, String> accounts = const {}}) async =>
      const ImportResult(0, 0, 0, 0, []);

  @override
  Future<List<String>> update(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description}) async =>
      const [];

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
          {bool reject = false}) async =>
      (done: ids.length, skipped: 0);

  @override
  Future<PostingOutcome> post(List<String> ids,
          {String agentId = '',
          Map<String, num> rates = const {},
          Map<String, ({String vendorId, num costPkr})> costs = const {},
          Map<String, PostingFx> rateFx = const {},
          Map<String, PostingFx> costFx = const {},
          String departure = '',
          String returnDate = '',
          List<String> datesOver = const [],
          String description = ''}) async =>
      const PostingOutcome(postings: [], already: 0);

  @override
  Future<int> reverse(String invoice, String reason) async => 0;

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String service) async =>
      (
        stuck: const [
          StuckRow(
              id: '1',
              name: 'Ali Raza',
              passport: 'AB1234567',
              agentName: 'Al Noor Travels',
              amountPkr: 45000,
              invoice: 'MF-INV-20261220-0007',
              paidPkr: 50000,
              reason: 'Taken off the invoice'),
          StuckRow(
              id: '2',
              name: 'Sara Raza',
              passport: 'CD7654321',
              agentName: 'Al Noor Travels',
              amountPkr: 45000,
              invoice: 'MF-INV-20261220-0007',
              paidPkr: 50000,
              reason: 'Taken off the invoice'),
        ],
        manual: const [
          StuckRow(
              id: '3',
              name: 'Bilal Khan',
              passport: 'EF9876543',
              agentName: 'Al Noor Travels',
              amountPkr: 45000,
              invoice: 'MF-INV-20261220-0007',
              paidPkr: 50000,
              reason:
                  'Line cannot be identified for certain — check manually'),
        ],
      );

  @override
  Future<int> reconcileStuck(List<String> ids) async => 0;

  @override
  Future<ManualResolved> manualResolve(String id, String action,
          {String invoice = '',
          bool notOnInvoice = false,
          StuckLine? line}) async =>
      (name: '', agentName: '', invoice: '', amountPkr: 0, wasPkr: 0);
}

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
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
      find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('posting-entry/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('posted list, view popup, edit inside view', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1600, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(_Api()),
        travellerFilePickerProvider.overrideWithValue(() async =>
            (name: 'visas.csv', bytes: Uint8List(0))),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(body: ServicePostingScreen()),
        ),
      ),
    ));
    await t.pumpAndSettle();
    // Big red alert banner + sign on the undated posted visa.
    expect(find.byKey(const ValueKey('posting-missing-dates-alert')),
        findsOneWidget);
    expect(find.textContaining('NO TRAVEL DATES'), findsWidgets);
    await t.tap(find.byKey(const ValueKey('posting-view-posted')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-no-dates-2')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('posting-view-1')), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('posting-view-1')));
    await t.pumpAndSettle();
    await _shot(t, '01-posted-list-view-button.png');
    await t.tap(find.byKey(const ValueKey('posting-view-1')));
    await t.pumpAndSettle();
    expect(find.text('ACCOUNT & AMOUNT'), findsOneWidget);
    // Account, selling rate and posting reference are never blank on
    // a posted row (owner screenshot 21 Dec: all three showed —).
    expect(find.text('Al Noor Travels'), findsWidgets);
    expect(find.textContaining('45,000'), findsWidgets);
    expect(find.text('MF-PST-20261220-0004'), findsOneWidget);
    expect(find.byKey(const ValueKey('posting-entry-edit')), findsOneWidget);
    await _shot(t, '02-view-popup-full-detail.png');
    await t.tap(find.byKey(const ValueKey('posting-entry-edit')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-entry-agent')), findsOneWidget);
    expect(find.byKey(const ValueKey('posting-entry-save')), findsOneWidget);
    await _shot(t, '03-edit-inside-view.png');
  });

  testWidgets('stuck rows reconcile preview', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1600, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(_Api()),
        travellerFilePickerProvider.overrideWithValue(() async =>
            (name: 'visas.csv', bytes: Uint8List(0))),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(body: ServicePostingScreen()),
        ),
      ),
    ));
    await t.pumpAndSettle();
    // The alert shows by itself on load — no click, no searching.
    expect(find.byKey(const ValueKey('posting-sync-alert')), findsOneWidget);
    expect(find.textContaining('manual check'), findsWidgets);
    await _shot(t, '05-sync-alert-banner.png');
    await t.ensureVisible(find.byKey(const ValueKey('posting-stuck-rows')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-stuck-rows')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('manual-check-dialog')),
        findsOneWidget);
    expect(find.textContaining('Need a manual check'), findsOneWidget);
    expect(find.textContaining('Why here:'), findsWidgets);
    expect(find.byKey(const ValueKey('posting-stuck-approve')),
        findsOneWidget);
    await _shot(t, '04-stuck-rows-reconcile-preview.png');
  });
}
