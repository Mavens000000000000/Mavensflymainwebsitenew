/// Console redesign batch S1 — quotation safety repairs.
///
/// One test (or group) per repair, against a fake adapter and an
/// in-memory draft store: no network, no real localStorage.
///
///   * T1-T3   G04-P1 / G04-P2: the quotations list and the confirmed
///             bookings scroll to every row and the pager.
///   * T4-T6, T13a, T15a, T17   G03-P4: the builder asks before unsaved
///             work is lost (app-bar back arrow and Esc on step 1).
///   * T18     the 4 s autosave also keeps a Remarks-only change.
///   * T7-T11, T16   G03-P3 / G04-P5: a new or duplicated quotation
///             cannot replace the stored draft unseen; saving another
///             quotation never deletes it.
///   * T12, T13, T15b   G03-P2: the save result shows on every step,
///             with a toast that never repeats the result's words.
///   * T14     G04-P29: vouchers issued this session stay listed across
///             tab switches, per signed-in person, and show on their
///             booking row.
///   * T19-T23 review fixes: no leaving while a save runs; the notices
///             above the step keep two thirds of a short screen for
///             the step; the toast floats above the action bar; the
///             leave dialog and the new buttons are readable in the
///             console's dark mode.
///   * T24     G03-P1 (BF-01-now): "Saving these changes gives this
///             quotation a new number." under Save quotation whenever the
///             next save takes a new number; words only, the save call
///             and payload unchanged.
///
/// Every number, payload and price the fake returns is the fake's own;
/// nothing here changes what the console sends.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart'
    show ConsolePalette, consoleBrightness;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/widgets/admin_quotation_button.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

// ── Fakes ────────────────────────────────────────────────────────────────

enum SaveMode { success, fail, upsertFailedThenSuccess }

class _Fake implements QuotationAdapter {
  _Fake({
    List<QuotationRow> listRows = const [],
    this.bookingsRows = const [],
    this.saved = const {},
    this.saveMode = SaveMode.success,
  }) : listRows = [...listRows];

  /// Grows on every successful save, as the real list would.
  final List<QuotationRow> listRows;
  final List<AdminBooking> bookingsRows;

  /// What `getQuotation` returns, by number.
  final Map<String, SavedQuotation> saved;
  final SaveMode saveMode;

  int saveCalls = 0;
  int listCalls = 0;
  int voucherCalls = 0;
  final List<String?> saveRetries = [];
  final List<QuotationDraft> savedDrafts = [];

  @override
  Future<List<QuotationRow>> listQuotations() async {
    listCalls++;
    return [...listRows];
  }

  @override
  Future<SavedQuotation?> getQuotation(String number) async => saved[number];

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async => [];

  @override
  Future<List<AdminBooking>> listBookings() async => bookingsRows;

  @override
  Future<QuotationSaveResult> saveQuotation(
    QuotationDraft draft, {
    String? retryQuotationNo,
    void Function(QuotationSaveStage stage)? onStage,
  }) async {
    saveCalls++;
    saveRetries.add(retryQuotationNo);
    savedDrafts.add(draft);
    switch (saveMode) {
      case SaveMode.success:
        break;
      case SaveMode.fail:
        throw const QuotationAdapterException(
          'Could not reach the web app. Nothing was saved.',
        );
      case SaveMode.upsertFailedThenSuccess:
        if (saveCalls == 1) {
          throw const QuotationAdapterException(
            'The number MFLY-UMR-2026-0007 was issued but the save did '
            'not land. Retry with the same number.',
            code: 'upsert_failed',
            issuedNumber: 'MFLY-UMR-2026-0007',
          );
        }
    }
    final no = retryQuotationNo ?? 'MFLY-UMR-2026-0013';
    listRows.insert(
      0,
      QuotationRow(
        number: no,
        date: DateTime(2026, 12, 4),
        customer: draft.header.customer,
        type: draft.type,
        clientType: draft.clientType,
        totalPax: draft.header.totalPax,
        netTotalPkr: 0,
        status: QuotationStatus.draft,
        preparedBy: 'Test User',
      ),
    );
    return QuotationSaveResult(
      quotationNo: no,
      pdfUrl: 'https://drive.example/quotation.pdf',
    );
  }

  @override
  Future<QuotationSaveResult> saveQuotationJson(
    Map<String, dynamic> quotationJson, {
    DocumentTheme theme = DocumentTheme.premium,
    String? retryQuotationNo,
  }) async =>
      const QuotationSaveResult(quotationNo: 'MFLY-UMR-2026-0013');

  @override
  Future<QuotationPdfResult> savePdfToDrive({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  }) async =>
      const QuotationPdfResult(
        pdfUrl: 'https://drive.example/pdf',
        driveFileId: 'file-1',
      );

  @override
  Future<QuotationVoucherResult> issueVoucher({
    required String quotationNo,
    required VoucherScope scope,
    required bool carriesAmounts,
  }) async {
    voucherCalls++;
    return QuotationVoucherResult(
      quotationNo: quotationNo,
      voucherNo: 'MFLY-VCH-2026-${voucherCalls.toString().padLeft(4, '0')}',
      scope: scope,
    );
  }

  @override
  Future<QuotationStatusResult> changeStatus({
    required String quotationNo,
    required QuotationStatus status,
  }) async =>
      QuotationStatusResult(quotationNo: quotationNo, status: status);

  @override
  bool get mastersIsMock => true;

  @override
  int get lastListSkipped => 0;

  @override
  int get lastBookingsSkipped => 0;
}

/// A save that waits until the test lets it answer.
class _HangingFake extends _Fake {
  _HangingFake({super.saved});

  final gate = Completer<void>();

