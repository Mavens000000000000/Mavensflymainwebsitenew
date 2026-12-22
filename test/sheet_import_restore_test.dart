// Owner, 22 Dec: Recent 10 entries were put in Sheet import and its
// pinned header pushed import/search/allocate off the screen. They
// belong in Bookings & payments; Sheet import stands whole again,
// search big and first, everything in one glance.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart'
    show myBookingsProvider;
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

PostingRow _row(String id, String name, {String agent = ''}) => PostingRow(
      id: id,
      missing: const [],
      line: int.parse(id),
      fields: {
        'name': name,
        'passportNumber': 'AB123456$id',
        'visaType': 'Umrah',
        'salePkr': 45000,
      },
      errors: const [],
      state: 'imported',
      agentId: const {
        'Al Noor Travels': 'AG1',
        'Gill Travel': 'AG2',
      }[agent] ??
          '',
      agentName: agent,
      importedAt: '2026-12-12T08:00:00Z',
      source: 'group.xlsx',
      postingRef: '',
      invoice: '',
      postedBy: '',
      postedAt: '',
      paidPkr: 0,
      edits: const [],
      reversals: const [],
      invoiceTotalPkr: 0,
      importStatus: 'Imported',
      allocation: agent.isEmpty ? 'Not Allocated' : 'Allocated',
      posting: 'Not Posted to Agent Account',
      payment: '',
      block: agent.isEmpty ? 'No agent is allocated.' : '',
    );

class _Api implements ServicePostingApi {
  @override
  Future<({int done, int skipped, int posted})> delete(List<String> ids) async =>
      (done: ids.length, skipped: 0, posted: 0);

  final calls = <String>[];

