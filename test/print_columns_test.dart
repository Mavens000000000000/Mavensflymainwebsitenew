// Print columns chooser, Phase 1 (owner, 26 Dec 2026): tick what
// shows on a report print/Excel, default all ticked, selection
// remembered per report. Visa Travel Tracking + the finance reports
// door (_showReport: P&L, Balance Sheet, Trial Balance, Cash/Bank
// Book, profit, outstanding, aging).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/visa_travel_report.dart';
import 'package:mavensfly/features/admin/widgets/print_columns.dart';

const _visaHeaders = [
  'S.No', 'Posting Date', 'Departure', 'Return', 'Passenger',
  'Passport No.', 'Visa Type', 'Agent', 'Vendor',
  'Planned Stay', 'Days Remaining', 'Travel Status',
  'Posting Reference', 'Posted By',
];

Map<String, dynamic> _row(String id, String name) => {
      'id': id, 'posted': true, 'ref': 'POST-$id', 'invoice': 'INV-$id',
      'postedAt': '2026-12-18T05:00:00.000Z', 'postedBy': 'Asif',
      'agentId': 'a1', 'agentName': 'Al Noor Travels',
      'vendorId': 'v1', 'vendorName': 'Vendor Sample One',
      'name': name, 'passportNumber': 'ZZ000000$id', 'visaType': 'Umrah',
      'departure': '2027-01-05', 'return': '2027-01-20',
      'plannedDays': 15, 'remainingDays': 40,
      'remaining': '40 Days Remaining', 'status': 'upcoming',
      'statusLabel': 'Upcoming', 'history': const [],
    };

class _FakeApi implements VisaTravelApi {
  @override
  Future<VisaTravelReport> report() async => VisaTravelReport(
        rows: [
          VisaTraveller.fromMap(_row('1', 'Earliest Traveller')),
          VisaTraveller.fromMap(_row('2', 'Middle Traveller')),
        ],
        today: '2026-12-26',
        generatedAt: '2026-12-26T05:00:00.000Z',
        canEdit: true,
        canSeePosting: false,
      );
  @override
  Future<VisaTraveller> setDates(String id,
          {required String departure, required String returnDate}) =>
      throw UnimplementedError();
  @override
  Future<VisaTraveller> confirmReturned(String id, String actual) =>
      throw UnimplementedError();
  @override
  Future<VisaTraveller> undoReturned(String id, String reason) =>
      throw UnimplementedError();
}

