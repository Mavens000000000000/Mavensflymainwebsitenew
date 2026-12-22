// Owner, 22 Dec (02:46 PKT): in the Posting Center "back to
// Unposted" popup he clicks a traveller, selects the Agent Account,
// adds the travelling dates and saves — but the row stayed stuck in
// Unposted: no green Saved/Posted confirmation, the row did not
// leave the popup, and the list below did not update. Saving with
// an account chosen must post the row into that account at once.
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
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';

import 'support/test_output.dart';

PostingRow _row(int i, {bool posted = false, bool dated = false}) =>
    PostingRow(
      id: '$i',
      line: i,
      fields: {
        'name': 'Traveller $i',
        'passportNumber': 'ZZ${1000000 + i}',
        'visaType': 'Umrah',
        'gender': 'Male',
        'travelDate': dated ? '2026-12-24' : '',
        'returnDate': dated ? '2027-01-08' : '',
        'salePkr': 45000,
      },
      errors: const [],
      state: 'imported',
      agentId: posted ? 'AG1' : '',
      agentName: posted ? 'Al Noor Travels' : '',
      importedAt: '2026-12-20T08:00:00Z',
      source: 'visas.xlsx',
      postingRef: posted ? 'MF-PST-20261222-0001' : '',
      invoice: posted ? 'MF-INV-20261222-000$i' : '',
      postedBy: posted ? 'accounts@x' : '',
      postedAt: posted ? '2026-12-22T09:00:00Z' : '',
      paidPkr: 0,
      invoiceTotalPkr: 45000,
      importStatus: 'Imported',
      allocation: posted ? 'Allocated' : 'Not Allocated',
      posting: posted
          ? 'Posted to Agent Account'
          : 'Not Posted to Agent Account',
      payment: posted ? 'Payment Pending' : '',
      block: posted ? '' : 'No agent is allocated.',
      travelDeparture: dated ? '2026-12-24' : '',
      travelReturn: dated ? '2027-01-08' : '',
      reversals: posted
          ? const []
          : const [
              PostingReversal('MF-PST-1', 'Al Noor Travels', 1, 45000,
                  'accounts@x', '2026-12-21T10:00:00Z',
                  'Removed from invoice MF-INV-20261220-0009 by CEO; '
                      'back to Unposted, account cleared, selling '
                      'amount retained.'),
            ],
    );

class _FakeApi implements ServicePostingApi {
  @override
  Future<({int done, int skipped, int posted})> delete(List<String> ids) async =>
      (done: ids.length, skipped: 0, posted: 0);

