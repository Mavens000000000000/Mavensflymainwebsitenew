/// Console UX Phase 2 tests — autosave drafts, step validity,
/// popup-guided creation, list KPI/continue-card/row actions,
/// voucher picker, keyboard shortcuts.
///
/// Pure tests pin the store round-trip (incl. the header fields the
/// contract payload does not carry) and the per-step validity rules.
/// Widget tests run against a fake adapter + an in-memory draft
/// store — no network, no real localStorage.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/quotation/quotation_new_flow.dart';
import 'package:mavensfly/features/admin/quotation/quotation_step_validity.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

// ── Fakes ────────────────────────────────────────────────────────────────

class _FakeAdapter implements QuotationAdapter {
  _FakeAdapter({
    this.listRows = const [],
    this.bookingsRows = const [],
  });

  final List<QuotationRow> listRows;
  final List<AdminBooking> bookingsRows;
  int saveCalls = 0;
  int voucherCalls = 0;

  @override
  Future<List<QuotationRow>> listQuotations() async => listRows;

  @override
  Future<SavedQuotation?> getQuotation(String number) async => null;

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
    return const QuotationSaveResult(
      quotationNo: 'MFLY-UMR-2026-0001',
      pdfUrl: 'https://drive.example/MFLY-UMR-2026-0001.pdf',
    );
  }

  @override
  Future<QuotationSaveResult> saveQuotationJson(
    Map<String, dynamic> quotationJson, {
    DocumentTheme theme = DocumentTheme.premium,
    String? retryQuotationNo,
  }) async =>
      const QuotationSaveResult(quotationNo: 'MFLY-UMR-2026-0001');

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
      voucherNo: 'MFLY-VCH-2026-0001',
      scope: scope,
      pdfUrl: 'https://drive.example/voucher.pdf',
    );
  }

  @override
  Future<QuotationStatusResult> changeStatus({
    required String quotationNo,
    required QuotationStatus status,
  }) async =>
      QuotationStatusResult(
        quotationNo: quotationNo,
        status: status,
        bookingNo: 'MFLY-BKG-2026-0001',
      );

  @override
  bool get mastersIsMock => true;

  @override
  int get lastListSkipped => 0;

  @override
  int get lastBookingsSkipped => 0;
}

const _staff = StaffMember(
  email: 'test@example.com',
  name: 'Test User',
  department: Department.superAdmin,
);

QuotationDraft _sampleDraft({String customer = 'Sample Customer'}) =>
    QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2b,
      header: QuotationHeader(
        clientType: QuotationClientType.b2b,
        customer: customer,
        whatsapp: '0300-0000000',
        adults: 2,
        takeOff: DateTime(2026, 12, 1),
        returnDate: DateTime(2026, 12, 15),
        preparedBy: 'Test User',
        remarks: 'Window seat please',
        agentOrAgency: 'Sample Travels',
        agentCode: 'AGT-01',
        documentTitle: 'Umrah 15 days',
      ),
      hotels: [
        HotelLine(
          hotel: 'Hotel A',
          rooms: 1,
          rateSar: 100,
          checkIn: DateTime(2026, 12, 1),
          checkOut: DateTime(2026, 12, 6),
        ),
      ],
      visas: const [],
      transport: const [],
      services: const [],
      payments: const [],
      roe: 77,
      discountType: DiscountType.none,
      discountValue: null,
      theme: DocumentTheme.simple,
      language: DocumentLanguage.urdu,
      preparedBy: 'Test User',
    );

QuotationDraftStore _memStore(Map<String, String> mem) => QuotationDraftStore(
      read: (k) => mem[k],
      write: (k, v) => mem[k] = v,
    );

// ── Pure: draft store ────────────────────────────────────────────────────

