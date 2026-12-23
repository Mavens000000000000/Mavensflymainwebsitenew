// Console polish audit, area 5 (22 Dec 2026): the entrance, the shell,
// the dashboard, Settings, User Management, notifications, Website
// Leads and CRM Insights, each on a laptop (1280) and a phone (390),
// with their dialogs, in pictures.
//
// Every scene is pumped with fake providers and made-up people (ZZ
// names, example.test addresses), laid out in the real Inter, and must
// finish with no layout exception. Pictures go under
// build/test-output/polish/area5/<scene>-<stage>-<width>.png, where
// <stage> is POLISH_STAGE (default 'after'). With POLISH_STAGE=before
// the pictures are taken and the overflow check is only reported, so
// the broken state can be photographed before it is fixed.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/currency/app_currency.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/net/online_status.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/widgets/offline_bar.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/fx.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/models/sheet_connection.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/data/repositories.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/sheets/sheets_sync.dart';
import 'package:mavensfly/features/admin/admin_crm_insights.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_dashboard_home.dart';
import 'package:mavensfly/features/admin/admin_email_ai.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_leads.dart';
import 'package:mavensfly/features/admin/admin_logs.dart';
import 'package:mavensfly/features/admin/admin_notify_matrix.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/admin_settings.dart';
import 'package:mavensfly/features/admin/admin_sheets.dart';
import 'package:mavensfly/features/admin/admin_staff.dart';
import 'package:mavensfly/features/admin/admin_twilio.dart';
import 'package:mavensfly/features/admin/admin_wa_vendor_templates.dart';
import 'package:mavensfly/features/admin/admin_whatsapp_templates.dart';
import 'package:mavensfly/features/admin/backup_card.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/console_help.dart';
import 'package:mavensfly/features/admin/dashboard/accounts_queue.dart';
import 'package:mavensfly/features/admin/department_records_card.dart';
import 'package:mavensfly/features/admin/erase_data_card.dart';
import 'package:mavensfly/features/admin/invoice_posting_queue.dart';
import 'package:mavensfly/features/admin/lead_ownership_widgets.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/staff_access_problem.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

import 'support/console_look.dart';
import 'support/made_up_days.dart';
import 'support/ops_sample_days.dart';
import 'support/test_output.dart';

// ── People and records: all made up ───────────────────────────────────

final _owner = StaffMember(
  email: kSuperAdminEmails.first,
  name: 'ZZ Owner',
  department: Department.superAdmin,
  role: 'systemAdmin',
);
const _accountant = StaffMember(
  email: 'zz.accounts@example.test',
  name: 'ZZ Amna Test',
  department: Department.accounts,
);

const _sales = StaffMember(
  email: 'zz.sales@example.test',
  name: 'ZZ Bilal Test',
  department: Department.sales,
);

/// The clock the screens read: every record below is dated from it.
final _now = runClock;

List<Lead> _leads() => [
      for (var i = 0; i < 5; i++)
        Lead(
          id: 'zz-lead-$i',
          kind: i.isEven ? LeadKind.inquiry : LeadKind.booking,
          name: 'ZZ Lead Person $i',
          phone: '+92 300 000000$i',
          summary: 'Umrah, 4 travellers, 14 nights, Makkah and Madinah '
              'hotels near the Haram, with transport between the cities',
          dept: i.isEven ? 'sales' : 'umrah',
          status: LeadStatus.values[i % LeadStatus.values.length],
          createdAt: _now.subtract(Duration(hours: 3 * i + 1)),
          raw: {
            'source': i.isEven ? 'microsoft-ads' : 'excel-import',
            if (i == 0) 'campaign': 'Ramadan family packages 2027',
            'service': 'Umrah package with transport',
            'email': 'zz.lead$i@example.test',
            'city': 'Lahore',
            'message': 'We are a family of four. Please quote a 14 night '
                'package in Ramadan with a hotel close to the Haram and '
                'airport transfers. Travelling from Lahore.',
          },
        ),
    ];

List<AppNotification> _notifications() => [
      AppNotification(
        id: 'n1',
        title: 'New website lead: ZZ Lead Person 0',
        body: 'Umrah package with transport, 4 travellers, from Lahore.',
        type: 'lead',
        dept: 'sales',
        at: _now.subtract(const Duration(minutes: 20)),
        event: 'lead.new',
        priority: 'high',
      ),
      AppNotification(
        id: 'n2',
        title: 'Invoice MF-INV-ZZ-0001 is overdue by 12 days',
        body: 'ZZ Noor Travels owes Rs 250,000 on this invoice.',
        type: 'invoice',
        at: _now.subtract(const Duration(hours: 5)),
        event: 'invoice.overdue',
        priority: 'urgent',
      ),
      AppNotification(
        id: 'n3',
        title: 'Backup completed',
        body: 'The nightly backup finished with 1,204 records.',
        type: 'system',
        at: _now.subtract(const Duration(days: 1)),
        event: 'system.backup',
        priority: 'normal',
        readBy: [kSuperAdminEmails.first],
      ),
    ];

List<ActivityEntry> _activity() => [
      for (var i = 0; i < 4; i++)
        ActivityEntry(
          id: 'a$i',
          byEmail: 'zz.sales@example.test',
          dept: 'sales',
          action: i.isEven ? 'lead.status' : 'lead.note',
          summary: 'ZZ Sales marked ZZ Lead Person $i as contacted',
          at: _now.subtract(Duration(hours: i + 1)),
        ),
    ];

Map<String, dynamic> _logRow(int i, {bool failed = false}) => {
      'id': 'row$i',
      'at': _now.subtract(Duration(minutes: 7 * i)).toIso8601String(),
      'deliveredAt': _now.subtract(Duration(minutes: 7 * i)).toIso8601String(),
      'to': 'zz.person$i@example.test',
      'subject': 'Your MavensFLY quotation MF-QT-ZZ-000$i',
      'title': 'Quotation MF-QT-ZZ-000$i sent',
      'body': 'The quotation was emailed to the customer.',
      'action': 'sendQuotation',
      'event': 'quotation.sent',
      'type': 'quotation',
      'dept': 'sales',
      'by': 'zz.sales@example.test',
      'status': failed ? 'failed' : 'sent',
      'ok': !failed,
      'sent': !failed,
      'failed': failed,
      'delivered': !failed,
      'error': failed ? 'Mailbox unavailable (550)' : '',
      'priority': 'normal',
      'whatsapp': false,
      'push': true,
      'attempts': failed ? 3 : 1,
    };

