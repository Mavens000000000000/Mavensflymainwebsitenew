import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/finance_notes.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show travellerFilePickerProvider;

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
  /// Delete (owner, 22 Dec): like the server, a posted row stays. A
  /// test may dictate the server's answer with [deleteResult].
  ({int done, int skipped, int posted})? deleteResult;
  @override
  Future<({int done, int skipped, int posted})> delete(
      List<String> ids) async {
    calls.add('delete ${ids.join(',')}');
    final posted = rows.where((r) => ids.contains(r.id) && r.posted).length;
    rows = [
      for (final r in rows)
        if (!ids.contains(r.id) || r.posted) r,
    ];
    return deleteResult ??
        (done: ids.length - posted, skipped: posted, posted: posted);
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
    final before = rows.firstWhere((r) => r.id == id);
    // As the server: what was not sent stays as it is.
    final sale =
        int.tryParse(fields['salePkr'] ?? '') ?? before.salePkr.toInt();
    calls.add('editPosted $id agent=$agentId sale=$sale '
        'cost=${cost?.vendorId}/${cost?.costPkr} clear=$clearCost '
        'reason=$reason');
    final moved = agentId.isNotEmpty && agentId != before.agentId;
    rows = [
      for (final r in rows)
        r.id == id
            ? _row(r.id, fields['name'] ?? r.text('name'),
                agent: moved ? names[agentId]! : r.agentName,
                sale: sale,
                invoice: moved ? 'MF-INV-20261221-0009' : r.invoice,
                payment: 'Payment Pending',
                invoiceTotal: sale)
            : r,
    ];
    return (
      invoice: moved ? 'MF-INV-20261221-0009' : before.invoice,
      agentName: moved ? names[agentId]! : before.agentName,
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

/// Answers a posting as the server does when rows changed while the
/// posting window was open: a row the CEO deleted is in none of its
/// lists, one that another desk posted is only counted.
class _MeanwhileApi extends _FakeApi {
  _MeanwhileApi(super.rows,
      {this.deleted = const {}, this.postedElsewhere = const {}});
  final Set<String> deleted, postedElsewhere;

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
    calls.add('post ${ids.join(',')}');
    final done = [
      for (final id in ids)
        if (!deleted.contains(id) && !postedElsewhere.contains(id)) id,
    ];
    rows = [
      for (final r in rows)
        if (!deleted.contains(r.id))
          ids.contains(r.id)
              ? _row(r.id, r.text('name'),
                  agent: r.agentName,
                  invoice: 'MF-INV-20261222-0001',
                  payment: 'Payment Pending')
              : r,
    ];
    return PostingOutcome(postings: [
      if (done.isNotEmpty)
        PostingDone('MF-PST-20261222-0001', 'MF-INV-20261222-0001',
            'Al Noor Travels', done.length, done.length * 45000),
    ], already: ids.where(postedElsewhere.contains).length);
  }
}

/// The visa board as the server sends it since 19 Dec: the owner's
/// import format, Passenger name, Passport number, Visa type, Gender.
class _VisaApi extends _FakeApi {
  _VisaApi(super.rows);
  Map<String, String> saved = const {};

  @override
  Future<PostingBoard> board(String service) async {
    final b = await super.board(service);
    return PostingBoard(
      service: b.service,
      fields: const [
        PostingField('name', 'Passenger name', 'text', true),
        PostingField('passportNumber', 'Passport number', 'passport', true),
        PostingField('nationality', 'Nationality', 'text', false, need: true),
        PostingField('visaType', 'Visa type', 'text', true),
        PostingField('gender', 'Gender', 'gender', false, need: true),
        PostingField('agent', 'Agent', 'text', false),
        PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
      ],
      template: const [
        ['Passenger name', 'Passport number', 'Visa type', 'Gender'],
        ['Muhammad Ali (example)', 'AB1234567', 'Umrah', 'Male'],
      ],
      rows: b.rows,
      agents: b.agents,
      batches: b.batches,
      services: b.services,
      canImport: b.canImport,
      canPost: b.canPost,
    );
  }

  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun,
      Map<String, String> accounts = const {}}) async {
    calls.add('import dry=$dryRun rows=${table.length - 1}');
    const keys = ['name', 'passportNumber', 'visaType', 'gender'];
    return ImportResult(table.length - 1, table.length - 1, 0, 0, [
      for (var i = 1; i < table.length; i++)
        PreviewRow(i + 1, {
          for (var c = 0; c < keys.length && c < table[i].length; c++)
            keys[c]: table[i][c],
        }, const [], '', ''),
    ]);
  }

  @override
  Future<List<String>> update(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description}) async {
    saved = fields;
    return super.update(id, fields);
  }
}

Future<_VisaApi> _pumpVisa(WidgetTester t, List<PostingRow> rows) async {
  t.view.physicalSize = const Size(1800, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _VisaApi(rows);
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(api),
      travellerFilePickerProvider.overrideWithValue(() async => (
            name: 'visas.csv',
            bytes: Uint8List.fromList(utf8.encode(
                'Passenger name,Passport number,Visa type,Gender\n'
                'Ali Raza,AB1234567,Umrah,Male\n'
                'Sara Khan,CD7654321,Visit,Female\n')),
          )),
    ],
    child: const MaterialApp(home: Scaffold(body: ServicePostingScreen())),
  ));
  await t.pumpAndSettle();
  return api;
}

