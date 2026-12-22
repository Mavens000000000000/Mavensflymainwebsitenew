// Visa Travel & Return Tracking: the report screen over a fake server,
// the dates editor, and the Reports dashboard.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/management_reports.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/management_reports.dart';
import 'package:mavensfly/features/admin/reports_hub.dart';
import 'package:mavensfly/features/admin/travel_dates_editor.dart';
import 'package:mavensfly/features/admin/visa_travel_report.dart';

Map<String, dynamic> _row(String id, String name, String status, String label,
        {int? remaining, String remainingText = '', bool posted = true,
        String departure = '2026-12-10', String ret = '2026-12-30'}) =>
    {
      'id': id, 'posted': posted, 'ref': 'POST-$id', 'invoice': 'INV-$id',
      'postedAt': '2026-12-01T05:00:00.000Z', 'postedBy': 'Asif',
      'agentId': 'a1', 'agentName': id == 'r3' ? 'Zam Zam Tours' : 'Al Noor',
      'name': name, 'passportNumber': 'PP$id', 'visaType': 'Umrah',
      'departure': departure, 'return': ret, 'plannedDays': 20,
      'remainingDays': remaining, 'remaining': remainingText,
      'status': status, 'statusLabel': label, 'history': const [],
    };

class _FakeApi implements VisaTravelApi {
  final calls = <String>[];
  bool canEdit = true;
  bool canSetDates = false;

  @override
  Future<VisaTravelReport> report() async => VisaTravelReport(
        rows: [
          VisaTraveller.fromMap(_row('r1', 'Ahmed Travelling', 'travelling',
              'Travel Started', remaining: 10, remainingText: '10 Days Remaining')),
          VisaTraveller.fromMap(_row('r2', 'Bina Overdue', 'overdue',
              'Return Overdue', remaining: -3, remainingText: '3 Days Overdue')),
          VisaTraveller.fromMap(_row('r3', 'Chand NoDates', 'none',
              'No Travel Dates', departure: '', ret: '')),
          VisaTraveller.fromMap(_row('r4', 'Dua Reversed', 'reversed',
              'Posting Reversed', posted: false)),
        ],
        today: '2026-12-20',
        generatedAt: '2026-12-20T05:00:00.000Z',
        canEdit: canEdit,
        canSetDates: canSetDates,
        canSeePosting: false,
      );

  @override
  Future<VisaTraveller> setDates(String id,
      {required String departure,
      required String returnDate,
      TravelSeen? seen,
      String reason = ''}) async {
    calls.add('dates $id $departure $returnDate'
        '${seen == null ? '' : ' seen ${seen.departure} ${seen.returnDate}'}');
    return VisaTraveller.fromMap(_row(id, 'x', 'upcoming', 'Upcoming'));
  }

  @override
  Future<DatesFilled> fillDates(List<String> ids,
          {required String departure, required String returnDate}) async =>
      (saved: const <VisaTraveller>[], kept: const <VisaTraveller>[],
        failed: const <({String id, String name, String reason})>[]);

  @override
  Future<VisaTraveller> confirmReturned(String id, String actual) async {
    calls.add('returned $id $actual');
    return VisaTraveller.fromMap({
      ..._row(id, 'Bina Overdue', 'returned', 'Returned',
          remainingText: 'Returned'),
      'returnedActual': actual, 'returnedBy': 'Ops',
      'returnedAt': '2026-12-20T06:00:00.000Z',
    });
  }

  @override
  Future<VisaTraveller> undoReturned(String id, String reason) async {
    calls.add('undo $id $reason');
    return VisaTraveller.fromMap(_row(id, 'Bina Overdue', 'overdue',
        'Return Overdue', remaining: -3, remainingText: '3 Days Overdue'));
  }
}