List<Map<String, dynamic>> _logRows() =>
    [for (var i = 0; i < 6; i++) _logRow(i, failed: i == 2)];

List<SheetConnection> _sheets() => [
      SheetConnection(
        id: 's1',
        name: 'ZZ Ramadan leads sheet',
        sheetUrl: 'https://docs.google.com/spreadsheets/d/zz-sheet-1/edit',
        sheetId: 'zz-sheet-1',
        tabName: 'Leads',
        campaign: 'Ramadan family packages 2027',
        dept: 'sales',
        headers: const ['Name', 'Phone', 'Service'],
        mapping: const {'name': 'Name', 'phone': 'Phone'},
        lastSyncAt: _now.subtract(const Duration(hours: 2)),
        importedCount: 42,
        lastImported: 3,
        lastSkipped: 1,
        status: 'ok',
      ),
      SheetConnection(
        id: 's2',
        name: 'ZZ Visa enquiries',
        sheetUrl: 'https://docs.google.com/spreadsheets/d/zz-sheet-2/edit',
        sheetId: 'zz-sheet-2',
        dept: 'visas',
        lastError: 'The sheet could not be read: it is not shared with '
            'the service account.',
        enabled: false,
      ),
    ];

List<Map<String, dynamic>> _vendorTemplates() => [
      {
        'id': 't1',
        'service': 'hotel',
        'event': 'quoteRequest',
        'name': 'Hotel quote request',
        'sid': 'HX000000000000000000000000000000zz',
        'enabled': true,
        'check': {'status': 'approved'},
      },
      {
        'id': 't2',
        'service': 'transport',
        'event': 'confirmation',
        'name': 'Transport confirmation',
        'sid': '',
        'enabled': false,
        'check': <String, dynamic>{},
      },
    ];

const _notifySettings = <String, dynamic>{
  'whatsappEnabled': true,
  'pushEnabled': true,
  'emailEnabled': true,
  'ceoWhatsApp': '+92 300 0000000',
  'mutedTypes': <String>['sheet'],
  'events': <String, dynamic>{},
};

const _noDesk = DeskMetrics(
  byStatus: {},
  total: 0,
  quotesReceived: 0,
  awaitingVendors: 0,
  available: 0,
  notAvailable: 0,
  responseRate: null,
  medianResponse: null,
  lowestQuotePkr: 0,
  highestQuotePkr: 0,
);

