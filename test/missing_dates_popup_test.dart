// Owner, 22 Dec: 45 posted visas with no travel dates — See Posted
// must open one big popup screen (not a squeezed list below), a row
// click opens the traveller card, and Edit there must add the
// travelling dates and save. Also: See Unposted must show the
// returned rows themselves in a popup.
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

PostingRow _row(int i,
        {bool returned = false,
        bool dated = false,
        String agent = 'Test Agent Two',
        String? invoice}) =>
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
      agentId: returned ? '' : agent == 'Test Agent One' ? 'AG1' : 'AG2',
      agentName: returned ? '' : agent,
      importedAt: '2026-12-20T08:00:00Z',
      source: 'visas.xlsx',
      postingRef: returned ? '' : 'MF-PST-20261220-0001',
      invoice: returned ? '' : (invoice ?? 'MF-INV-20261220-000$i'),
      postedBy: returned ? '' : 'accounts@x',
      postedAt: returned ? '' : '2026-12-20T09:00:00Z',
      paidPkr: 0,
      invoiceTotalPkr: 45000,
      importStatus: 'Imported',
      allocation: returned ? 'Not Allocated' : 'Allocated',
      posting: returned
          ? 'Not Posted to Agent Account'
          : 'Posted to Agent Account',
      payment: returned ? '' : 'Payment Pending',
      block: returned ? 'No agent is allocated.' : '',
      travelDeparture: dated ? '2026-12-24' : '',
      travelReturn: dated ? '2027-01-08' : '',
      reversals: returned
          ? const [
              PostingReversal('MF-PST-1', 'Test Agent Two', 1, 45000,
                  'accounts@x', '2026-12-21T10:00:00Z',
                  'Removed from invoice MF-INV-20261220-0009 by CEO; '
                      'back to Unposted, account cleared, selling '
                      'amount retained.'),
            ]
          : const [],
    );

class _FakeApi implements ServicePostingApi {
  @override
  Future<({int done, int skipped, int posted})> delete(List<String> ids) async =>
      (done: ids.length, skipped: 0, posted: 0);

