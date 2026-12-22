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
///   * item 18 — error voice: a plain sentence first; a printer's own
///     short words may follow in brackets (owner, 20 Dec: "show the
///     real reason"), never an exception's type, code or stack line.
///
/// No network, no Firestore: fake transports/adapters throughout.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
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
// The pdf package's own Arabic shaper: the one the documents use
// (document_strings.dart), not exported publicly.
// ignore: implementation_imports
import 'package:pdf/src/pdf/font/arabic.dart' as arabic;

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
      // The app's one messenger, wired as main.dart wires it: since
      // 5 December (b4968db2) the builder's document actions report
      // through it, so without the key their messages reach no one.
      scaffoldMessengerKey: rootMessengerKey,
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

/// One priced visa line through the UI (same route as the Phase 1
/// wizard suite): Visas step, Add Adult line, then the line's popup
/// (081abc2e): type, Travellers, Rate, Save line.
Future<void> _addPricedVisaLine(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Visas'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Visas'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Add Adult line'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Add Adult line'));
  await tester.pumpAndSettle();

  bool keyed(Widget w, RegExp shape) {
    final key = w.key;
    return w is TextFormField &&
        key is ValueKey<String> &&
        shape.hasMatch(key.value);
  }

  final type = find.widgetWithText(TextFormField, 'Type to search…');
  final travellers =
      find.byWidgetPredicate((w) => keyed(w, RegExp(r'^visa-\d+-pax$')));
  final rate = find
      .byWidgetPredicate((w) => keyed(w, RegExp(r'^visa-\d+-rate@\d+$')));
  await tester.enterText(type, 'Umrah Visa');
  await tester.enterText(travellers, '2');
  await tester.enterText(rate, '100');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Save line'));
  await tester.pumpAndSettle();
  expect(find.text('1. Umrah Visa — Adult'), findsOneWidget);
}

Future<void> _goToLastStep(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Review & save'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Review & save'));
  await tester.pumpAndSettle();
}