/// The Posting Center's server with nothing imported yet. Only what the
/// screen asks for when it opens; a press that would write fails loudly.
class _EmptyPosting implements ServicePostingApi {
  const _EmptyPosting();

  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
        service: service,
        fields: const [PostingField('name', 'Traveller name', 'text', true)],
        template: const [
          ['Traveller name'],
        ],
        rows: const [],
        agents: const [PostingAgent('AG1', 'ZZ Noor Travels')],
        batches: const [],
        services: const ['visa', 'hotel'],
        canImport: true,
        canPost: true,
      );

  @override
  Future<PostingSummary> summary() async => const PostingSummary(
      all: PostingCount(total: 3, posted: 1), services: {}, labels: {});

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String service) async =>
      (stuck: const <StuckRow>[], manual: const <StuckRow>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

/// [n] bookings that wait for an invoice, the oldest first.
List<ConfirmedBooking> _waiting(int n) => [
      for (var i = 1; i <= n; i++)
        ConfirmedBooking(
          number: 'MF-BKG-261201-${120000 + i}',
          customerName: 'ZZ Person $i',
          stage: BookingStage.confirmed,
          dept: 'sales',
          createdBy: 'zz.sales@example.test',
          components: [
            BookingComponent(
                id: 'c1',
                kind: 'hotel',
                status: ComponentStatus.confirmed,
                supplierRef: 'ZZREF$i',
                sellPkr: 45000,
                startAt: _now),
          ],
          createdAt: _now,
          updatedAt: _now.subtract(Duration(hours: 200 - i)),
        ),
    ];

/// [n] invoices of [pkr] rupees that are not in the ledger, raised today.
List<InvoiceDoc> _unposted(int n, {num pkr = 45000}) => [
      for (var i = 1; i <= n; i++)
        InvoiceDoc(
          id: 'i$i',
          number: 'MF-INV-20261222-${'$i'.padLeft(4, '0')}',
          customerName: 'ZZ Person $i',
          phone: '+92 300 0000000',
          dept: 'sales',
          status: 'sent',
          createdBy: 'zz.sales@example.test',
          items: [InvoiceItem(title: 'Hotel · Makkah · 4 nights', unitPkr: pkr)],
          createdAt: _now.subtract(Duration(minutes: i)),
        ),
    ];

/// Every provider a screen in this area reads, answered from memory.
// Riverpod does not export the overrides' type by name.
// ignore: strict_top_level_inference
_overrides(StaffMember? me,
        {List<ConfirmedBooking> bookings = const [],
        List<InvoiceDoc> invoices = const [],
        List<Party> parties = const []}) =>
    [
      // Accounts presses Post while the connection is down.
      invoicePosterProvider.overrideWithValue(
          (doc) async => throw Exception('no connection')),
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      // The sample list minus the record that carries an owner's real
      // address: nothing real goes into a picture.
      staffListProvider.overrideWith((ref) => Stream.value([
            for (final s in sampleStaff())
              if (!kSuperAdminEmails.contains(s.email)) s
          ])),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
      invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
      leadsProvider.overrideWith((ref) => AsyncValue.data(_leads())),
      leadNotesProvider
          .overrideWith((ref, key) => Stream.value(const <LeadNote>[])),
      activityProvider.overrideWith((ref) => Stream.value(_activity())),
      notificationsProvider
          .overrideWith((ref, me) => Stream.value(_notifications())),
      notificationSettingsProvider
          .overrideWith((ref) => Stream.value(_notifySettings)),
      myNotifyPrefsProvider
          .overrideWith((ref) => Stream.value(const <String, dynamic>{})),
      waTemplatesProvider
          .overrideWith((ref) => Stream.value(const <String, dynamic>{})),
      vendorWaTemplatesProvider
          .overrideWith((ref) => Stream.value(_vendorTemplates())),
      sheetConnectionsProvider.overrideWith((ref) => Stream.value(_sheets())),
      integrationSettingsProvider
          .overrideWith((ref) => Stream.value(const <String, dynamic>{})),
      emailLogProvider.overrideWith((ref) => Stream.value(_logRows())),
      gatewayJobsProvider.overrideWith((ref) => Stream.value(_logRows())),
      notificationOutboxProvider
          .overrideWith((ref) => Stream.value(_logRows())),
      internalQueueProvider.overrideWith((ref) => Stream.value(_logRows())),
      deskMetricsProvider.overrideWith((ref) => _noDesk),
      finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
      partiesProvider.overrideWith((ref) => Stream.value(parties)),
      finAccountsProvider.overrideWith((ref) => Stream.value(<FinAccount>[])),
      rateTableProvider.overrideWith((ref) => Stream.value(RateTable.empty)),
      rateHistoryProvider
          .overrideWith((ref) => Stream.value(const <RateLogEntry>[])),
      legacyDeskRatesProvider
          .overrideWith((ref) => Stream.value(FxRates.empty)),
      paymentSettingsProvider
          .overrideWith((ref) => Stream.value(const <String, dynamic>{})),
      currencyRatesProvider
          .overrideWith((ref) => Stream.value(const <String, double>{})),
      backupFetchProvider.overrideWithValue(() async => const <int>[]),
      backupSaveProvider.overrideWithValue((name, bytes) async {}),
      eraseTradingDataProvider
          .overrideWithValue(({bool restartNumbers = false}) async => 0),
      stampRecordDepartmentsProvider.overrideWithValue(
          ({required bool apply}) async => DeptRecordsReport.fromMap(const {
                'stamped': 0,
                'setCount': 0,
                'leftCount': 0,
                'set': [],
                'left': [],
              })),
      leadLockLegacyProvider.overrideWith((ref) => Stream.value(false)),
      servicePostingApiProvider.overrideWithValue(const _EmptyPosting()),
      postingSummaryProvider.overrideWith((ref) async => const PostingSummary(
          all: PostingCount(total: 3, posted: 1),
          services: {},
          labels: {})),
    ];

// ── The harness ───────────────────────────────────────────────────────

String get _stage => Platform.environment['POLISH_STAGE'] ?? 'after';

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

/// Layout exceptions raised while a scene was pumped, by scene.
final _problems = <String, List<String>>{};

void _window(WidgetTester t, double width, double height,
    {double text = 1}) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  // Installed here, inside the test body: the test binding sets its
  // own handler after setUp has run, so a handler set there is lost.
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    _errors.add(details.toString());
    previous?.call(details);
  };
  addTearDown(() {
    FlutterError.onError = previous;
    _errors.clear();
  });
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester t, String scene, double width) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('polish/area5/$scene-$_stage-${width.toInt()}.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// Every error Flutter reported while the current scene was pumped,
/// in full (the overflowing widget and the tree it sits in), for the
/// audit list.
final _errors = <String>[];

/// Collects the errors of the pumps so far under [scene], writes them
/// to `build/test-output/polish/area5/log/<scene>.txt` and clears them,
/// so the next scene starts clean. In the 'before' stage the problems
/// are only reported; otherwise they fail the test.
void _check(WidgetTester t, String scene) {
  final seen = <String>[];
  for (var e = t.takeException(); e != null; e = t.takeException()) {
    seen.add(e.toString().split('\n').first);
  }
  if (_errors.isNotEmpty) {
    testOutputFile('polish/area5/log/$scene.txt')
        .writeAsStringSync(_errors.join('\n\n'));
  }
  // Two reports are not layout faults: the debug-only note that a
  // ListTile inside a decorated panel paints its ink under the panel
  // (every console list, pre-existing, invisible to staff), and the
  // Settings tracking card reading Firestore directly, which has no
  // provider to answer from in a test.
  final heads = [
    for (final e in _errors)
      if (!e.contains('ListTile background color or ink splashes') &&
          !e.contains('[core/no-app]'))
        e.split('\n').first.replaceFirst('══╡ ', ''),
  ];
  final unknown = heads.isNotEmpty ||
      (seen.isNotEmpty && _errors.isEmpty);
  _errors.clear();
  if (!unknown) return;
  _problems.putIfAbsent(scene, () => []).addAll(heads);
  // ignore: avoid_print
  print('POLISH $scene: ${heads.isEmpty ? seen.join(' | ') : heads.join(' | ')}');
  if (_stage != 'before') {
    fail('$scene raised a layout exception: '
        '${heads.isEmpty ? seen.first : heads.first}');
  }
}

Widget _app(Widget home,
        {StaffMember? me,
        List<ConfirmedBooking> bookings = const [],
        List<InvoiceDoc> invoices = const [],
        List<Party> parties = const []}) =>
    ProviderScope(
      overrides: _overrides(me ?? _owner,
          bookings: bookings, invoices: invoices, parties: parties),
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          builder: consoleLookBuilder,
          home: home,
        ),
      ),
    );

/// A page of this area inside a bare console body, as the shell shows it.
Widget _section(Widget body,
        {StaffMember? me,
        List<ConfirmedBooking> bookings = const [],
        List<InvoiceDoc> invoices = const []}) =>
    _app(Scaffold(body: body), me: me, bookings: bookings, invoices: invoices);