Future<_FakeApi> _pump(WidgetTester t,
    {bool canEdit = true, bool canSetDates = false}) async {
  t.view.physicalSize = const Size(1700, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _FakeApi()
    ..canEdit = canEdit
    ..canSetDates = canSetDates;
  await t.pumpWidget(ProviderScope(
    overrides: [visaTravelApiProvider.overrideWithValue(api)],
    child: const MaterialApp(
        home: Scaffold(body: VisaTravelReportScreen())),
  ));
  await t.pumpAndSettle();
  return api;
}

String _cardCount(WidgetTester t, String key) => t
    .widget<Text>(find
        .descendant(
            of: find.byKey(ValueKey('travel-card-$key')),
            matching: find.byType(Text))
        .first)
    .data!;

void main() {
  test('the stay is counted from the two calendar dates', () {
    expect(plannedStay('2026-12-15', '2027-01-05'), 21);
    expect(plannedStay('2026-12-15', ''), isNull);
    expect(plannedStay('2026-12-15', '2026-12-14'), isNull);
    expect(travelDate('2026-12-05'), '05 Dec 2026');
    expect(TravelDatesEditor.problem('2026-12-15', '2026-12-14'), isNotNull);
    expect(TravelDatesEditor.problem('2026-12-15', ''), isNull);
  });

  testWidgets('the editor shows the stay, and says when it is incomplete',
      (t) async {
    Widget ed(String d, String r) => MaterialApp(
        home: Scaffold(
            body: TravelDatesEditor(
                departure: d, returnDate: r, onChanged: (_, _) {})));
    await t.pumpWidget(ed('2026-12-15', '2027-01-05'));
    expect(find.text('Planned stay: 21 Days'), findsOneWidget);
    expect(find.text('15 Dec 2026'), findsOneWidget);
    await t.pumpWidget(ed('2026-12-15', ''));
    expect(find.byKey(const ValueKey('travel-stay')), findsNothing);
    expect(find.textContaining('incomplete'), findsOneWidget);
    await t.pumpWidget(ed('2026-12-15', '2026-12-01'));
    expect(find.textContaining('cannot be before'), findsOneWidget);
  });

  testWidgets('the report lists posted visas with live cards and filters',
      (t) async {
    await _pump(t);
    // Big red alert banner + sign on the undated visa.
    expect(find.byKey(const ValueKey('travel-missing-dates-alert')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('travel-no-dates-r3')),
        findsOneWidget);
    expect(find.text('NO TRAVEL DATES'), findsWidgets);
    expect(find.text('Ahmed Travelling'), findsOneWidget);
    expect(find.text('10 Days Remaining'), findsOneWidget);
    expect(find.text('3 Days Overdue'), findsOneWidget);
    expect(find.textContaining(RegExp('posting reversed', caseSensitive: false)),
        findsOneWidget);
    // A reversed posting is not counted as a traveller.
    expect(_cardCount(t, 'total'), '3');
    expect(_cardCount(t, 'overdue'), '1');
    expect(_cardCount(t, 'returned'), '0');

    await t.tap(find.byKey(const ValueKey('travel-card-overdue')));
    await t.pumpAndSettle();
    expect(find.text('Bina Overdue'), findsOneWidget);
    expect(find.text('Ahmed Travelling'), findsNothing);

    await t.tap(find.byKey(const ValueKey('travel-quick-missing')));
    await t.pumpAndSettle();
    expect(find.text('Chand NoDates'), findsOneWidget);
    expect(find.text('Bina Overdue'), findsNothing);

    await t.tap(find.byKey(const ValueKey('travel-quick-all')));
    await t.enterText(find.byType(TextField).first, 'zam zam');
    await t.pumpAndSettle();
    expect(find.text('Chand NoDates'), findsOneWidget);
    expect(find.text('Ahmed Travelling'), findsNothing);
    expect(_cardCount(t, 'total'), '1');
  });

  testWidgets('an overdue passenger is confirmed returned, then corrected',
      (t) async {
    final api = await _pump(t);
    await t.tap(find.byKey(const ValueKey('travel-row-r2')));
    await t.pumpAndSettle();
    expect(find.text('Confirm Passenger Returned'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('travel-returned')));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirm returned'));
    await t.pumpAndSettle();
    expect(api.calls.single, 'returned r2 2026-12-20');
    expect(find.text('Correct Confirmed Return'), findsOneWidget);
    expect(find.text('Confirm Passenger Returned'), findsNothing);

    await t.tap(find.byKey(const ValueKey('travel-undo')));
    await t.pumpAndSettle();
    await t.enterText(
        find.byKey(const ValueKey('travel-undo-reason')), 'wrong passenger');
    await t.tap(find.text('Withdraw confirmation'));
    await t.pumpAndSettle();
    expect(api.calls.last, 'undo r2 wrong passenger');
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    // The list and the cards follow at once.
    expect(_cardCount(t, 'overdue'), '1');
    expect(_cardCount(t, 'returned'), '0');
  });

  testWidgets('a read-only login gets no travel controls, and a reversed '
      'posting cannot be confirmed', (t) async {
    await _pump(t, canEdit: false);
    await t.tap(find.byKey(const ValueKey('travel-row-r2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('travel-edit')), findsNothing);
    expect(find.byKey(const ValueKey('travel-returned')), findsNothing);
  });

  testWidgets('Accounts, who may post, set the dates here too; the return '
      'stays with the desks', (t) async {
    final api = await _pump(t, canEdit: false, canSetDates: true);
    await t.tap(find.byKey(const ValueKey('travel-row-r2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('travel-returned')), findsNothing);
    await t.tap(find.byKey(const ValueKey('travel-edit')));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Clear').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('travel-save')));
    await t.pumpAndSettle();
    // With what the window showed, so nothing newer is put back.
    expect(api.calls.single, 'dates r2 2026-12-10  seen 2026-12-10 2026-12-30');
  });

  // Screens 2 of the review of 22 December: after one save the button was
  // gone on every other visa until somebody pressed Refresh, and Accounts
  // work through the missing dates one by one.
  testWidgets('Accounts save the dates of one visa, and the next one still has '
      'its button', (t) async {
    final api = await _pump(t, canEdit: false, canSetDates: true);
    final edit = find.byKey(const ValueKey('travel-edit'));
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.byKey(const ValueKey('travel-row-r1')));
    await tap(edit);
    await tap(find.byKey(const ValueKey('travel-save')));
    expect(api.calls.single, startsWith('dates r1 '));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    // One that has its dates, and one that has none.
    for (final id in ['r2', 'r3']) {
      await tap(find.byKey(ValueKey('travel-row-$id')));
      expect(edit, findsOneWidget, reason: id);
      expect(find.byKey(const ValueKey('travel-returned')), findsNothing,
          reason: 'the return stays with the visa desk');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }
  });

  test('a report with one row changed keeps everything else', () {
    final was = VisaTravelReport(
        rows: [
          VisaTraveller.fromMap(_row('r1', 'One', 'none', 'No Travel Dates')),
          VisaTraveller.fromMap(_row('r2', 'Two', 'none', 'No Travel Dates')),
        ],
        today: '2026-12-20', generatedAt: '2026-12-20T05:00:00.000Z',
        canEdit: false, canSetDates: true, canSeePosting: true);
    final now = was.withRow(VisaTraveller.fromMap(
        _row('r2', 'Two', 'upcoming', 'Upcoming')));
    expect([for (final r in now.rows) '${r.id} ${r.status}'],
        ['r1 none', 'r2 upcoming']);
    expect((now.canEdit, now.canSetDates, now.canSeePosting),
        (false, true, true));
    expect((now.today, now.generatedAt), (was.today, was.generatedAt));
  });

  testWidgets('a reversed posting keeps its dates editable but cannot be '
      'confirmed returned', (t) async {
    await _pump(t);
    await t.tap(find.byKey(const ValueKey('travel-row-r4')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('travel-returned')), findsNothing);
    expect(find.byKey(const ValueKey('travel-edit')), findsOneWidget);
  });

  testWidgets('the Reports dashboard draws only what the login can open',
      (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    String? opened;
    const open = {'Visa Travel Tracking', 'Import & Posting', 'Statements'};
    final api = FakeReportsApi();
    await t.pumpWidget(ProviderScope(
        overrides: [managementReportsProvider.overrideWithValue(api)],
        child: MaterialApp(
            home: Scaffold(
                body: ReportsHubScreen(
                    onOpenSection: (l) => opened = l,
                    canOpenSection: open.contains)))));
    await t.pumpAndSettle();
    // The reports the server runs for this login, and its saved view.
    expect(find.text('Quotation Register'), findsOneWidget);
    expect(find.text('Agent Business'), findsOneWidget);
    expect(find.text('My confirmed'), findsOneWidget);
    expect(find.text('Visa Travel & Return Tracking'), findsOneWidget);
    expect(find.text('Party Statements'), findsOneWidget);
    expect(find.text('General Ledger'), findsNothing);
    expect(find.text('ACCOUNTS & FINANCE'), findsNothing);
    await t.tap(find.text('Visa Travel & Return Tracking'));
    expect(opened, 'Visa Travel Tracking');
    await t.enterText(find.byType(TextField), 'statement');
    await t.pumpAndSettle();
    expect(find.text('Visa Travel & Return Tracking'), findsNothing);
    expect(find.text('Party Statements'), findsOneWidget);
    expect(find.text('Quotation Register'), findsNothing);
  });

  testWidgets('a report: server filters, totals, drill-down, export, save',
      (t) async {
    t.view.physicalSize = const Size(1500, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = FakeReportsApi();
    String? opened;
    await t.pumpWidget(ProviderScope(
        overrides: [managementReportsProvider.overrideWithValue(api)],
        child: MaterialApp(
            home: Scaffold(
                body: ReportsHubScreen(
                    onOpenSection: (l) => opened = l,
                    canOpenSection: (_) => true)))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('report-live-agentBusiness')));
    await t.pumpAndSettle();
    // The first run asks for this month, by dates.
    expect(api.runs.last.$1, 'agentBusiness');
    expect(api.runs.last.$2['from'], isNotEmpty);
    expect(find.text('Al Noor'), findsOneWidget);
    expect(find.text('TOTAL'), findsOneWidget);
    // A group row opens the quotations behind it, filtered to it.
    await t.tap(find.text('Al Noor'));
    await t.pumpAndSettle();
    expect(api.runs.last.$1, 'quotations');
    expect(api.runs.last.$2['agent'], 'Al Noor');
    expect(find.text('Q3'), findsOneWidget);
    // A filter is sent to the server, not applied on the screen.
    await t.tap(find.byKey(const ValueKey('report-filter-status')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Confirmed').last);
    await t.pumpAndSettle();
    expect(api.runs.last.$2['status'], 'Confirmed');
    // Sorting too.
    await t.tap(find.byKey(const ValueKey('report-sort-valuePkr')).last);
    await t.pumpAndSettle();
    expect(api.sorts.last, 'valuePkr');
    // Saving a view keeps the period by name.
    await t.tap(find.byKey(const ValueKey('report-save-view')).last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('view-name')), 'Noor confirmed');
    await t.tap(find.byKey(const ValueKey('view-save')));
    await t.pumpAndSettle();
    expect(api.saved.single.$1, 'Noor confirmed');
    expect(api.saved.single.$2['agent'], 'Al Noor');
    expect(api.saved.single.$2['status'], 'Confirmed');
    // A row opens its record's screen.
    await t.tap(find.text('Q3'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('report-open-section')));
    await t.pumpAndSettle();
    expect(opened, 'Quotations');
  });

  testWidgets('the dashboard figures: only what is sent, and a tap drills in',
      (t) async {
    t.view.physicalSize = const Size(1500, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = FakeReportsApi()
      ..figures = {
        'sales': {
          'thisMonth': {'quotedPkr': 750000, 'confirmedPkr': 650000, 'count': 3, 'confirmed': 2, 'conversion': 66.7},
          'lastMonth': {'quotedPkr': 100000, 'confirmedPkr': 325000, 'count': 1, 'confirmed': 0, 'conversion': 0},
        },
        'byService': {
          'rows': [
            {'name': 'Air Ticket', 'valuePkr': 400000},
          ],
          'range': {'from': '2026-09-16', 'to': '2026-12-14'},
        },
        'topAgents': {'rows': [], 'range': {}},
      };
    await t.pumpWidget(ProviderScope(
        overrides: [managementReportsProvider.overrideWithValue(api)],
        child: MaterialApp(
            home: Scaffold(
                body: ReportsHubScreen(
                    onOpenSection: (_) {}, canOpenSection: (_) => true)))));
    await t.pumpAndSettle();
    expect(find.text('PKR 650,000'), findsOneWidget);
    expect(find.text('Up 100% vs last month'), findsOneWidget);
    expect(find.text('66.7%'), findsOneWidget);
    // Finance figures were not sent: not drawn.
    expect(find.byKey(const ValueKey('chart-stat-collections')), findsNothing);
    expect(find.byKey(const ValueKey('chart-stat-receivables')), findsNothing);
    expect(find.byKey(const ValueKey('chart-bars-agents')), findsNothing);
    await t.tap(find.byKey(const ValueKey('chart-bar-services-Air Ticket')));
    await t.pumpAndSettle();
    expect(api.runs.last.$1, 'quotations');
    expect(api.runs.last.$2['service'], 'Air Ticket');
    expect(api.runs.last.$2['from'], '2026-09-16');
  });

  testWidgets('a refused report says why and shows no rows', (t) async {
    final api = FakeReportsApi()..fail = 'Your login cannot open this report.';
    await t.pumpWidget(ProviderScope(
        overrides: [managementReportsProvider.overrideWithValue(api)],
        child: MaterialApp(
            home: Scaffold(
                body: ManagementReportPanel(
                    info: api.infos.first, all: api.infos)))));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-error')), findsOneWidget);
    expect(find.text('Your login cannot open this report.'), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);
  });
}

class FakeReportsApi implements ManagementReportsApi {
  String fail = '';
  final runs = <(String, Map<String, String>)>[];
  final sorts = <String>[];
  final saved = <(String, Map<String, String>)>[];
  final infos = [
    ReportInfo.fromMap({
      'key': 'quotations',
      'title': 'Quotation Register',
      'category': 'Sales Reports',
      'about': 'Every quotation',
      'section': 'Quotations',
      'filters': ['date', 'status', 'agent', 'search'],
    }),
    ReportInfo.fromMap({
      'key': 'agentBusiness',
      'title': 'Agent Business',
      'category': 'Agent & Customer Reports',
      'about': 'B2B business per agent',
      'group': true,
      'filters': ['date'],
      'drill': {'report': 'quotations', 'filter': 'agent'},
    }),
  ];

  @override
  Future<List<ReportInfo>> catalog() async => infos;

  @override
  Future<ReportResult> run(String report,
      {Map<String, String> filters = const {},
      String sortKey = '',
      bool ascending = false,
      int page = 1,
      int pageSize = 50}) async {
    if (fail.isNotEmpty) throw ReportFailure(fail);
    runs.add((report, filters));
    if (sortKey.isNotEmpty) sorts.add(sortKey);
    return ReportResult.fromMap(report == 'agentBusiness'
        ? {
            'title': 'Agent Business',
            'columns': [
              {'key': 'name', 'label': 'Agent', 'type': 'text'},
              {'key': 'count', 'label': 'Quotations', 'type': 'int'},
            ],
            'rows': [
              {'id': 'Al Noor', 'name': 'Al Noor', 'count': 2},
            ],
            'totals': {'count': 2},
            'total': 1,
          }
        : {
            'title': 'Quotation Register',
            'columns': [
              {'key': 'number', 'label': 'Quotation', 'type': 'text'},
              {'key': 'status', 'label': 'Status', 'type': 'text'},
              {'key': 'valuePkr', 'label': 'Value PKR', 'type': 'money'},
            ],
            'rows': [
              {'id': 'Q3', 'number': 'Q3', 'status': 'Sent', 'valuePkr': 400000},
            ],
            'totals': {'valuePkr': 400000},
            'options': {
              'status': ['Confirmed', 'Sent'],
            },
            'total': 1,
          });
  }

  @override
  Future<(String, String)> export(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false}) async =>
      ('x.csv', 'a,b');

  @override
  Future<ReportResult> exportAll(String report,
          {Map<String, String> filters = const {},
          String sortKey = '',
          bool ascending = false}) =>
      run(report, filters: filters);

  Map<String, dynamic> figures = const {};
  @override
  Future<Map<String, dynamic>> summary() async => figures;

  @override
  Future<List<ReportView>> views() async => [
        ReportView.fromMap({
          'id': 'v1',
          'name': 'My confirmed',
          'report': 'quotations',
          'filters': {'status': 'Confirmed'},
        }),
      ];

  @override
  Future<void> saveView(
      {String id = '',
      required String name,
      required String report,
      required Map<String, String> filters,
      String frequency = 'none',
      String emails = ''}) async {
    saved.add((name, filters));
  }

  @override
  Future<void> deleteView(String id) async {}
}