  @override
  Future<QuotationSaveResult> saveQuotation(
    QuotationDraft draft, {
    String? retryQuotationNo,
    void Function(QuotationSaveStage stage)? onStage,
  }) async {
    await gate.future;
    return super.saveQuotation(draft,
        retryQuotationNo: retryQuotationNo, onStage: onStage);
  }
}

const _staff = StaffMember(
  email: 'test@example.com',
  name: 'Test User',
  department: Department.superAdmin,
);

String _no(String kind, int i) =>
    'MFLY-$kind-2026-${i.toString().padLeft(4, '0')}';

final _sixtyRows = [
  for (var i = 1; i <= 60; i++)
    QuotationRow(
      number: _no('UMR', i),
      date: DateTime(2026, 11, 28),
      customer: 'Customer $i',
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      totalPax: 2,
      netTotalPkr: 450000,
      status: QuotationStatus.confirmed,
      preparedBy: 'Test User',
    ),
];

/// One bookings list for the whole file: the bookings tab keeps a
/// 60-second static cache, so every test that opens it must see the
/// same rows.
final _sixtyBookings = [
  for (var i = 1; i <= 60; i++)
    AdminBooking(
      number: _no('BKG', i),
      quotationNo: _no('UMR', i),
      customer: 'Customer $i',
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      totalPax: 2,
      takeOff: DateTime(2026, 12, 1),
      returnDate: DateTime(2026, 12, 15),
      status: QuotationStatus.confirmed,
    ),
];

/// A complete, ready (savable) B2C draft.
QuotationDraft _draft({
  String number = '',
  String customer = 'Saved Customer',
  List<QuotationPayment> payments = const [],
  String preparedBy = 'Test User',
}) =>
    QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      header: QuotationHeader(
        quotationNo: number,
        clientType: QuotationClientType.b2c,
        customer: customer,
        contact: '0300-0000000',
        adults: 2,
        takeOff: DateTime(2026, 12, 1),
        returnDate: DateTime(2026, 12, 15),
        preparedBy: preparedBy,
        remarks: 'Window seat please',
        documentTitle: 'Umrah 15 days',
      ),
      hotels: const [],
      visas: const [VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 100)],
      transport: const [],
      services: const [],
      payments: payments,
      roe: 77,
      discountType: DiscountType.none,
      discountValue: null,
      theme: DocumentTheme.premium,
      language: DocumentLanguage.english,
      preparedBy: preparedBy,
    );

const _savedNo = 'MFLY-UMR-2026-0012';

SavedQuotation _savedRecord({List<QuotationPayment> payments = const []}) =>
    SavedQuotation(
      number: _savedNo,
      draft: _draft(number: _savedNo, payments: payments),
      status: QuotationStatus.sent,
      customer: 'Saved Customer',
      preparedBy: 'Test User',
      theme: DocumentTheme.premium,
      pdfUrl: '',
      driveFileId: '',
    );

QuotationDraftStore _memStore(Map<String, String> mem) => QuotationDraftStore(
      read: (k) => mem[k],
      write: (k, v) => mem[k] = v,
    );

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The page's vertical scroller (tables also hold a sideways one).
final _vertical = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<void> _scrollTo(WidgetTester tester, Finder target) {
  // A missing scroller reads as what it means, not as "No element".
  expect(_vertical, findsWidgets, reason: 'the page cannot scroll');
  return tester.scrollUntilVisible(target, 200, scrollable: _vertical.first);
}

/// A host page that pushes [page], as the list and the bookings tab do.
Future<void> _pumpHost(
  WidgetTester tester,
  Widget Function() page, {
  bool disableAnimations = false,
}) async {
  _size(tester, const Size(1600, 1100));
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => page())),
              child: const Text('Host page'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Host page'));
  await tester.pumpAndSettle();
}

/// The saved quotation, opened from a host page.
Widget Function() _savedBuilder(_Fake fake, QuotationDraftStore store) =>
    () => AdminQuotationBuilder(
          viewer: _staff,
          adapter: fake,
          type: QuotationType.umrahFullPackage,
          header: const QuotationHeader(
            quotationNo: _savedNo,
            status: QuotationStatus.sent,
            customer: 'Saved Customer',
            preparedBy: 'Test User',
          ),
          draftStore: store,
        );

/// A new quotation, opened from a host page.
Widget Function() _newBuilder(_Fake fake, QuotationDraftStore store,
        {QuotationHeader? header}) =>
    () => AdminQuotationBuilder(
          viewer: _staff,
          adapter: fake,
          header: header ?? const QuotationHeader(preparedBy: 'Test User'),
          draftStore: store,
        );

Finder _fieldWith(String text) => find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == text,
    );

final _customerField = find.byType(TextField).at(1);

/// The builder's text field under the label [label].
Finder _labelled(String label) => find.descendant(
      of: find
          .ancestor(of: find.text(label), matching: find.byType(Column))
          .first,
      matching: find.byType(TextField),
    );