/// Presses [label] in the console's menu: the fixed rail on a laptop,
/// the drawer on a phone (opened first). A row further down the menu is
/// scrolled to; a row in a folded group (a long menu starts with FINANCE
/// folded) is reached by opening its [group] from the heading, as a
/// clerk does.
Future<void> _openFromMenu(WidgetTester t, String label,
    {String? group}) async {
  if (find.byType(AdminSidebar).evaluate().isEmpty) {
    await t.tap(find.byTooltip('Open navigation'));
    await _settle(t);
  }
  final menu = find.byType(AdminSidebar);
  final list = find.descendant(of: menu, matching: find.byType(Scrollable));
  String menuWords() => t
      .widgetList<Text>(find.descendant(of: menu, matching: find.byType(Text)))
      .map((x) => x.data)
      .join(', ');
  Future<void> scrollTo(Finder f) async {
    final atFirst = menuWords();
    final seen = <String>{};
    if (f.evaluate().isEmpty && list.evaluate().isNotEmpty) {
      t.state<ScrollableState>(list.first).position.jumpTo(0);
      await t.pump();
    }
    for (var i = 0; i < 30 && f.evaluate().isEmpty; i++) {
      if (list.evaluate().isEmpty) break;
      seen.add(menuWords());
      await t.drag(list.first, const Offset(0, -120), warnIfMissed: false);
      await t.pump();
    }
    expect(f, findsWidgets,
        reason: 'not in the menu. At first it held: $atFirst. While '
            'scrolling: ${seen.join(' | ')}. At the end: ${menuWords()}');
    await t.ensureVisible(f.first);
    await _settle(t);
  }

  final row = find.descendant(of: menu, matching: find.text(label));
  if (row.evaluate().isEmpty && group != null) {
    final heading = find.descendant(of: menu, matching: find.text(group));
    await scrollTo(heading);
    if (row.evaluate().isEmpty) {
      await t.tap(heading.first);
      await _settle(t);
    }
  }
  await scrollTo(row);
  await t.tap(row.first);
  await _settle(t);
}

/// The Journal Entry page's narration box.
Finder get _narration => find.byWidgetPredicate((w) =>
    w is TextField &&
    (w.decoration?.labelText ?? '').startsWith('Narration'));

/// The title the top bar shows: the open screen's name.
String _pageTitle(WidgetTester t) =>
    t.widget<AdminTopBar>(find.byType(AdminTopBar)).title;

/// Opens [open] from a button on an empty page, so a dialog can be
/// photographed on its own.
Future<void> _openDialog(WidgetTester t, double width, double height,
    Future<void> Function(BuildContext) open,
    {StaffMember? me, double text = 1}) async {
  _window(t, width, height, text: text);
  await t.pumpWidget(_app(
    Scaffold(
      body: Center(
        child: Builder(
          builder: (c) => TextButton(
              onPressed: () => open(c), child: const Text('open')),
        ),
      ),
    ),
    me: me,
  ));
  await t.tap(find.text('open'));
  await _settle(t);
}

/// Every dialog has a labelled way out: a Close/Cancel/Done button or
/// a close icon with a tooltip.
void _expectWayOut(String scene) {
  final buttons = find.byWidgetPredicate((w) =>
      (w is TextButton || w is OutlinedButton || w is FilledButton) &&
      w is ButtonStyleButton &&
      w.child is Text &&
      const ['Close', 'Cancel', 'Done', 'Back']
          .contains(((w.child as Text).data ?? '').trim()));
  final icons = find.byWidgetPredicate((w) =>
      w is IconButton &&
      (w.tooltip == 'Close' || w.tooltip == 'Cancel'));
  expect(buttons.evaluate().isNotEmpty || icons.evaluate().isNotEmpty,
      isTrue,
      reason: '$scene has no labelled Close');
}

/// Whether a text was cut short with an ellipsis. [text] is a string or
/// a finder.
bool _cut(WidgetTester t, Object text) => t
    .renderObject<RenderParagraph>(
        text is Finder ? text : find.text(text as String))
    .didExceedMaxLines;

/// The colour the picture shows at [at], read from what is painted: a
/// message under a window, or dimmed behind one, has another colour than
/// its own there.
Future<Color> _painted(WidgetTester t, Offset at) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  late Color colour;
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = (await image.toByteData())!;
    final i = 4 * (at.dy.floor() * image.width + at.dx.floor());
    colour = Color.fromARGB(bytes.getUint8(i + 3), bytes.getUint8(i),
        bytes.getUint8(i + 1), bytes.getUint8(i + 2));
  });
  return colour;
}

/// The field somebody is typing in, by the words in it; null for none.
String? _typingIn(WidgetTester t) => t
    .stateList<EditableTextState>(find.byType(EditableText))
    .where((f) => f.widget.focusNode.hasFocus)
    .firstOrNull
    ?.textEditingValue
    .text;

const _widths = [1280.0, 390.0, 360.0];
double _height(double width) => width > 600 ? 800 : (width > 380 ? 844 : 800);

