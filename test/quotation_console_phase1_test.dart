/// Console UX Phase 1 tests (owner approved 2026-11-28).
///
/// Covers the Phase 1 items from CONSOLE-UX-PLAN.md §6:
///   * item 1 — Print + Preview wired everywhere (builder action
///     bar + menu, stored-PDF action widget panel + row menu);
///   * item 2 — one language source of truth (the Step 7 picker;
///     no re-ask dialog on the builder's document actions);
///   * item 3 — staged save progress (adapter stage callbacks +
///     builder stage labels);
///   * item 4 — table skeletons on the list + bookings tab
///     (delayed, no bare spinner);
///   * item 5 — the four master kinds load in parallel;
///   * item 6 — the voucher gateway wait outlasts the server's 180s;
///   * item 17 — a numberless voucher is a preview and carries the
///     PREVIEW band;
///   * item 18 — error voice: no raw exception text reaches the
///     operator.
///
/// No network, no Firestore: fake transports/adapters throughout.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/print_language.dart';
import 'package:mavensfly/data/admin_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_masters.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf.dart';
import 'package:mavensfly/features/admin/quotation/document/document_strings.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_pdf_actions.dart';

// ── Fakes ────────────────────────────────────────────────────────────────

/// Canned gateway answers, keyed by action (same shape as the D-09
/// suite's fake).
class _FakeTransport implements QuotationTransport {
  _FakeTransport(this._answers);

  final Map<String, Map<String, dynamic> Function(Map<String, dynamic>)>
      _answers;

  final List<(String, Map<String, dynamic>)> calls = [];

  @override
  Future<Map<String, dynamic>> call(
      String action, Map<String, dynamic> params) async {
    calls.add((action, Map<String, dynamic>.from(params)));
    final handler = _answers[action];
    if (handler == null) {
      throw QuotationAdapterException('Fake has no answer for $action');
    }
    return handler(params);
  }
}

/// A priced draft for the adapter-level tests.
QuotationDraft _draft() => QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      header: QuotationHeader(
        customer: 'Test Customer',
        contact: '0300-0000000',
        adults: 2,
        takeOff: DateTime(2026, 12, 1),
        returnDate: DateTime(2026, 12, 15),
        preparedBy: 'Test Admin',
      ),
      hotels: [
        HotelLine(
          city: 'Makkah',
          hotel: 'Test Hotel',
          rooms: 1,
          pax: 2,
          rateSar: 100,
          checkIn: DateTime(2026, 12, 1),
          checkOut: DateTime(2026, 12, 6),
        ),
      ],
      visas: const [VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 100)],
      transport: const [],
      services: const [],
      payments: const [],
      roe: 77,
      discountType: DiscountType.none,
      discountValue: 0,
      theme: DocumentTheme.premium,
      language: DocumentLanguage.english,
      preparedBy: 'Test Admin',
    );

/// Widget-test adapter: configurable masters/list behaviour and a
/// save whose stages the test advances one gate at a time.
class _Phase1FakeAdapter implements QuotationAdapter {
  /// Master kinds whose fetch has STARTED, in order (item 5).
  final List<MasterKind> mastersStarted = [];

  /// When set, getMasters waits on this completer per kind.
  final Map<MasterKind, Completer<List<MasterRow>>> masterGates = {};

  /// When set, listQuotations waits on this completer (item 4).
  Completer<List<QuotationRow>>? listGate;

  /// When set, listBookings waits on this completer (item 4).
  Completer<List<AdminBooking>>? bookingsGate;

  /// Save stage gates (item 3): the save pauses after reporting each
  /// stage until the matching gate completes.
  final List<Completer<void>> saveGates = [
    Completer<void>(),
    Completer<void>(),
    Completer<void>(),
  ];

  /// Stages the fake was asked to report, in order.
  final List<QuotationSaveStage> stagesSeen = [];

  QuotationSaveResult saveResult = const QuotationSaveResult(
    quotationNo: 'MFLY-UMR-2026-0001',
    pdfUrl: 'https://drive.example/MFLY-UMR-2026-0001.pdf',
  );

  @override
  Future<List<QuotationRow>> listQuotations() =>
      listGate?.future ?? Future.value(const <QuotationRow>[]);