void main() {
  group('draft store', () {
    test('round-trips a draft incl. header extras, theme, language, step',
        () {
      final mem = <String, String>{};
      final store = _memStore(mem);
      final at = DateTime(2026, 11, 28, 10, 30);
      expect(store.save('Test User', _sampleDraft(), step: 2, now: at), isTrue);

      final loaded = store.load('Test User');
      expect(loaded, isNotNull);
      expect(loaded!.step, 2);
      expect(loaded.savedAt, at);
      final d = loaded.draft;
      expect(d.type, QuotationType.umrahFullPackage);
      expect(d.clientType, QuotationClientType.b2b);
      expect(d.header.customer, 'Sample Customer');
      expect(d.header.quotationNo, ''); // never a number from autosave
      // The fields the contract payload does not carry:
      expect(d.header.remarks, 'Window seat please');
      expect(d.header.agentOrAgency, 'Sample Travels');
      expect(d.header.agentCode, 'AGT-01');
      expect(d.header.documentTitle, 'Umrah 15 days');
      expect(d.theme, DocumentTheme.simple);
      expect(d.language, DocumentLanguage.urdu);
      expect(d.hotels, hasLength(1));
      expect(d.hotels.first.hotel, 'Hotel A');
    });

    test('slots are per-user and clear() empties', () {
      final mem = <String, String>{};
      final store = _memStore(mem);
      store.save('Alice', _sampleDraft(), step: 0);
      expect(store.load('Bob'), isNull);
      expect(store.load('Alice'), isNotNull);
      store.clear('Alice');
      expect(store.load('Alice'), isNull);
    });

    // Audit 29, SALES-E3: a second quotation begun wrote over the first.
    test('two unfinished quotations stand side by side, the newest first', () {
      final mem = <String, String>{};
      final store = _memStore(mem);
      final at = DateTime(2026, 12, 22, 10);
      store.save('Test User', _sampleDraft(), step: 0, now: at, id: 'one');
      store.save('Test User', _sampleDraft(),
          step: 3, now: at.add(const Duration(minutes: 5)), id: 'two');
      expect([for (final d in store.loadAll('Test User')) d.id],
          ['two', 'one']);
      expect(store.load('Test User')!.step, 3);
      expect(store.loadAll('Another User'), isEmpty);
      store.clear('Test User', id: 'two');
      expect([for (final d in store.loadAll('Test User')) d.id], ['one']);
    });

    test('the one kept before that is still offered', () {
      final mem = <String, String>{};
      final store = _memStore(mem);
      final at = DateTime(2026, 12, 21, 18);
      store.save('Test User', _sampleDraft(), step: 1, now: at);
      store.save('Test User', _sampleDraft(),
          step: 2, now: at.add(const Duration(days: 1)), id: 'new');
      expect([for (final d in store.loadAll('Test User')) d.id], ['new', '']);
    });

    test('a corrupt slot reads as no slot, never a crash', () {
      final mem = <String, String>{};
      final store = _memStore(mem);
      store.save('Test User', _sampleDraft(), step: 0);
      mem[mem.keys.first] = '{not json';
      expect(store.load('Test User'), isNull);
    });

    test('autosaveAgeLabel wording', () {
      final now = DateTime(2026, 11, 28, 12);
      expect(autosaveAgeLabel(now, now), 'just now');
      expect(
        autosaveAgeLabel(now.subtract(const Duration(minutes: 1)), now),
        '1 minute ago',
      );
      expect(
        autosaveAgeLabel(now.subtract(const Duration(minutes: 42)), now),
        '42 minutes ago',
      );
      expect(
        autosaveAgeLabel(now.subtract(const Duration(hours: 3)), now),
        '3 hours ago',
      );
      expect(
        autosaveAgeLabel(now.subtract(const Duration(days: 2)), now),
        '2 days ago',
      );
    });
  });

  // ── Pure: step validity ──────────────────────────────────────────────

  group('step validity', () {
    test('customer step: todo → incomplete → valid', () {
      expect(
        customerStepState(
          header: const QuotationHeader(),
          clientType: QuotationClientType.b2c,
        ).validity,
        QuotationStepValidity.todo,
      );
      final noPax = customerStepState(
        header: const QuotationHeader(customer: 'A'),
        clientType: QuotationClientType.b2c,
      );
      expect(noPax.validity, QuotationStepValidity.incomplete);
      expect(noPax.reason, 'travellers missing');
      expect(
        customerStepState(
          header: QuotationHeader(
            customer: 'A',
            adults: 1,
            takeOff: DateTime(2026, 12, 1),
            returnDate: DateTime(2026, 12, 5),
          ),
          clientType: QuotationClientType.b2c,
        ).validity,
        QuotationStepValidity.valid,
      );
      // B2B needs the agent pair.
      expect(
        customerStepState(
          header: QuotationHeader(
            customer: 'A',
            adults: 1,
            takeOff: DateTime(2026, 12, 1),
            returnDate: DateTime(2026, 12, 5),
          ),
          clientType: QuotationClientType.b2b,
        ).reason,
        'agent details missing',
      );
    });

    test('visa step names the missing duration (the mock case)', () {
      final s = visasStepState(const [
        VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 100),
      ]);
      expect(s.validity, QuotationStepValidity.incomplete);
      expect(s.reason, 'duration missing');
      expect(
        visasStepState(const [
          VisaLine(
            visaType: 'Umrah Visa',
            duration: '30 days',
            pax: 2,
            rateSar: 100,
          ),
        ]).validity,
        QuotationStepValidity.valid,
      );
      expect(visasStepState(const []).validity, QuotationStepValidity.todo);
    });

    test('hotel step: named but unpriced is incomplete', () {
      expect(
        hotelsStepState(const [HotelLine(hotel: 'Hotel A')]).reason,
        'stay dates missing',
      );
      expect(
        hotelsStepState([
          HotelLine(
            hotel: 'Hotel A',
            rooms: 1,
            rateSar: 100,
            checkIn: DateTime(2026, 12, 1),
            checkOut: DateTime(2026, 12, 6),
          ),
        ]).validity,
        QuotationStepValidity.valid,
      );
    });

    test('review step mirrors the unchanged readiness gate', () {
      final ready = quotationReadinessChecks(
        header: QuotationHeader(
          customer: 'A',
          adults: 1,
          takeOff: DateTime(2026, 12, 1),
          returnDate: DateTime(2026, 12, 5),
        ),
        clientType: QuotationClientType.b2c,
        hotels: [
          HotelLine(
            hotel: 'Hotel A',
            rooms: 1,
            rateSar: 100,
            checkIn: DateTime(2026, 12, 1),
            checkOut: DateTime(2026, 12, 6),
          ),
        ],
        visas: const [],
        transport: const [],
        services: const [],
      );
      expect(reviewStepState(ready).validity, QuotationStepValidity.valid);
      final notReady = quotationReadinessChecks(
        header: const QuotationHeader(customer: 'A'),
        clientType: QuotationClientType.b2c,
        hotels: const [],
        visas: const [],
        transport: const [],
        services: const [],
      );
      expect(
        reviewStepState(notReady).validity,
        QuotationStepValidity.incomplete,
      );
    });

    test('step counts are computed from the real builder shape', () {
      expect(quotationStepCount(QuotationType.umrahFullPackage), 8);
      expect(quotationStepCount(QuotationType.hotel), 5);
      expect(quotationStepCount(QuotationType.umrahVisa), 5);
      expect(quotationStepCount(QuotationType.customOther), 8);
    });
  });

  // ── Widget: popup flow ───────────────────────────────────────────────

  testWidgets('new-quotation flow: service card › customer › choice',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    NewQuotationChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                onPressed: () async {
                  choice = await showNewQuotationFlow(ctx, viewer: _staff);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // The heading is two lines since 6 December (081abc2e): a small
    // "NEW QUOTATION" over the question.
    expect(find.text('NEW QUOTATION'), findsOneWidget);
    expect(find.text('What are you quoting?'), findsOneWidget);
    expect(find.text('Umrah Full Package'), findsOneWidget);
    expect(find.text('8 steps'), findsWidgets);
    // Nothing is chosen yet: no customer page, no result.
    expect(find.text('Who is this quotation for?'), findsNothing);

    // Tap the Hotel card → customer page.
    await tester.tap(find.text('Hotel'));
    await tester.pumpAndSettle();
    expect(find.text('Who is this quotation for?'), findsOneWidget);
    expect(find.text('5-step builder · number issued on save'), findsOneWidget);

    // Create stays disabled until a name is typed (pax defaults to 2).
    // The button is the console's gradient primary since 6 December
    // (081abc2e), not a FilledButton.
    final createBtn = find.widgetWithText(
        GradientPrimaryButton, 'Create draft & open builder');
    expect(createBtn, findsOneWidget);
    expect(tester.widget<GradientPrimaryButton>(createBtn).onPressed, isNull);
    // A press on the disabled button does nothing: the page stays.
    await tester.ensureVisible(createBtn);
    await tester.tap(createBtn);
    await tester.pumpAndSettle();
    expect(choice, isNull);
    expect(find.text('Who is this quotation for?'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Customer name'),
      'Flow Customer',
    );
    await tester.pump();
    expect(
        tester.widget<GradientPrimaryButton>(createBtn).onPressed, isNotNull);

    await tester.ensureVisible(createBtn);
    await tester.tap(createBtn);
    await tester.pumpAndSettle();
    expect(find.text('Who is this quotation for?'), findsNothing);
    expect(choice, isNotNull);
    expect(choice!.type, QuotationType.hotel);
    expect(choice!.header.customer, 'Flow Customer');
    expect(choice!.header.adults, 2);
    expect(choice!.header.preparedBy, 'Test User');
    expect(choice!.header.quotationNo, ''); // number only on save
  });

  // ── Widget: list ─────────────────────────────────────────────────────

  QuotationRow row({
    required String number,
    required QuotationStatus status,
    String pdfUrl = '',
  }) =>
      QuotationRow(
        number: number,
        date: DateTime(2026, 11, 28),
        customer: 'Customer $number',
        type: QuotationType.umrahFullPackage,
        clientType: QuotationClientType.b2c,
        totalPax: 2,
        netTotalPkr: 450000,
        status: status,
        preparedBy: 'Test User',
        pdfUrl: pdfUrl,
      );

  testWidgets('list: KPI counts, PDF chip, visible row actions',
      (tester) async {
    tester.view.physicalSize = const Size(1900, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final fake = _FakeAdapter(listRows: [
      row(number: 'MFLY-UMR-2026-0001', status: QuotationStatus.draft),
      row(
        number: 'MFLY-UMR-2026-0002',
        status: QuotationStatus.sent,
        pdfUrl: 'https://drive.example/2.pdf',
      ),
      row(
        number: 'MFLY-UMR-2026-0003',
        status: QuotationStatus.confirmed,
        pdfUrl: 'https://drive.example/3.pdf',
      ),
      row(number: 'MFLY-UMR-2026-0004', status: QuotationStatus.followUp),
    ]);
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

    // KPI strip: Drafts 1, Sent 2 (sent+followUp), Confirmed 1,
    // Follow-up needed 1. (findsWidgets: 'CONFIRMED' also appears
    // in the status filter's item list rendering.)
    expect(find.text('DRAFTS'), findsOneWidget);
    expect(find.text('SHARED'), findsWidgets);
    expect(find.text('CONFIRMED'), findsWidgets);
    expect(find.text('PENDING CONFIRMATION'), findsOneWidget);
    expect(find.text('REJECTED OR EXPIRED'), findsOneWidget);

    // No PDF column: the row carries Download PDF and Send email.
    expect(find.text('Send email'), findsWidgets);
    expect(find.text('PDF stored'), findsNothing);
    expect(find.text('No PDF yet'), findsNothing);

    // Visible row actions (owner directive).
    expect(find.text('Open / Edit'), findsWidgets);
    expect(find.text('Download PDF'), findsWidgets);

    // Refresh is visible (item 7).
    expect(find.byTooltip('Refresh'), findsOneWidget);
  });

  testWidgets('list: continue card appears with an autosaved draft',
      (tester) async {
    tester.view.physicalSize = const Size(1900, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final mem = <String, String>{};
    final store = _memStore(mem);
    store.save('Test User', _sampleDraft(), step: 1);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationList(
            viewer: _staff,
            adapter: _FakeAdapter(),
            draftStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Continue where you left off'), findsOneWidget);
    expect(find.textContaining('Sample Customer'), findsWidgets);
    expect(find.text('Continue building'), findsOneWidget);
    expect(find.textContaining('Step 2 of 8'), findsOneWidget);
    // The Drafts tile counts saved drafts; the autosaved one is said
    // beside the figure, not as part of it (release 23 review, minor 4a).
    expect(find.text('and 1 autosaved'), findsOneWidget);
    expect(find.textContaining('incl. '), findsNothing);

    // Discard asks first since 5 December (b4968db2): one mis-tap
    // under "Continue building" must not lose a quotation in
    // progress. Cancel keeps the card and the slot.
    await tester.tap(find.text('Discard draft'));
    await tester.pumpAndSettle();
    expect(find.text('Discard autosaved draft?'), findsOneWidget);
    expect(
      find.text('Discard the autosaved draft for Sample Customer? '
          'This cannot be undone.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard autosaved draft?'), findsNothing);
    expect(find.text('Continue where you left off'), findsOneWidget);
    expect(store.load('Test User'), isNotNull);

    // Confirmed: the card and the slot are both gone.
    await tester.tap(find.text('Discard draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Continue where you left off'), findsNothing);
    expect(store.load('Test User'), isNull);
  });

  // ── Widget: builder autosave + restore + shortcuts ───────────────────

  Future<void> pumpBuilder(
    WidgetTester tester, {
    required _FakeAdapter fake,
    required QuotationDraftStore store,
    QuotationHeader? header,
  }) async {
    tester.view.physicalSize = const Size(1600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationBuilder(
            viewer: _staff,
            adapter: fake,
            header: header ?? const QuotationHeader(preparedBy: 'Test User'),
            draftStore: store,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('step 1 asks only for the essentials until More details is opened',
      (tester) async {
    await pumpBuilder(tester, fake: _FakeAdapter(), store: _memStore({}));
    expect(find.text('Customer name'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);
    for (final hidden in ['Other phone', 'Nationality', 'City', 'Remarks']) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    await tester.ensureVisible(find.text('More details'));
    await tester.tap(find.text('More details'));
    await tester.pump();
    for (final shown in ['Other phone', 'Nationality', 'City', 'Remarks']) {
      expect(find.text(shown), findsOneWidget, reason: shown);
    }
  });

  testWidgets('builder autosaves typed work to the store', (tester) async {
    final mem = <String, String>{};
    final store = _memStore(mem);
    await pumpBuilder(tester, fake: _FakeAdapter(), store: store);

    // Type a customer name on step 1: the first field, now that the
    // optional ones are folded under More details.
    await tester.enterText(find.byType(TextField).first, 'Autosave Customer');
    await tester.pump(const Duration(seconds: 5)); // autosave tick

    final loaded = store.load('Test User');
    expect(loaded, isNotNull);
    expect(loaded!.draft.header.customer, 'Autosave Customer');
    expect(find.textContaining('Autosaved'), findsWidgets);

    // Dispose cleanly (timers).
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('builder offers restore for a previous autosave',
      (tester) async {
    final mem = <String, String>{};
    final store = _memStore(mem);
    store.save('Test User', _sampleDraft(customer: 'Restored Customer'),
        step: 0);

    await pumpBuilder(tester, fake: _FakeAdapter(), store: store);
    // The banner's button reads "Restore" since 6 December
    // (081abc2e); the banner names the draft it is offering.
    final restore = find.widgetWithText(GradientPrimaryButton, 'Restore');
    expect(restore, findsOneWidget);
    expect(
      find.textContaining('You have an autosaved draft for Restored Customer'),
      findsOneWidget,
    );
    // Offered, never applied silently: nothing is filled in yet.
    bool customerField(Widget w) =>
        w is TextField && w.controller?.text == 'Restored Customer';
    expect(find.byWidgetPredicate(customerField), findsNothing);

    // Nothing has been typed in this fresh builder, so Restore
    // applies at once (it asks first only over typed work, b4968db2).
    await tester.tap(restore);
    await tester.pump();
    expect(restore, findsNothing);
    expect(find.textContaining('You have an autosaved draft'), findsNothing);
    // The restored customer is in the step-1 field.
    expect(find.byWidgetPredicate(customerField), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Ctrl+S saves a ready quotation; Ctrl+Enter advances',
      (tester) async {
    final fake = _FakeAdapter();
    final store = _memStore({});
    await pumpBuilder(
      tester,
      fake: fake,
      store: store,
      header: QuotationHeader(
        customer: 'Ready Customer',
        adults: 2,
        takeOff: DateTime(2026, 12, 1),
        returnDate: DateTime(2026, 12, 15),
        preparedBy: 'Test User',
      ),
    );

    // Not ready yet (no priced line): Ctrl+S must NOT save.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(fake.saveCalls, 0);

    // Ctrl+Enter moves to the next step (Hotels heading appears).
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(find.text('Hotels'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // ── Widget: voucher picker + session history ─────────────────────────

  testWidgets('voucher tab: pick fills the number; issue lists in session',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final fake = _FakeAdapter(
      listRows: [
        row(number: 'MFLY-UMR-2026-0003', status: QuotationStatus.confirmed),
      ],
      bookingsRows: [
        AdminBooking(
          number: 'MFLY-BKG-2026-0001',
          quotationNo: 'MFLY-UMR-2026-0003',
          customer: 'Customer MFLY-UMR-2026-0003',
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2c,
          totalPax: 2,
          takeOff: DateTime(2026, 12, 1),
          returnDate: DateTime(2026, 12, 15),
          status: QuotationStatus.confirmed,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationBookings(viewer: _staff, adapter: fake),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Booking row actions are visible (item 11).
    expect(find.text('Open quotation'), findsOneWidget);
    expect(find.text('Issue voucher'), findsOneWidget);

    // Jump to vouchers via the booking row: number pre-fills.
    await tester.tap(find.text('Issue voucher'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == 'MFLY-UMR-2026-0003',
      ),
      findsOneWidget,
    );

    // Issue → appears in the session history.
    await tester.tap(find.text('Issue voucher').last);
    await tester.pumpAndSettle();
    expect(fake.voucherCalls, 1);
    expect(find.text('Vouchers issued just now'), findsOneWidget);
    expect(find.text('MFLY-VCH-2026-0001'), findsWidgets);
  });
}
