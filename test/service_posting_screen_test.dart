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
        List<String> missing = const [], String agentId = 'AG1'}) =>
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
      agentId: agent.isEmpty ? '' : agentId,
      agentName: agent,
      importedAt: '2026-12-12T08:00:00Z',
      source: 'group.xlsx',
      postingRef: invoice.isEmpty ? '' : 'MF-PST-20261212-0001',
      invoice: invoice,
      postedBy: invoice.isEmpty ? '' : 'accounts@x',
      postedAt: invoice.isEmpty ? '' : '2026-12-12T09:00:00Z',
      paidPkr: 0,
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
  _FakeApi(this.rows, {this.canPost = true});
  List<PostingRow> rows;
  final bool canPost;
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
        // Al Noor and Bukhari: the CEO linked a sale agent to each (owner,
        // 19 Dec 2026). Hira Tours: nobody is linked.
        agents: const [
          PostingAgent('AG1', 'Al Noor Travels', salesAgent: 'sana@x'),
          PostingAgent('AG2', 'Hira Tours'),
          PostingAgent('AG3', 'Bukhari Travels', salesAgent: 'omar@x'),
        ],
        saleAgents: const [
          (email: 'omar@x', name: 'Omar Umrah'),
          (email: 'sana@x', name: 'Sana Khalid'),
        ],
        batches: const [
          PostingBatch('group.xlsx', 'Nida', '2026-12-12T08:00:00Z', 4, 3, 1, 0)
        ],
        services: const ['visa', 'ticket', 'hotel', 'transport'],
        canImport: true,
        canPost: canPost,
      );

  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun}) async {
    calls.add('import dry=$dryRun rows=${table.length - 1}');
    return ImportResult(table.length - 1, table.length - 1, 0, 0, [
      for (var i = 1; i < table.length; i++)
        PreviewRow(i + 1, {'name': table[i].first}, const [], '', ''),
    ]);
  }

  @override
  Future<List<String>> update(String id, Map<String, String> fields) async {
    calls.add('update $id ${fields['salePkr']}');
    return const [];
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    calls.add('allocate ${ids.join(',')} $agentId reject=$reject');
    rows = [
      for (final r in rows)
        ids.contains(r.id) ? _row(r.id, r.text('name'), agent: 'Al Noor Travels') : r,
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

  (String, String) travel = ('', '');
  (Map<String, PostingFx>, Map<String, PostingFx>) fx = ({}, {});

  /// The sale agent each posting sent (null: none sent).
  final saleAgents = <String?>[];

  @override
  Future<PostingOutcome> post(List<String> ids,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      String? saleAgent}) async {
    saleAgents.add(saleAgent);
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
      saleAgents: b.saleAgents,
      batches: b.batches,
      services: b.services,
      canImport: b.canImport,
      canPost: b.canPost,
    );
  }

  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun}) async {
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
  Future<List<String>> update(String id, Map<String, String> fields) async {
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
    {bool canPost = true}) async {
  t.view.physicalSize = const Size(1800, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _FakeApi(rows, canPost: canPost);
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
    await t.tap(find.widgetWithText(MenuItemButton, 'Al Noor Travels').last);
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
    expect(t.widget<Text>(find.byKey(const ValueKey('post-held'))).data, '0');
    await t.tap(find.byKey(const ValueKey('post-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'post 1,2,3 agent=AG1 rates=45000,45000,45000');
    expect(_chip('Posted to Agent Account'), findsNWidgets(3));
    expect(_chip('Payment Pending'), findsNWidgets(3));
    expect(find.text('MF-INV-20261212-0001'), findsNWidgets(3));
    expect(find.text('Ready for posting 0'), findsOneWidget);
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

  testWidgets('keys: Ctrl+A ticks what can be posted, Ctrl+Enter posts, Esc '
      'clears', (t) async {
    final api = await _pump(t, [
      _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
      _row('2', 'Sara Raza', agent: 'Al Noor Travels'),
      _row('4', 'No Passport', state: 'failed'),
    ]);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.pump();
    expect(find.text('2 ticked · PKR 90,000'), findsOneWidget,
        reason: 'the failed row is not ticked');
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
    await t.tap(find.byKey(const ValueKey('posting-reverse-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'reverse MF-INV-1 wrong agent');
    expect(find.text('Ready for posting 2'), findsOneWidget);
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
      'a typed ROE fills the rupees and goes with the posting; no profit '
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
    await t.tap(find.byKey(const ValueKey('fx-convert-Rate-0')));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    await t.enterText(
        find.byKey(const ValueKey('fx-convert-Rate-amount')), '470');
    await t.enterText(find.byKey(const ValueKey('fx-convert-Rate-roe')), '77');
    await t.pump();
    expect(
        t.widget<TextField>(find.byKey(const ValueKey('post-rate-all')))
            .controller!
            .text,
        '36,190');
    expect(find.textContaining('typed for this entry'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('post-apply-all')));
    await t.pump();
    expect(t.widget<Text>(find.byKey(const ValueKey('post-held'))).data, '0');
    await t.tap(find.byKey(const ValueKey('post-confirm')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'post 1 agent=AG1 rates=36190');
    expect(api.fx.$1['1'], (currency: 'SAR', amount: '470', rate: '77'));
    expect(api.fx.$2, isEmpty);
  });

  group('the sale agent of a posting (owner, 19 Dec)', () {
    Finder saleBox() => find.descendant(
        of: find.byKey(const ValueKey('post-sale-agent')),
        matching: find.byType(TextField));
    String saleShown(WidgetTester t) =>
        t.widget<TextField>(saleBox()).controller!.text;
    Future<void> pick(WidgetTester t, Finder menu, String label) async {
      await t.tap(menu);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(MenuItemButton, label).last);
      await t.pumpAndSettle();
    }

    Future<void> openPost(WidgetTester t) async {
      await t.tap(find.byKey(const ValueKey('posting-tick-all')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('posting-post')));
      await t.pumpAndSettle();
    }

    testWidgets('an agent the CEO linked starts on that sale agent, and the '
        'posting carries it', (t) async {
      final api = await _pump(t, [
        _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
        _row('2', 'Sara Raza', agent: 'Al Noor Travels'),
      ]);
      await openPost(t);
      expect(find.byKey(const ValueKey('post-sale-agent')), findsOneWidget);
      expect(saleShown(t), 'Sana Khalid');
      expect(find.text("Counts in this sale agent's Sales performance."),
          findsOneWidget);
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.calls.last, 'post 1,2 agent=AG1 rates=45000,45000');
      expect(api.saleAgents.last, 'sana@x');
    });

    testWidgets('the box lists sale agents and the office sale only; a '
        'sale agent chosen by hand wins over the link', (t) async {
      final api = await _pump(t, [
        _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
      ]);
      await openPost(t);
      await t.tap(saleBox());
      await t.pumpAndSettle();
      for (final n in [
        'Omar Umrah',
        'Sana Khalid',
        'No sale agent (office sale)'
      ]) {
        expect(find.widgetWithText(MenuItemButton, n), findsWidgets,
            reason: n);
      }
      // One account: no "each agent's own" choice.
      expect(find.widgetWithText(MenuItemButton, "Each agent's linked sale agent"),
          findsNothing);
      await t.tap(find.widgetWithText(MenuItemButton, 'Omar Umrah').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.saleAgents.last, 'omar@x');
    });

    testWidgets('an agent nobody is linked to: nothing is chosen and Post '
        'asks; the office sale is sent as empty, never the poster',
        (t) async {
      final api = await _pump(t, [
        _row('1', 'Ali Raza', agent: 'Hira Tours', agentId: 'AG2'),
      ]);
      await openPost(t);
      expect(saleShown(t), '');
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.calls.where((c) => c.startsWith('post')), isEmpty);
      expect(
          find.text(
              'Choose the sale agent, or "No sale agent (office sale)"'),
          findsOneWidget);
      await pick(t, saleBox(), 'No sale agent (office sale)');
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.calls.last, 'post 1 agent=AG2 rates=45000');
      expect(api.saleAgents.last, '');
    });

    testWidgets('choosing another agent follows its link until the box is '
        'changed by hand', (t) async {
      final api = await _pump(t, [_row('1', 'Ali Raza')]);
      await openPost(t);
      expect(saleShown(t), '', reason: 'no agent chosen yet');
      final agentMenu = find.descendant(
          of: find.byWidgetPredicate((w) =>
              w is DropdownMenu<String> &&
              '${w.key}'.contains('post-agent-')),
          matching: find.byType(TextField));
      await pick(t, agentMenu, 'Bukhari Travels');
      expect(saleShown(t), 'Omar Umrah');
      await pick(t, agentMenu, 'Hira Tours');
      expect(saleShown(t), '', reason: 'Hira Tours has no linked sale agent');
      await pick(t, saleBox(), 'Sana Khalid');
      await pick(t, agentMenu, 'Bukhari Travels');
      expect(saleShown(t), 'Sana Khalid', reason: 'chosen by hand: kept');
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.calls.last, 'post 1 agent=AG3 rates=45000');
      expect(api.saleAgents.last, 'sana@x');
    });

    testWidgets('rows going to two linked agents: each invoice counts for '
        "its own agent's sale agent (nothing is sent)", (t) async {
      final api = await _pump(t, [
        _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
        _row('2', 'Sara Raza', agent: 'Bukhari Travels', agentId: 'AG3'),
      ]);
      await openPost(t);
      expect(saleShown(t), "Each agent's linked sale agent");
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.calls.last, 'post 1,2 rates=45000,45000');
      expect(api.saleAgents.last, isNull);
    });

    testWidgets('two agents and one has no link: Post asks for a sale agent',
        (t) async {
      final api = await _pump(t, [
        _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
        _row('2', 'Sara Raza', agent: 'Hira Tours', agentId: 'AG2'),
      ]);
      await openPost(t);
      expect(saleShown(t), '');
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.calls.where((c) => c.startsWith('post')), isEmpty);
      await pick(t, saleBox(), 'Sana Khalid');
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.saleAgents.last, 'sana@x');
    });

    // Review ATTR-6: "Each agent's linked sale agent" would send nothing,
    // and the unlinked account's invoice would go out with no answer.
    testWidgets('two agents and one has no link: "Each agent\'s linked sale '
        'agent" is not offered', (t) async {
      final api = await _pump(t, [
        _row('1', 'Ali Raza', agent: 'Al Noor Travels'),
        _row('2', 'Sara Raza', agent: 'Hira Tours', agentId: 'AG2'),
      ]);
      await openPost(t);
      await t.tap(saleBox());
      await t.pumpAndSettle();
      expect(
          find.widgetWithText(MenuItemButton, "Each agent's linked sale agent"),
          findsNothing);
      expect(find.widgetWithText(MenuItemButton, 'Sana Khalid'), findsWidgets);
      await t.tapAt(Offset.zero);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('post-confirm')));
      await t.pumpAndSettle();
      expect(api.calls.where((c) => c.startsWith('post')), isEmpty,
          reason: 'nothing posted without an answer');
    });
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
      expect(api.saved['gender'], 'Female');
      expect(api.saved['name'], 'Bilal Khan');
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
      expect(api.saved['gender'], 'X');
    });
  });
}