  @override
  Future<SavedQuotation?> getQuotation(String number) async => null;

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) {
    mastersStarted.add(kind);
    final gate = masterGates[kind];
    if (gate != null) return gate.future;
    return Future.value(const <MasterRow>[]);
  }

  @override
  Future<List<AdminBooking>> listBookings() =>
      bookingsGate?.future ?? Future.value(const <AdminBooking>[]);

  @override
  Future<QuotationSaveResult> saveQuotation(
    QuotationDraft draft, {
    String? retryQuotationNo,
    void Function(QuotationSaveStage stage)? onStage,
  }) async {
    onStage?.call(QuotationSaveStage.saving);
    stagesSeen.add(QuotationSaveStage.saving);
    await saveGates[0].future;
    onStage?.call(QuotationSaveStage.rendering);
    stagesSeen.add(QuotationSaveStage.rendering);
    await saveGates[1].future;
    onStage?.call(QuotationSaveStage.storing);
    stagesSeen.add(QuotationSaveStage.storing);
    await saveGates[2].future;
    return saveResult;
  }

  @override
  Future<QuotationSaveResult> saveQuotationJson(
    Map<String, dynamic> quotationJson, {
    DocumentTheme theme = DocumentTheme.premium,
    String? retryQuotationNo,
  }) async =>
      saveResult;

  @override
  Future<QuotationPdfResult> savePdfToDrive({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  }) async {
    onStage?.call(QuotationSaveStage.rendering);
    onStage?.call(QuotationSaveStage.storing);
    return const QuotationPdfResult(
      pdfUrl: 'https://drive.example/pdf',
      driveFileId: 'file-1',
    );
  }

  @override
  Future<QuotationVoucherResult> issueVoucher({
    required String quotationNo,
    required VoucherScope scope,
    required bool carriesAmounts,
  }) async =>
      QuotationVoucherResult(
        quotationNo: quotationNo,
        voucherNo: 'MFLY-VCH-2026-0001',
        scope: scope,
      );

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

final _readyHeader = QuotationHeader(
  customer: 'Test Customer',
  contact: '0300-0000000',
  adults: 2,
  takeOff: DateTime(2026, 12, 1),
  returnDate: DateTime(2026, 12, 15),
  preparedBy: 'Test User',
);

Future<void> _pumpBuilder(WidgetTester tester, _Phase1FakeAdapter fake) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AdminQuotationBuilder(
          viewer: _staff,
          header: _readyHeader,
          adapter: fake,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// One priced visa line through the UI (same key-based route as the
/// Phase 1 wizard suite): Visas step → Add Adult line → type/pax/rate.
Future<void> _addPricedVisaLine(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Visas'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Visas'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Add Adult line'));
  await tester.pumpAndSettle();
  final type = find.byWidgetPredicate(
    (w) =>
        w is TextFormField &&
        (w.key as ValueKey<String>?)?.value.startsWith('visa-') == true &&
        (w.key as ValueKey<String>?)?.value.endsWith('-type') == true,
  );
  final travellers = find.byWidgetPredicate(
    (w) =>
        w is TextFormField &&
        (w.key as ValueKey<String>?)?.value.endsWith('-pax') == true,
  );
  final rate = find.byWidgetPredicate(
    (w) =>
        w is TextFormField &&
        (w.key as ValueKey<String>?)?.value.endsWith('-rate') == true,
  );
  await tester.enterText(type, 'Umrah Visa');
  await tester.enterText(travellers, '2');
  await tester.enterText(rate, '100');
  await tester.pumpAndSettle();
}

Future<void> _goToLastStep(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Payments & review'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Payments & review'));
  await tester.pumpAndSettle();
}

/// Records every printing-platform call instead of opening dialogs.
/// On the VM the stub route sends Preview/Print to the `printPdf`
/// channel method and Download to `sharePdf`.
void _mockPrinting(List<String> calls, {bool fail = false}) {
  TestWidgetsFlutterBinding.ensureInitialized()
      .defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('net.nfet.printing'),
    (call) async {
      calls.add(call.method);
      if (fail) {
        throw PlatformException(code: 'no-printer', message: 'RAW-FAIL-MARKER');
      }
      return true;
    },
  );
}

void _clearPrintingMock() {
  TestWidgetsFlutterBinding.ensureInitialized()
      .defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('net.nfet.printing'), null);
}

