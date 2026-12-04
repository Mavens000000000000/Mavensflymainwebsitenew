// Batch S1 picture harness: the eight quotation screens in scope, before
// and after, drawn by the batch 0.1 offline camera's own parts (fonts,
// viewport, dark switch, reduced motion, error collector, sha256) around
// the real quotation screens with a fake, offline adapter and an
// in-memory draft store.
//
// Why a harness of its own: the Route A camera has no frame for the
// builder, the bookings tab or the vouchers tab, and its Quotations frame
// opens on the first screen only (PLAN-batch-S1 section 6). This file
// uses only APIs present at 886afab, so the same file draws the base
// ("before") and the batch head ("after") with the same Flutter.
//
// It lives OUTSIDE test/ (the default `flutter test` never runs it), it
// asserts nothing about the app, and it never uses matchesGoldenFile.
// Nothing leaves the machine: no Firebase app exists (asserted before the
// first and after the last frame), flutter_test answers every dart:io
// HTTP request with a local 400, and the adapter below never calls out.
//
// One run = one variant (each in its own isolate, so the session voucher
// list and the bookings tab's 60-second cache start empty):
//
//   $FL test tool/shots/s1/s1_frames_test.dart --no-pub -r expanded \
//     --dart-define=S1_OUT=<folder> --dart-define=S1_VARIANT=390-light \
//     --dart-define=S1_COMMIT=$(git rev-parse --short HEAD)
//
// S1_VARIANT: 1440-light, 1440-dark, 390-light, 390-dark or
// 390-light-reduced-motion. Pictures: <S1_OUT>/<variant>/<frame>.png and
// one manifest row per picture in <S1_OUT>/<variant>/manifest.json.
// Every picture carries the SAMPLE band (all data here is SAMPLE).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderEditable, RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart'
    show cc, consoleBrightness, consoleTheme, loadConsoleBrightness,
        setConsoleBrightness;
import 'package:mavensfly/data/firebase/firebase_bootstrap.dart';
import 'package:mavensfly/data/models/cms_models.dart' show StaffMember;
import 'package:mavensfly/features/admin/firestore_health.dart'
    show FirestoreHealthBanner;
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_masters.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart'
    show AdminNavItem;
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart'
    show AdminSidebar;
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart'
    show AdminTopBar;

import '../admin/camera.dart';
import '../admin/demo_staff.dart';
import '../admin/fixtures.dart' as fixtures;
import '../admin/frame.dart' show productionRoot;

const _out = String.fromEnvironment('S1_OUT', defaultValue: 'build/shots/s1');
const _variant = String.fromEnvironment(
  'S1_VARIANT',
  defaultValue: '390-light',
);
const _commit = String.fromEnvironment('S1_COMMIT', defaultValue: 'unknown');
const _only = String.fromEnvironment('S1_ONLY');

// ── SAMPLE data ───────────────────────────────────────────────────────

/// 60 rows: more than one table page (50), so the pager shows and can be
/// reached. Rows 41-60 repeat rows 1-20 with their own numbers and names.
const _rows = 60;

String _n4(int i) => i.toString().padLeft(4, '0');

List<QuotationRow> _quotationRows() {
  final base = fixtures.sampleQuotationRows();
  return [
    for (var i = 1; i <= _rows; i++)
      if (i <= base.length)
        base[i - 1]
      else
        QuotationRow(
          number: 'MFLY-UMR-2099-${_n4(i)}',
          date: base[i - 41].date,
          customer: fixtures.sampleCustomer(i),
          type: base[i - 41].type,
          clientType: base[i - 41].clientType,
          totalPax: base[i - 41].totalPax,
          netTotalPkr: base[i - 41].netTotalPkr,
          status: base[i - 41].status,
          preparedBy: base[i - 41].preparedBy,
        ),
  ];
}

List<AdminBooking> _bookingRows() {
  final base = fixtures.sampleQuotationBookings();
  return [
    for (var i = 1; i <= _rows; i++)
      if (i <= base.length)
        base[i - 1]
      else
        AdminBooking(
          number: 'MFLY-BKG-2099-${_n4(i)}',
          quotationNo: 'MFLY-UMR-2099-${_n4(i)}',
          customer: fixtures.sampleCustomer(i),
          type: base[i - 41].type,
          clientType: base[i - 41].clientType,
          totalPax: base[i - 41].totalPax,
          takeOff: base[i - 41].takeOff,
          returnDate: base[i - 41].returnDate,
          status: base[i - 41].status,
        ),
  ];
}