void main() {
  setUpAll(() async {
    await _loadFonts();
  });

  tearDownAll(() {
    if (_problems.isEmpty) return;
    // ignore: avoid_print
    print('POLISH SUMMARY: ${_problems.length} scene(s) with problems: '
        '${_problems.keys.join(', ')}');
  });

  tearDown(() => portalWorkspace.value = null);

  group('entrance', () {
    for (final w in _widths) {
      testWidgets('department gateway at $w', (t) async {
        _window(t, w, _height(w));
        await t.pumpWidget(_app(const DepartmentGateway()));
        await _settle(t);
        expect(find.text('Choose your department'), findsOneWidget);
        await _shot(t, 'entrance', w);
        _check(t, 'entrance-$w');
      });

      testWidgets('sign-in dialog at $w', (t) async {
        await _openDialog(
            t,
            w,
            _height(w),
            (c) => showDialog<void>(
                context: c,
                builder: (_) => const DepartmentSignInDialog(
                    workspace: Workspace.finance)));
        expect(find.byType(DepartmentSignInDialog), findsOneWidget);
        await _shot(t, 'entrance-sign-in-dialog', w);
        _expectWayOut('sign-in dialog');
        _check(t, 'entrance-sign-in-dialog-$w');
      });

      testWidgets('department chooser at $w', (t) async {
        _window(t, w, _height(w));
        await t.pumpWidget(
            _app(DepartmentChooser(me: _owner, onSignOut: () {})));
        await _settle(t);
        expect(find.text('Welcome, ZZ Owner'), findsOneWidget);
        await _shot(t, 'department-chooser', w);
        _check(t, 'department-chooser-$w');
      });

      testWidgets('wrong department at $w', (t) async {
        _window(t, w, _height(w));
        await t.pumpWidget(_app(WrongDepartment(
            me: _accountant, asked: Workspace.sales, onSignOut: () {})));
        await _settle(t);
        await _shot(t, 'wrong-department', w);
        _check(t, 'wrong-department-$w');
      });

      testWidgets('staff access problem at $w', (t) async {
        _window(t, w, _height(w));
        await t.pumpWidget(_app(StaffAccessProblem(
          error: const StaffAccessError('unverified'),
          email: 'zz.new@example.test',
          onRetry: () {},
          sendVerification: () async {},
          onSignOut: () {},
        )));
        await _settle(t);
        await _shot(t, 'staff-access-problem', w);
        _check(t, 'staff-access-problem-$w');
      });
    }
  });

  group('shell and dashboard', () {
    for (final w in _widths) {
      testWidgets('CEO console at $w', (t) async {
        _window(t, w, w > 600 ? 800 : 1400);
        portalWorkspace.value = Workspace.ceo;
        await t.pumpWidget(_app(const AdminDashboard()));
        await _settle(t);
        expect(find.text('Dashboard'), findsWidgets);
        await _shot(t, 'console-dashboard', w);
        _check(t, 'console-dashboard-$w');

        if (w <= 600) {
          // The menu drawer.
          await t.tap(find.byTooltip('Open navigation'));
          await _settle(t);
          await _shot(t, 'console-drawer', w);
          _check(t, 'console-drawer-$w');
          await t.tapAt(Offset(w - 10, 400));
          await _settle(t);
        }

        // The notification centre from the bell.
        await t.tap(find.byTooltip('2 unread notifications'));
        await _settle(t);
        const long = 'Invoice MF-INV-ZZ-0001 is overdue by 12 days';
        expect(find.text(long), findsOneWidget);
        await _shot(t, 'notification-centre', w);
        _expectWayOut('notification centre');
        // The word "Notifications" on one line (it was two letters wide
        // on a phone), the sentence of a notification not cut short,
        // and Mark all read still offered.
        expect(t.getSize(find.text('Notifications')).height, lessThan(32));
        expect(_cut(t, long), isFalse, reason: 'the title is cut');
        expect(_cut(t, find.textContaining('ZZ Noor Travels owes')), isFalse,
            reason: 'the body is cut');
        expect(find.widgetWithText(TextButton, 'Mark all read'),
            findsOneWidget);
        _check(t, 'notification-centre-$w');
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await _settle(t);
        _check(t, 'notification-centre-close-$w');
      });

      for (final text in [1.0, 1.3]) {
        testWidgets('the CEO\'s six figures at $w, text at $text: whole, and '
            'the tiles of a row are level', (t) async {
          _window(t, w, 1600, text: text);
          portalWorkspace.value = Workspace.ceo;
          // What is owed is the sum of the accounts, as on the Finance
          // dashboard, and not of the newest papers.
          await t.pumpWidget(_app(const Scaffold(body: AdminDashboardHome()),
              invoices: _unposted(1, pkr: 12345678),
              parties: const [
                Party(
                    id: 'zz-1',
                    name: 'ZZ Person 1',
                    type: 'customer',
                    openingPkr: 12345678),
              ]));
          await _settle(t);
          await _shot(t, 'ceo-figures${text == 1 ? '' : '-large-text'}', w);
          final heights = <double, Set<int>>{};
          for (final (label, figure, note) in const [
            ('Sales this month', 'PKR 12,345,678', 'Today PKR 12,345,678'),
            ('Profit this month', 'PKR 12,345,678', 'After PKR 0 posted cost'),
            ('Collected this month', 'PKR 0', ' '),
            ('Customers owe us', 'PKR 12,345,678', '1 unpaid invoices'),
            ('We owe vendors', 'PKR 0', ' '),
            ('Cash and bank', 'PKR 0', ' '),
          ]) {
            final tile = find.byKey(ValueKey('ceo-$label'));
            final box = t.getRect(tile);
            heights.putIfAbsent(box.top, () => {}).add(box.height.round());
            for (final words in [label.toUpperCase(), figure, note]) {
              final f = find.descendant(of: tile, matching: find.text(words));
              final p = t.renderObject<RenderParagraph>(f);
              expect(p.didExceedMaxLines, isFalse, reason: '$words is cut');
              expect(p.size.width,
                  greaterThan(p.getMaxIntrinsicWidth(double.infinity) - 1),
                  reason: '$words is on two lines');
              expect(box.deflate(14).expandToInclude(t.getRect(f)),
                  box.deflate(14),
                  reason: '$words runs out of its tile');
            }
          }
          expect(heights.values.where((row) => row.length > 1), isEmpty,
              reason: 'tiles of one row differ in height: $heights');
          _check(t, 'ceo-figures-$w-$text');
        });
      }

      testWidgets('the Sales dashboard at $w: the month tiles leave no '
          'blank line above the work list', (t) async {
        _window(t, w, 1600);
        portalWorkspace.value = Workspace.sales;
        await t.pumpWidget(
            _app(const Scaffold(body: AdminDashboardHome()), me: _sales));
        await _settle(t);
        await _shot(t, 'sales-dashboard', w);
        for (final label in [
          'ENQUIRIES THIS MONTH',
          'CONFIRMED THIS MONTH',
          'CONVERSION THIS MONTH',
        ]) {
          final f = find.descendant(
              of: find.byKey(const ValueKey('dashboard-month-trend')),
              matching: find.text(label));
          expect(_cut(t, f), isFalse, reason: '$label is cut');
          expect(t.getSize(f).height, lessThan(18),
              reason: '$label has a box for two lines');
        }
        _check(t, 'sales-dashboard-$w');
      });

      testWidgets('shortcuts and updates at $w', (t) async {
        await _openDialog(t, w, _height(w),
            (c) => showConsoleHelp(c, const <ConsoleShortcut>[]));
        expect(find.text('Shortcuts & updates'), findsOneWidget);
        await _shot(t, 'console-help', w);
        _expectWayOut('console help');
        _check(t, 'console-help-$w');
      });

      testWidgets('offline bar at $w', (t) async {
        _window(t, w, _height(w));
        addTearDown(() => onlineStatus.value = true);
        await t.pumpWidget(RepaintBoundary(
          key: const ValueKey('shot'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: consoleTheme(ConsolePalette.light, AppTheme.console),
            builder: (context, child) =>
                OfflineBarHost(probe: () async => false, child: child!),
            home: const Scaffold(body: Center(child: Text('page'))),
          ),
        ));
        onlineStatus.value = false;
        await _settle(t);
        expect(find.textContaining('You are offline'), findsOneWidget);
        await _shot(t, 'offline-bar', w);
        _check(t, 'offline-bar-$w');
      });
    }

    // Release 23 review, major 1: on a phone the menu was dead once a
    // narration was typed in Journal Entry, because the close meant for
    // the drawer closed "Leave without saving?" in the same moment it
    // opened. The drawer closes first now and the question stands:
    // Cancel keeps the page and the text, Leave goes. "Switch
    // department" in the same menu asks too. On a laptop the fixed
    // menu behaves the same.
    for (final w in [390.0, 1366.0]) {
      testWidgets('a typed Journal Entry asks before the menu leaves it, '
          'and before Switch department, at $w', (t) async {
        _window(t, w, w > 600 ? 650 : 664);
        portalWorkspace.value = Workspace.finance;
        await t.pumpWidget(_app(const AdminDashboard()));
        await _settle(t);
        await _openFromMenu(t, 'Journal Entry', group: 'FINANCE');
        expect(_narration, findsOneWidget);

        Future<void> type() async {
          await t.ensureVisible(_narration);
          await t.enterText(_narration, 'ZZ rent of December');
          await _settle(t);
        }

        // The question comes, and stays until it is answered.
        await type();
        await _openFromMenu(t, 'Vouchers', group: 'FINANCE');
        expect(find.text('Leave without saving?'), findsOneWidget);
        expect(find.byType(Drawer), findsNothing,
            reason: 'the drawer is closed before the question is asked');
        await _shot(t, 'journal-leave-question', w);
        // Cancel: the page and the typed text are still there.
        await t.tap(find.widgetWithText(TextButton, 'Cancel'));
        await _settle(t);
        expect(find.text('Leave without saving?'), findsNothing);
        expect(find.text('ZZ rent of December'), findsOneWidget);
        expect(_pageTitle(t), 'Journal Entry');
        // Leave: Vouchers opens and the text is gone.
        await _openFromMenu(t, 'Vouchers', group: 'FINANCE');
        expect(find.text('Leave without saving?'), findsOneWidget);
        await t.tap(find.widgetWithText(FilledButton, 'Leave'));
        await _settle(t);
        expect(find.text('Leave without saving?'), findsNothing);
        expect(_pageTitle(t), 'Vouchers');
        expect(find.text('ZZ rent of December'), findsNothing);
        // An untouched journal goes without a question.
        await _openFromMenu(t, 'Journal Entry', group: 'FINANCE');
        expect(_pageTitle(t), 'Journal Entry');
        await _openFromMenu(t, 'Vouchers', group: 'FINANCE');
        expect(find.text('Leave without saving?'), findsNothing);
        expect(_pageTitle(t), 'Vouchers');

        // Switch department asks the same question.
        await _openFromMenu(t, 'Journal Entry', group: 'FINANCE');
        await type();
        await _openFromMenu(t, 'Switch department');
        expect(find.text('Leave without saving?'), findsOneWidget);
        await t.tap(find.widgetWithText(TextButton, 'Cancel'));
        await _settle(t);
        expect(find.byType(DepartmentChooser), findsNothing);
        expect(find.text('ZZ rent of December'), findsOneWidget);
        await _openFromMenu(t, 'Switch department');
        await t.tap(find.widgetWithText(FilledButton, 'Leave'));
        await _settle(t);
        expect(find.byType(DepartmentChooser), findsOneWidget);
        expect(find.text('ZZ rent of December'), findsNothing);
        _check(t, 'journal-leave-$w');
      });
    }
  });

  group('settings', () {
    for (final w in _widths) {
      testWidgets('Settings at $w', (t) async {
        _window(t, w, w > 600 ? 2600 : 4200);
        await t.pumpWidget(_section(const AdminSettingsSection()));
        await _settle(t);
        expect(find.text('Settings'), findsWidgets);
        await _shot(t, 'settings', w);
        // A card title on one line beside or above its Save button.
        for (final title in [
          'Bank Transfer Details',
          'WhatsApp & Push Notifications',
          'Website display rates',
        ]) {
          expect(t.getSize(find.text(title)).height, lessThan(32),
              reason: '$title wraps');
        }
        _check(t, 'settings-$w');
      });

      testWidgets('notification matrix at $w', (t) async {
        await _openDialog(t, w, _height(w), showNotifyMatrix);
        await _shot(t, 'notify-matrix', w);
        _expectWayOut('notify matrix');
        // The footer sentence on at most four lines (it was one word a
        // line beside the buttons, some twenty lines tall), and the
        // event descriptions whole.
        expect(
            t.getSize(find.textContaining('event(s) overridden')).height,
            lessThan(100));
        expect(_cut(t, find.textContaining('A lead nobody answers')),
            isFalse,
            reason: 'the event description is cut');
        _check(t, 'notify-matrix-$w');
      });

      testWidgets('my notifications at $w', (t) async {
        await _openDialog(t, w, _height(w), showMyNotifications);
        await _shot(t, 'my-notifications', w);
        _expectWayOut('my notifications');
        _check(t, 'my-notifications-$w');
      });

      testWidgets('my notifications at $w with larger text', (t) async {
        // "WhatsApp" ran up to the next tick box, 14 px past its cell.
        await _openDialog(t, w, _height(w), showMyNotifications, text: 1.3);
        _check(t, 'my-notifications-large-text-$w');
      });

      testWidgets('erase data confirmation at $w', (t) async {
        _window(t, w, _height(w));
        await t.pumpWidget(_section(const SingleChildScrollView(
            child: EraseDataCard())));
        await _settle(t);
        await t.tap(find.byKey(const ValueKey('erase-data-open')));
        await _settle(t);
        await _shot(t, 'erase-data-dialog', w);
        _expectWayOut('erase data');
        _check(t, 'erase-data-dialog-$w');
      });
    }
  });

  group('system screens', () {
    final screens = <String, Widget>{
      'system-logs': const AdminSystemLogs(),
      'google-sheets': const AdminSheetsSection(),
      'twilio-setup': const AdminTwilioSetup(),
      'email-ai-setup': const AdminEmailAiSetup(),
      'whatsapp-templates': const AdminWhatsAppTemplates(),
      'vendor-wa-templates': const AdminVendorWaTemplates(),
      'crm-insights': const AdminCrmInsights(),
    };
    for (final w in _widths) {
      for (final e in screens.entries) {
        testWidgets('${e.key} at $w', (t) async {
          _window(t, w, w > 600 ? 1400 : 2400);
          await t.pumpWidget(_section(e.value));
          await _settle(t);
          await _shot(t, e.key, w);
          // Sentences a phone used to cut short.
          if (e.key == 'twilio-setup') {
            expect(_cut(t, find.textContaining('Try WhatsApp')), isFalse,
                reason: 'the sender helper text is cut');
          }
          if (e.key == 'whatsapp-templates') {
            expect(_cut(t, 'Lead / customer assigned'), isFalse,
                reason: 'the event name is cut');
          }
          if (e.key == 'google-sheets') {
            // A phone read "SYNC ER…" and "CONNEC…".
            for (final tag in ['AUTO-SYNC', 'CONNECTED', 'OFF', 'SYNC ERROR']) {
              expect(_cut(t, tag), isFalse, reason: 'the tag $tag is cut');
            }
          }
          if (e.key == 'email-ai-setup' && w > 600) {
            // The tag that says whether the key is saved stands at the
            // right edge of its card, where the eye looks for it.
            for (final tag in ['NOT SAVED', 'NO KEY SAVED']) {
              final f = find.widgetWithText(StatusChip, tag);
              final card = find.ancestor(of: f, matching: find.byType(AdminPanel));
              expect(t.getRect(f).right,
                  moreOrLessEquals(t.getRect(card).right - 17, epsilon: 1),
                  reason: 'the tag $tag');
            }
          }
          _check(t, '${e.key}-$w');
        });
      }
    }
  });

  group('user management', () {
    for (final w in _widths) {
      testWidgets('User Management at $w', (t) async {
        _window(t, w, w > 600 ? 1200 : 2400);
        await t.pumpWidget(_section(const AdminStaffSection()));
        await _settle(t);
        expect(find.text('User Management'), findsWidgets);
        await _shot(t, 'user-management', w);
        _check(t, 'user-management-$w');

        await t.tap(find.text('Create User'));
        await _settle(t);
        await _shot(t, 'user-create-dialog', w);
        _expectWayOut('create user');
        expect(find.text('Temporary password'), findsOneWidget);
        expect(find.text('The user must change it on first login'),
            findsOneWidget);
        expect(_cut(t, 'The user must change it on first login'), isFalse,
            reason: 'the password helper is cut');
        // Dice and Copy beside the box, not beside the box and its line.
        final password = find.byWidgetPredicate((x) =>
            x is TextField &&
            x.decoration?.labelText == 'Temporary password');
        await t.ensureVisible(password);
        await _settle(t);
        final typed = t.getCenter(
            find.descendant(of: password, matching: find.byType(EditableText)));
        for (final tip in ['Generate new', 'Copy']) {
          expect(t.getCenter(find.byTooltip(tip)).dy,
              moreOrLessEquals(typed.dy, epsilon: 4),
              reason: '$tip hangs below the password');
        }
        await _shot(t, 'user-create-password', w);
        _check(t, 'user-create-dialog-$w');
      });
    }

    // Turned on its side the phone built the form anew: the cursor was
    // gone and the keyboard closed in the middle of a name.
    testWidgets('Create User: turning the phone keeps the field that is '
        'being typed in', (t) async {
      for (final label in ['Full name *', 'Mobile number', 'Branch / office']) {
        _window(t, 390, 844);
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(_section(const AdminStaffSection()));
        await _settle(t);
        await t.tap(find.text('Create User'));
        await _settle(t);
        final field = find.widgetWithText(TextField, label);
        await t.ensureVisible(field);
        await _settle(t);
        await t.tap(field);
        await _settle(t);
        await t.enterText(field, 'ZZ 0300');
        for (final (w, h) in const [(844.0, 390.0), (390.0, 844.0)]) {
          t.view.physicalSize = Size(w, h);
          await _settle(t);
          expect(_typingIn(t), 'ZZ 0300', reason: '$label at ${w}x$h');
          expect(t.testTextInput.isVisible, isTrue,
              reason: 'the keyboard closed: $label at ${w}x$h');
        }
      }
      // A 390 px high window has no room for the page behind the form.
      _errors.clear();
      t.takeException();
    });

    // Between 600 and 640 the rows used to keep the laptop layout and
    // overflow beside the five icon actions.
    testWidgets('User Management at 620', (t) async {
      _window(t, 620, 1200);
      await t.pumpWidget(_section(const AdminStaffSection()));
      await _settle(t);
      await _shot(t, 'user-management', 620);
      _check(t, 'user-management-620');
    });
  });

  group('accounts queue', () {
    for (final w in _widths) {
      testWidgets('the queues opened from the dashboard at $w', (t) async {
        _window(t, w, _height(w));
        await t.pumpWidget(_section(
            const SingleChildScrollView(child: AccountsQueue()),
            me: _accountant));
        await _settle(t);
        for (final (key, title) in const [
          ('ledger', 'Invoices not in the ledger'),
          ('bookings', 'Bookings without an invoice'),
        ]) {
          await t.tap(find.byKey(ValueKey('accounts-queue-$key')));
          await _settle(t);
          expect(find.byType(AccountsQueueDialog), findsOneWidget);
          expect(find.text(title), findsWidgets);
          await _shot(t, 'accounts-queue-$key-dialog', w);
          _expectWayOut('accounts queue $key');
          _check(t, 'accounts-queue-$key-dialog-$w');
          await t.tap(find.byKey(const ValueKey('accounts-queue-close')));
          await _settle(t);
          expect(find.byType(AccountsQueueDialog), findsNothing);
        }
      });

      // A refusal must be seen. It stood on the dashboard, dimmed and
      // under the window, and the clerk thought the invoice was posted.
      testWidgets('"was NOT posted" is said in front of the queue at $w',
          (t) async {
        final h = w > 600 ? 650.0 : 664.0;
        _window(t, w, h);
        await t.pumpWidget(_section(
            const SingleChildScrollView(child: AccountsQueue()),
            me: _accountant,
            invoices: _unposted(10)));
        await _settle(t);
        final tile = find.byKey(const ValueKey('accounts-queue-ledger'));
        await t.ensureVisible(tile);
        await _settle(t);
        await t.tap(tile);
        await _settle(t);
        final post = find.widgetWithText(OutlinedButton, 'Post to ledger');
        await t.tap(post.first);
        await _settle(t);
        final sure = find.widgetWithText(FilledButton, 'Post to ledger');
        await t.tap(sure);
        await _settle(t);
        await _settle(t);
        await _shot(t, 'accounts-queue-refused', w);
        final message = find.descendant(
            of: find.byType(AccountsQueueDialog),
            matching: find.byType(SnackBar));
        final words = t.getRect(find.descendant(
            of: message,
            matching: find.textContaining('0001 was NOT posted. Check your')));
        // Its own red at the middle of the window: nothing over it and
        // nothing dimming it.
        expect(await _painted(t, Offset(w / 2, words.top - 4)), cc.error,
            reason: 'the message is covered or dimmed at $w');
        // The window goes on working under it.
        await t.tap(post.at(1));
        await _settle(t);
        expect(sure, findsOneWidget, reason: 'Post cannot be pressed');
        await t.tap(find.text('Cancel'));
        await _settle(t);
        // A tap beside the window still closes it.
        await t.tapAt(Offset(6, h / 2));
        await _settle(t);
        expect(find.byType(AccountsQueueDialog), findsNothing);
        _check(t, 'accounts-queue-refused-$w');
        await t.pump(const Duration(seconds: 6));
      });

      // 7 of 12 could be pressed on a laptop: the list ran out of the
      // window and nothing moved it.
      testWidgets('12 bookings without an invoice at $w: every one can be '
          'reached and posted', (t) async {
        final h = w > 600 ? 650.0 : 664.0;
        _window(t, w, h);
        await t.pumpWidget(_section(
            const SingleChildScrollView(child: AccountsQueue()),
            me: _accountant,
            bookings: _waiting(12)));
        await _settle(t);
        final tile = find.byKey(const ValueKey('accounts-queue-bookings'));
        await t.ensureVisible(tile);
        await _settle(t);
        await t.tap(tile);
        await _settle(t);
        await _shot(t, 'accounts-queue-12-bookings', w);
        Finder post(int i) => find
            .byKey(ValueKey('waiting-post-MF-BKG-261201-${120000 + i}'))
            .hitTestable();
        expect(post(1), findsOneWidget);
        expect(post(12), findsNothing, reason: 'the test needs a long list');
        // A finger on a phone, the wheel on a laptop.
        final middle = Offset(w / 2, h / 2);
        final wheel = TestPointer(9, PointerDeviceKind.mouse)..hover(middle);
        for (var i = 0; i < 20 && post(12).evaluate().isEmpty; i++) {
          if (w > 600) {
            await t.sendEventToBinding(wheel.scroll(const Offset(0, 120)));
          } else {
            await t.dragFrom(middle, const Offset(0, -200));
          }
          await _settle(t);
        }
        expect(post(12), findsOneWidget);
        // The window's own hint: Up and Down choose a booking. The one
        // they stand on is in view.
        if (w > 600) {
          for (var i = 0; i < 12; i++) {
            await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          }
          await _settle(t);
          expect(post(1), findsOneWidget);
          for (var i = 0; i < 11; i++) {
            await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          }
          await _settle(t);
          expect(post(12), findsOneWidget);
        }
        _check(t, 'accounts-queue-12-bookings-$w');
      });

      // The Posting Center in its full-screen window: what it answers to
      // a press stands on that window, not on the dashboard behind it.
      testWidgets('the Posting Center opened from the dashboard at $w',
          (t) async {
        _window(t, w, _height(w));
        await t.pumpWidget(_section(
            const SingleChildScrollView(child: AccountsQueue()),
            me: _accountant));
        await _settle(t);
        await t.tap(find.byKey(const ValueKey('accounts-queue-unposted')));
        await _settle(t);
        expect(find.byType(AccountsQueueDialog), findsOneWidget);
        _expectWayOut('accounts queue unposted');
        // On a phone a press on the ticks opens what can be done with them.
        if (w < 600) {
          await t.tap(find.byKey(const ValueKey('posting-bar-more')));
          await _settle(t);
        }
        final allocate = find.byKey(const ValueKey('posting-allocate'));
        await t.ensureVisible(allocate);
        await _settle(t);
        await t.tap(allocate);
        await _settle(t);
        await _shot(t, 'accounts-queue-unposted-dialog', w);
        expect(find.text('Tick the rows to allocate first.').hitTestable(),
            findsOneWidget,
            reason: 'the answer is behind the window');
        _check(t, 'accounts-queue-unposted-dialog-$w');
        await t.tap(find.byKey(const ValueKey('accounts-queue-close')));
        await _settle(t);
        expect(find.byType(AccountsQueueDialog), findsNothing);
      });
    }
  });

  group('website leads', () {
    for (final w in _widths) {
      testWidgets('Website Leads at $w', (t) async {
        _window(t, w, w > 600 ? 1000 : 1800);
        await t.pumpWidget(_section(const AdminLeadsSection()));
        await _settle(t);
        expect(find.text('ZZ Lead Person 0'), findsWidgets);
        await _shot(t, 'website-leads', w);
        _check(t, 'website-leads-$w');
      });

      testWidgets('lead detail at $w', (t) async {
        final lead = _leads().first;
        await _openDialog(
            t,
            w,
            _height(w),
            (c) => showDialog<void>(
                context: c, builder: (_) => LeadDetailDialog(lead: lead)));
        expect(find.text('ZZ Lead Person 0'), findsWidgets);
        await _shot(t, 'lead-detail-dialog', w);
        _expectWayOut('lead detail');
        _check(t, 'lead-detail-dialog-$w');
      });
    }
  });
}