  _FakeApi(this.rows);
  List<PostingRow> rows;
  final calls = <String>[];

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
        agents: const [
          PostingAgent('AG1', 'Test Agent One'),
          PostingAgent('AG2', 'Test Agent Two'),
        ],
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
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _FakeTravel implements VisaTravelApi {
  _FakeTravel(this.api);
  final _FakeApi api;
  final saved = <String>[];
  int requests = 0;

  @override
  Future<VisaTraveller> setDates(String id,
      {required String departure,
      required String returnDate,
      TravelSeen? seen,
      String reason = ''}) async {
    saved.add('$id $departure $returnDate');
    api.rows = [
      for (final r in api.rows)
        r.id == id
            ? _row(int.parse(id),
                dated: true, agent: r.agentName, invoice: r.invoice)
            : r,
    ];
    return VisaTraveller.fromMap(
        {'id': id, 'departure': departure, 'return': returnDate});
  }

  @override
  Future<DatesFilled> fillDates(List<String> ids,
      {required String departure, required String returnDate}) async {
    requests++;
    return (
      saved: [
        for (final id in ids)
          await setDates(id, departure: departure, returnDate: returnDate),
      ],
      kept: const <VisaTraveller>[],
      failed: const <({String id, String name, String reason})>[],
    );
  }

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
    testOutputFile('missing-dates-grouped/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('45 missing dates: big popup, card, Edit adds dates',
      (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1500, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _FakeApi([
      for (var i = 1; i <= 45; i++) _row(i),
      for (var i = 101; i <= 105; i++) _row(i, returned: true),
    ]);
    final travel = _FakeTravel(api);
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(api),
        visaTravelApiProvider.overrideWithValue(travel),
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
    expect(find.textContaining('posted visas have NO TRAVEL DATES'),
        findsOneWidget);
    expect(find.textContaining('5 Visa rows'), findsOneWidget);

    // See Posted opens the big popup screen with all 45, searchable.
    await t.tap(find.text('See Posted'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('missing-dates-dialog')),
        findsOneWidget);
    expect(find.textContaining('45 posted visas with no travel dates'),
        findsOneWidget);
    // Grouped: travel agents first, not 45 loose traveller rows.
    expect(find.byKey(const ValueKey('missing-dates-agents')),
        findsOneWidget);
    expect(find.text('Test Agent Two'), findsWidgets);
    expect(find.byKey(const ValueKey('missing-dates-row-1')), findsNothing);
    await _shot(t, '01-missing-dates-agents.png');
    await t.enterText(
        find.byKey(const ValueKey('missing-dates-search')), 'Traveller 7');
    await t.pumpAndSettle();
    expect(find.text('Showing 1 of 45'), findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('missing-dates-search')), '');
    await t.pumpAndSettle();

    // Agent -> its invoices -> that invoice's travellers.
    await t.tap(
        find.byKey(const ValueKey('missing-dates-agent-AG2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('missing-dates-invoices')),
        findsOneWidget);
    await _shot(t, '02-missing-dates-invoices.png');
    await t.scrollUntilVisible(
        find.byKey(
            const ValueKey('missing-dates-invoice-MF-INV-20261220-0001')),
        200,
        scrollable: find.descendant(
            of: find.byKey(const ValueKey('missing-dates-invoices')),
            matching: find.byType(Scrollable)));
    await t.ensureVisible(find.byKey(
        const ValueKey('missing-dates-invoice-MF-INV-20261220-0001')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(
        const ValueKey('missing-dates-invoice-MF-INV-20261220-0001')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('missing-dates-apply-all')),
        findsOneWidget);
    // Row click opens the card; Edit carries the travelling dates.
    await t.tap(find.byKey(const ValueKey('missing-dates-row-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-entry-title')),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-entry-edit')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('posting-entry-travel-dates')),
        findsOneWidget);
    expect(find.text('TRAVELLING DATES'), findsOneWidget);
    await _shot(t, '03-edit-travelling-dates.png');

    // Pick departure and return, save: alert clears, row leaves list.
    await t.tap(find.byKey(const ValueKey('travel-departure')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('travel-return')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-entry-save')));
    await t.pumpAndSettle();
    expect(travel.saved.length, 1);
    expect(find.textContaining('44 posted visas with no travel dates'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('missing-dates-row-1')), findsNothing);
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();

    // See Unposted shows the 5 returned rows themselves.
    await t.tap(find.text('See Unposted'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('returned-dialog')), findsOneWidget);
    expect(find.textContaining('5 Visa rows back to Unposted'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('returned-row-101')), findsOneWidget);
    expect(find.textContaining('Removed from invoice'), findsWidgets);
    await _shot(t, '04-returned-unposted-popup.png');
  });

  testWidgets('100 on one invoice: Apply to all, plus one manual', (t) async {
    await t.runAsync(_fonts);
    t.view.physicalSize = const Size(1500, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _FakeApi([
      for (var i = 1; i <= 100; i++)
        _row(i, agent: 'Test Agent One', invoice: 'MF-INV-BIG-100'),
      _row(201, agent: 'Test Agent One', invoice: 'MF-INV-SOLO-1'),
    ]);
    final travel = _FakeTravel(api);
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(api),
        visaTravelApiProvider.overrideWithValue(travel),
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
    await t.tap(find.text('See Posted'));
    await t.pumpAndSettle();
    expect(find.textContaining('101 posted visas with no travel dates'),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('missing-dates-agent-AG1')));
    await t.pumpAndSettle();
    await t.tap(
        find.byKey(const ValueKey('missing-dates-invoice-MF-INV-BIG-100')));
    await t.pumpAndSettle();
    expect(find.text('Apply to all 100'), findsOneWidget);
    await _shot(t, '05-invoice-apply-to-all.png');
    // Choose dates once, apply to the whole invoice.
    await t.tap(find.byKey(const ValueKey('travel-departure')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('travel-return')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('missing-dates-apply-all')));
    await t.pumpAndSettle();
    expect(travel.saved.length, 100);
    expect(travel.requests, 1, reason: 'one request for the whole invoice');
    expect(find.byKey(const ValueKey('missing-dates-saved')), findsOneWidget);
    expect(find.textContaining('applied to 100 travellers'), findsOneWidget);
    expect(find.textContaining('1 posted visa with no travel dates'),
        findsOneWidget);
    await _shot(t, '06-apply-all-saved-green.png');
    // The solo traveller: manual dates on his own card.
    await t.tap(
        find.byKey(const ValueKey('missing-dates-invoice-MF-INV-SOLO-1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('missing-dates-row-201')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-entry-edit')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('travel-departure')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('travel-return')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('posting-entry-save')));
    await t.pumpAndSettle();
    expect(travel.saved.length, 101);
    expect(find.byKey(const ValueKey('missing-dates-done')), findsOneWidget);
  });
}