Future<void> _shot(WidgetTester t, GlobalKey key, String name) async {
  await t.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/shots')..createSync(recursive: true);
    File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// Opens the chooser from a plain button and captures its result.
Widget _harness(GlobalKey key, void Function(Set<String>?) onResult,
    {required List<String> headers,
    required String reportKey,
    String title = 'Sample Report',
    Set<String> lockedIds = const {},
    Set<int> lockedIndexes = const {},
    String actionLabel = 'Apply columns'}) {
  return RepaintBoundary(
    key: key,
    child: MaterialApp(
      theme: AppTheme.console,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              key: const ValueKey('open-chooser'),
              onPressed: () async {
                onResult(await showPrintColumnsDialog(context,
                    reportTitle: title,
                    reportKey: reportKey,
                    headers: headers,
                    lockedIds: lockedIds,
                    lockedIndexes: lockedIndexes,
                    actionLabel: actionLabel));
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(resetPrintColumnMemory);

  group('filter math', () {
    test('all ticked is the old output, untouched', () {
      final rows = [
        ['1', 'Earliest Traveller', 'Al Noor Travels'],
      ];
      final out = filterPrintColumns(
          const ['S.No', 'Passenger', 'Agent'], rows, const {});
      expect(out.headers, ['S.No', 'Passenger', 'Agent']);
      expect(identical(out.rows, rows), isTrue);
    });

    test('hidden agent and vendor values appear nowhere', () {
      final rows = [
        [
          '1', '18 Dec 2026', '05 Jan 2027', '20 Jan 2027',
          'Earliest Traveller', 'ZZ0000001', 'Umrah', 'AGENT-SECRET',
          'VENDOR-SECRET', '15 Days', '40 Days Remaining', 'Upcoming',
          'POST-1', 'Asif',
        ],
      ];
      final out = filterPrintColumns(
          _visaHeaders, rows, {'agent', 'vendor'},
          lockedIds: const {'passenger'});
      final everything = [...out.headers, ...out.rows.expand((r) => r)]
          .join('|');
      expect(everything.contains('AGENT-SECRET'), isFalse);
      expect(everything.contains('VENDOR-SECRET'), isFalse);
      expect(everything.contains('Agent'), isFalse);
      expect(everything.contains('Vendor'), isFalse);
      expect(out.headers, contains('Passenger'));
      expect(out.rows.single, contains('Earliest Traveller'));
      expect(out.headers.length, 12);
      expect(out.rows.single.length, 12);
    });

    test('a locked column stays even if an old selection hid it', () {
      final out = filterPrintColumns(_visaHeaders, const [
        ['1']
      ], {
        'passenger'
      }, lockedIds: const {
        'passenger'
      });
      expect(out.headers, _visaHeaders);
    });

    test('group label rows keep their label (Trial Balance paper)', () {
      // Screen Type / paper Code share position 2: hidden by index.
      final hidden = hiddenPrintColumnIndexes(
          const ['Account', 'Type', 'Debit', 'Credit'], {'type', 'debit'},
          lockedIndexes: const {0});
      expect(hidden, {1, 2});
      expect(filterPrintRow(['ASSETS'], 4, hidden), ['ASSETS']);
      expect(
          filterPrintRow(['Cash', '1000', '5,000', ''], 4, hidden),
          ['Cash', '']);
      expect(
          filterPrintRow(['GRAND TOTAL', '', '9,000', '9,000'], 4, hidden),
          ['GRAND TOTAL', '9,000']);
    });

    test('blank and duplicate headings get usable ids and labels', () {
      final cols = printColumnsOf(const ['', 'PKR', 'PKR'],
          lockedIndexes: const {0});
      expect(cols.map((c) => c.id), ['column-1', 'pkr', 'pkr-2']);
      expect(cols.first.label, 'Item');
      expect(cols.first.locked, isTrue);
      final out = filterPrintColumns(
          const ['', 'PKR'], const [
        ['ASSETS', ''],
        ['Cash', '5,000'],
      ], {
        'pkr'
      }, lockedIndexes: const {
        0
      });
      expect(out.headers, ['']);
      expect(out.rows, [
        ['ASSETS'],
        ['Cash'],
      ]);
    });
  });

  group('remembered selection', () {
    test('save and restore, per report', () {
      saveHiddenPrintColumns('visa-travel-tracking', {'agent'});
      saveHiddenPrintColumns('trial-balance', {'type'});
      expect(loadHiddenPrintColumns('visa-travel-tracking'), {'agent'});
      expect(loadHiddenPrintColumns('trial-balance'), {'type'});
      expect(loadHiddenPrintColumns('cash-book'), isEmpty);
    });

    test('a column added later arrives ticked; stale ids drop', () {
      saveHiddenPrintColumns('sample', {'agent', 'gone-column'});
      final saved = savedHiddenPrintColumns(
          'sample', const ['Passenger', 'Agent', 'New Column']);
      expect(saved, {'agent'});
      final out = filterPrintColumns(
          const ['Passenger', 'Agent', 'New Column'],
          const [
            ['A', 'B', 'C']
          ],
          saved);
      expect(out.headers, ['Passenger', 'New Column']);
    });
  });

  testWidgets('visa chooser: default all tick, untick agent+vendor, '
      'confirm saves', (t) async {
    t.view.physicalSize = const Size(1500, 950);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    Set<String>? result;
    var answered = false;
    await t.pumpWidget(_harness(key, (r) {
      result = r;
      answered = true;
    },
        headers: _visaHeaders,
        reportKey: 'visa-travel-tracking',
        title: 'Visa Travel & Return Tracking',
        lockedIds: const {'passenger'},
        actionLabel: 'Print / PDF'));
    await t.tap(find.byKey(const ValueKey('open-chooser')));
    await t.pumpAndSettle();
    expect(find.text('14 of 14 shown'), findsOneWidget);
    expect(find.text('Passenger'), findsOneWidget);
    expect(find.text('Always shown'), findsOneWidget);
    // Passenger is locked: tapping it changes nothing.
    await t.tap(find.byKey(const ValueKey('print-col-passenger')));
    await t.pumpAndSettle();
    expect(find.text('14 of 14 shown'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('print-col-agent')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('print-col-vendor')));
    await t.pumpAndSettle();
    expect(find.text('12 of 14 shown'), findsOneWidget);
    await _shot(t, key, 'print-columns-visa-chooser.png');

    await t.tap(find.byKey(const ValueKey('print-columns-confirm')));
    await t.pumpAndSettle();
    expect(answered, isTrue);
    expect(result, {'agent', 'vendor'});
    expect(loadHiddenPrintColumns('visa-travel-tracking'),
        {'agent', 'vendor'});
  });

  testWidgets('cancel prints and saves nothing; select all and reset '
      'restore every tick', (t) async {
    t.view.physicalSize = const Size(1500, 950);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    saveHiddenPrintColumns('trial-balance', {'type'});
    Set<String>? result;
    var answered = false;
    await t.pumpWidget(_harness(key, (r) {
      result = r;
      answered = true;
    },
        headers: const ['Account', 'Type', 'Debit', 'Credit'],
        reportKey: 'trial-balance',
        title: 'Trial Balance',
        lockedIndexes: const {0}));
    await t.tap(find.byKey(const ValueKey('open-chooser')));
    await t.pumpAndSettle();
    // The remembered selection is restored.
    expect(find.text('3 of 4 shown'), findsOneWidget);
    await _shot(t, key, 'print-columns-trial-balance.png');
    // Cancel: nothing returned, saved selection untouched.
    await t.tap(find.byKey(const ValueKey('print-columns-cancel')));
    await t.pumpAndSettle();
    expect(answered, isTrue);
    expect(result, isNull);
    expect(loadHiddenPrintColumns('trial-balance'), {'type'});

    // Reopen, untick Debit too, then Select all brings every tick back.
    answered = false;
    await t.tap(find.byKey(const ValueKey('open-chooser')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('print-col-debit')));
    await t.pumpAndSettle();
    expect(find.text('2 of 4 shown'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('print-columns-select-all')));
    await t.pumpAndSettle();
    expect(find.text('4 of 4 shown'), findsOneWidget);
    // Untick Credit, Reset restores the default (all ticked).
    await t.tap(find.byKey(const ValueKey('print-col-credit')));
    await t.pumpAndSettle();
    expect(find.text('3 of 4 shown'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('print-columns-reset')));
    await t.pumpAndSettle();
    expect(find.text('4 of 4 shown'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('print-columns-confirm')));
    await t.pumpAndSettle();
    expect(result, isEmpty);
    expect(loadHiddenPrintColumns('trial-balance'), isEmpty);
  });

  testWidgets('at least one column: confirm disables when none ticked',
      (t) async {
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(_harness(key, (_) {},
        headers: const ['Date', 'Amount'], reportKey: 'sample-none'));
    await t.tap(find.byKey(const ValueKey('open-chooser')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('print-col-date')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('print-col-amount')));
    await t.pumpAndSettle();
    expect(find.text('0 of 2 shown'), findsOneWidget);
    expect(find.text('Tick at least one column to continue.'),
        findsOneWidget);
    final confirm = t.widget<FilledButton>(
        find.byKey(const ValueKey('print-columns-confirm')));
    expect(confirm.onPressed, isNull);
  });

  testWidgets('staff chooser never shows a column staff was not given',
      (t) async {
    // Department-wise Profit is profit-gated upstream; a staff export
    // without Cost/Margin hands the chooser only these headings, and
    // there is no tick that can bring Cost back.
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(_harness(key, (_) {},
        headers: const ['Department', 'Files', 'Sell'],
        reportKey: 'department-profit-staff',
        title: 'Department-wise Profit',
        lockedIndexes: const {0}));
    await t.tap(find.byKey(const ValueKey('open-chooser')));
    await t.pumpAndSettle();
    expect(find.text('Cost'), findsNothing);
    expect(find.text('Margin'), findsNothing);
    expect(find.text('3 of 3 shown'), findsOneWidget);
  });

  testWidgets('cash book chooser screenshot (Date locked)', (t) async {
    t.view.physicalSize = const Size(1500, 950);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(_harness(key, (_) {},
        headers: const ['Date', 'Account', 'Voucher', 'In', 'Out'],
        reportKey: 'cash-book',
        title: 'Cash Book (01 Dec 2026 – 26 Dec 2026)',
        lockedIndexes: const {0}));
    await t.tap(find.byKey(const ValueKey('open-chooser')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('print-col-account')));
    await t.pumpAndSettle();
    expect(find.text('4 of 5 shown'), findsOneWidget);
    await _shot(t, key, 'print-columns-cash-book.png');
  });

  testWidgets('visa screen: PDF/Print opens the chooser first, '
      'cancel exports nothing', (t) async {
    t.view.physicalSize = const Size(1900, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: [visaTravelApiProvider.overrideWithValue(_FakeApi())],
        child: MaterialApp(
          theme: AppTheme.console,
          home: const Scaffold(body: VisaTravelReportScreen()),
        ),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('travel-pdf')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('print-columns-dialog')),
        findsOneWidget);
    expect(find.text('14 of 14 shown'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('print-col-agent')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('print-col-vendor')));
    await t.pumpAndSettle();
    expect(find.text('12 of 14 shown'), findsOneWidget);
    await _shot(t, key, 'print-columns-visa-screen.png');
    await t.tap(find.byKey(const ValueKey('print-columns-cancel')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('print-columns-dialog')), findsNothing);
    expect(loadHiddenPrintColumns('visa-travel-tracking'), isEmpty);
    // Excel opens the same chooser with its own action label.
    await t.tap(find.byKey(const ValueKey('travel-xlsx')));
    await t.pumpAndSettle();
    expect(find.text('Export Excel'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('print-columns-cancel')));
    await t.pumpAndSettle();
  });

  testWidgets('visa screen: a selection saved under the old vendor '
      'column name still hides Vendor', (t) async {
    t.view.physicalSize = const Size(1900, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // Saved before the column was renamed to just Vendor.
    saveHiddenPrintColumns('visa-travel-tracking', {'vendor-shirka'});
    await t.pumpWidget(ProviderScope(
      overrides: [visaTravelApiProvider.overrideWithValue(_FakeApi())],
      child: MaterialApp(
        theme: AppTheme.console,
        home: const Scaffold(body: VisaTravelReportScreen()),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('travel-pdf')));
    await t.pumpAndSettle();
    expect(find.text('13 of 14 shown'), findsOneWidget);
    expect(find.text('Vendor'), findsOneWidget);
    expect(find.textContaining('Shirka'), findsNothing);
    await t.tap(find.byKey(const ValueKey('print-columns-cancel')));
    await t.pumpAndSettle();
  });
}
