// Pictures for the owner (22 Dec): the Posting Center's top tick, the
// per-row Delete / Set aside icon and the CEO's bulk Delete. Written to
// build/test-output/posting-rows-delete/. Production console theme.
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
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;

import 'support/test_output.dart';

PostingRow _row(String id, String name,
        {String agent = '', int sale = 45000, String invoice = '',
        String state = 'imported', String payment = '',
        List<String> missing = const [],
        List<PostingEdit> edits = const [],
        List<PostingReversal> reversals = const [],
        num invoiceTotal = 0,
        num paid = 0}) =>
    PostingRow(
      id: id,
      missing: missing,
      line: int.parse(id),
      fields: {
        'name': name,
        'passportNumber': 'AB123456$id',
        'visaType': 'Umrah',
        'salePkr': sale,
      },
      errors: state == 'failed' ? ['Passport number is missing.'] : [],
      state: state,
      agentId: agent.isEmpty ? '' : 'AG1',
      agentName: agent,
      importedAt: '2026-12-12T08:00:00Z',
      source: 'group.xlsx',
      postingRef: invoice.isEmpty ? '' : 'MF-PST-20261212-0001',
      invoice: invoice,
      postedBy: invoice.isEmpty ? '' : 'accounts@x',
      postedAt: invoice.isEmpty ? '' : '2026-12-12T09:00:00Z',
      paidPkr: paid,
      edits: edits,
      reversals: reversals,
      invoiceTotalPkr: invoiceTotal,
      importStatus: state == 'failed' ? 'Failed' : 'Imported',
      allocation: state == 'failed'
          ? ''
          : agent.isEmpty
              ? 'Not Allocated'
              : 'Allocated',
      posting: state == 'failed'
          ? ''
          : invoice.isEmpty
              ? 'Not Posted to Agent Account'
              : 'Posted to Agent Account',
      payment: payment,
      block: state == 'failed'
          ? 'It failed its checks.'
          : agent.isEmpty
              ? 'No agent is allocated.'
              : sale <= 0
                  ? 'The sale amount is missing.'
                  : '',
    );

class _FakeApi implements ServicePostingApi {
  /// Delete (owner, 22 Dec): like the server, a posted row stays.
  @override
  Future<({int done, int skipped, int posted})> delete(
      List<String> ids) async {
    calls.add('delete ${ids.join(',')}');
    final posted = rows.where((r) => ids.contains(r.id) && r.posted).length;
    rows = [
      for (final r in rows)
        if (!ids.contains(r.id) || r.posted) r,
    ];
    return (done: ids.length - posted, skipped: posted, posted: posted);
  }

