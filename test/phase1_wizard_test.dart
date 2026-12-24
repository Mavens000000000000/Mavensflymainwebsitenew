/// Phase 1 wizard tests — the rebuilt quotation wizard in the web copy.
///
/// Pure tests: live pricing is non-zero with 2 hotel lines + 1 visa line,
/// discount value is applied, readiness gating (a blank line is NOT a
/// priced line), and the draft JSON shape.
///
/// Widget tests (fake adapter, no network): Save calls the adapter and
/// shows the real MFLY number on success; Save failure shows the honest
/// error and no success text; an `upsert_failed` failure offers a
/// same-number retry; the list hydrates from the adapter and shows an
/// honest error + Retry on failure.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';

// ── Fake adapter ─────────────────────────────────────────────────────────

/// How the fake's next `saveQuotation` behaves.
enum SaveMode { success, fail, upsertFailedThenSuccess }

class FakeQuotationAdapter implements QuotationAdapter {
  FakeQuotationAdapter({
    this.saveMode = SaveMode.success,
    this.saveResult = const QuotationSaveResult(
      quotationNo: 'MFLY-UMR-2026-0001',
      pdfUrl: 'https://drive.example/MFLY-UMR-2026-0001.pdf',
    ),
    this.saveError = const QuotationAdapterException(
      'Could not reach the web app. Nothing was saved.',
    ),
    this.upsertFailedNumber = 'MFLY-UMR-2026-0007',
    this.listRows = const [],
    this.listError,
    this.bookingsRows = const [],
    this.savedQuotation,
    this.getError,
  });

  final SaveMode saveMode;
  final QuotationSaveResult saveResult;
  final QuotationAdapterException saveError;
  final String upsertFailedNumber;
  final List<QuotationRow> listRows;
  final QuotationAdapterException? listError;
  final List<AdminBooking> bookingsRows;

  /// What `getQuotation` returns (reopen hydration tests).
  final SavedQuotation? savedQuotation;
  final QuotationAdapterException? getError;

  /// Every save call's `retryQuotationNo`, in order.
  final List<String?> saveRetries = [];
  int saveCalls = 0;
  int getCalls = 0;

  @override
  Future<List<QuotationRow>> listQuotations() async {
    if (listError != null) throw listError!;
    return listRows;
  }

  @override
  Future<SavedQuotation?> getQuotation(String number) async {
    getCalls++;
    if (getError != null) throw getError!;
    return savedQuotation;
  }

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
    // Report the stages a real save passes through (Phase 1, item 3).
    onStage?.call(QuotationSaveStage.saving);
    onStage?.call(QuotationSaveStage.rendering);
    onStage?.call(QuotationSaveStage.storing);
    switch (saveMode) {
      case SaveMode.success:
        return saveResult;
      case SaveMode.fail:
        throw saveError;
      case SaveMode.upsertFailedThenSuccess:
        if (saveCalls == 1) {
          throw QuotationAdapterException(
            'The number $upsertFailedNumber was issued but the save '
            'did not land. Retry with the same number.',
            code: 'upsert_failed',
            issuedNumber: upsertFailedNumber,
          );
        }
        return saveResult;
    }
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

// ── Shared fixtures ──────────────────────────────────────────────────────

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

/// 2 hotel lines (per-room SAR 100, 1 room, 5 nights = SAR 500 each) +
/// 1 visa line (SAR 100 × 2 travellers = SAR 200).
QuotationPricing _twoHotelsOneVisa({
  DiscountType discountType = DiscountType.none,
  double? discountValue = 0,
}) =>
    liveQuotationPricing(
      hotels: [
        HotelLine(
          hotel: 'Hotel A',
          rooms: 1,
          rateSar: 100,
          checkIn: DateTime(2026, 12, 1),
          checkOut: DateTime(2026, 12, 6),
        ),
        HotelLine(
          hotel: 'Hotel B',
          rooms: 1,
          rateSar: 100,
          checkIn: DateTime(2026, 12, 1),
          checkOut: DateTime(2026, 12, 6),
        ),
      ],
      visas: const [VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 100)],
      transport: const [],
      services: const [],
      roe: 77,
      discountType: discountType,
      discountValue: discountValue,
    );