Future<_FakeApi> _pump(WidgetTester t, List<PostingRow> rows,
    {bool canPost = true,
    bool canDelete = false,
    _FakeApi? server,
    ({List<StuckRow> stuck, List<StuckRow> manual})? stuckResult}) async {
  t.view.physicalSize = const Size(1800, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = server ??
      _FakeApi(rows,
          canPost: canPost, canDelete: canDelete, stuckResult: stuckResult);
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(api),
      travellerFilePickerProvider.overrideWithValue(() async => (
            name: 'group.csv',
            bytes: Uint8List.fromList(utf8.encode(
                'Traveller name,Passport number,Visa type\nAli,AB1234567,Umrah\nSara,AB1234568,Umrah\n')),
          )),
    ],
    child: const MaterialApp(home: Scaffold(body: ServicePostingScreen())),
  ));
  await t.pumpAndSettle();
  return api;
}

Finder _chip(String s) =>
    find.byWidgetPredicate((w) => w is StatusChip && w.text == s);

void main() {
  final rows = [
    _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
    _row('2', 'Sara Raza'),
    _row('3', 'Bilal Khan'),
    _row('4', 'No Passport', state: 'failed'),
  ];

  testWidgets('each row shows its separate statuses and the views count',
      (t) async {
    await _pump(t, rows);
    expect(_chip('Allocated'), findsOneWidget);
    expect(_chip('Not Allocated'), findsNWidgets(2));
    expect(_chip('Not Posted to Agent Account'), findsNWidgets(3));
    expect(_chip('Failed'), findsOneWidget);
    expect(find.text('Ready for posting 1'), findsOneWidget);
    expect(find.text('Not allocated 2'), findsOneWidget);
    expect(find.text('Failed or rejected 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('posting-history')), findsOneWidget);
    // The guided steps: the card names the step, and "next" jumps to
    // the first step with work waiting (the failed row here).
    expect(find.text('Next: fix 1 failed'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-next-step')));
    await t.pump();
    expect(find.text('Step 2 · Fix what failed'), findsOneWidget);
    expect(find.text('Next: fix 1 failed'), findsNothing);
    await t.tap(find.byKey(const ValueKey('posting-view-unallocated')));
    await t.pump();
    expect(find.text('Step 3 · Choose the agent or customer'), findsOneWidget);
    expect(find.text('Ali Raza'), findsNothing);
    expect(find.text('Sara Raza'), findsOneWidget);
  });

  testWidgets('tick many, allocate to one agent, post together', (t) async {
    final api = await _pump(t, rows);
    await t.tap(find.text('Sara Raza'));
    await t.tap(find.text('Bilal Khan'));
    await t.pump();
    expect(find.text('2 ticked · PKR 90,000'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-agent')));
    await t.pumpAndSettle();
    await t.tap(find.text('Al Noor Travels').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-allocate')));
    await t.pumpAndSettle();
    expect(api.calls, contains('allocate 2,3 AG1 reject=false'));
    expect(find.text('Ready for posting 3'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-post')));
    await t.pumpAndSettle();
    // The posting screen: every row with its rate, the total, one press.
    expect(find.byKey(const ValueKey('post-total')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const ValueKey('post-total'))).data, 'PKR 135,000');
    // The top tick marks the failed row too (owner, 22 Dec); the
    // posting holds it with its reason and posts the three ready ones.
    expect(t.widget<Text>(find.byKey(const ValueKey('post-held'))).data, '1');
    await t.tap(find.byKey(const ValueKey('post-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'post 1,2,3 agent=AG1 rates=45000,45000,45000');
    // The failed row is still unposted, so the screen stays on the
    // Unposted view; the three posted rows are in their own view.
    await t.tap(find.byKey(const ValueKey('posting-view-posted')));
    await t.pump();
    expect(_chip('Posted to Agent Account'), findsNWidgets(3));
    expect(_chip('Payment Pending'), findsNWidgets(3));
    expect(find.text('MF-INV-20261212-0001'), findsNWidgets(3));
    expect(find.text('Ready for posting 0'), findsOneWidget);
  });

  // Audit 29, posting-E2: ticks stayed on rows that had left the view,
  // and the next Allocate moved those travellers to the next agent too.
  testWidgets('a row that Allocate takes out of sight keeps no tick',
      (t) async {
    final api = await _pump(t, [...rows, _row('5', 'Hina Noor')]);
    Future<void> allocateTo(String agent) async {
      await t.tap(find.byKey(const ValueKey('posting-agent')));
      await t.pumpAndSettle();
      await t.tap(find.text(agent).last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-allocate')));
      await t.pumpAndSettle();
    }

    await t.tap(find.byKey(const ValueKey('posting-view-unallocated')));
    await t.pump();
    await t.tap(find.text('Sara Raza'));
    await t.tap(find.text('Bilal Khan'));
    await t.pump();
    await allocateTo('Al Noor Travels');
    expect(api.calls.last, 'allocate 2,3 AG1 reject=false');
    expect(find.text('Sara Raza'), findsNothing);
    expect(find.text('0 ticked · PKR 0'), findsOneWidget);
    await t.tap(find.text('Hina Noor'));
    await t.pump();
    await allocateTo('Gill Travel');
    expect(api.calls.last, 'allocate 5 AG2 reject=false');
  });

  testWidgets('rows of another account move only on a yes, and what is on '
      'show stays ticked', (t) async {
    final api = await _pump(t, rows);
    await t.tap(find.text('Ali Raza'));
    await t.tap(find.text('Sara Raza'));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-agent')));
    await t.pumpAndSettle();
    await t.tap(find.text('Gill Travel').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-allocate')));
    await t.pumpAndSettle();
    expect(
        find.text('1 of the 2 ticked rows already stands with Al Noor '
            'Travels. Move it to Gill Travel too?'),
        findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('allocate')), isEmpty);
    await t.tap(find.byKey(const ValueKey('posting-allocate')));
    await t.pumpAndSettle();
    await t.tap(find.text('Move'));
    await t.pumpAndSettle();
    expect(api.calls, contains('allocate 1,2 AG2 reject=false'));
    // Allocate, then Post or Add costing, is one chain of work.
    expect(find.textContaining('2 ticked'), findsOneWidget);
  });

  testWidgets('a row that is not ready stops the posting with its reason',
      (t) async {
    final api = await _pump(t, rows);
    await t.tap(find.text('Sara Raza'));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-post')));
    await t.pumpAndSettle();
    // No agent chosen: the row is named with its reason and nothing posts.
    expect(find.byKey(const ValueKey('post-why-2')), findsOneWidget);
    expect(find.text('Agent not selected'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('post-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('post')), isEmpty);
    expect(find.text('Choose the agent'), findsOneWidget);
  });

  testWidgets('rates: one for all, then one row changed; the total follows; '
      'a row with no rate is held back', (t) async {
    final api = await _pump(t, [
      _row('1', 'Ali Raza', agent: 'Al Noor Travels', sale: 0),
      _row('2', 'Sara Raza', agent: 'Al Noor Travels', sale: 0),
      _row('3', 'Bilal Khan', agent: 'Al Noor Travels', sale: 0),
    ]);
    expect(find.byKey(const ValueKey('unposted-total')), findsOneWidget);
    expect(find.text('UNPOSTED ENTRIES  3'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-post')));
    await t.pumpAndSettle();
    expect(find.text('Rate required'), findsNWidgets(3));
    expect(find.text('Post the 0 ready'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('post-rate-all')), '45,000');
    await t.tap(find.byKey(const ValueKey('post-apply-all')));
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('post-total'))).data, 'PKR 135,000');
    await t.enterText(find.byKey(const ValueKey('post-rate-2')), '52000');
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('post-total'))).data, 'PKR 142,000');
    await t.enterText(find.byKey(const ValueKey('post-rate-3')), '');
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('post-total'))).data, 'PKR 97,000');
    expect(find.text('Post the 2 ready'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('post-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'post 1,2 agent=AG1 rates=45000,52000');
  });

  testWidgets('keys: Ctrl+A ticks every row on show, Ctrl+Enter posts the '
      'ready ones, Esc clears', (t) async {
    final api = await _pump(t, [
      _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
      _row('2', 'Sara Raza', agent: 'Al Noor Travels'),
      _row('4', 'No Passport', state: 'failed'),
    ]);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.pump();
    expect(find.text('3 ticked · PKR 135,000'), findsOneWidget,
        reason: 'the failed row is ticked too (owner, 22 Dec); the '
            'posting holds it with its reason');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-confirm')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('post-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'post 1,2 agent=AG1 rates=45000,45000');
    await t.tap(find.byKey(const ValueKey('posting-view-failed')));
    await t.pump();
    await t.tap(find.text('No Passport'));
    await t.pump();
    expect(find.text('1 ticked · PKR 45,000'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.text('0 ticked · PKR 0'), findsOneWidget);
  });

  testWidgets('a wrong posting is reversed in one press with its reason',
      (t) async {
    final api = await _pump(t, [
      _row('1', 'Ali Raza',
          agent: 'Al Noor Travels',
          invoice: 'MF-INV-1',
          payment: 'Payment Pending'),
      _row('2', 'Sara Raza',
          agent: 'Al Noor Travels',
          invoice: 'MF-INV-1',
          payment: 'Payment Pending'),
    ]);
    await t.tap(find.byKey(const ValueKey('posting-view-posted')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-reverse-1')));
    await t.pumpAndSettle();
    expect(find.textContaining('2 rows, PKR 90,000, Al Noor Travels'),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-reverse-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('reverse')), isEmpty,
        reason: 'no reason, no reversal');
    await t.enterText(
        find.byKey(const ValueKey('posting-reverse-reason')), 'wrong agent');
    await t.pump(); // The button is grey until there is a reason.
    await t.tap(find.byKey(const ValueKey('posting-reverse-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'reverse MF-INV-1 wrong agent');
    expect(find.text('Ready for posting 2'), findsOneWidget);
  });

  testWidgets('stuck rows preview first, approve puts them back Unposted',
      (t) async {
    final api = await _pump(t, [
      _row('1', 'Ali Raza',
          agent: 'Al Noor Travels',
          invoice: 'MF-INV-1',
          payment: 'Payment Pending'),
      _row('2', 'Sara Raza',
          agent: 'Al Noor Travels',
          invoice: 'MF-INV-1',
          payment: 'Payment Pending'),
    ], stuckResult: (
      stuck: const [
        StuckRow(
            id: '1',
            name: 'Ali Raza',
            passport: 'AB1234561',
            agentName: 'Al Noor Travels',
            amountPkr: 45000,
            invoice: 'MF-INV-1',
            paidPkr: 0,
            reason: 'Taken off the invoice'),
      ],
      manual: const [
        StuckRow(
            id: '2',
            name: 'Sara Raza',
            passport: 'AB1234562',
            agentName: 'Al Noor Travels',
            amountPkr: 45000,
            invoice: 'MF-INV-1',
            paidPkr: 90000,
            reason:
                'Line cannot be identified for certain — check manually'),
      ],
    ));
    // The alert is already there by itself, before any click.
    expect(find.byKey(const ValueKey('posting-sync-alert')), findsOneWidget);
    expect(find.textContaining('1 old Visa row still shows Posted'), findsOneWidget);
    expect(find.textContaining('1 Visa row needs a manual check'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-stuck-rows')));
    await t.pumpAndSettle();
    // Preview only: nothing reconciled before approval, and the
    // manual row is shown apart with its paid warning.
    expect(api.calls, isEmpty,
        reason: 'preview only, nothing reconciled');
    expect(find.byKey(const ValueKey('manual-check-dialog')),
        findsOneWidget);
    expect(find.textContaining('Ali Raza'), findsWidgets);
    expect(find.textContaining('Need a manual check'), findsOneWidget);
    expect(find.textContaining('Why here:'), findsWidgets);
    expect(find.textContaining('Money was received on this invoice'),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-stuck-approve')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'reconcileStuck 1');
    expect(find.byKey(const ValueKey('manual-check-done')),
        findsOneWidget);
    expect(find.textContaining('back to Unposted'), findsWidgets);
  });

  testWidgets('alert shows rows that came back Unposted by themselves',
      (t) async {
    await _pump(t, [
      _row('1', 'Ali Raza', reversals: const [
        PostingReversal('MF-INV-1', 'Al Noor Travels', 1, 45000,
            'accounts@x', '2026-12-21T18:00:00Z',
            'Removed from invoice MF-INV-1 by CEO; back to Unposted, '
                'account cleared, selling amount retained.'),
      ]),
      _row('2', 'Sara Raza'),
    ]);
    expect(find.byKey(const ValueKey('posting-sync-alert')), findsOneWidget);
    expect(
        find.textContaining(
            '1 Visa row taken off an invoice or agent account came back '
            'Unposted by itself'),
        findsOneWidget);
  });

  testWidgets('a desk has no stuck-rows button', (t) async {
    await _pump(t, [
      _row('1', 'Ali Raza',
          agent: 'Al Noor Travels',
          invoice: 'MF-INV-1',
          payment: 'Payment Pending'),
    ], canPost: false);
    expect(find.byKey(const ValueKey('posting-stuck-rows')), findsNothing);
  });

  testWidgets('a desk has no reverse button', (t) async {
    await _pump(t, [
      _row('1', 'Ali Raza',
          agent: 'Al Noor Travels',
          invoice: 'MF-INV-1',
          payment: 'Payment Pending'),
    ], canPost: false);
    expect(find.byKey(const ValueKey('posting-reverse-1')), findsNothing);
  });

  testWidgets('a desk that cannot post has no Post button', (t) async {
    await _pump(t, rows, canPost: false);
    expect(find.byKey(const ValueKey('posting-post')), findsNothing);
    expect(find.text('Accounts posts allocated rows.'), findsOneWidget);
  });

  testWidgets('import shows the check first, then stores', (t) async {
    final api = await _pump(t, rows);
    await t.tap(find.byKey(const ValueKey('posting-import')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-preview-count')), findsOneWidget);
    expect(api.calls, ['import dry=true rows=2']);
    await t.tap(find.byKey(const ValueKey('posting-preview-import')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'import dry=false rows=2');
  });

  testWidgets('the pencil corrects a row', (t) async {
    final api = await _pump(t, rows);
    await t.tap(find.byKey(const ValueKey('posting-edit-3')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('posting-edit-salePkr')), '40000');
    await t.tap(find.byKey(const ValueKey('posting-edit-save')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'update 3 40000');
  });

  test('a note is a balanced pair on the right accounts', () {
    expect(noteAccounts(credit: true, vendor: false, dept: 'visas'),
        (debit: 'sales_visas', credit: kAccountsReceivableId));
    expect(noteAccounts(credit: false, vendor: false, dept: 'visas'),
        (debit: kAccountsReceivableId, credit: 'sales_visas'));
    expect(noteAccounts(credit: false, vendor: true, dept: 'hotels'),
        (debit: kAccountsPayableId, credit: 'cos_hotels'));
    expect(noteAccounts(credit: true, vendor: true, dept: 'hotels'),
        (debit: 'cos_hotels', credit: kAccountsPayableId));
    expect(noteNumber(true, DateTime(2026, 12, 12, 9, 30, 15)),
        'MF-CN-261212-093015');
  });

  testWidgets('details still to fill in are a reminder and hold nothing back; '
      'a typed ROE makes the rupees and goes with the posting; no profit '
      'is shown beside the entry', (t) async {
    final api = await _pump(t, [
      _row('1', 'Kiran Fatima', agent: 'Al Noor Travels', sale: 0,
          missing: const ['Nationality', 'Passport expiry', 'Visa country']),
    ]);
    expect(
        _chip('To fill in later: Nationality, Passport expiry, Visa country'),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-post')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-later-1')), findsOneWidget);
    expect(find.textContaining('Details missing'), findsNothing);
    expect(find.text('Profit'.toUpperCase()), findsNothing);
    // SAR with no Daily ROE for today: the ROE is typed for this entry.
    await t.tap(find.byKey(const ValueKey('post-rate-currency')));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('post-rate-all')), '470');
    await t.enterText(find.byKey(const ValueKey('post-rate-roe')), '77');
    await t.pump();
    // The amount stays in riyals, and the rupees stand under it.
    expect(
        t.widget<Text>(find.byKey(const ValueKey('post-rate-unit'))).data,
        '= PKR 36,190 per row');
    expect(find.text('1 SAR = PKR 77, typed here.'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('post-apply-all')));
    await t.pump();
    expect(
        t.widget<TextField>(find.byKey(const ValueKey('post-rate-1')))
            .controller!
            .text,
        '470');
    expect(find.text('= PKR 36,190'), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const ValueKey('post-held'))).data, '0');
    await t.tap(find.byKey(const ValueKey('post-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'post 1 agent=AG1 rates=36190');
    expect(api.fx.$1['1'], (currency: 'SAR', amount: '470', rate: '77'));
    expect(api.fx.$2, isEmpty);
  });

  group('visa import format: name, passport, visa type, gender', () {
    PostingRow withGender(String id, String name, String gender) {
      final r = _row(id, name);
      return PostingRow(
        id: r.id,
        line: r.line,
        fields: {...r.fields, 'gender': gender},
        errors: r.errors,
        state: r.state,
        agentId: r.agentId,
        agentName: r.agentName,
        importedAt: r.importedAt,
        source: r.source,
        postingRef: r.postingRef,
        invoice: r.invoice,
        postedBy: r.postedBy,
        postedAt: r.postedAt,
        paidPkr: r.paidPkr,
        importStatus: r.importStatus,
        allocation: r.allocation,
        posting: r.posting,
        payment: r.payment,
        block: r.block,
      );
    }

    test('the key columns follow the template, then other required fields',
        () async {
      final b = await _VisaApi(const []).board('visa');
      expect([for (final f in keyFields(b)) f.key],
          ['name', 'passportNumber', 'visaType', 'gender']);
      // A board whose template lacks a required field still shows it.
      final old = await _FakeApi(const []).board('visa');
      expect([for (final f in keyFields(old)) f.key],
          ['name', 'passportNumber', 'visaType']);
    });

    testWidgets('the table shows the four columns, gender included',
        (t) async {
      await _pumpVisa(t, [
        withGender('1', 'Ali Raza', 'Male'),
        withGender('2', 'Sara Khan', 'Female'),
      ]);
      for (final h in ['Passenger name', 'Passport number', 'Visa type',
          'Gender']) {
        expect(find.text(h), findsWidgets, reason: h);
      }
      expect(find.text('Female'), findsOneWidget);
      expect(find.text('Male'), findsOneWidget);
    });

    testWidgets('the import check lists name, passport, visa type, gender',
        (t) async {
      final api = await _pumpVisa(t, const []);
      await t.tap(find.text('Import Excel or CSV'));
      await t.pumpAndSettle();
      expect(find.text('Row 2: Ali Raza · AB1234567 · Umrah · Male'),
          findsOneWidget);
      expect(find.text('Row 3: Sara Khan · CD7654321 · Visit · Female'),
          findsOneWidget);
      await t.tap(find.byKey(const ValueKey('posting-preview-import')));
      await t.pumpAndSettle();
      expect(api.calls.last, 'import dry=false rows=2');
    });

    testWidgets('the edit box picks Male or Female and saves it', (t) async {
      final api = await _pumpVisa(t, [withGender('3', 'Bilal Khan', '')]);
      // The pencil sits at the far right of the wide table: scroll to it.
      await t.ensureVisible(find.byKey(const ValueKey('posting-edit-3')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-edit-3')));
      await t.pumpAndSettle();
      expect(find.text('Gender (fill in later)'), findsOneWidget);
      expect(find.textContaining('needed to post'), findsNothing);
      await t.tap(find.byKey(const ValueKey('posting-edit-gender')));
      await t.pumpAndSettle();
      await t.tap(find.text('Female').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-edit-save')));
      await t.pumpAndSettle();
      // Only what was changed: the other boxes may have been corrected
      // elsewhere since this list was read.
      expect(api.saved, {'gender': 'Female'});
    });

    testWidgets('a value from the sheet that is not Male or Female stays '
        'listed until corrected', (t) async {
      final api = await _pumpVisa(t, [withGender('5', 'Hina Shah', 'X')]);
      // The pencil sits at the far right of the wide table: scroll to it.
      await t.ensureVisible(find.byKey(const ValueKey('posting-edit-5')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-edit-5')));
      await t.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('posting-edit-gender')),
              matching: find.text('X')),
          findsOneWidget);
      await t.tap(find.byKey(const ValueKey('posting-edit-save')));
      await t.pumpAndSettle();
      // Saving does not turn it into something else.
      expect(api.calls.last, 'update 5 null');
      expect(api.saved, isEmpty);
    });
  });

  group('posted entry view and edit (owner, 21 Dec)', () {
    List<PostingRow> posted() => [
          _row('1', 'Ali Raza',
              agent: 'Al Noor Travels',
              invoice: 'MF-INV-1',
              payment: 'Payment Pending',
              invoiceTotal: 90000,
              edits: const [
                PostingEdit(
                    by: 'accounts@x',
                    at: '2026-12-20T10:00:00Z',
                    reason: 'rate corrected',
                    changed: ['Sale amount (PKR)'],
                    fromAgent: 'Al Noor Travels',
                    toAgent: 'Al Noor Travels',
                    fromAmountPkr: 47000,
                    toAmountPkr: 45000,
                    fromInvoice: 'MF-INV-1',
                    toInvoice: 'MF-INV-1'),
              ]),
          _row('2', 'Sara Raza',
              agent: 'Al Noor Travels',
              invoice: 'MF-INV-1',
              payment: 'Payment Pending',
              invoiceTotal: 90000),
        ];

    Future<void> openPosted(WidgetTester t) async {
      await t.tap(find.byKey(const ValueKey('posting-view-posted')));
      await t.pump();
      await t.ensureVisible(find.byKey(const ValueKey('posting-view-1')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-view-1')));
      await t.pumpAndSettle();
    }

    testWidgets('view shows the whole posted entry and its history',
        (t) async {
      await _pump(t, posted());
      await openPosted(t);
      expect(find.byKey(const ValueKey('posting-entry-title')),
          findsOneWidget);
      expect(find.text('TRAVELLER'), findsOneWidget);
      expect(find.text('ACCOUNT & AMOUNT'), findsOneWidget);
      expect(find.text('POSTING'), findsOneWidget);
      expect(find.text('CORRECTIONS'), findsOneWidget);
      expect(find.textContaining('rate corrected'), findsOneWidget);
      expect(find.textContaining('PKR 90,000'), findsWidgets);
      expect(find.byKey(const ValueKey('posting-entry-edit')),
          findsOneWidget);
    });

    testWidgets('edit inside view moves the entry to another agent and '
        'changes the rate', (t) async {
      final api = await _pump(t, posted());
      await openPosted(t);
      await t.tap(find.byKey(const ValueKey('posting-entry-edit')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-entry-agent')));
      await t.pumpAndSettle();
      await t.tap(find.text('Gill Travel').last);
      await t.pumpAndSettle();
      await t.enterText(
          find.byKey(const ValueKey('posting-entry-salePkr')), '40000');
      await t.ensureVisible(
          find.byKey(const ValueKey('posting-entry-reason')));
      await t.enterText(
          find.byKey(const ValueKey('posting-entry-reason')), 'wrong agent');
      await t.tap(find.byKey(const ValueKey('posting-entry-save')));
      await t.pumpAndSettle();
      expect(api.calls.last,
          'editPosted 1 agent=AG2 sale=40000 cost=null/null '
          'clear=false reason=wrong agent');
      expect(find.textContaining('Moved to Gill Travel'), findsOneWidget);
    });

    testWidgets('a login that cannot post sees the entry view only',
        (t) async {
      await _pump(t, posted(), canPost: false);
      await openPosted(t);
      expect(find.byKey(const ValueKey('posting-entry-view-only')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('posting-entry-edit')),
          findsNothing);
    });
  });

  // Owner, 22 Dec: "when I click at the top they do not all get marked".
  testWidgets('the top tick marks every unposted row on show, the failed one '
      'too, and it is alive in the Failed view', (t) async {
    await _pump(t, rows);
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('posting-picked'))).data,
        startsWith('4 ticked'));
    // The same tick again clears them all.
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('posting-picked'))).data,
        startsWith('0 ticked'));
    // Failed view: the head tick used to be dead here.
    await t.tap(find.byKey(const ValueKey('posting-view-failed')));
    await t.pump();
    expect(
        t
            .widget<Checkbox>(find.byKey(const ValueKey('posting-tick-all')))
            .onChanged,
        isNotNull);
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('posting-picked'))).data,
        startsWith('1 ticked'));
  });

  testWidgets('Set aside says what it did: kept as Rejected, nothing deleted',
      (t) async {
    final api = await _pump(t, rows);
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-reject')));
    await t.pumpAndSettle();
    expect(find.text('Set 4 rows aside as Rejected?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Set aside'));
    await t.pumpAndSettle();
    expect(api.calls, contains('allocate 1,2,3,4  reject=true'));
    expect(
        find.text('4 set aside as Rejected: kept in the view Set aside, '
            'nothing deleted.'),
        findsOneWidget);
  });

  testWidgets('without the CEO right there is no Delete; the row icon only '
      'sets aside and says so', (t) async {
    final api = await _pump(t, rows);
    expect(find.byKey(const ValueKey('posting-delete-picked')), findsNothing);
    expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('posting-delete-2')))
            .tooltip,
        'Set aside as Rejected (nothing is deleted)');
    await t.tap(find.byKey(const ValueKey('posting-delete-2')));
    await t.pumpAndSettle();
    expect(find.text('Set this row aside as Rejected?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Set aside'));
    await t.pumpAndSettle();
    expect(api.calls, contains('allocate 2  reject=true'));
    expect(api.calls.where((c) => c.startsWith('delete')), isEmpty);
    expect(
        find.text('Set aside as Rejected: kept in the view Set aside, '
            'nothing deleted.'),
        findsOneWidget);
  });

  testWidgets('CEO: Delete takes the ticked rows away after one confirmation; '
      'a posted row keeps no tick and stays', (t) async {
    final api = await _pump(t, [
      _row('1', 'Ali Raza',
          agent: 'Al Noor Travels',
          invoice: 'MF-INV-20261212-0001',
          payment: 'Payment Pending'),
      _row('2', 'Sara Raza'),
      _row('3', 'Bilal Khan'),
      _row('4', 'No Passport', state: 'failed'),
    ], canDelete: true);
    expect(find.byKey(const ValueKey('posting-delete-picked')), findsOneWidget);
    // Nothing ticked: told, nothing called.
    await t.tap(find.byKey(const ValueKey('posting-delete-picked')));
    await t.pumpAndSettle();
    expect(find.text('Tick the rows to delete first.'), findsOneWidget);
    expect(api.calls.where((c) => c.startsWith('delete')), isEmpty);
    await t.pump(const Duration(seconds: 5));
    // The top tick leaves the posted row alone; the rest go.
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('posting-picked'))).data,
        startsWith('3 ticked'));
    await t.tap(find.byKey(const ValueKey('posting-delete-picked')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-delete-confirm')), findsOneWidget);
    expect(find.text('Delete 3 traveller rows?'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-delete-go')));
    await t.pumpAndSettle();
    expect(api.calls, contains('delete 2,3,4'));
    expect(find.text('3 deleted.'), findsOneWidget);
    expect(find.text('Sara Raza'), findsNothing);
    expect(find.text('Bilal Khan'), findsNothing);
    // The posted row is the only one left (it lives in the Posted view).
    expect(api.rows.map((r) => r.id), ['1']);
    expect(t.widget<Text>(find.byKey(const ValueKey('posting-picked'))).data,
        startsWith('0 ticked'));
  });

  testWidgets('CEO: one row\'s bin icon deletes that row after confirmation; '
      'Cancel keeps it', (t) async {
    final api = await _pump(t, rows, canDelete: true);
    expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('posting-delete-2')))
            .tooltip,
        'Delete this row');
    await t.tap(find.byKey(const ValueKey('posting-delete-2')));
    await t.pumpAndSettle();
    expect(find.text('Delete 1 traveller row?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('delete')), isEmpty);
    expect(find.text('Sara Raza'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-delete-2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-delete-go')));
    await t.pumpAndSettle();
    expect(api.calls, contains('delete 2'));
    expect(find.text('Sara Raza'), findsNothing);
    expect(find.text('1 deleted.'), findsOneWidget);
  });

  testWidgets('View More page: the CEO has Delete there too, nobody else',
      (t) async {
    await _pump(t, rows, canDelete: true);
    await t.tap(find.byKey(const ValueKey('posting-view-more')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-full-delete')), findsOneWidget);
    // The page's own table sits over the screen's: its tick is the last.
    await t.tap(find.byKey(const ValueKey('posting-tick-all')).last);
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-full-delete')));
    await t.pumpAndSettle();
    expect(find.text('Delete 4 traveller rows?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
  });

  testWidgets('View More page without the CEO right shows no Delete',
      (t) async {
    await _pump(t, rows);
    await t.tap(find.byKey(const ValueKey('posting-view-more')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-full-delete')), findsNothing);
    expect(find.byKey(const ValueKey('posting-full-allocate')), findsOneWidget);
  });


  testWidgets('Allocate says how many ticked failed rows it skipped',
      (t) async {
    final api = await _pump(t, rows);
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-agent')));
    await t.pumpAndSettle();
    await t.tap(find.text('Al Noor Travels').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-allocate')));
    await t.pumpAndSettle();
    expect(api.calls, contains('allocate 1,2,3 AG1 reject=false'));
    expect(
        find.text('3 allocated to Al Noor Travels. 1 failed or rejected row '
            'skipped: they cannot be allocated.'),
        findsOneWidget);
  });

  testWidgets('Allocate with only failed rows ticked says they cannot be '
      'allocated', (t) async {
    final api = await _pump(t, rows);
    await t.tap(find.byKey(const ValueKey('posting-view-failed')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-allocate')));
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('allocate')), isEmpty);
    expect(
        find.text('Only failed or rejected rows are ticked: they cannot be '
            'allocated. Fix the failed ones first.'),
        findsOneWidget);
  });

  // The CEO deletes rows that Accounts has open in the posting window:
  // the server skips them without a word, and the screen used to say
  // they "were already posted" and open the Posted view.
  group('rows deleted while the posting window is open', () {
    final open = [
      _row('1', 'Test Traveller One', agent: 'Al Noor Travels'),
      _row('2', 'Test Traveller Two', agent: 'Al Noor Travels'),
      _row('3', 'Test Traveller Three', agent: 'Al Noor Travels'),
    ];

    Future<void> postAll(WidgetTester t,
        {Set<String> deleted = const {},
        Set<String> postedElsewhere = const {}}) async {
      final api = _MeanwhileApi(open,
          deleted: deleted, postedElsewhere: postedElsewhere);
      await _pump(t, open, server: api);
      await t.tap(find.byKey(const ValueKey('posting-tick-all')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('posting-post')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.calls, contains('post 1,2,3'));
    }

    final postedView = find.text('Step 5 · Posted');

    testWidgets('all of them: said so, and the Posted view stays shut',
        (t) async {
      await postAll(t, deleted: {'1', '2', '3'});
      expect(
          find.text('Nothing was posted: these rows are no longer in the '
              'Posting Center.'),
          findsOneWidget);
      expect(find.textContaining('already posted'), findsNothing);
      expect(postedView, findsNothing);
      expect(find.text('Test Traveller One'), findsNothing);
    });

    testWidgets('one of them: the others post, and the missing one is named '
        'as missing', (t) async {
      await postAll(t, deleted: {'2'});
      expect(
          find.text('Posted: 2 to Al Noor Travels on MF-INV-20261222-0001. '
              '1 row is no longer in the Posting Center: nothing was posted '
              'for it.'),
          findsOneWidget);
      expect(postedView, findsOneWidget);
    });

    testWidgets('posted by another desk meanwhile: the old words, and the '
        'Posted view', (t) async {
      await postAll(t, postedElsewhere: {'1', '2', '3'});
      expect(
          find.text('Nothing new was posted: these rows were already posted.'),
          findsOneWidget);
      expect(postedView, findsOneWidget);
    });

    testWidgets('one posted elsewhere, two deleted: each is said', (t) async {
      await postAll(t, postedElsewhere: {'1'}, deleted: {'2', '3'});
      expect(
          find.text('Nothing new was posted: 1 of these rows was already '
              'posted. 2 rows are no longer in the Posting Center: nothing '
              'was posted for them.'),
          findsOneWidget);
      expect(postedView, findsOneWidget);
    });

    testWidgets('one row posted from its own window: it says "saved" of what '
        'was changed on it, and of nothing else', (t) async {
      final api = _MeanwhileApi(open, deleted: {'1'});
      await _pump(t, open, server: api);
      await t.ensureVisible(find.byKey(const ValueKey('posting-view-1')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-view-1')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('posting-entry-edit')));
      await t.pumpAndSettle();
      final save = find.byKey(const ValueKey('posting-entry-save'));
      await t.tap(save);
      await t.pumpAndSettle();
      expect(api.calls, ['post 1']);
      expect(find.text('Not posted: it is no longer in the Posting Center.'),
          findsOneWidget);
      await t.enterText(
          find.byKey(const ValueKey('posting-entry-salePkr')), '46000');
      await t.tap(save);
      await t.pumpAndSettle();
      expect(api.calls.skip(1), ['update 1 46000', 'post 1']);
      expect(
          find.text('Saved, but not posted: it is no longer in the Posting '
              'Center.'),
          findsOneWidget);
    });
  });

  testWidgets('the delete words count the posted rows kept and the rows '
      'not found', (t) async {
    final api = await _pump(t, rows, canDelete: true);
    api.deleteResult = (done: 1, skipped: 3, posted: 2);
    await t.tap(find.byKey(const ValueKey('posting-tick-all')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('posting-delete-picked')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-delete-go')));
    await t.pumpAndSettle();
    expect(api.calls, contains('delete 1,2,3,4'));
    expect(
        find.text('1 deleted. 2 posted rows kept. 1 not found or not open '
            'to your login.'),
        findsOneWidget);
  });

}