Future<void> _keys(WidgetTester tester, LogicalKeyboardKey key,
    {bool control = false}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Future<void> _backArrow(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();
}

const _leaveTitle = 'Leave without saving?';

void main() {
  // Tables remember their page per state key (KP-025); every test
  // starts from a fresh memory.
  setUp(() {
    resetTableMemory();
    resetIssuedThisSession();
  });

  // ── T1, T2 · G04-P1: the quotations list reaches every row ───────────

  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets(
        'T1/T2 quotations list at ${size.width.toInt()}: every row and the '
        'pager are reachable, the page header stays', (tester) async {
      _size(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminQuotationList(
              viewer: _staff,
              adapter: _Fake(listRows: _sixtyRows),
              draftStore: _memStore({}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.text(_no('UMR', 50)));
      expect(find.text(_no('UMR', 50)).hitTestable(), findsOneWidget);
      await _scrollTo(tester, find.byTooltip('Next page'));
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.text(_no('UMR', 60)));
      expect(find.text(_no('UMR', 60)).hitTestable(), findsOneWidget);
      // The page header (title, filters, New quotation) never scrolls.
      expect(find.text('New quotation').hitTestable(), findsOneWidget);
    });
  }

  // ── T3 · G04-P2: confirmed bookings reach every row ──────────────────

  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets(
        'T3 confirmed bookings at ${size.width.toInt()}: every row and the '
        'pager are reachable', (tester) async {
      _size(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminQuotationBookings(
              viewer: _staff,
              adapter: _Fake(bookingsRows: _sixtyBookings),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _scrollTo(tester, find.text(_no('BKG', 50)));
      expect(find.text(_no('BKG', 50)).hitTestable(), findsOneWidget);
      await _scrollTo(tester, find.byTooltip('Next page'));
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.text(_no('BKG', 60)));
      expect(find.text(_no('BKG', 60)).hitTestable(), findsOneWidget);
      // The module header and the tab bar stay.
      expect(find.text('CONFIRMED BOOKINGS').hitTestable(), findsOneWidget);
    });
  }

  // ── T4-T6, T13a, T15a, T17 · G03-P4: the leave check ────────────────

  testWidgets(
      'T4 saved quotation, edited: Esc on step 1 and the back arrow ask; '
      'Keep editing stays; Esc on a later step only goes back a step; '
      'Leave without saving leaves', (tester) async {
    final fake = _Fake(saved: {_savedNo: _savedRecord()});
    await _pumpHost(tester, _savedBuilder(fake, _memStore({})));
    expect(find.textContaining(_savedNo), findsWidgets);

    await tester.enterText(_customerField, 'Changed Customer');
    await tester.pump();
    await _keys(tester, LogicalKeyboardKey.escape);
    expect(find.text(_leaveTitle), findsOneWidget);
    expect(find.text('Your changes to $_savedNo will be lost.'),
        findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text(_leaveTitle), findsNothing);
    expect(find.text('Host page'), findsNothing);

    // KP-014: on step 2, Esc goes back one step and never asks.
    await _keys(tester, LogicalKeyboardKey.enter, control: true);
    expect(find.text('Hotels'), findsWidgets);
    await _keys(tester, LogicalKeyboardKey.escape);
    expect(find.text(_leaveTitle), findsNothing);
    expect(find.text('Customer name'), findsWidgets);

    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsOneWidget);
    await tester.tap(find.text('Leave without saving'));
    await tester.pumpAndSettle();
    expect(find.text('Host page'), findsOneWidget);
    expect(fake.saveCalls, 0);
  });

  testWidgets(
      'T4b Ctrl+S still saves after Keep editing; once saved the builder '
      'closes at once and the list reloads with the saved row (KP-014, '
      'KP-021)', (tester) async {
    _size(tester, const Size(1600, 1100));
    final fake = _Fake(
      listRows: [
        QuotationRow(
          number: _savedNo,
          date: DateTime(2026, 11, 28),
          customer: 'Saved Customer',
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2c,
          totalPax: 2,
          netTotalPkr: 1000,
          status: QuotationStatus.sent,
          preparedBy: 'Test User',
        ),
      ],
      saved: {_savedNo: _savedRecord()},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationList(
            viewer: _staff,
            adapter: fake,
            draftStore: _memStore({}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open / Edit'));
    await tester.pumpAndSettle();

    await tester.enterText(_customerField, 'Corrected Customer');
    await tester.pump();
    await _keys(tester, LogicalKeyboardKey.escape);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    expect(fake.saveCalls, 1);

    final listsBefore = fake.listCalls;
    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsNothing);
    expect(fake.listCalls, greaterThan(listsBefore));
    expect(find.text('MFLY-UMR-2026-0013'), findsOneWidget);
    expect(find.text('Corrected Customer'), findsOneWidget);
  });

  testWidgets(
      'T5 saved quotation, nothing changed: the back arrow leaves at once, '
      'also after a status change', (tester) async {
    final fake = _Fake(saved: {_savedNo: _savedRecord()});
    await _pumpHost(tester, _savedBuilder(fake, _memStore({})));
    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsNothing);
    expect(find.text('Host page'), findsOneWidget);

    // Again, now changing the status first (stored by the server at once).
    await tester.tap(find.text('Host page'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      await _keys(tester, LogicalKeyboardKey.enter, control: true);
    }
    final status = find.byType(DropdownButtonFormField<QuotationStatus>);
    await tester.ensureVisible(status);
    await tester.pumpAndSettle();
    await tester.tap(status);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmed').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Update status'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update status'));
    await tester.pumpAndSettle();
    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsNothing);
    expect(find.text('Host page'), findsOneWidget);
  });

  testWidgets(
      'T6 new quotation with autosave running: the back arrow leaves at '
      'once and the on-close autosave keeps the typed work (KP-001)',
      (tester) async {
    final store = _memStore({});
    await _pumpHost(tester, _newBuilder(_Fake(), store));
    await tester.enterText(_customerField, 'Typed Customer');
    await tester.pump();
    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsNothing);
    expect(find.text('Host page'), findsOneWidget);
    expect(store.load('Test User')?.draft.header.customer, 'Typed Customer');
  });

  testWidgets(
      'T13a after an upsert_failed save the back arrow asks (the '
      'same-number retry would be lost, KP-005)', (tester) async {
    final fake = _Fake(saveMode: SaveMode.upsertFailedThenSuccess);
    final ready = _draft();
    await _pumpHost(
      tester,
      () => AdminQuotationBuilder(
        viewer: _staff,
        adapter: fake,
        header: ready.header,
        initialDraft: ready,
        draftStore: _memStore({}),
      ),
    );
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    expect(fake.saveCalls, 1);
    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsOneWidget);
    expect(find.text('Your changes to MFLY-UMR-2026-0007 will be lost.'),
        findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Host page'), findsNothing);
  });

  testWidgets(
      'T17 saved quotation: a change to Remarks alone (printed on the '
      'PDF, not in the save payload) still asks', (tester) async {
    final fake = _Fake(saved: {_savedNo: _savedRecord()});
    await _pumpHost(tester, _savedBuilder(fake, _memStore({})));
    await tester.enterText(_fieldWith('Window seat please'), 'Aisle seat');
    await tester.pump();
    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsOneWidget);
  });

  testWidgets(
      'T15a with animations off, the leave dialog arrives without a scale '
      'or slide', (tester) async {
    final fake = _Fake(saved: {_savedNo: _savedRecord()});
    await _pumpHost(tester, _savedBuilder(fake, _memStore({})),
        disableAnimations: true);
    await tester.enterText(_customerField, 'Changed Customer');
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final title = find.text(_leaveTitle);
    expect(title, findsOneWidget);
    expect(find.ancestor(of: title, matching: find.byType(ScaleTransition)),
        findsNothing);
    expect(find.ancestor(of: title, matching: find.byType(SlideTransition)),
        findsNothing);
    await tester.pumpAndSettle();
  });

  // ── A3 · the 4 s autosave also keeps payload-less header fields ──────

  testWidgets(
      'T18 new quotation: a change to Remarks alone is autosaved on the '
      'next tick (slot key, format and timing unchanged)', (tester) async {
    final store = _memStore({});
    await _pumpHost(tester, _newBuilder(_Fake(), store));
    await tester.enterText(_customerField, 'Typed Customer');
    await tester.pump(const Duration(seconds: 5));
    expect(store.load('Test User')?.draft.header.customer, 'Typed Customer');
    expect(store.load('Test User')?.draft.header.remarks, '');

    await tester.enterText(_labelled('Remarks'), 'Wheelchair at Jeddah');
    await tester.pump(const Duration(seconds: 5));
    expect(store.load('Test User')?.draft.header.remarks,
        'Wheelchair at Jeddah');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // ── T7-T11, T16 · G03-P3 / G04-P5: the stored draft is held ─────────

  QuotationDraftStore storedOld(Map<String, String> mem) {
    final store = _memStore(mem);
    store.save('Test User', _draft(customer: 'Old Customer'), step: 0);
    return store;
  }

  String? storedCustomer(QuotationDraftStore store) =>
      store.load('Test User')?.draft.header.customer;

  testWidgets(
      'T7 fresh new quotation with a stored draft: nothing autosaves '
      'until the choice; "Start new (replaces that draft)" resumes it',
      (tester) async {
    final store = storedOld({});
    await _pumpHost(tester, _newBuilder(_Fake(), store));
    expect(
        find.textContaining('You have an autosaved draft for Old Customer'),
        findsOneWidget);
    expect(find.textContaining('This quotation is not autosaved until you '
        'choose.'), findsOneWidget);
    expect(find.text('Autosave paused'), findsOneWidget);
    expect(find.text('Restore draft'), findsOneWidget);

    await tester.enterText(_customerField, 'New Customer');
    await tester.pump(const Duration(seconds: 5));
    expect(storedCustomer(store), 'Old Customer');

    await tester.tap(find.text('Start new (replaces that draft)'));
    await tester.pump();
    expect(find.text('Restore draft'), findsNothing);
    expect(find.text('Autosave paused'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(storedCustomer(store), 'New Customer');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'T8 leaving a new quotation while the choice is pending asks, names '
      'the kept draft, and leaves the stored draft untouched',
      (tester) async {
    final store = storedOld({});
    await _pumpHost(tester, _newBuilder(_Fake(), store));
    await tester.enterText(_customerField, 'New Customer');
    await tester.pump();
    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsOneWidget);
    expect(
        find.text('Your changes to this new quotation will be lost. Your '
            'autosaved draft for Old Customer is kept.'),
        findsOneWidget);
    await tester.tap(find.text('Leave without saving'));
    await tester.pumpAndSettle();
    expect(find.text('Host page'), findsOneWidget);
    expect(storedCustomer(store), 'Old Customer');
  });

  testWidgets(
      'T9 a save while the choice is pending keeps the stored draft and '
      'hides the chip; with no stored draft a save clears the slot (KP-001)',
      (tester) async {
    final store = storedOld({});
    final fake = _Fake();
    final ready = _draft(customer: 'New Customer');
    await _pumpHost(
      tester,
      () => AdminQuotationBuilder(
        viewer: _staff,
        adapter: fake,
        header: ready.header,
        initialDraft: ready,
        draftStore: store,
      ),
    );
    expect(find.text('Restore draft'), findsOneWidget);
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    expect(fake.saveCalls, 1);
    expect(storedCustomer(store), 'Old Customer');
    expect(find.text('Restore draft'), findsNothing);
    expect(find.text('Autosave paused'), findsNothing);
    expect(find.text('Autosave on'), findsNothing);

    // No stored draft: today's rule, the slot is cleared on save.
    await tester.pumpWidget(const SizedBox.shrink());
    final empty = _memStore({});
    await _pumpHost(
      tester,
      () => AdminQuotationBuilder(
        viewer: _staff,
        adapter: _Fake(),
        header: ready.header,
        initialDraft: ready,
        draftStore: empty,
      ),
    );
    expect(find.text('Restore draft'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(storedCustomer(empty), 'New Customer');
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    expect(empty.load('Test User'), isNull);
  });

  Future<_Fake> pumpListWithDraft(
      WidgetTester tester, QuotationDraftStore store,
      {SavedQuotation? record}) async {
    _size(tester, const Size(1900, 1100));
    final fake = _Fake(
      listRows: [
        QuotationRow(
          number: _savedNo,
          date: DateTime(2026, 11, 28),
          customer: 'Saved Customer',
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2c,
          totalPax: 2,
          netTotalPkr: 1000,
          status: QuotationStatus.sent,
          preparedBy: 'Another User',
        ),
      ],
      saved: {_savedNo: record ?? _savedRecord()},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationList(
            viewer: _staff,
            adapter: fake,
            draftStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return fake;
  }

  testWidgets(
      'T10 Duplicate with a stored draft: the offer appears, nothing '
      'autosaves; the copy keeps the Duplicate rule (KP-019)',
      (tester) async {
    final store = storedOld({});
    final fake = await pumpListWithDraft(
      tester,
      store,
      record: _savedRecord(payments: [
        QuotationPayment(
          date: DateTime(2026, 11, 29),
          method: 'Bank transfer',
          reference: 'TT-1',
          amountPkr: 5000,
        ),
      ]),
    );
    await tester.tap(find.byTooltip('Duplicate'));
    await tester.pumpAndSettle();
    expect(find.text('New quotation — Umrah Full Package'), findsOneWidget);
    expect(
        find.textContaining('You have an autosaved draft for Old Customer'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(storedCustomer(store), 'Old Customer');

    // KP-019: no number, Draft, payments cleared, prepared by the viewer.
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    expect(fake.saveCalls, 1);
    final sent = fake.savedDrafts.single;
    expect(sent.header.quotationNo, '');
    expect(sent.status, QuotationStatus.draft);
    expect(sent.payments, isEmpty);
    expect(sent.preparedBy, 'Test User');
    expect(fake.saveRetries.single, isNull);
    expect(storedCustomer(store), 'Old Customer');
  });

  testWidgets('T10b Duplicate, then "Restore draft" brings the stored draft',
      (tester) async {
    final store = storedOld({});
    await pumpListWithDraft(tester, store);
    await tester.tap(find.byTooltip('Duplicate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore draft'));
    await tester.pumpAndSettle();
    expect(find.text('Restore draft'), findsNothing);
    expect(_fieldWith('Old Customer'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('T10c Duplicate of a Sheets-only record still refuses, word '
      'for word (KP-019)', (tester) async {
    final store = storedOld({});
    await pumpListWithDraft(
      tester,
      store,
      record: const SavedQuotation(
        number: _savedNo,
        draft: null,
        status: QuotationStatus.sent,
        customer: 'Saved Customer',
        preparedBy: 'Another User',
        theme: DocumentTheme.premium,
        pdfUrl: '',
        driveFileId: '',
      ),
    );
    await tester.tap(find.byTooltip('Duplicate'));
    await tester.pumpAndSettle();
    expect(
      find.text('$_savedNo was saved in the Sheets system — its lines '
          'cannot be duplicated here yet. Open it to work on the '
          'original.'),
      findsOneWidget,
    );
    expect(storedCustomer(store), 'Old Customer');
  });

  testWidgets(
      'T11 "Continue building" opens the stored draft with no offer and '
      'keeps autosaving into the same slot', (tester) async {
    final store = storedOld({});
    await pumpListWithDraft(tester, store);
    await tester.tap(find.text('Continue building'));
    await tester.pumpAndSettle();
    expect(find.text('Restore draft'), findsNothing);
    expect(find.text('Autosave paused'), findsNothing);
    await tester.enterText(_fieldWith('Old Customer'), 'Old Customer Ltd');
    await tester.pump(const Duration(seconds: 5));
    expect(storedCustomer(store), 'Old Customer Ltd');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'T16 saving an existing quotation never deletes the unfinished new '
      'draft (critique finding 1)', (tester) async {
    final store = storedOld({});
    final fake = _Fake(saved: {_savedNo: _savedRecord()});
    await _pumpHost(tester, _savedBuilder(fake, store));
    expect(find.text('Restore draft'), findsNothing);
    await tester.enterText(_customerField, 'Corrected Customer');
    await tester.pump();
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    expect(fake.saveCalls, 1);
    expect(storedCustomer(store), 'Old Customer');
  });

  // ── T12, T13, T15b · G03-P2: the save result on every step ──────────

  Future<_Fake> pumpReady(WidgetTester tester,
      {SaveMode mode = SaveMode.success, bool disableAnimations = false}) async {
    final fake = _Fake(saveMode: mode);
    final ready = _draft(customer: 'Ready Customer');
    await _pumpHost(
      tester,
      () => AdminQuotationBuilder(
        viewer: _staff,
        adapter: fake,
        header: ready.header,
        initialDraft: ready,
        draftStore: _memStore({}),
      ),
      disableAnimations: disableAnimations,
    );
    return fake;
  }

  testWidgets(
      'T12 Ctrl+S on step 2: the saved number shows on step 2, once, with '
      'a toast', (tester) async {
    final fake = await pumpReady(tester);
    await _keys(tester, LogicalKeyboardKey.enter, control: true);
    expect(find.text('Add Adult line'), findsNothing); // step 2: Hotels
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    expect(fake.saveCalls, 1);
    final result = find.text('Saved. Quotation number: MFLY-UMR-2026-0013');
    expect(result, findsOneWidget);
    expect(result.hitTestable(), findsOneWidget);
    expect(find.text('Quotation saved as MFLY-UMR-2026-0013.'), findsOneWidget);
  });

  testWidgets(
      'T13 a failure on step 1 shows "Not saved." once with a toast; an '
      'upsert_failed on step 2 offers the same-number retry right there '
      '(KP-005)', (tester) async {
    await pumpReady(tester, mode: SaveMode.fail);
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    expect(find.textContaining('Not saved.'), findsOneWidget);
    expect(find.textContaining('Not saved.').hitTestable(), findsOneWidget);
    expect(find.text('Save failed. The reason is at the top of the page.'),
        findsOneWidget);
    expect(find.textContaining('Saved. Quotation number:'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    final fake = await pumpReady(tester, mode: SaveMode.upsertFailedThenSuccess);
    await _keys(tester, LogicalKeyboardKey.enter, control: true);
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    final retry = find.text('Retry save with the SAME number');
    expect(retry, findsOneWidget);
    expect(retry.hitTestable(), findsOneWidget);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(fake.saveCalls, 2);
    expect(fake.saveRetries, [null, 'MFLY-UMR-2026-0007']);
    expect(find.text('Saved. Quotation number: MFLY-UMR-2026-0007'),
        findsOneWidget);
  });

  testWidgets(
      'T15b with animations off, the save toast arrives without a scale or '
      'slide', (tester) async {
    await pumpReady(tester, disableAnimations: true);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final toast = find.text('Quotation saved as MFLY-UMR-2026-0013.');
    expect(toast, findsOneWidget);
    // Only the toast's own motion counts: between the page's Scaffold and
    // the text (the page route's settled transitions sit above it).
    final page = find.ancestor(of: toast, matching: find.byType(Scaffold));
    Finder between(Type t) => find.ancestor(
          of: toast,
          matching: find.descendant(of: page.first, matching: find.byType(t)),
        );
    expect(between(ScaleTransition), findsNothing);
    // The one stock SlideTransition here is the SnackBar's swipe-to-
    // dismiss (Dismissible): it moves only under the person's finger.
    // The toast must not slide in, so every offset stays zero.
    for (final when in const [Duration.zero, Duration(milliseconds: 120)]) {
      await tester.pump(when);
      for (final e in between(SlideTransition).evaluate()) {
        expect((e.widget as SlideTransition).position.value, Offset.zero);
      }
    }
    await tester.pumpAndSettle();
  });

  // ── T14 · G04-P29: issued vouchers stay listed ───────────────────────

  testWidgets(
      'T14 a voucher issued here stays listed after switching tabs and '
      'modules, shows on its booking row, and is not shown to another '
      'person', (tester) async {
    _size(tester, const Size(1600, 1100));
    final fake = _Fake(bookingsRows: _sixtyBookings);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationModule(viewer: _staff, adapter: fake),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('BOOKINGS & VOUCHERS'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Issue voucher').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Issue voucher').last);
    await tester.pumpAndSettle();
    expect(fake.voucherCalls, 1);
    expect(find.text('Issued this session'), findsOneWidget);
    expect(
      find.text('Vouchers issued here stay listed for re-download and '
          'sharing until this page is reloaded. The full voucher log '
          'stays in the system record — a console history view needs a '
          'read action that does not exist yet.'),
      findsOneWidget,
    );

    // The booking row shows the voucher under its number.
    await tester.tap(find.text('CONFIRMED BOOKINGS'));
    await tester.pumpAndSettle();
    expect(find.text('MFLY-VCH-2026-0001'), findsOneWidget);
    expect(find.byTooltip('Voucher MFLY-VCH-2026-0001 issued this session'),
        findsOneWidget);

    // Away to another module tab and back: still listed.
    await tester.tap(find.text('QUOTATIONS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BOOKINGS & VOUCHERS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('VOUCHERS'));
    await tester.pumpAndSettle();
    expect(find.text('Issued this session'), findsOneWidget);
    expect(find.text('MFLY-VCH-2026-0001'), findsWidgets);

    // Another person on the same open page sees none of them.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationBookings(
            viewer: const StaffMember(
              email: 'other@example.com',
              name: 'Other User',
              department: Department.superAdmin,
            ),
            adapter: fake,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Voucher MFLY-VCH-2026-0001 issued this session'),
        findsNothing);
    await tester.tap(find.text('VOUCHERS'));
    await tester.pumpAndSettle();
    expect(find.text('Issued this session'), findsNothing);
  });

  // ── T19-T23 · review fixes ───────────────────────────────────────────

  const stillSaving =
      'Still saving. You can leave once the result shows at the top of '
      'the page.';

  testWidgets(
      'T19 new quotation: while a save runs, the back arrow and Esc do not '
      'leave and say why; after the save answers, leaving works as before',
      (tester) async {
    final store = _memStore({});
    final fake = _HangingFake();
    final ready = _draft(customer: 'Hanging Customer');
    await _pumpHost(
      tester,
      () => AdminQuotationBuilder(
        viewer: _staff,
        adapter: fake,
        header: ready.header,
        initialDraft: ready,
        draftStore: store,
      ),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Host page'), findsNothing);
    expect(find.text(_leaveTitle), findsNothing);
    expect(find.text(stillSaving), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Host page'), findsNothing);

    fake.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Saved. Quotation number: MFLY-UMR-2026-0013'),
        findsOneWidget);
    expect(store.load('Test User'), isNull); // KP-001: cleared on save
    await _backArrow(tester);
    expect(find.text('Host page'), findsOneWidget);
  });

  testWidgets(
      'T20 saved quotation: while its save runs, back neither leaves nor '
      'claims the changes "will be lost"', (tester) async {
    final fake = _HangingFake(saved: {_savedNo: _savedRecord()});
    await _pumpHost(tester, _savedBuilder(fake, _memStore({})));
    await tester.enterText(_customerField, 'Corrected Customer');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(_leaveTitle), findsNothing);
    expect(find.textContaining('will be lost'), findsNothing);
    expect(find.text(stillSaving), findsOneWidget);
    expect(find.text('Host page'), findsNothing);

    fake.gate.complete();
    await tester.pumpAndSettle();
    expect(fake.savedDrafts.single.header.customer, 'Corrected Customer');
    await _backArrow(tester); // saved and unchanged: leaves at once
    expect(find.text('Host page'), findsOneWidget);
  });

  /// The step's own scroller: the one holding the step content.
  double stepArea(WidgetTester tester, Finder inStep) => tester
      .getSize(find
          .ancestor(of: inStep, matching: find.byType(SingleChildScrollView))
          .first)
      .height;

  for (final size in const [Size(390, 640), Size(390, 844), Size(844, 390)]) {
    testWidgets(
        'T21 at ${size.width.toInt()}x${size.height.toInt()}: the stored-'
        'draft offer and a same-number retry together leave the step 200 px '
        '(two thirds of a short region); the retry stays reachable', (tester) async {
      final store = storedOld({});
      final fake = _Fake(saveMode: SaveMode.upsertFailedThenSuccess);
      final ready = _draft(customer: 'New Customer');
      await _pumpHost(
        tester,
        () => AdminQuotationBuilder(
          viewer: _staff,
          adapter: fake,
          header: ready.header,
          initialDraft: ready,
          draftStore: store,
        ),
      );
      _size(tester, size);
      await tester.pumpAndSettle();
      final probe = find.text('Customer name');
      await _keys(tester, LogicalKeyboardKey.keyS, control: true);
      ScaffoldMessenger.of(tester.element(probe)).removeCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(find.text('Restore draft'), findsOneWidget);
      final retry = find.text('Retry save with the SAME number');
      expect(retry, findsOneWidget);
      final step = stepArea(tester, probe);
      final notices = stepArea(tester, find.text('Restore draft'));
      // The step keeps 200 px of the region between the step rail and
      // the action bar (two thirds of a region under 300 px).
      final region = step + notices;
      expect(step, greaterThanOrEqualTo(math.min(200, region * 2 / 3) - 0.5),
          reason: 'notices $notices, step $step');
      if (size.height >= 640) expect(step, greaterThanOrEqualTo(200));
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      expect(retry.hitTestable(), findsOneWidget);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(fake.saveRetries, [null, 'MFLY-UMR-2026-0007']);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets(
        'T22 at ${size.width.toInt()}: the save toast floats above the '
        'action bar, so its buttons stay in reach', (tester) async {
      await pumpReady(tester);
      _size(tester, size);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      // The toast's own surface (the SnackBar widget spans its margin).
      final toast = find
          .descendant(
              of: find.byType(SnackBar), matching: find.byType(Material))
          .first;
      expect(find.text('Quotation saved as MFLY-UMR-2026-0013.'),
          findsOneWidget);
      final next = find.widgetWithText(FilledButton, 'Next');
      expect(tester.getRect(toast).bottom,
          lessThanOrEqualTo(tester.getRect(next).top));
      expect(next.hitTestable(), findsOneWidget);
      await tester.pumpAndSettle();
    });
  }

  double luminance(Color c) {
    double ch(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  double contrast(Color a, Color b) {
    final la = luminance(a), lb = luminance(b);
    return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
  }

  Color ink(WidgetTester tester, Finder text) =>
      tester.renderObject<RenderParagraph>(text).text.style!.color!;

  testWidgets(
      'T23 console dark mode: the leave dialog, "Start new (replaces that '
      'draft)" and "Retry save with the SAME number" read at 4.5:1 or '
      'better', (tester) async {
    consoleBrightness.value = true;
    addTearDown(() => consoleBrightness.value = false);
    const night = ConsolePalette.night;
    final store = storedOld({});
    final fake = _Fake(saveMode: SaveMode.upsertFailedThenSuccess);
    final ready = _draft(customer: 'New Customer');
    await _pumpHost(
      tester,
      () => AdminQuotationBuilder(
        viewer: _staff,
        adapter: fake,
        header: ready.header,
        initialDraft: ready,
        draftStore: store,
      ),
    );
    await _keys(tester, LogicalKeyboardKey.keyS, control: true);
    final startNew = find.text('Start new (replaces that draft)');
    expect(contrast(ink(tester, startNew), night.ink50),
        greaterThanOrEqualTo(4.5));
    final retry = find.text('Retry save with the SAME number');
    final errorGround =
        Color.alphaBlend(night.error.withValues(alpha: .08), night.paper);
    expect(contrast(ink(tester, retry), errorGround),
        greaterThanOrEqualTo(4.5));

    await _backArrow(tester);
    expect(find.text(_leaveTitle), findsOneWidget);
    final dialogGround = tester
        .widget<Material>(find
            .descendant(
                of: find.byType(AlertDialog), matching: find.byType(Material))
            .first)
        .color!;
    final body = find.textContaining('will be lost');
    expect(contrast(ink(tester, body), dialogGround),
        greaterThanOrEqualTo(4.5));
    expect(contrast(ink(tester, find.text(_leaveTitle)), dialogGround),
        greaterThanOrEqualTo(4.5));
    expect(contrast(ink(tester, find.text('Keep editing')), dialogGround),
        greaterThanOrEqualTo(4.5));
    expect(
        contrast(ink(tester, find.text('Leave without saving')), night.error),
        greaterThanOrEqualTo(4.5));
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // ── T24 · G03-P1 (BF-01-now): the new-number line, words only ───────

  const newNumber = 'Saving these changes gives this quotation a new number.';

  /// Ctrl+Enter until the step with "Save quotation" (the last one).
  Future<void> toLastStep(WidgetTester tester) async {
    for (var i = 0;
        i < 8 && find.text('Save quotation').evaluate().isEmpty;
        i++) {
      await _keys(tester, LogicalKeyboardKey.enter, control: true);
    }
    expect(find.text('Save quotation'), findsOneWidget);
  }

  Finder saveButton() => find.ancestor(
      of: find.text('Save quotation'), matching: find.byType(FilledButton));

  testWidgets(
      'T24a a quotation opened from the list: the exact words under Save '
      'quotation, only on the step that has it; the save call and payload '
      'are unchanged and the line stays after the save', (tester) async {
    final fake = _Fake(saved: {_savedNo: _savedRecord()});
    await _pumpHost(tester, _savedBuilder(fake, _memStore({})));
    expect(find.textContaining('new number'), findsNothing); // step 1
    await _keys(tester, LogicalKeyboardKey.enter, control: true);
    expect(find.textContaining('new number'), findsNothing); // step 2
    await toLastStep(tester);
    expect(find.text(newNumber), findsOneWidget);
    expect(find.textContaining('new number'), findsOneWidget);
    // Directly under the button.
    expect(tester.getRect(find.text(newNumber)).top,
        greaterThanOrEqualTo(tester.getRect(saveButton()).bottom));

    await tester.tap(find.text('Save quotation'));
    await tester.pumpAndSettle();
    // The same call as before the line: no number sent, the payload is the
    // loaded record's own.
    expect(fake.saveCalls, 1);
    expect(fake.saveRetries, [null]);
    expect(fake.savedDrafts.single.toJson(),
        _savedRecord().draft!.toJson());
    expect(find.text('Saved. Quotation number: MFLY-UMR-2026-0013'),
        findsOneWidget);
    expect(find.text(newNumber), findsOneWidget);
  });

  testWidgets(
      'T24b a brand-new quotation: no line before its first save; shown '
      'from the moment the save succeeds; a second press sends the same '
      'call again', (tester) async {
    final fake = await pumpReady(tester);
    await toLastStep(tester);
    expect(find.textContaining('new number'), findsNothing);
    await tester.tap(find.text('Save quotation'));
    await tester.pumpAndSettle();
    expect(fake.saveRetries, [null]);
    expect(find.text(newNumber), findsOneWidget);
    // Back a step: the bar there has no Save quotation and no line.
    await tester.tap(find.widgetWithText(TextButton, 'Back'));
    await tester.pumpAndSettle();
    expect(find.textContaining('new number'), findsNothing);
    await toLastStep(tester);
    expect(find.text(newNumber), findsOneWidget);
    await tester.tap(find.text('Save quotation'));
    await tester.pumpAndSettle();
    expect(fake.saveCalls, 2);
    expect(fake.saveRetries, [null, null]);
    expect(fake.savedDrafts[1].toJson(), fake.savedDrafts[0].toJson());
  });

  testWidgets(
      'T24c a new quotation whose first save failed has no number yet: no '
      'line, also with a same-number retry waiting; the line shows once '
      'the retry lands', (tester) async {
    await pumpReady(tester, mode: SaveMode.fail);
    await toLastStep(tester);
    await tester.tap(find.text('Save quotation'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not saved.'), findsOneWidget);
    expect(find.textContaining('new number'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    final fake =
        await pumpReady(tester, mode: SaveMode.upsertFailedThenSuccess);
    await toLastStep(tester);
    await tester.tap(find.text('Save quotation'));
    await tester.pumpAndSettle();
    expect(find.text('Retry save with the SAME number'), findsOneWidget);
    expect(find.textContaining('new number'), findsNothing);
    await tester.tap(find.text('Retry save with the SAME number'));
    await tester.pumpAndSettle();
    expect(fake.saveRetries, [null, 'MFLY-UMR-2026-0007']);
    expect(find.text(newNumber), findsOneWidget);
  });

  testWidgets(
      'T24d a Duplicate (no number) shows no line until it is saved',
      (tester) async {
    final copy = _draft(customer: 'Copy Customer');
    final fake = _Fake();
    await _pumpHost(
      tester,
      () => AdminQuotationBuilder(
        viewer: _staff,
        adapter: fake,
        header: copy.header,
        initialDraft: copy,
        draftStore: _memStore({}),
      ),
    );
    await toLastStep(tester);
    expect(find.textContaining('new number'), findsNothing);
  });

  for (final dark in const [false, true]) {
    testWidgets(
        'T24e at 390 ${dark ? 'dark' : 'light'}: the line stays inside the '
        'bar under the button (wrapping if it must), nothing overflows, and '
        'it reads at 4.5:1 or better', (tester) async {
      consoleBrightness.value = dark;
      addTearDown(() => consoleBrightness.value = false);
      final fake = _Fake(saved: {_savedNo: _savedRecord()});
      await _pumpHost(tester, _savedBuilder(fake, _memStore({})));
      // To the last step first: the price summary step on the way has a
      // known overflow at 390 (the ROE row, batch 5), not this line's.
      await toLastStep(tester);
      _size(tester, const Size(390, 844));
      await tester.pumpAndSettle();
      final line = find.text(newNumber);
      expect(line.hitTestable(), findsOneWidget);
      final rect = tester.getRect(line);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(390));
      expect(rect.bottom, lessThanOrEqualTo(844));
      expect(rect.top,
          greaterThanOrEqualTo(tester.getRect(saveButton()).bottom));
      expect(tester.takeException(), isNull);
      final ground =
          (dark ? ConsolePalette.night : ConsolePalette.light).surface;
      expect(contrast(ink(tester, line), ground), greaterThanOrEqualTo(4.5));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