bool _checkOk(List<({String label, bool ok})> checks, String label) =>
    checks.firstWhere((c) => c.label == label).ok;

Future<void> _pumpBuilder(
  WidgetTester tester,
  FakeQuotationAdapter fake, {
  QuotationHeader? header,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AdminQuotationBuilder(
          viewer: _staff,
          header: header ?? _readyHeader,
          adapter: fake,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Fill one priced visa line through the UI: Visas step, Add Adult
/// line, then the line's popup: visa type, Travellers 2, Rate (SAR)
/// 100 (SAR 200 total), Save line. Since the 6 December redesign
/// (081abc2e) a line is edited in a popup, not in fields on the step,
/// and nothing joins the quotation until Save line is pressed. The
/// visa type is the popup's type-to-search field (it has no key, so
/// it is found by its hint); Travellers and Rate keep their keys
/// (`visa-<n>-pax`, `visa-<n>-rate@<pick>`). The visa TYPE must be
/// filled: an unnamed line is excluded from totals (sheet parity,
/// V-19 D6), so it would not count as priced and Save would stay
/// blocked.
Future<void> _addPricedVisaLine(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Visas'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Visas'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Add Adult line'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Add Adult line'));
  await tester.pumpAndSettle();
  expect(find.text('Add Adult visa line'), findsOneWidget);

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
  expect(type, findsOneWidget);
  expect(travellers, findsOneWidget);
  expect(rate, findsOneWidget);
  await tester.enterText(type, 'Umrah Visa');
  await tester.enterText(travellers, '2');
  await tester.enterText(rate, '100');
  await tester.pumpAndSettle();

  await tester.tap(find.text('Save line'));
  await tester.pumpAndSettle();
  // The popup is gone and the line is on the step, priced; the Summary
  // has the same riyals as the total of the quotation.
  expect(find.text('Add Adult visa line'), findsNothing);
  expect(find.text('1. Umrah Visa — Adult'), findsOneWidget);
  expect(find.text('SAR 200'), findsNWidgets(2));
  expect(
      find.descendant(
          of: find.byKey(const ValueKey('summary-totalSar')),
          matching: find.text('SAR 200')),
      findsOneWidget);
}

// ── Pure tests ───────────────────────────────────────────────────────────

void main() {
  group('live pricing', () {
    test('non-zero with 2 hotel lines + 1 visa line', () {
      final p = _twoHotelsOneVisa();
      // Hotels: 2 × (100 × 1 room × 5 nights) = SAR 1,000.
      expect(p.hotelSubtotalSar, 1000);
      // Visa: 100 × 2 = SAR 200.
      expect(p.visaSubtotalSar, 200);
      expect(p.grossTotalSar, 1200);
      // PKR at ROE 77: 1,200 × 77 = 92,400.
      expect(p.grossTotalPkr, 92400);
      expect(p.netTotalPkr, 92400);
      expect(p.netTotalPkr, greaterThan(0));
    });

    test('discount value applied — PKR amount', () {
      final p = _twoHotelsOneVisa(
        discountType: DiscountType.pkrAmount,
        discountValue: 5000,
      );
      expect(p.discountPkr, 5000);
      expect(p.netTotalPkr, 92400 - 5000);
    });

    test('discount value applied — percentage', () {
      final p = _twoHotelsOneVisa(
        discountType: DiscountType.percentage,
        discountValue: 10,
      );
      expect(p.discountPkr, closeTo(9240, 0.01));
      expect(p.netTotalPkr, closeTo(92400 - 9240, 0.01));
    });

    test('discount type None ignores the value', () {
      final p = _twoHotelsOneVisa(
        discountType: DiscountType.none,
        discountValue: 9999,
      );
      expect(p.discountPkr, 0);
      expect(p.netTotalPkr, 92400);
    });
  });

  // ── V-19 pricing parity (D1/D2/D6) ───────────────────────────────────
  // The sheet engine (computeQuotation_) is the parity target; see
  // phase-a/V19-PARITY.md. TEST values only — never real rates.
  group('V-19 parity — blank discount, hotel qty, unnamed lines', () {
    test('D1: Round To Total with a BLANK value applies no discount '
        '(net == gross, never NET 0)', () {
      final p = _twoHotelsOneVisa(
        discountType: DiscountType.roundToTotal,
        discountValue: null,
      );
      expect(p.discountPkr, 0);
      expect(p.netTotalPkr, p.grossTotalPkr);
      expect(p.netTotalPkr, greaterThan(0));
    });

    test('D1: blank value = no discount for percentage / SAR / PKR too',
        () {
      for (final t in [
        DiscountType.percentage,
        DiscountType.sarAmount,
        DiscountType.pkrAmount,
      ]) {
        final p = _twoHotelsOneVisa(discountType: t, discountValue: null);
        expect(p.discountPkr, 0, reason: '$t with a blank value');
        expect(p.netTotalPkr, p.grossTotalPkr,
            reason: '$t with a blank value');
      }
    });

    test('D1: a TYPED 0 is a real value (sheet parity) — Round To '
        'Total target 0 means net 0', () {
      final p = _twoHotelsOneVisa(
        discountType: DiscountType.roundToTotal,
        discountValue: 0,
      );
      expect(p.netTotalPkr, 0);
    });

    test('D2: hotel Per Night prices rate × pax × nights (sheet rule), '
        'not × rooms', () {
      final h = HotelLine(
        hotel: 'Hotel A',
        rooms: 5, // rooms must NOT drive a Per Night line
        pax: 2,
        rateSar: 100,
        basis: RateBasis.perNight,
        checkIn: DateTime(2026, 12, 1),
        checkOut: DateTime(2026, 12, 6), // 5 nights
      );
      expect(hotelLineTotalSar(h), 100 * 2 * 5);
    });

    test('D2: every non-Per-Room hotel basis uses pax; Per Room uses '
        'rooms', () {
      HotelLine line(RateBasis b) => HotelLine(
            hotel: 'Hotel A',
            rooms: 3,
            pax: 2,
            rateSar: 100,
            basis: b,
            checkIn: DateTime(2026, 12, 1),
            checkOut: DateTime(2026, 12, 4), // 3 nights
          );
      expect(hotelLineTotalSar(line(RateBasis.perRoom)), 100 * 3 * 3);
      for (final b in [
        RateBasis.perPerson,
        RateBasis.perAdult,
        RateBasis.perChild,
        RateBasis.perInfant,
        RateBasis.perNight,
        RateBasis.perVehicle,
        RateBasis.perTrip,
        RateBasis.perGroup,
        RateBasis.perTicket,
        RateBasis.perService,
      ]) {
        expect(hotelLineTotalSar(line(b)), 100 * 2 * 3, reason: '$b');
      }
    });

    test('D6: unnamed lines are excluded from totals (sheet rule)', () {
      final p = liveQuotationPricing(
        hotels: [
          HotelLine(
            hotel: '', // blank name — excluded even with rate + dates
            rooms: 2,
            pax: 2,
            rateSar: 100,
            checkIn: DateTime(2026, 12, 1),
            checkOut: DateTime(2026, 12, 6),
          ),
          HotelLine(
            hotel: 'Hotel B',
            rooms: 1,
            rateSar: 100,
            checkIn: DateTime(2026, 12, 1),
            checkOut: DateTime(2026, 12, 6),
          ),
        ],
        visas: const [VisaLine(visaType: '', pax: 2, rateSar: 100)],
        transport: const [TransportLine(service: '', qty: 1, rate: 200)],
        services: const [ServiceLine(service: '', qty: 2, rate: 30)],
        roe: 77,
        discountType: DiscountType.none,
        discountValue: null,
      );
      // Only the named hotel counts: 100 × 1 room × 5 nights.
      expect(p.hotelSubtotalSar, 500);
      expect(p.visaSubtotalSar, 0);
      expect(p.transportSubtotalSar, 0);
      expect(p.otherSubtotalSar, 0);
      expect(p.grossTotalSar, 500);
    });

    test('D6: an unnamed line does not count as priced (readiness)', () {
      final checks = quotationReadinessChecks(
        header: _readyHeader,
        clientType: QuotationClientType.b2c,
        hotels: [
          HotelLine(
            hotel: '',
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
      expect(_checkOk(checks, 'At least one priced line'), isFalse);
    });
  });

  group('readiness gating', () {
    test('blank hotel line does NOT count as priced (audit F12)', () {
      final checks = quotationReadinessChecks(
        header: _readyHeader,
        clientType: QuotationClientType.b2c,
        hotels: [HotelLine()], // blank: rate 0, rooms 0, no dates
        visas: const [],
        transport: const [],
        services: const [],
      );
      expect(_checkOk(checks, 'Customer name'), isTrue);
      expect(_checkOk(checks, 'Adults/Children/Infants pax'), isTrue);
      expect(_checkOk(checks, 'Take-off and return dates'), isTrue);
      expect(_checkOk(checks, 'At least one priced line'), isFalse);
      expect(checks.every((c) => c.ok), isFalse);
    });

    test('missing customer / pax / dates are not ready', () {
      final checks = quotationReadinessChecks(
        header: const QuotationHeader(),
        clientType: QuotationClientType.b2c,
        hotels: [],
        visas: const [],
        transport: const [],
        services: const [],
      );
      expect(_checkOk(checks, 'Customer name'), isFalse);
      expect(_checkOk(checks, 'Adults/Children/Infants pax'), isFalse);
      expect(_checkOk(checks, 'Take-off and return dates'), isFalse);
      expect(_checkOk(checks, 'At least one priced line'), isFalse);
    });

    test('full valid state is ready', () {
      final checks = quotationReadinessChecks(
        header: _readyHeader,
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
      expect(checks.every((c) => c.ok), isTrue);
    });
  });

  group('draft JSON', () {
    test('shape matches the Drive contract §3', () {
      final draft = QuotationDraft(
        type: QuotationType.umrahFullPackage,
        clientType: QuotationClientType.b2c,
        header: _readyHeader,
        hotels: [
          HotelLine(
            hotel: 'Hotel A',
            rooms: 1,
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
        discountType: DiscountType.pkrAmount,
        discountValue: 5000,
        theme: DocumentTheme.premium,
        language: DocumentLanguage.english,
        preparedBy: 'Test User',
      );
      final json = draft.toJson();
      expect(json['typeCode'], 'UMR');
      expect((json['customer'] as Map)['name'], 'Test Customer');
      expect((json['trip'] as Map)['adults'], 2);
      expect((json['trip'] as Map)['takeOff'], '2026-12-01');
      expect(((json['lines'] as Map)['hotels'] as List).length, 1);
      expect(((json['lines'] as Map)['visas'] as List).length, 1);
      expect((json['pricing'] as Map)['discountValue'], 5000);
    });
  });

  // ── Widget tests ───────────────────────────────────────────────────────

  group('builder — Save', () {
    testWidgets('Save calls the adapter and shows the real MFLY number',
        (tester) async {
      final fake = FakeQuotationAdapter();
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);

      await tester.ensureVisible(find.text('Review & save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review & save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save quotation'));
      await tester.pumpAndSettle();

      expect(fake.saveCalls, 1);
      // The real number shows in two places since 5 December
      // (b4968db2, H-3): the review step's panel and the sticky bar
      // under the buttons, so a save from any step reports where the
      // operator is looking.
      expect(
        find.text('Saved. Quotation number: MFLY-UMR-2026-0001'),
        findsNWidgets(2),
      );
      expect(find.textContaining('Not saved.'), findsNothing);
    });

    testWidgets('Save failure shows the honest error, no success text',
        (tester) async {
      final fake =
          FakeQuotationAdapter(saveMode: SaveMode.fail);
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);

      await tester.ensureVisible(find.text('Review & save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review & save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save quotation'));
      await tester.pumpAndSettle();

      expect(fake.saveCalls, 1);
      // Panel and sticky bar both carry the adapter's own words
      // (b4968db2, H-3); neither claims a save.
      expect(
        find.text(
          'Not saved. Could not reach the web app. Nothing was saved.',
        ),
        findsNWidgets(2),
      );
      expect(find.textContaining('Saved. Quotation number:'), findsNothing);
      // Nothing to retry with: no number was issued.
      expect(find.textContaining('Retry save'), findsNothing);
    });

    // The retry is offered in two places (b4968db2, H-3): on the review
    // step's panel and on the sticky bar, which is in sight from every
    // step. Each offer is pressed in its own test below: an offer that
    // asked for a fresh number would give the customer two.
    Future<void> retryReusesTheNumber(
      WidgetTester tester,
      String offer,
    ) async {
      final fake = FakeQuotationAdapter(
        saveMode: SaveMode.upsertFailedThenSuccess,
      );
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);

      await tester.ensureVisible(find.text('Review & save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review & save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save quotation'));
      await tester.pumpAndSettle();

      expect(fake.saveCalls, 1);
      expect(find.textContaining('Saved. Quotation number:'), findsNothing);
      expect(find.text('Retry save (same number)'), findsOneWidget);
      expect(find.text('Retry save with the SAME number'), findsOneWidget);
      await tester.ensureVisible(find.text(offer));
      await tester.pumpAndSettle();
      await tester.tap(find.text(offer));
      await tester.pumpAndSettle();

      expect(fake.saveCalls, 2);
      expect(fake.saveRetries[0], isNull);
      expect(fake.saveRetries[1], 'MFLY-UMR-2026-0007');
      expect(
        find.text('Saved. Quotation number: MFLY-UMR-2026-0001'),
        findsNWidgets(2),
      );
      expect(find.textContaining('Not saved.'), findsNothing);
      expect(find.textContaining('Retry save'), findsNothing);
    }

    testWidgets(
        'upsert_failed offers a same-number retry that reuses the number',
        (tester) async {
      await retryReusesTheNumber(tester, 'Retry save with the SAME number');
    });

    testWidgets(
        'upsert_failed: the retry on the sticky bar reuses the number too',
        (tester) async {
      await retryReusesTheNumber(tester, 'Retry save (same number)');
    });
  });

  group('builder — reopen hydration (Step E follow-up)', () {
    QuotationDraft hydratedDraft() => QuotationDraft(
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2c,
          header: QuotationHeader(
            quotationNo: 'MFLY-UMR-2026-0009',
            customer: 'Hydrated Customer',
            contact: '0300-1111111',
            adults: 2,
            takeOff: DateTime(2026, 12, 1),
            returnDate: DateTime(2026, 12, 15),
            preparedBy: 'Test User',
          ),
          hotels: const [],
          visas: const [
            VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 100),
          ],
          transport: const [],
          services: const [],
          payments: const [],
          roe: 77,
          discountType: DiscountType.none,
          discountValue: 0,
          theme: DocumentTheme.premium,
          language: DocumentLanguage.english,
          preparedBy: 'Test User',
        );

    testWidgets(
        'reopening a saved quotation repopulates fields and totals',
        (tester) async {
      final fake = FakeQuotationAdapter(
        savedQuotation: SavedQuotation(
          number: 'MFLY-UMR-2026-0009',
          draft: hydratedDraft(),
          status: QuotationStatus.draft,
          customer: 'Hydrated Customer',
          preparedBy: 'Test User',
          theme: DocumentTheme.premium,
          pdfUrl: 'https://drive.example/MFLY-UMR-2026-0009.pdf',
          driveFileId: 'file-9',
        ),
      );
      await _pumpBuilder(
        tester,
        fake,
        header: const QuotationHeader(
          quotationNo: 'MFLY-UMR-2026-0009',
          customer: 'Hydrated Customer',
          preparedBy: 'Test User',
        ),
      );

      expect(fake.getCalls, 1);
      // Customer field repopulated from the saved record. The
      // contact number is in the saved record only (the header the
      // list passes in has none), so it proves the fields came from
      // the load.
      expect(find.text('Hydrated Customer'), findsWidgets);
      expect(find.text('0300-1111111'), findsOneWidget);
      // No summary-only / error banner.
      expect(find.textContaining('not migrated'), findsNothing);
      expect(find.textContaining('Could not load'), findsNothing);

      // The price summary carries the real total (200 SAR × 77),
      // not the 0 the blank reopen used to show: the hotels' subtotal
      // and the gross in riyals, the riyals in rupees and the gross in
      // rupees, and once more each as a figure of the Summary.
      await tester.ensureVisible(find.text('Price summary'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Price summary'));
      await tester.pumpAndSettle();
      expect(find.text('SAR 200'), findsNWidgets(3));
      expect(find.text('PKR 15,400'), findsNWidgets(3));
      expect(find.text('Total amount'), findsOneWidget);
    });

    testWidgets(
        'summary-only document (sheet engine) shows the honest banner',
        (tester) async {
      final fake = FakeQuotationAdapter(
        savedQuotation: const SavedQuotation(
          number: 'MFLY-UMR-2026-0010',
          draft: null,
          status: QuotationStatus.sent,
          customer: 'Sheet Customer',
          preparedBy: 'Test User',
          theme: DocumentTheme.premium,
          pdfUrl: '',
          driveFileId: '',
        ),
      );
      await _pumpBuilder(
        tester,
        fake,
        header: const QuotationHeader(
          quotationNo: 'MFLY-UMR-2026-0010',
          customer: 'Sheet Customer',
          preparedBy: 'Test User',
        ),
      );

      expect(fake.getCalls, 1);
      // Reworded on 5 December (f6545463) when the Sheets wording
      // left the console: the same warning, in today's words.
      expect(
        find.textContaining('older record whose lines were not migrated'),
        findsOneWidget,
      );
      expect(
        find.textContaining('only its summary is here'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Do not save from this screen'),
        findsOneWidget,
      );
    });

    testWidgets('a failed load shows the honest error banner',
        (tester) async {
      final fake = FakeQuotationAdapter(
        getError: const QuotationAdapterException(
          'Could not reach the quotation system.',
        ),
      );
      await _pumpBuilder(
        tester,
        fake,
        header: const QuotationHeader(
          quotationNo: 'MFLY-UMR-2026-0011',
          preparedBy: 'Test User',
        ),
      );

      expect(
        find.textContaining('Could not load the saved quotation'),
        findsOneWidget,
      );
    });

    testWidgets('a NEW quotation never calls getQuotation',
        (tester) async {
      final fake = FakeQuotationAdapter();
      await _pumpBuilder(tester, fake);
      expect(fake.getCalls, 0);
    });
  });

  group('list', () {
    testWidgets('shows rows from the adapter', (tester) async {
      final fake = FakeQuotationAdapter(
        listRows: [
          QuotationRow(
            number: 'MFLY-UMR-2026-0001',
            date: DateTime(2026, 11, 10),
            customer: 'Test Customer',
            type: QuotationType.umrahFullPackage,
            clientType: QuotationClientType.b2c,
            totalPax: 2,
            netTotalPkr: 92400,
            status: QuotationStatus.draft,
            preparedBy: 'Test User',
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminQuotationList(viewer: _staff, adapter: fake),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('MFLY-UMR-2026-0001'), findsOneWidget);
      expect(find.text('Test Customer'), findsOneWidget);
    });

    // On a phone the row keeps one overflow button with its 48px tap
    // target, plus the table's 32px Open button: they spilled 12px out
    // of a 76px slot ('A RenderFlex overflowed by 12 pixels') until the
    // slot became 88px. Both sides of the 640px switch.
    for (final width in [390.0, 639.0]) {
      testWidgets('the row buttons fit their slot at ${width.toInt()}px '
          'on a touch platform', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        final fake = FakeQuotationAdapter(
          listRows: [
            QuotationRow(
              number: 'MFLY-UMR-2026-0001',
              date: DateTime(2026, 11, 10),
              customer: 'Test Customer',
              type: QuotationType.umrahFullPackage,
              clientType: QuotationClientType.b2c,
              totalPax: 2,
              netTotalPkr: 92400,
              status: QuotationStatus.draft,
              preparedBy: 'Test User',
            ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AdminQuotationList(viewer: _staff, adapter: fake),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('MFLY-UMR-2026-0001'), findsOneWidget);
        expect(find.byTooltip('Actions'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets('fetch failure shows an honest error + Retry', (tester) async {
      final fake = FakeQuotationAdapter(
        listError: const QuotationAdapterException(
          'Could not load quotations. Check the connection and try again.',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminQuotationList(viewer: _staff, adapter: fake),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Could not load quotations'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}