  _FakeApi(this.rows);
  List<PostingRow> rows;
  final calls = <String>[];
  bool blockPost = false;

  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
        service: service,
        fields: const [
          PostingField('name', 'Passenger name', 'text', true),
          PostingField('passportNumber', 'Passport number', 'passport', true),
          PostingField('visaType', 'Visa type', 'text', true),
          PostingField('gender', 'Gender', 'gender', false),
          PostingField('travelDate', 'Travel date', 'date', false),
          PostingField('returnDate', 'Return date', 'date', false),
          PostingField('agent', 'Agent', 'text', false),
          PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
        ],
        template: const [
          ['Passenger name'],
          ['']
        ],
        rows: rows,
        agents: const [PostingAgent('AG1', 'Al Noor Travels')],
        customers: const [],
        vendors: const [],
        batches: const [],
        services: const ['visa', 'hotel'],
        canImport: true,
        canPost: true,
      );

  @override
  Future<PostingSummary> summary() async => PostingSummary(
      all: PostingCount(
          total: rows.length,
          unposted: rows.where((r) => !r.posted).length,
          posted: rows.where((r) => r.posted).length),
      services: const {},
      labels: const {'visa': 'Visa'});

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String service) async =>
      (stuck: const <StuckRow>[], manual: const <StuckRow>[]);

  @override
  Future<List<String>> update(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description}) async {
    calls.add('update $id ${fields['travelDate']} ${fields['returnDate']}');
    _keep([id], (r) => r.saved(fields: {
          for (final e in fields.entries)
            e.key: e.key == 'salePkr' ? num.tryParse(e.value) ?? 0 : e.value,
        }));
    return const [];
  }

  /// The rate and the account stay on the row, as on the real server.
  void _keep(List<String> ids, PostingRow Function(PostingRow) save) => rows = [
        for (final r in rows) ids.contains(r.id) ? save(r) : r,
      ];

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    calls.add('allocate $ids $agentId');
    _keep(ids, (r) => r.saved(agentId: agentId, agentName: 'Al Noor Travels'));
    return (done: ids.length, skipped: 0);
  }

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
    calls.add('post $ids agent=$agentId rates=$rates '
        'departure=$departure return=$returnDate');
    if (blockPost) {
      return const PostingOutcome(
        postings: [],
        already: 0,
        blocked: [(name: 'Traveller 101', reason: 'Vendor missing')],
      );
    }
    // At the rate that is sent, else at the one the row has.
    final row = rows.firstWhere((r) => r.id == ids.first);
    final sale = rates[row.id] ?? row.salePkr;
    rows = [
      for (final r in rows)
        ids.contains(r.id)
            ? _row(int.parse(r.id), posted: true, dated: true)
            : r,
    ];
    return PostingOutcome(
      postings: [
        PostingDone('MF-PST-20261222-0001', 'MF-INV-20261222-0101',
            'Al Noor Travels', ids.length, sale),
      ],
      already: 0,
    );
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _FakeTravel implements VisaTravelApi {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

Future<void> _fonts() async {
  Future<void> load(String family, String file) async {
    final l = FontLoader(family)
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
  await loadMaterialIconsFont();
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('unposted_save_post/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<_FakeApi> _pump(WidgetTester t, {bool blockPost = false}) async {
  await t.runAsync(_fonts);
  t.view.physicalSize = const Size(1500, 1050);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _FakeApi([for (var i = 101; i <= 105; i++) _row(i)])
    ..blockPost = blockPost;
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(api),
      visaTravelApiProvider.overrideWithValue(_FakeTravel()),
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

/// The owner's exact flow: See Unposted, click the traveller, Edit,
/// select the Agent Account, add travelling dates, Save.
Future<void> _ownerFlow(WidgetTester t) async {
  await t.tap(find.text('See Unposted'));
  await t.pumpAndSettle();
  expect(find.byKey(const ValueKey('returned-dialog')), findsOneWidget);
  expect(find.textContaining('5 Visa rows back to Unposted'),
      findsOneWidget);
  await t.tap(find.byKey(const ValueKey('returned-row-101')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('posting-entry-edit')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('posting-entry-agent')));
  await t.pumpAndSettle();
  await t.tap(find.text('Al Noor Travels').last);
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('travel-departure')));
  await t.pumpAndSettle();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('travel-return')));
  await t.pumpAndSettle();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
  await _shot(t, '01-edit-agent-and-dates.png');
  await t.tap(find.byKey(const ValueKey('posting-entry-save')));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
      'save with agent + dates posts at once: green confirmation, '
      'row leaves the Unposted popup, count drops', (t) async {
    final api = await _pump(t);
    await _ownerFlow(t);
    // The save really posted (not only allocated), and the account was
    // on the entry before that: it stays when a posting does not go
    // through.
    expect(api.calls.skip(1), [
      'allocate [101] AG1',
      startsWith('post [101] agent=AG1 rates={} '),
    ]);
    expect(api.calls.first, startsWith('update 101 '));
    // Green confirmation inside the popup, row gone, count updated.
    expect(find.byKey(const ValueKey('returned-saved')), findsOneWidget);
    expect(
        find.textContaining('Saved — Traveller 101 posted into Al Noor '
            'Travels account (invoice MF-INV-20261222-0101, PKR 45,000)'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('returned-row-101')), findsNothing);
    expect(find.textContaining('4 Visa rows back to Unposted'),
        findsOneWidget);
    await _shot(t, '02-posted-green-row-gone.png');
    // Closing the popup: the board below is already updated.
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(find.textContaining('4 Visa rows'), findsOneWidget);
  });

  testWidgets('a blocked post says why and the row stays put', (t) async {
    final api = await _pump(t, blockPost: true);
    await _ownerFlow(t);
    expect(api.calls.any((c) => c.startsWith('post [101]')), isTrue);
    // Still in the entry card, with the reason on screen.
    expect(find.byKey(const ValueKey('posting-entry-error')),
        findsOneWidget);
    expect(find.textContaining('Vendor missing'), findsOneWidget);
    expect(find.textContaining('not posted'), findsOneWidget);
    // Nothing that was chosen here is lost with it.
    expect(api.rows.first.agentId, 'AG1');
    expect(api.rows.first.text('travelDate'), isNotEmpty);
  });
}