/// Stands in for the printing plugin's native side instead of opening
/// dialogs. On the VM the stub route sends Preview/Print to the
/// `printPdf` channel method and Download to `sharePdf`.
///
/// A real print dialog asks the app for the document (`onLayout`)
/// and then reports that it closed (`onCompleted`); the fake does the
/// same, so the app's call finishes the way it does on a device, and
/// every document handed over lands in [documents]. (The fake used to
/// answer `true`, which the plugin cannot read: the call was counted
/// and then failed, and nothing noticed while the builder swallowed
/// its own errors.)
void _mockPrinting(
  List<String> calls, {
  bool fail = false,
  List<Uint8List>? documents,
}) {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('net.nfet.printing');
  const codec = StandardMethodCodec();

  // One callback from the native side into the plugin, with its answer.
  Future<Object?> tellApp(String method, Map<String, Object?> args) async {
    final reply = await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(MethodCall(method, args)),
      null,
    );
    return reply == null ? null : codec.decodeEnvelope(reply);
  }

  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call.method);
    if (fail) {
      throw PlatformException(code: 'no-printer', message: 'RAW-FAIL-MARKER');
    }
    final args = (call.arguments as Map).cast<String, Object?>();
    if (call.method == 'printPdf') {
      final document = await tellApp('onLayout', {
        for (final k in const [
          'job',
          'width',
          'height',
          'marginLeft',
          'marginTop',
          'marginRight',
          'marginBottom',
        ])
          k: args[k],
      });
      documents?.add(document! as Uint8List);
      await tellApp('onCompleted', {'job': args['job'], 'completed': true});
    } else if (call.method == 'sharePdf') {
      documents?.add(args['doc']! as Uint8List);
    }
    return 1;
  });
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
      // Since 7 December (d3b8f61f) Urdu reaches the page ready to
      // draw: each word joined, its letters in drawing order. The
      // page sets the words down left to right exactly as given, and
      // Urdu is read from the right, so the first word of the
      // sentence has to come LAST. Read that way, right to left, the
      // band must say "Preview — this voucher has not been issued".
      const said = 'پیش نظارہ — یہ واؤچر جاری نہیں ہوا';
      final drawn = DocStrings(DocumentLanguage.urdu).previewBandText;
      expect(
        drawn.split(' ').reversed.toList(),
        arabic.convert(said).split(' '),
      );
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
            // No quotationPdfStore handler: since the 2026-12-05
            // Drive removal a save never stores, so a store attempt
            // would throw in the fake and fail these tests.
          }),
          docSettingsLoader: () async => null,
          pdfRenderer: renderFails
              ? (_) async => throw Exception('RAW-RENDER-MARKER')
              : (_) async =>
                  Uint8List.fromList('%PDF-1.4 fake'.codeUnits),
        );

    test('saveQuotation reports only saving (Drive removed 2026-12-05)',
        () async {
      final stages = <QuotationSaveStage>[];
      final result = await adapter().saveQuotation(
        _draft(),
        onStage: stages.add,
      );
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfUrl, isNull);
      expect(result.pdfError, isNull);
      expect(stages, [QuotationSaveStage.saving]);
    });

    test('savePdfToDrive refuses with pdf_store_disabled', () async {
      await expectLater(
        adapter().savePdfToDrive(
          quotationNo: 'MFLY-UMR-2026-0336',
          theme: DocumentTheme.premium,
          draft: _draft(),
        ),
        throwsA(isA<QuotationAdapterException>()
            .having((e) => e.code, 'code', 'pdf_store_disabled')),
      );
    });

    test('item 18 — a throwing renderer cannot affect the save',
        () async {
      final result = await adapter(renderFails: true).saveQuotation(_draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfError, isNull);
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
      expect(find.textContaining('Could not load the service rates'),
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
      // Inside the 200ms grace delay nothing shows yet: neither the
      // skeleton nor the labelled line and its spinner, so a fast load
      // flashes nothing (8 Dec 2026: the line used to show at once).
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('console-table-skeleton')),
          findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.textContaining('Loading quotations'), findsNothing);
      // Past the delay: the row skeleton holds the table's shape.
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const ValueKey('console-table-skeleton')),
          findsOneWidget);
      // No BARE spinner. Since 5 December (f6545463) a first load
      // also says what it is doing and for how long, on one line
      // above the skeleton: a small spinner beside the words. That
      // labelled one is the only spinner allowed on the screen.
      final spinner = find.byType(CircularProgressIndicator);
      expect(spinner, findsOneWidget);
      expect(tester.getSize(spinner), const Size(16, 16));
      final line = find.ancestor(of: spinner, matching: find.byType(Row));
      expect(
        find.descendant(
          of: line.first,
          matching: find.text('Loading quotations — fetching the full list… 0s'),
        ),
        findsOneWidget,
      );
      // The seconds are counted, not decoration.
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text('Loading quotations — fetching the full list… 1s'),
        findsOneWidget,
      );
      fake.listGate!.complete(const <QuotationRow>[]);
      await tester.pumpAndSettle();
      // Loaded: the skeleton, the line and its spinner are all gone.
      expect(find.byKey(const ValueKey('console-table-skeleton')),
          findsNothing);
      expect(find.textContaining('Loading quotations'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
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
      // Since 5 December (f6545463) the bar holds one primary, Save
      // quotation, and one Document menu with every document exit in
      // it: Preview PDF moved off the bar into the menu, and Save PDF
      // to Drive left with the Drive store. Same actions, one place.
      expect(find.text('Save quotation'), findsOneWidget);
      const exits = [
        'Preview PDF',
        'Print PDF',
        'Download PDF',
        'Preview voucher',
        'Print voucher',
      ];
      for (final label in exits) {
        expect(find.text(label), findsNothing, reason: '$label before open');
      }
      await tester.ensureVisible(find.text('Document').last);
      await tester.tap(find.text('Document').last);
      await tester.pumpAndSettle();
      for (final label in exits) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // No button for a store that no longer exists.
      expect(find.textContaining('Drive'), findsNothing);
    });

    testWidgets(
        'preview/print/download render with the picker language — '
        'no re-ask dialog', (tester) async {
      final calls = <String>[];
      final documents = <Uint8List>[];
      _mockPrinting(calls, documents: documents);
      final fake = _Phase1FakeAdapter();
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);
      await _goToLastStep(tester);

      Future<void> tapBar(String label) async {
        // Every document exit is one tap inside the bar's Document
        // menu (f6545463), Preview PDF included.
        await tester.ensureVisible(find.text('Document').last);
        await tester.tap(find.text('Document').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        // The old behaviour re-asked here; it must never appear again.
        expect(find.text('Print language'), findsNothing, reason: label);
        // And the action went through: no failure message.
        expect(find.textContaining('Could not'), findsNothing, reason: label);
      }

      // The Urdu face is embedded only in a document set in Urdu.
      bool setInUrdu(Uint8List pdf) =>
          String.fromCharCodes(pdf).contains('NotoNaskhArabic');

      // English first (the picker's default): an English document.
      await tapBar('Preview PDF');
      expect(calls, ['printPdf']);
      expect(setInUrdu(documents.single), isFalse);
      calls.clear();
      documents.clear();

      // Pick Urdu on Step 7 — the one language truth.
      await tester.ensureVisible(find.text('Urdu — اردو'));
      await tester.tap(find.text('Urdu — اردو'));
      await tester.pumpAndSettle();
      expect(PrintLanguagePreference.last, DocumentLanguage.urdu);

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
      // Every exit handed over a real document, set in the picker's
      // language without asking again.
      expect(documents, hasLength(5));
      for (final pdf in documents) {
        expect(String.fromCharCodes(pdf.take(4)), '%PDF');
        expect(setInUrdu(pdf), isTrue);
      }
      // The picker choice survived every action (remembered, not reset).
      expect(PrintLanguagePreference.last, DocumentLanguage.urdu);
    });

    testWidgets(
        'item 18 — a failed print speaks plainly: the printer message, '
        'short, in brackets; no type, code or stack', (tester) async {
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
      // One plain sentence from the guarded runner (b4968db2), in
      // place of the builder's own message. Since the owner's "show the
      // real reason" (20 Dec) it ends with the printer's own short
      // words in brackets (plan step 4, 21 Dec) — never the raw
      // PlatformException with its code, nulls or a stack line.
      expect(
        find.text('Could not build the PDF. Please try again. '
            '(RAW-FAIL-MARKER)'),
        findsOneWidget,
      );
      expect(calls, ['printPdf']);
      expect(find.textContaining('PlatformException'), findsNothing);
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.textContaining('no-printer'), findsNothing);
      expect(find.textContaining('null'), findsNothing);
      expect(find.textContaining('#0'), findsNothing);
    });
  });

  // ── Item 3: staged save in the builder UI ────────────────────────────

  group('item 3 — staged save progress in the builder', () {
    testWidgets('save shows Saving › Rendering › Preparing, then the number',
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
      // The third stage reads "Preparing PDF…" since the Drive store
      // was removed on 5 December (f6545463); no Drive wording is left.
      expect(find.textContaining('Preparing PDF'), findsWidgets);
      expect(find.textContaining('Drive'), findsNothing);
      expect(find.textContaining('Saved. Quotation number'), findsNothing);

      fake.saveGates[2].complete();
      await tester.pumpAndSettle();
      // Panel and sticky bar both carry the number (b4968db2, H-3).
      expect(find.text('Saved. Quotation number: MFLY-UMR-2026-0001'),
          findsNWidgets(2));
      expect(find.textContaining('Preparing PDF'), findsNothing);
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