/// A complete, savable SAMPLE quotation (Umrah full package, B2C).
QuotationDraft _sampleDraft({
  String number = '',
  String customer = 'SAMPLE Customer 01',
}) => QuotationDraft(
  type: QuotationType.umrahFullPackage,
  clientType: QuotationClientType.b2c,
  header: QuotationHeader(
    quotationNo: number,
    clientType: QuotationClientType.b2c,
    customer: customer,
    contact: '0300-0000000',
    adults: 2,
    takeOff: DateTime(2099, 1, 10),
    returnDate: DateTime(2099, 1, 24),
    preparedBy: kDemoStaff.name,
    remarks: 'SAMPLE remark',
    documentTitle: 'SAMPLE Umrah 15 days',
  ),
  hotels: const [],
  visas: const [VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 100)],
  transport: const [],
  services: const [],
  payments: const [],
  roe: 77,
  discountType: DiscountType.none,
  discountValue: null,
  theme: DocumentTheme.premium,
  language: DocumentLanguage.english,
  preparedBy: kDemoStaff.name,
);

enum _Save { success, upsertFailed }

/// Offline adapter: SAMPLE lists, a SAMPLE saved record for any number,
/// and writes that answer locally (nothing is sent anywhere).
class _S1Adapter implements QuotationAdapter {
  _S1Adapter({this.save = _Save.success});

  final _Save save;
  int _saves = 0;
  int _vouchers = 0;

  @override
  Future<List<QuotationRow>> listQuotations() async => _quotationRows();

  @override
  Future<List<AdminBooking>> listBookings() async => _bookingRows();

  @override
  Future<SavedQuotation?> getQuotation(String number) async => SavedQuotation(
    number: number,
    draft: _sampleDraft(number: number),
    status: QuotationStatus.sent,
    customer: 'SAMPLE Customer 01',
    preparedBy: kDemoStaff.name,
    theme: DocumentTheme.premium,
    pdfUrl: '',
    driveFileId: '',
  );

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async =>
      const <MasterRow>[];

  @override
  Future<QuotationSaveResult> saveQuotation(
    QuotationDraft draft, {
    String? retryQuotationNo,
    void Function(QuotationSaveStage stage)? onStage,
  }) async {
    _saves++;
    if (save == _Save.upsertFailed && _saves == 1) {
      throw const QuotationAdapterException(
        'The number MFLY-UMR-2099-0041 was issued but the save did not '
        'land. Retry with the same number.',
        code: 'upsert_failed',
        issuedNumber: 'MFLY-UMR-2099-0041',
      );
    }
    return QuotationSaveResult(
      quotationNo: retryQuotationNo ?? 'MFLY-UMR-2099-0041',
      pdfUrl: 'https://example.invalid/SAMPLE-quotation.pdf',
    );
  }

  @override
  Future<QuotationSaveResult> saveQuotationJson(
    Map<String, dynamic> quotationJson, {
    DocumentTheme theme = DocumentTheme.premium,
    String? retryQuotationNo,
  }) async => const QuotationSaveResult(quotationNo: 'MFLY-UMR-2099-0041');

  @override
  Future<QuotationPdfResult> savePdfToDrive({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  }) async => const QuotationPdfResult(pdfUrl: '', driveFileId: '');

  @override
  Future<QuotationVoucherResult> issueVoucher({
    required String quotationNo,
    required VoucherScope scope,
    required bool carriesAmounts,
  }) async {
    _vouchers++;
    return QuotationVoucherResult(
      quotationNo: quotationNo,
      voucherNo: 'MFLY-VCH-2099-${_vouchers.toString().padLeft(4, '0')}',
      scope: scope,
    );
  }

  @override
  Future<QuotationStatusResult> changeStatus({
    required String quotationNo,
    required QuotationStatus status,
  }) async => QuotationStatusResult(quotationNo: quotationNo, status: status);

  @override
  bool get mastersIsMock => true;

  @override
  int get lastListSkipped => 0;

  @override
  int get lastBookingsSkipped => 0;
}

QuotationDraftStore _store({QuotationDraft? stored}) {
  final mem = <String, String>{};
  final store = QuotationDraftStore(
    read: (k) => mem[k],
    write: (k, v) => mem[k] = v,
  );
  if (stored != null) store.save(kDemoStaff.name, stored, step: 0);
  return store;
}

// ── The frame: the shell's chrome around the quotation module ─────────

