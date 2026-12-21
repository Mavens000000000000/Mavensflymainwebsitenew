// Owner, 22 Dec (03:26 PKT): the Posting Center alert said visas
// "need a manual check", but he checked — they are posted in the
// client/agent account. Why are they stuck there? The card must say
// why, show the real state, and sort each row out inside the card.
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

PostingRow _row(int i, {bool posted = false, bool dated = false}) =>
    PostingRow(
      id: '$i',
      line: i,
      fields: {
        'name': 'Traveller $i',
        'passportNumber': 'AB${1000000 + i}',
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
  _FakeApi(this.rows);
  List<PostingRow> rows;
  final calls = <String>[];
  List<StuckRow> manual = [
    const StuckRow(
      id: '101', name: 'Traveller 101', passport: 'AB1000101',
      agentName: 'Al Noor Travels', amountPkr: 45000,
      invoice: 'MF-INV-20261222-0101', paidPkr: 0,
      invoiceStatus: 'unpaid', reasonCode: 'no-line-match',
      reason: 'Posted to Al Noor Travels on invoice '
          'MF-INV-20261222-0101, but no line on that invoice carries '
          "this traveller's name or passport — the line may be "
          'grouped or renamed.',
    ),
    const StuckRow(
      id: '102', name: 'Traveller 102', passport: 'AB1000102',
      agentName: 'Al Noor Travels', amountPkr: 45000,
      invoice: 'MF-INV-20261222-0102', paidPkr: 0,
      invoiceStatus: '', reasonCode: 'invoice-missing',
      reason: 'Invoice MF-INV-20261222-0102 was not found in the '
          'system, but this row still shows posted to Al Noor Travels.',
    ),
  ];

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
        template: const [['Passenger name'], ['']],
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
      (stuck: const <StuckRow>[], manual: manual);

  @override
  Future<({String name, String agentName, String invoice})> manualResolve(
      String id, String action) async {
    calls.add('manualResolve $id $action');
    final r = manual.firstWhere((x) => x.id == id);
    manual = [for (final x in manual) if (x.id != id) x];
    return (name: r.name, agentName: r.agentName, invoice: r.invoice);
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
  final icons = FontLoader('MaterialIcons')
    ..addFont(File('${Platform.environment['HOME']}/flutter-sdk/flutter/'
            'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .readAsBytes()
        .then((b) => ByteData.view(b.buffer)));
  await icons.load();
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('../../manual-check-2026-12-22/screenshots')
        .createSync(recursive: true);
    File('../../manual-check-2026-12-22/screenshots/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}


Future<_FakeApi> _pump(WidgetTester t) async {
  await t.runAsync(_fonts);
  t.view.physicalSize = const Size(1500, 1050);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _FakeApi(
      [_row(101, posted: true, dated: true), _row(102, posted: true, dated: true)]);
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

void main() {
  testWidgets(
      'manual-check card: why + real state per row, confirm and '
      'unpost sort out inside the card with green confirmation',
      (t) async {
    final api = await _pump(t);
    // Owner's banner, then Review.
    expect(find.textContaining('need a manual check'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('posting-sync-alert-check')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('manual-check-dialog')),
        findsOneWidget);
    expect(find.textContaining('2 Visa rows to check'), findsOneWidget);
    // Why + where posted, per row — not just "check manually".
    expect(find.textContaining('Why here: Posted to Al Noor Travels'),
        findsOneWidget);
    expect(find.textContaining('grouped or renamed'), findsOneWidget);
    expect(find.textContaining('was not found in the system'),
        findsOneWidget);
    await _shot(t, '01-manual-check-card.png');
    // Confirm the correctly-posted one: green, row leaves, count drops.
    await t.tap(find.byKey(const ValueKey('manual-confirm-101')));
    await t.pumpAndSettle();
    expect(api.calls, contains('manualResolve 101 confirm'));
    expect(find.byKey(const ValueKey('manual-check-done')),
        findsOneWidget);
    expect(find.textContaining('confirmed posted correctly'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('manual-row-101')), findsNothing);
    expect(find.textContaining('1 Visa row to check'), findsOneWidget);
    await _shot(t, '02-confirmed-green-row-gone.png');
    // Unpost the wrong one from the same card.
    await t.tap(find.byKey(const ValueKey('manual-unpost-102')));
    await t.pumpAndSettle();
    expect(api.calls, contains('manualResolve 102 unpost'));
    expect(find.textContaining('back to Unposted'), findsWidgets);
    expect(find.textContaining('All sorted out'), findsOneWidget);
    await _shot(t, '03-all-sorted.png');
  });
}