  /// The account each row was given: the server keeps it.
  final _given = <String, String>{};
  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
        service: service,
        fields: const [
          PostingField('name', 'Traveller name', 'text', true),
          PostingField('passportNumber', 'Passport number', 'passport', true),
          PostingField('visaType', 'Visa type', 'text', true),
          PostingField('agent', 'Agent', 'text', false),
          PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
        ],
        template: const [
          ['Traveller name'],
          ['']
        ],
        rows: [
          _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
          _row('2', 'Sara Raza', agent: _given['2'] ?? ''),
          _row('3', 'Bilal Khan', agent: _given['3'] ?? ''),
        ],
        agents: const [
          PostingAgent('AG1', 'Al Noor Travels'),
          PostingAgent('AG2', 'Gill Travel'),
        ],
        customers: const [PostingAgent('CU1', 'Walk-in Customer')],
        vendors: const [PostingAgent('VN1', 'kashif MTTL')],
        batches: const [
          PostingBatch('group.xlsx', 'Nida', '2026-12-12T08:00:00Z', 3, 3, 0, 0)
        ],
        services: const ['visa', 'ticket', 'hotel', 'transport'],
        canImport: true,
        canPost: true,
      );
  @override
  Future<ImportResult> import(String s, String src, List<List<String>> t,
      {required bool dryRun}) async {
    calls.add('import dry=$dryRun');
    return ImportResult(2, 2, 0, 0, [
      for (var i = 1; i < t.length; i++)
        PreviewRow(i + 1, {'name': t[i].first}, const [], '', ''),
    ]);
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    calls.add('allocate ${ids.join(',')} $agentId');
    for (final id in ids) {
      _given[id] = agentId == 'AG2' ? 'Gill Travel' : 'Al Noor Travels';
    }
    return (done: ids.length, skipped: 0);
  }

  @override
  Future<PostingSummary> summary() async => const PostingSummary(
        all: PostingCount(total: 3, unposted: 3, ready: 1, noAgent: 2),
        services: {'visa': PostingCount(unposted: 3)},
        labels: {'visa': 'Visa'},
      );
  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String s) async =>
      (stuck: const <StuckRow>[], manual: const <StuckRow>[]);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _fonts() async {
  Future<void> load(String f, String file) async {
    final l = FontLoader(f)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await l.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  for (final root in [
    '${Platform.environment['HOME']}/flutter-sdk/flutter',
    '${Platform.environment['HOME']}/workspace/.flutter-sdk/flutter',
  ]) {
    final f = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (f.existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
      await icons.load();
      break;
    }
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  await t.pump();
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('../screenshots').createSync(recursive: true);
    File('../screenshots/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets(
      'sheet import whole again: search, import, allocate, post in view; '
      'no recent entries here', (t) async {
    await t.runAsync(_fonts);
    // The owner's laptop size: everything must stand in one glance.
    t.view.physicalSize = const Size(1366, 768);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api();
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(api),
        profitVisibleProvider.overrideWithValue(true),
        travellerFilePickerProvider.overrideWithValue(() async => (
              name: 'group.csv',
              bytes: Uint8List.fromList(utf8.encode(
                  'Traveller name,Passport number,Visa type\n'
                  'Ali,AB1234567,Umrah\nSara,AB1234568,Umrah\n')),
            )),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(
            body: Column(children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(children: [
                  Text('Bookings & payments'),
                  SizedBox(width: 24),
                  Text('Sheet import (B2B & B2C)',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
              Expanded(child: ServicePostingScreen(embedded: true)),
            ]),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();

    // Recent entries are NOT in Sheet import any more.
    expect(find.byType(RecentEntriesCard), findsNothing);
    expect(find.text('Recent 10 entries'), findsNothing);

    // Search, import, template, agent, allocate, post: all on screen.
    for (final k in [
      'posting-search',
      'posting-agent-filter',
      'posting-template',
      'posting-import',
      'posting-agent',
      'posting-allocate',
      'posting-post',
    ]) {
      final f = find.byKey(ValueKey(k));
      expect(f, findsOneWidget, reason: k);
      final rect = t.getRect(f);
      expect(rect.bottom, lessThanOrEqualTo(768), reason: '$k in view');
      expect(rect.top, greaterThanOrEqualTo(0), reason: k);
    }
    // Rows themselves stand below the actions, not squeezed away.
    expect(find.text('Sara Raza'), findsOneWidget);
    await _shot(t, '01-sheet-import-restored.png');

    // Name search works.
    await t.enterText(find.byKey(const ValueKey('posting-search')), 'Sara');
    await t.pumpAndSettle();
    expect(find.text('Sara Raza'), findsOneWidget);
    expect(find.text('Bilal Khan'), findsNothing);
    await t.enterText(find.byKey(const ValueKey('posting-search')), '');
    await t.pumpAndSettle();

    // Tick, choose agent, allocate (move into the agent account).
    await t.tap(find.text('Sara Raza'));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-agent')));
    await t.pumpAndSettle();
    await t.tap(find.text('Gill Travel').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-allocate')));
    await t.pumpAndSettle();
    expect(api.calls, contains('allocate 2 AG2'));

    // View More: a whole new full-screen travellers page, adjust
    // buttons on top (owner, 22 Dec).
    await t.tap(find.byKey(const ValueKey('posting-view-more')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-full-page')), findsOneWidget);
    for (final k in [
      'posting-full-search',
      'posting-full-picked',
      'posting-full-agent',
      'posting-full-allocate',
      'posting-full-post',
      'posting-full-costing',
    ]) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    expect(find.text('Sara Raza'), findsWidgets);
    await _shot(t, '03-view-more-full-screen.png');
    // Select there, choose the agent account, allocate from the top.
    await t.tap(find.text('Bilal Khan').last);
    await t.pump();
    expect(find.textContaining('2 selected'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-full-agent')));
    await t.pumpAndSettle();
    await t.tap(find.text('Gill Travel').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-full-allocate')));
    await t.pumpAndSettle();
    expect(api.calls, contains('allocate 2,3 AG2'));
    // Add costing opens the posting dialog with vendor + cost.
    await t.tap(find.byKey(const ValueKey('posting-full-costing')));
    await t.pumpAndSettle();
    expect(find.text('Vendor for all'), findsWidgets);
    expect(find.text('Cost for all (PKR)'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-full-close')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-full-page')), findsNothing);

    // Import opens its check first.
    await t.tap(find.byKey(const ValueKey('posting-import')));
    await t.pumpAndSettle();
    expect(api.calls, contains('import dry=true'));
  });

  testWidgets('recent 10 entries stand in Bookings & payments',
      (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1366, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final jv = FinTxn(
      id: 'j1',
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 22),
      debitAccountId: kCashId,
      creditAccountId: kAccountsReceivableId,
      amountPkr: 82795,
      partyId: 'a1',
      refNo: 'JV-1042',
      description: 'refund processed into Gill Travel account',
      createdAt: DateTime(2026, 12, 22, 4, 10),
    );
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(_Api()),
        staffSelfProvider.overrideWith((ref) => Stream.value(
            const StaffMember(
                email: 'ceo@x.com',
                name: 'CEO',
                department: Department.superAdmin))),
        finPermsProvider.overrideWithValue(const FinanceUser(
            email: 'ceo@x.com',
            admin: true,
            role: 'financeManager',
            perms: {
              'view': true,
              'post': true,
              'export': true,
              'edit': true,
              'void': true,
              'parties': true
            })),
        finTxnsProvider.overrideWith((ref) => Stream.value([jv])),
        partiesProvider.overrideWith((ref) => Stream.value(
            const [Party(id: 'a1', name: 'Gill Travel', type: 'agent')])),
        invoicesProvider.overrideWith((ref) => Stream.value(const [])),
        finAccountsProvider.overrideWith((ref) => Stream.value(const [
              FinAccount(
                  id: kAccountsReceivableId,
                  name: 'Accounts Receivable',
                  type: AccountType.asset),
              FinAccount(
                  id: kCashId, name: 'Cash in Hand', type: AccountType.asset),
            ])),
        myBookingsProvider.overrideWithValue(const []),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(body: PostingCenterScreen()),
        ),
      ),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Bookings & payments'), findsOneWidget);
    expect(find.text('Sheet import (B2B & B2C)'), findsOneWidget);
    expect(find.byType(RecentEntriesCard), findsOneWidget);
    expect(find.text('Recent 10 entries'), findsOneWidget);
    await _shot(t, '02-recent-in-bookings-payments.png');
  });
}