/// As `ComposedQuotationsFrame` (tool/shots/admin/frame.dart), with one
/// difference: the module is [_S1Module], which hands an in-memory draft
/// store to the list (the real `AdminQuotationModule` has no store
/// parameter; on the test VM its default store reads nothing).
class _S1Frame extends StatefulWidget {
  const _S1Frame({
    required this.items,
    required this.adapter,
    required this.store,
  });

  final List<AdminNavItem> items;
  final QuotationAdapter adapter;
  final QuotationDraftStore store;

  @override
  State<_S1Frame> createState() => _S1FrameState();
}

class _S1FrameState extends State<_S1Frame> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    loadConsoleBrightness();
  }

  @override
  void dispose() {
    consoleBrightness.value = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: consoleBrightness,
    builder: (context, _, _) => Theme(
      data: consoleTheme(cc, Theme.of(context)),
      child: _console(context),
    ),
  );

  Widget _console(BuildContext context) {
    final items = widget.items;
    final index = items.indexWhere((i) => i.label == 'Quotations');
    final selected = index < 0 ? 0 : index;
    final wide = MediaQuery.sizeOf(context).width >= 980;
    AdminSidebar sideNav({required bool drawer}) => AdminSidebar(
      items: items,
      selected: selected,
      onSelect: (_) {
        if (drawer) Navigator.of(context).maybePop();
      },
      collapsed: false,
      onToggleCollapse: () {},
      isDrawer: drawer,
      me: kDemoStaff,
    );
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: cc.paper,
      drawer: wide ? null : Drawer(width: 264, child: sideNav(drawer: true)),
      body: Row(
        children: [
          if (wide) sideNav(drawer: false),
          Expanded(
            child: Column(
              children: [
                const FirestoreHealthBanner(),
                AdminTopBar(
                  title: 'Quotations',
                  group: index < 0 ? '' : items[index].group,
                  me: kDemoStaff,
                  showMenuButton: !wide,
                  onMenuPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  onBack: () {},
                  onForward: null,
                  onGroup: () {},
                  dueCount: 0,
                  onOpenNotifications: () {},
                  isDark: cc.dark,
                  onToggleBrightness: () => setConsoleBrightness(!cc.dark),
                  onViewWebsite: () {},
                  onSignOut: () {},
                ),
                const Divider(height: 1),
                Expanded(
                  child: _S1Module(
                    viewer: kDemoStaff,
                    adapter: widget.adapter,
                    store: widget.store,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `AdminQuotationModule` (widgets/admin_quotation_button.dart, unchanged
/// by S1) line for line, with the draft store passed to the list.
class _S1Module extends StatelessWidget {
  const _S1Module({
    required this.viewer,
    required this.adapter,
    required this.store,
  });

  final StaffMember viewer;
  final QuotationAdapter adapter;
  final QuotationDraftStore store;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabBar(
          labelColor: cc.ink800,
          unselectedLabelColor: cc.textSecondary,
          indicatorColor: cc.ink500,
          tabs: const [
            Tab(text: 'QUOTATIONS'),
            Tab(text: 'BOOKINGS & VOUCHERS'),
            Tab(text: 'MASTERS'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: [
              AdminQuotationList(
                viewer: viewer,
                adapter: adapter,
                draftStore: store,
              ),
              AdminQuotationBookings(viewer: viewer, adapter: adapter),
              AdminQuotationMasters(viewer: viewer, adapter: adapter),
            ],
          ),
        ),
      ],
    ),
  );
}

// ── Driving ───────────────────────────────────────────────────────────

/// The camera's fixed schedule (one frame, then 1,100 ms in 50 ms steps),
/// after every action: never pumpAndSettle.
Future<void> _steps(WidgetTester tester) => settle(tester);

Future<void> _tap(WidgetTester tester, Finder f, {bool reveal = true}) async {
  if (f.evaluate().isEmpty) throw StateError('Nothing to tap: $f');
  if (reveal) {
    await tester.ensureVisible(f.first);
    await tester.pump();
  }
  await tester.tap(f.first, warnIfMissed: false);
  await _steps(tester);
}

Future<void> _key(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await _steps(tester);
}

/// Every vertical scroller inside [of], outermost first, jumped to its
/// end (a person dragging to the bottom). Returns what moved.
Future<List<String>> _scrollToEnd(WidgetTester tester, Finder of) async {
  final moved = <String>[];
  for (var pass = 0; pass < 3; pass++) {
    final scrollables = find
        .descendant(
          of: of,
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .evaluate()
        .toList();
    var any = false;
    for (final e in scrollables) {
      final state = (e as StatefulElement).state as ScrollableState;
      final p = state.position;
      if (p.hasContentDimensions && p.pixels < p.maxScrollExtent) {
        final box = e.renderObject! as RenderBox;
        final top = box.localToGlobal(Offset.zero).dy;
        moved.add(
          '${p.pixels.toStringAsFixed(0)} -> '
          '${p.maxScrollExtent.toStringAsFixed(0)} (viewport '
          '${top.toStringAsFixed(0)}..'
          '${(top + box.size.height).toStringAsFixed(0)})',
        );
        p.jumpTo(p.maxScrollExtent);
        any = true;
      }
    }
    await _steps(tester);
    if (!any) break;
  }
  return moved;
}

/// As [_scrollToEnd], laying out with zero-length pumps only (the clock
/// does not move, nothing is rebuilt).
Future<List<String>> _jumpToEnd(WidgetTester tester, Finder of) async {
  final moved = <String>[];
  for (var pass = 0; pass < 3; pass++) {
    var any = false;
    for (final e in find
        .descendant(
          of: of,
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .evaluate()) {
      final p = ((e as StatefulElement).state as ScrollableState).position;
      if (p.hasContentDimensions && p.pixels < p.maxScrollExtent) {
        moved.add(
          '${p.pixels.toStringAsFixed(0)} -> '
          '${p.maxScrollExtent.toStringAsFixed(0)}',
        );
        p.jumpTo(p.maxScrollExtent);
        any = true;
      }
    }
    await tester.pump();
    if (!any) break;
  }
  return moved;
}

/// A tab of a TabBar, tapped where it stands (never scrolled into view:
/// that would page the TabBarView behind it instead).
Future<void> _tab(WidgetTester tester, String label) =>
    _tap(tester, find.widgetWithText(Tab, label), reveal: false);

Future<void> _openBookingsTab(WidgetTester tester) =>
    _tab(tester, 'BOOKINGS & VOUCHERS');

/// What a frame's flow did not reach (a tap that missed because its
/// target could not be scrolled into view, for instance). Recorded in the
/// manifest row as `unreached`, so a picture never claims a screen it
/// does not show.
final _unreached = <String>[];

/// Checks that [shows] is on screen after a step; records [what] in
/// [_unreached] and returns a note when it is not.
List<String> _reached(Finder shows, String what) {
  if (shows.evaluate().isNotEmpty) return <String>[];
  _unreached.add(what);
  return ['NOT REACHED: $what'];
}

/// Every sideways scroller inside [of] back to its start (after the
/// pager, which sits at the table's right end at 390).
Future<void> _scrollLeft(WidgetTester t, Finder of) async {
  for (final e in find
      .descendant(
        of: of,
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        ),
      )
      .evaluate()) {
    ((e as StatefulElement).state as ScrollableState).position.jumpTo(0);
  }
  await _steps(t);
}

/// The table's pager, brought into view as a person would (at 390 the
/// table scrolls sideways in its own box, and the pager sits at its right
/// end), then checked. Returns the notes and the pager's "Next page".
Future<(List<String>, Finder)> _pager(WidgetTester t) async {
  final next = find.byTooltip('Next page');
  if (next.evaluate().isNotEmpty) {
    await t.ensureVisible(next.first);
    await _steps(t);
  }
  return (_reached(next.hitTestable(), 'the pager under row 50'), next);
}

Finder get _builder => find.byType(AdminQuotationBuilder);

/// Through the popup-guided flow: Umrah Full Package, a customer name,
/// "Create draft & open builder".
Future<void> _newQuotation(WidgetTester tester, String customer) async {
  // In the fixed page header: tapped where it stands (scrolling it
  // "into view" pages the module's TabBarView at 1440, and the list,
  // no longer mounted, then opens nothing).
  await _tap(tester, find.text('New quotation'), reveal: false);
  // The service card inside the popup (the list's rows behind it show
  // the same words in their Type column).
  await _tap(
    tester,
    find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Umrah Full Package'),
    ),
  );
  await tester.enterText(
    find.widgetWithText(TextField, 'Customer name'),
    customer,
  );
  await _steps(tester);
  await _tap(
    tester,
    find.widgetWithText(FilledButton, 'Create draft & open builder'),
  );
}

// ── Frames ────────────────────────────────────────────────────────────

class _Frame {
  const _Frame(
    this.id,
    this.screen,
    this.what,
    this.flow, {
    this.store,
    this.endOf,
  });

  /// Frames scrolled to the end: scrolled again after the unnamed text
  /// is redrawn in the production face, because that redraw makes the
  /// rows taller (in production they are that tall from the start).
  final Finder? endOf;
  final String id;
  final String screen;
  final String what;
  final Future<List<String>> Function(WidgetTester tester) flow;
  final QuotationDraft? store;
  _S1Adapter adapter() =>
      id.startsWith('F6a') ? _S1Adapter(save: _Save.upsertFailed) : _S1Adapter();
}

final _readyStored = _sampleDraft(customer: 'SAMPLE Draft A');

final _frames = <_Frame>[
  _Frame(
    'F1a-quotations-list--first',
    'G04-S1',
    'Quotations, 60 SAMPLE rows (two table pages), first view',
    (t) async => const [],
  ),
  _Frame(
    'F1b-quotations-list--end',
    'G04-S1',
    'Quotations, every vertical scroller dragged to its end (page 1: row '
        '50 and the pager)',
    (t) async => [
      ...await _scrollToEnd(t, find.byType(AdminQuotationList)),
      ...(await _pager(t)).$1,
    ],
    endOf: find.byType(AdminQuotationList),
  ),
  _Frame(
    'F1c-quotations-list--page2-end',
    'G04-S1',
    'Quotations, scrolled to the pager, "Next page", then scrolled to the '
        'end (page 2: row 60)',
    (t) async {
      final notes = await _scrollToEnd(t, find.byType(AdminQuotationList));
      final (seen, next) = await _pager(t);
      notes.addAll(seen);
      if (seen.isEmpty) await _tap(t, next.hitTestable(), reveal: false);
      await _scrollLeft(t, find.byType(AdminQuotationList));
      notes.addAll(await _scrollToEnd(t, find.byType(AdminQuotationList)));
      notes.addAll(_reached(
          find.text('MFLY-UMR-2099-0060').hitTestable(), 'row 60 on page 2'));
      return notes;
    },
    endOf: find.byType(AdminQuotationList),
  ),
  _Frame(
    'F2a-confirmed-bookings--first',
    'G04-S8',
    'Bookings & vouchers, confirmed bookings, 60 SAMPLE rows, first view',
    (t) async {
      await _openBookingsTab(t);
      return const [];
    },
  ),
  _Frame(
    'F2b-confirmed-bookings--end',
    'G04-S8',
    'Confirmed bookings, every vertical scroller dragged to its end (page '
        '1: row 50 and the pager)',
    (t) async {
      await _openBookingsTab(t);
      return [
        ...await _scrollToEnd(t, find.byType(AdminQuotationBookings)),
        ...(await _pager(t)).$1,
      ];
    },
    endOf: find.byType(AdminQuotationBookings),
  ),
  _Frame(
    'F2c-confirmed-bookings--page2-end',
    'G04-S8',
    'Confirmed bookings, scrolled to the pager, "Next page", then scrolled '
        'to the end (page 2: row 60)',
    (t) async {
      await _openBookingsTab(t);
      final of = find.byType(AdminQuotationBookings);
      final notes = await _scrollToEnd(t, of);
      final (seen, next) = await _pager(t);
      notes.addAll(seen);
      if (seen.isEmpty) await _tap(t, next.hitTestable(), reveal: false);
      await _scrollLeft(t, of);
      notes.addAll(await _scrollToEnd(t, of));
      notes.addAll(_reached(
          find.text('MFLY-BKG-2099-0060').hitTestable(), 'row 60 on page 2'));
      return notes;
    },
    endOf: find.byType(AdminQuotationBookings),
  ),
  _Frame(
    'F3-builder-leave--esc-after-edit',
    'G03-S5',
    'Open / Edit on a saved SAMPLE quotation, customer edited, Esc on step 1',
    (t) async {
      await _tap(t, find.text('Open / Edit'));
      final notes = _reached(_builder, 'the builder (Open / Edit)');
      if (notes.isNotEmpty) return notes;
      await t.enterText(find.byType(TextField).at(1), 'SAMPLE Edited Name');
      await _steps(t);
      await _key(t, LogicalKeyboardKey.escape);
      return const [];
    },
  ),
  _Frame(
    'F4a-restore-banner--new-quotation',
    'G03-S8',
    'Stored draft "SAMPLE Draft A", then New quotation for SAMPLE New Customer',
    (t) async {
      await _newQuotation(t, 'SAMPLE New Customer');
      return _reached(_builder, 'the builder (New quotation)');
    },
    store: _readyStored,
  ),
  _Frame(
    'F4b-restore-banner--list-after-close',
    'G03-S8',
    'As F4a, 5 s later the back arrow (and "Leave without saving" if asked): '
        'the list\'s continue card',
    (t) async {
      await _newQuotation(t, 'SAMPLE New Customer');
      final notes = _reached(_builder, 'the builder (New quotation)');
      if (notes.isNotEmpty) return notes;
      await t.pump(const Duration(seconds: 5));
      await _tap(t, find.byType(BackButton));
      final leave = find.text('Leave without saving');
      if (leave.evaluate().isNotEmpty) {
        notes.add('the back arrow asked "Leave without saving?"');
        await _tap(t, leave);
      }
      return notes;
    },
    store: _readyStored,
  ),
  _Frame(
    'F5-duplicate--with-stored-draft',
    'G04-S5',
    'Stored draft "SAMPLE Draft A", then the row action Duplicate',
    (t) async {
      await _tap(t, find.byTooltip('Duplicate'));
      return _reached(_builder, 'the builder (the row action Duplicate)');
    },
    store: _readyStored,
  ),
  _Frame(
    'F6a-save-result--step2-upsert-failed',
    'G03-S21',
    'Continue building a complete SAMPLE draft, step 2, Ctrl+S; the save '
        'answers upsert_failed (number issued, save did not land)',
    (t) async {
      await _tap(t, find.text('Continue building'));
      final notes = _reached(_builder, 'the builder (Continue building)');
      if (notes.isNotEmpty) return notes;
      await _key(t, LogicalKeyboardKey.enter, control: true);
      await _key(t, LogicalKeyboardKey.keyS, control: true);
      return const [];
    },
    store: _readyStored,
  ),
  _Frame(
    'F6b-save-result--last-step-saved',
    'G03-S16',
    'Continue building a complete SAMPLE draft, Ctrl+Enter to the last step '
        '(Payments & review), Ctrl+S succeeds',
    (t) async {
      await _tap(t, find.text('Continue building'));
      final notes = _reached(_builder, 'the builder (Continue building)');
      if (notes.isNotEmpty) return notes;
      for (var i = 0; i < 8; i++) {
        if (find.text('Payments & review').evaluate().length > 1 ||
            find.textContaining('Save quotation').evaluate().isNotEmpty) {
          break;
        }
        await _key(t, LogicalKeyboardKey.enter, control: true);
        notes.add('Ctrl+Enter ${i + 1}');
      }
      await _key(t, LogicalKeyboardKey.keyS, control: true);
      return notes;
    },
    store: _readyStored,
  ),
  _Frame(
    'F7-pre-vouchers--issued-end',
    'G04-S11',
    'Issue voucher from the first booking row, scrolled to the end, BEFORE '
        'any tab switch (where "Issued this session" is listed)',
    (t) async {
      await _openBookingsTab(t);
      await _tap(t, find.text('Issue voucher'));
      await _tap(t, find.text('Issue voucher').last);
      final notes = await _scrollToEnd(t, find.byType(AdminQuotationBookings));
      notes.addAll(_reached(find.text('Issued this session'),
          'the issued voucher listed after Issue voucher'));
      return notes;
    },
    endOf: find.byType(AdminQuotationBookings),
  ),
  _Frame(
    'F7a-vouchers--after-tab-switch-end',
    'G04-S11',
    'Issue voucher from the first booking row, then CONFIRMED BOOKINGS and '
        'back to VOUCHERS, scrolled to the end (where "Issued this session" '
        'is listed)',
    (t) async {
      await _openBookingsTab(t);
      await _tap(t, find.text('Issue voucher'));
      await _tap(t, find.text('Issue voucher').last);
      await _tab(t, 'CONFIRMED BOOKINGS');
      await _tab(t, 'VOUCHERS');
      return _scrollToEnd(t, find.byType(AdminQuotationBookings));
    },
    endOf: find.byType(AdminQuotationBookings),
  ),
  _Frame(
    'F7b-vouchers--booking-row',
    'G04-S8',
    'As F7a, then CONFIRMED BOOKINGS: the booking row the voucher was '
        'issued for',
    (t) async {
      await _openBookingsTab(t);
      await _tap(t, find.text('Issue voucher'));
      await _tap(t, find.text('Issue voucher').last);
      await _tab(t, 'CONFIRMED BOOKINGS');
      return const [];
    },
  ),
  // G03-P1 (BF-01-now): on a quotation that already has a number, the
  // note under Save quotation that saving takes a new number.
  _Frame(
    'F8-new-number-line--saved-last-step',
    'G03-S21',
    'Open / Edit on a saved SAMPLE quotation, Ctrl+Enter to the last step '
        '(Payments & review), not saved: under Save quotation',
    (t) async {
      await _tap(t, find.text('Open / Edit'));
      final notes = _reached(_builder, 'the builder (Open / Edit)');
      if (notes.isNotEmpty) return notes;
      for (var i = 0; i < 8; i++) {
        if (find.textContaining('Save quotation').evaluate().isNotEmpty) {
          break;
        }
        await _key(t, LogicalKeyboardKey.enter, control: true);
        notes.add('Ctrl+Enter ${i + 1}');
      }
      notes.addAll(_reached(find.textContaining('Save quotation'),
          'the last step (Save quotation)'));
      return notes;
    },
  ),
];

// ── Capture (as camera.dart's _capture, _withSampleBand and
//    _applyDefaultFamily; those are private there) ──────────────────────

Future<Uint8List> _capturePng(WidgetTester tester, double dpr) async {
  final element = find.byType(MaterialApp).evaluate().first;
  Uint8List? out;
  await tester.runAsync(() async {
    final shot = await captureImage(element);
    final band = (kSampleBandHeight * dpr).round();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImage(shot, ui.Offset.zero, ui.Paint());
    canvas.drawRect(
      ui.Rect.fromLTWH(
        0,
        shot.height.toDouble(),
        shot.width.toDouble(),
        band.toDouble(),
      ),
      ui.Paint()..color = const ui.Color(0xFF7A1F1F),
    );
    final paragraph =
        (ui.ParagraphBuilder(
                ui.ParagraphStyle(
                  fontFamily: 'Nunito_700',
                  fontSize: 13 * dpr,
                  maxLines: 1,
                ),
              )
              ..pushStyle(
                ui.TextStyle(
                  color: const ui.Color(0xFFFFFFFF),
                  letterSpacing: 0.6 * dpr,
                ),
              )
              ..addText(kSampleBandText))
            .build()
          ..layout(ui.ParagraphConstraints(width: shot.width - 24 * dpr));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(12 * dpr, shot.height + (band - paragraph.height) / 2),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(shot.width, shot.height + band);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    out = data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    image.dispose();
    picture.dispose();
    shot.dispose();
  });
  return out!;
}

bool _unnamed(InlineSpan span) => span.style?.fontFamily == null;

InlineSpan _named(InlineSpan span) {
  final style = (span.style ?? const TextStyle()).copyWith(
    fontFamily: 'Roboto',
  );
  if (span is TextSpan) {
    return TextSpan(
      text: span.text,
      children: span.children,
      style: style,
      recognizer: span.recognizer,
      mouseCursor: span.mouseCursor,
      onEnter: span.onEnter,
      onExit: span.onExit,
      semanticsLabel: span.semanticsLabel,
      locale: span.locale,
      spellOut: span.spellOut,
    );
  }
  return span;
}

/// Text with no font family, redrawn in the production default face
/// (B01-16). Returns [patched, remaining].
Future<List<List<String>>> _defaultFamily(WidgetTester tester) async {
  List<RenderObject> unnamed() => [
    for (final o in tester.allRenderObjects)
      if ((o is RenderParagraph && o.text is TextSpan && _unnamed(o.text)) ||
          (o is RenderEditable &&
              o.text is TextSpan &&
              _unnamed(o.text!) &&
              o.text!.toPlainText().isNotEmpty))
        o,
  ];
  String textOf(RenderObject o) =>
      (o is RenderParagraph ? o.text : (o as RenderEditable).text!)
          .toPlainText()
          .trim();
  final found = unnamed().where((o) => textOf(o).isNotEmpty).toList();
  if (found.isEmpty) return [[], []];
  final patched = <String>[];
  for (final o in found) {
    patched.add(textOf(o));
    if (o is RenderParagraph) {
      o.text = _named(o.text);
    } else if (o is RenderEditable) {
      o.text = _named(o.text!);
    }
  }
  await tester.pump();
  return [
    patched,
    [
      for (final o in unnamed())
        if (textOf(o).isNotEmpty) textOf(o),
    ],
  ];
}

// ── The run ───────────────────────────────────────────────────────────

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final parts = _variant.split('-');
  final width = ShotWidth.byWidth(int.parse(parts[0]))!;
  final dark = parts[1] == 'dark';
  final reduced = _variant.endsWith('reduced-motion');
  final dir = '$_out/$_variant';
  final rows = <Map<String, Object?>>[];
  final only = [
    for (final s in _only.split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];

  setUpAll(() async {
    expect(FirebaseBootstrap.initialized, isFalse);
    expect(HttpOverrides.current, isNotNull);
    await prepareTypeAndIcons();
    Directory(dir).createSync(recursive: true);
  });

  tearDownAll(() {
    File('$dir/manifest.json').writeAsStringSync(
      const JsonEncoder.withIndent(' ').convert({
        'variant': _variant,
        'commit': _commit,
        'rows': rows,
      }),
    );
    expect(FirebaseBootstrap.initialized, isFalse);
  });

  for (final frame in _frames) {
    if (only.isNotEmpty && !only.any(frame.id.startsWith)) continue;
    testWidgets('${frame.id} @ $_variant', (tester) async {
      setViewport(tester, width);
      if (reduced) emulateReducedMotion(tester);
      addTearDown(() => consoleBrightness.value = false);
      final errors = ShotErrors()..install();
      // Where each overflow comes from: the "relevant error-causing
      // widget" lines (widget and file:line under lib/), recorded next to
      // the camera's one-line message.
      final sources = <String>[];
      final collect = FlutterError.onError;
      FlutterError.onError = (details) {
        final text = details.toString();
        if (RegExp(r'overflowed by [\d.]+ pixels').hasMatch(text)) {
          final at = RegExp(r'(\w+)\s+\S*?file://\S*?/(lib/\S+?\.dart:\d+)')
              .firstMatch(text);
          sources.add(
            '${details.exceptionAsString().split('\n').first.trim()} <- '
            '${at == null ? 'source not given' : '${at[1]} ${at[2]}'}',
          );
        }
        collect?.call(details);
      };
      _unreached.clear();
      final notes = <String>[];
      try {
        // The live rail, read from the real dashboard (as the camera's
        // composed frame does).
        await tester.pumpWidget(productionRoot(key: ValueKey('${frame.id}#r')));
        await tester.pump();
        await precacheLogo(tester);
        await tester.pump(const Duration(milliseconds: 100));
        if (!width.wide) await openDrawer(tester);
        final items = readRail(tester);

        errors.phase = 'target';
        await tester.pumpWidget(
          productionRoot(
            key: ValueKey('${frame.id}#s1'),
            console: _S1Frame(
              items: items,
              adapter: frame.adapter(),
              store: _store(stored: frame.store),
            ),
          ),
        );
        await tester.pump();
        await precacheLogo(tester);
        if (dark) notes.add('dark: ${await switchToDark(tester)}');
        await _steps(tester);
        notes.addAll(await frame.flow(tester));
        await _steps(tester);
      } finally {
        FlutterError.onError = collect;
        errors.uninstall();
      }
      var fam = await _defaultFamily(tester);
      if (frame.endOf != null) {
        notes.add('again after the face redraw: '
            '${(await _jumpToEnd(tester, frame.endOf!)).join(', ')}');
        final again = await _defaultFamily(tester);
        fam = [
          [...fam[0], ...again[0]],
          again[1],
        ];
      }
      // The builder's autosave chip prints the wall clock (DateTime.now()
      // in the app; package:clock is not a dependency, so the harness
      // cannot fix it): recorded so two runs can be told apart by it.
      final clock = [
        for (final e in find.textContaining(RegExp(r'^Autosaved \d')).evaluate())
          (e.widget as Text).data ?? '',
      ];
      final png = await _capturePng(tester, width.dpr);
      File('$dir/${frame.id}.png').writeAsBytesSync(png);
      final sha = sha256Hex(png);
      final problems = [
        ...errors.others,
        for (final t in fam[1]) 'unnamed text still in the test font: "$t"',
      ];
      rows.add({
        'file': '$_variant/${frame.id}.png',
        'frame': frame.id,
        'screen': frame.screen,
        'what': frame.what,
        'variant': _variant,
        'viewport': width.viewport,
        'dpr': width.dpr,
        'theme': dark ? 'dark' : 'light',
        'reducedMotion': reduced,
        'data': 'SAMPLE',
        'overflows': errors.targetOverflows,
        'overflow_messages': errors.overflows,
        'overflow_sources': sources,
        'unreached': [..._unreached],
        if (clock.isNotEmpty) 'clock_text': clock,
        'notes': notes,
        if (fam[0].isNotEmpty) 'default_family_total': fam[0].length,
        'errors': problems,
        'bytes': png.length,
        'sha256': sha,
        'commit': _commit,
      });
      stdout.writeln(
        's1: ${frame.id} @ $_variant ${png.length} B '
        'overflows ${errors.targetOverflows} ${notes.join('; ')}',
      );
      // Dispose the builder and its autosave timer before the test ends.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      if (problems.isNotEmpty) fail(problems.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