void main() {
  setUp(() {
    // Session language memory is static — start every test from English.
    PrintLanguagePreference.remember(DocumentLanguage.english);
  });

  // ── Item 6: voucher wait ─────────────────────────────────────────────

  group('item 6 — voucher gateway wait', () {
    test('outlasts the server 180s voucher policy', () {
      expect(kGatewayWait['quotationVoucher'], const Duration(seconds: 210));
      expect(
        kGatewayWait['quotationVoucher']! > const Duration(seconds: 180),
        isTrue,
      );
    });
  });

  // ── Item 17: preview band ────────────────────────────────────────────

  group('item 17 — voucher preview band', () {
    VoucherDocument voucher(String no, {bool isPreview = false}) =>
        VoucherDocument.issue(
          theme: DocumentTheme.premium,
          company: const DocumentCompany(),
          voucherNo: no,
          scope: VoucherScope.full,
          customer: 'Test Customer',
          adults: 2,
          children: 0,
          infants: 0,
          preparedBy: 'Test User',
          sections: const [
            DocumentSection(
              number: '01',
              kicker: 'ACCOMMODATION',
              title: 'Hotels',
              columns: ['Hotel', 'Stay'],
              lines: [
                DocumentLine(
                  title: 'Test Hotel',
                  columns: ['Test Hotel', '5 nights'],
                ),
              ],
            ),
          ],
          isPreview: isPreview,
        );

    test('a numberless voucher is a preview by construction', () {
      expect(voucher('').isPreview, isTrue);
      expect(voucher('   ').isPreview, isTrue);
    });

    test('a numbered voucher is not a preview unless flagged', () {
      expect(voucher('MFLY-VCH-2026-0001').isPreview, isFalse);
      expect(
          voucher('MFLY-VCH-2026-0001', isPreview: true).isPreview, isTrue);
    });

    test('the band says PREVIEW — NOT ISSUED in both languages', () {
      expect(DocStrings(DocumentLanguage.english).previewBandText,
          'PREVIEW — NOT ISSUED');
      expect(DocStrings(DocumentLanguage.urdu).previewBandText,
          contains('پیش نظارہ'));
    });

    test('preview and numbered vouchers both render valid PDFs', () async {
      final preview = await renderVoucherPdf(voucher(''));
      final numbered = await renderVoucherPdf(voucher('MFLY-VCH-2026-0001'));
      for (final bytes in [preview, numbered]) {
        expect(bytes.length, greaterThan(1000));
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      }
    });
  });

  // ── Items 3 + 18: adapter stages and error voice ────────────────────

  group('item 3 — adapter reports save stages', () {
    LiveQuotationAdapter adapter({bool renderFails = false}) =>
        LiveQuotationAdapter(
          transport: _FakeTransport({
            'quotationSave': (_) => {'quotationNo': 'MFLY-UMR-2026-0336'},
            'quotationPdfStore': (_) => {
                  'quotationNo': 'MFLY-UMR-2026-0336',
                  'pdfUrl': 'https://drive.example/q.pdf',
                  'driveFileId': 'file-1',
                },
          }),
          docSettingsLoader: () async => null,
          pdfRenderer: renderFails
              ? (_) async => throw Exception('RAW-RENDER-MARKER')
              : (_) async =>
                  Uint8List.fromList('%PDF-1.4 fake'.codeUnits),
        );

    test('saveQuotation reports saving → rendering → storing in order',
        () async {
      final stages = <QuotationSaveStage>[];
      final result = await adapter().saveQuotation(
        _draft(),
        onStage: stages.add,
      );
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfUrl, 'https://drive.example/q.pdf');
      expect(stages, [
        QuotationSaveStage.saving,
        QuotationSaveStage.rendering,
        QuotationSaveStage.storing,
      ]);
    });

    test('savePdfToDrive reports rendering → storing', () async {
      final stages = <QuotationSaveStage>[];
      final result = await adapter().savePdfToDrive(
        quotationNo: 'MFLY-UMR-2026-0336',
        theme: DocumentTheme.premium,
        draft: _draft(),
        onStage: stages.add,
      );
      expect(result.pdfUrl, 'https://drive.example/q.pdf');
      expect(stages, [
        QuotationSaveStage.rendering,
        QuotationSaveStage.storing,
      ]);
    });

    test('item 18 — render failure pdfError carries no raw exception',
        () async {
      final result = await adapter(renderFails: true).saveQuotation(_draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfError, contains('could not be rendered'));
      expect(result.pdfError, isNot(contains('RAW-RENDER-MARKER')));
      expect(result.pdfError, isNot(contains('Exception')));
    });
  });

  // ── Item 5: parallel masters ─────────────────────────────────────────

  group('item 5 — masters load in parallel', () {
    testWidgets('builder starts all four kinds before any completes',
        (tester) async {
      final fake = _Phase1FakeAdapter();
      for (final kind in MasterKind.values) {
        fake.masterGates[kind] = Completer<List<MasterRow>>();
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminQuotationBuilder(
              viewer: _staff,
              header: _readyHeader,
              adapter: fake,
            ),
          ),
        ),
      );
      await tester.pump();
      // All four fetches are in flight; none has completed.
      expect(fake.mastersStarted, MasterKind.values);
      for (final gate in fake.masterGates.values) {
        gate.complete(const <MasterRow>[]);
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not load the rate masters'),
          findsNothing);
    });

    testWidgets('masters screen starts all four kinds before any completes',
        (tester) async {
      final fake = _Phase1FakeAdapter();
      for (final kind in MasterKind.values) {
        fake.masterGates[kind] = Completer<List<MasterRow>>();
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminQuotationMasters(viewer: _staff, adapter: fake),
          ),
        ),
      );
      await tester.pump();
      expect(fake.mastersStarted, MasterKind.values);
      for (final gate in fake.masterGates.values) {
        gate.complete(const <MasterRow>[]);
      }
      await tester.pumpAndSettle();
    });
  });

  // ── Item 4: skeletons ────────────────────────────────────────────────

  group('item 4 — table skeletons, no bare spinner', () {
    testWidgets('quotation list shows the delayed skeleton while loading',
        (tester) async {
      final fake = _Phase1FakeAdapter()
        ..listGate = Completer<List<QuotationRow>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminQuotationList(viewer: _staff, adapter: fake),
          ),
        ),
      );
      // Inside the 200ms grace delay: nothing yet (no flash on fast loads).
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('console-table-skeleton')),
          findsNothing);
      // Past the delay: the row skeleton holds the table's shape.
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const ValueKey('console-table-skeleton')),
          findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      fake.listGate!.complete(const <QuotationRow>[]);
      await tester.pumpAndSettle();
    });

    testWidgets('bookings tab shows the skeleton while loading',
        (tester) async {
      final fake = _Phase1FakeAdapter()
        ..bookingsGate = Completer<List<AdminBooking>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminQuotationBookings(viewer: _staff, adapter: fake),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const ValueKey('console-table-skeleton')),
          findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      fake.bookingsGate!.complete(const <AdminBooking>[]);
      await tester.pumpAndSettle();
    });
  });

  // ── Items 1 + 2: builder print/preview + language truth ─────────────

  group('items 1+2 — builder print/preview wiring, one language truth', () {
    tearDown(_clearPrintingMock);

    testWidgets('action bar carries Preview/Print for PDF and voucher',
        (tester) async {
      final fake = _Phase1FakeAdapter();
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);
      await _goToLastStep(tester);
      // Phase 2 (plan item 19): Preview PDF + Save stay visible on
      // the bar; the other document exits live in the one Document
      // menu. Same actions, regrouped — assert both places.
      expect(find.text('Preview PDF'), findsWidgets);
      expect(find.text('Save quotation'), findsWidgets);
      await tester.ensureVisible(find.text('Document').last);
      await tester.tap(find.text('Document').last);
      await tester.pumpAndSettle();
      for (final label in [
        'Preview voucher',
        'Print voucher',
        'Print PDF',
        'Download PDF',
        'Save PDF to Drive',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
    });

    testWidgets(
        'preview/print/download render with the picker language — '
        'no re-ask dialog', (tester) async {
      final calls = <String>[];
      _mockPrinting(calls);
      final fake = _Phase1FakeAdapter();
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);
      await _goToLastStep(tester);

      // Pick Urdu on Step 7 — the one language truth.
      await tester.ensureVisible(find.text('Urdu — اردو'));
      await tester.tap(find.text('Urdu — اردو'));
      await tester.pumpAndSettle();
      expect(PrintLanguagePreference.last, DocumentLanguage.urdu);

      Future<void> tapBar(String label) async {
        // Phase 2 (plan item 19): Preview PDF is on the bar; the
        // other document exits are one tap inside the Document menu.
        if (label != 'Preview PDF') {
          await tester.ensureVisible(
              find.byType(PopupMenuButton<String>).last);
          await tester.tap(find.byType(PopupMenuButton<String>).last);
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text(label).last);
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        // The old behaviour re-asked here; it must never appear again.
        expect(find.text('Print language'), findsNothing, reason: label);
      }

      await tapBar('Preview PDF');
      expect(calls, ['printPdf']);
      await tapBar('Print PDF');
      expect(calls, ['printPdf', 'printPdf']);
      await tapBar('Download PDF');
      expect(calls, ['printPdf', 'printPdf', 'sharePdf']);
      await tapBar('Preview voucher');
      expect(calls.length, 4);
      expect(calls.last, 'printPdf');
      await tapBar('Print voucher');
      expect(calls.length, 5);
      expect(calls.last, 'printPdf');
      // The picker choice survived every action (remembered, not reset).
      expect(PrintLanguagePreference.last, DocumentLanguage.urdu);
    });

    testWidgets('item 18 — a failed print speaks plainly, no raw error',
        (tester) async {
      final calls = <String>[];
      _mockPrinting(calls, fail: true);
      final fake = _Phase1FakeAdapter();
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);
      await _goToLastStep(tester);
      // Phase 2 (plan item 19): Print PDF lives in the Document menu.
      await tester.ensureVisible(find.text('Document').last);
      await tester.tap(find.text('Document').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Print PDF').last);
      await tester.tap(find.text('Print PDF').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Could not build the PDF on this device. Try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('RAW-FAIL-MARKER'), findsNothing);
      expect(find.textContaining('PlatformException'), findsNothing);
    });
  });

  // ── Item 3: staged save in the builder UI ────────────────────────────

  group('item 3 — staged save progress in the builder', () {
    testWidgets('save shows Saving → Rendering → Storing, then the number',
        (tester) async {
      final fake = _Phase1FakeAdapter();
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);
      await _goToLastStep(tester);

      await tester.ensureVisible(find.text('Save quotation').last);
      await tester.tap(find.text('Save quotation').last);
      await tester.pump();
      expect(find.textContaining('Saving quotation'), findsWidgets);

      fake.saveGates[0].complete();
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Rendering PDF'), findsWidgets);

      fake.saveGates[1].complete();
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Storing in Drive'), findsWidgets);

      fake.saveGates[2].complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Saved. Quotation number: MFLY-UMR-2026-0001'),
          findsOneWidget);
      expect(fake.stagesSeen, [
        QuotationSaveStage.saving,
        QuotationSaveStage.rendering,
        QuotationSaveStage.storing,
      ]);
    });
  });

  // ── Item 1: stored-PDF actions gain Preview/Print ────────────────────

  group('item 1 — QuotationPdfActions Preview/Print', () {
    Widget host(Widget child) => MaterialApp(
          home: Scaffold(
            body: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        );

    testWidgets('panel shows Preview/Print enabled when a PDF is stored',
        (tester) async {
      await tester.pumpWidget(host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0001',
        customer: 'Test Customer',
        pdfUrl: 'https://drive.example/q.pdf',
      )));
      for (final label in ['Preview PDF', 'Print PDF', 'Download PDF']) {
        final button = tester.widget<OutlinedButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(OutlinedButton),
          ),
        );
        expect(button.onPressed, isNotNull, reason: label);
      }
    });

    testWidgets('panel Preview/Print stay disabled with no stored PDF',
        (tester) async {
      await tester.pumpWidget(host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0001',
        customer: 'Test Customer',
      )));
      for (final label in ['Preview PDF', 'Print PDF', 'Download PDF']) {
        final button = tester.widget<OutlinedButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(OutlinedButton),
          ),
        );
        expect(button.onPressed, isNull, reason: label);
      }
    });

    testWidgets('compact row menu lists Preview/Print first', (tester) async {
      await tester.pumpWidget(host(const QuotationPdfActions(
        number: 'MFLY-UMR-2026-0001',
        customer: 'Test Customer',
        pdfUrl: 'https://drive.example/q.pdf',
        compact: true,
      )));
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(find.text('Preview PDF'), findsOneWidget);
      expect(find.text('Print PDF'), findsOneWidget);
      expect(find.text('Download PDF'), findsOneWidget);
    });
  });
}