  _FakeApi(this.rows,
      {this.canPost = true, this.canDelete = false, this.stuckResult});
  List<PostingRow> rows;
  final bool canPost;
  final bool canDelete;
  final ({List<StuckRow> stuck, List<StuckRow> manual})? stuckResult;
  final calls = <String>[];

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
        rows: rows,
        agents: const [
          PostingAgent('AG1', 'Al Noor Travels'),
          PostingAgent('AG2', 'Gill Travel'),
        ],
        customers: const [PostingAgent('CU1', 'Walk-in Customer')],
        vendors: const [PostingAgent('VN1', 'kashif MTTL')],
        batches: const [
          PostingBatch('group.xlsx', 'Nida', '2026-12-12T08:00:00Z', 4, 3, 1, 0)
        ],
        services: const ['visa', 'ticket', 'hotel', 'transport'],
        canImport: true,
        canPost: canPost,
        canDelete: canDelete,
      );

  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun,
      Map<String, String> accounts = const {}}) async {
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
      String? description}) async {
    calls.add('update $id ${fields['salePkr']}');
    return const [];
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    calls.add('allocate ${ids.join(',')} $agentId reject=$reject');
    rows = [
      for (final r in rows)
        ids.contains(r.id)
            ? reject
                ? _row(r.id, r.text('name'), state: 'rejected')
                : _row(r.id, r.text('name'), agent: 'Al Noor Travels')
            : r,
    ];
    return (done: ids.length, skipped: 0);
  }

  @override
  Future<int> reverse(String invoice, String reason) async {
    calls.add('reverse $invoice $reason');
    rows = [
      for (final r in rows)
        r.invoice == invoice
            ? _row(r.id, r.text('name'), agent: r.agentName)
            : r,
    ];
    return 2;
  }

  @override
  Future<PostedEdit> editPosted(String id,
      {required String agentId,
      required Map<String, String> fields,
      ({String vendorId, num costPkr})? cost,
      PostingFx? costFx,
      bool clearCost = false,
      String reason = '',
      TravelSeen? travelSeen}) async {
    final names = {
      'AG1': 'Al Noor Travels',
      'AG2': 'Gill Travel',
      'CU1': 'Walk-in Customer'
    };
    final sale = int.tryParse(fields['salePkr'] ?? '') ?? 0;
    calls.add('editPosted $id agent=$agentId sale=$sale '
        'cost=${cost?.vendorId}/${cost?.costPkr} clear=$clearCost '
        'reason=$reason');
    final before = rows.firstWhere((r) => r.id == id);
    final moved = agentId != before.agentId;
    rows = [
      for (final r in rows)
        r.id == id
            ? _row(r.id, fields['name'] ?? r.text('name'),
                agent: names[agentId] ?? '',
                sale: sale,
                invoice: moved ? 'MF-INV-20261221-0009' : r.invoice,
                payment: 'Payment Pending',
                invoiceTotal: sale)
            : r,
    ];
    return (
      invoice: moved ? 'MF-INV-20261221-0009' : before.invoice,
      agentName: names[agentId] ?? '',
      amountPkr: sale,
      moved: moved,
      bill: '',
      billPkr: 0,
      vendorName: '',
      voidedBill: '',
    );
  }

  @override
  Future<PostingSummary> summary() async => PostingSummary(
          all: PostingCount(
              total: rows.length,
              unposted: rows.where((r) => !r.posted).length,
              posted: rows.where((r) => r.posted).length),
          services: {
            'visa': PostingCount(unposted: rows.where((r) => !r.posted).length)
          },
          labels: const {
            'visa': 'Visa',
            'ticket': 'Ticket'
          });

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
      String service) async {
    // Not recorded: the alert fetches this by itself on load.
    if (stuckResult != null) return stuckResult!;
    return (stuck: const <StuckRow>[], manual: const <StuckRow>[]);
  }

  @override
  Future<int> reconcileStuck(List<String> ids) async {
    calls.add('reconcileStuck ${ids.join(',')}');
    rows = [
      for (final r in rows)
        ids.contains(r.id) ? _row(r.id, r.text('name')) : r,
    ];
    return ids.length;
  }

  @override
  Future<ManualResolved> manualResolve(String id, String action,
          {String invoice = '',
          bool notOnInvoice = false,
          StuckLine? line}) async =>
      (name: '', agentName: '', invoice: '', amountPkr: 0, wasPkr: 0);

  (String, String) travel = ('', '');
  (Map<String, PostingFx>, Map<String, PostingFx>) fx = ({}, {});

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
      String description = ''}) async {
    travel = (departure, returnDate);
    fx = (rateFx, costFx);
    calls.add('post ${ids.join(',')}'
        '${agentId.isEmpty ? '' : ' agent=$agentId'}'
        ' rates=${ids.map((i) => rates[i]).join(',')}');
    rows = [
      for (final r in rows)
        ids.contains(r.id)
            ? _row(r.id, r.text('name'),
                agent: r.agentName,
                invoice: 'MF-INV-20261212-0001',
                payment: 'Payment Pending')
            : r,
    ];
    return PostingOutcome(postings: [
      PostingDone('MF-PST-20261212-0001', 'MF-INV-20261212-0001',
          'Al Noor Travels', ids.length, ids.length * 45000),
    ], already: 0);
  }
}

/// The visa board as the server sends it since 19 Dec: the owner's
/// import format, Passenger name, Passport number, Visa type, Gender.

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
    testOutputFile('posting-rows-delete/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<_FakeApi> _pumpShot(WidgetTester t, List<PostingRow> rows, Size size
    ,
    {bool canDelete = false}) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _FakeApi(rows, canPost: true, canDelete: canDelete, stuckResult: null);
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(api),
      travellerFilePickerProvider.overrideWithValue(() async => (
            name: 'travellers.csv',
            bytes: Uint8List.fromList(utf8.encode('Traveller name\n')),
          )),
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
  return api;
}

final _rows = [
  _row('1', 'Ahmed Raza Khan'),
  _row('2', 'Fatima Noor'),
  _row('3', 'Bilal Ahmed'),
  _row('4', 'Zainab Ali', state: 'failed'),
];

void main() {
  testWidgets('laptop, CEO: the top tick marks all four; Delete in the bar; '
      'the confirmation', (t) async {
    await _pumpShot(t, _rows, const Size(1500, 900), canDelete: true);
    await t.ensureVisible(find.byKey(const ValueKey('posting-tick-all')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pumpAndSettle();
    expect(find.textContaining('4 ticked'), findsOneWidget);
    await _shot(t, 'after-laptop-tickall.png');
    await t.tap(find.byKey(const ValueKey('posting-delete-picked')));
    await t.pumpAndSettle();
    expect(find.text('Delete 4 traveller rows?'), findsOneWidget);
    await _shot(t, 'after-laptop-confirm.png');
  });

  testWidgets('phone, CEO: the top tick marks all four; Delete in the bar',
      (t) async {
    await _pumpShot(t, _rows, const Size(430, 900), canDelete: true);
    await t.ensureVisible(find.byKey(const ValueKey('posting-tick-all')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pumpAndSettle();
    expect(find.textContaining('4 ticked'), findsOneWidget);
    await _shot(t, 'after-phone-tickall.png');
  });

  testWidgets('laptop, staff: the row icon is Set aside and says nothing is '
      'deleted; no Delete button', (t) async {
    await _pumpShot(t, _rows, const Size(1500, 900));
    expect(find.byKey(const ValueKey('posting-delete-picked')), findsNothing);
    await t.tap(find.byKey(const ValueKey('posting-delete-2')));
    await t.pumpAndSettle();
    expect(find.text('Set this row aside as Rejected?'), findsOneWidget);
    await _shot(t, 'after-laptop-staff-setaside.png');
  });
}
