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
  });

  final SaveMode saveMode;
  final QuotationSaveResult saveResult;
  final QuotationAdapterException saveError;
  final String upsertFailedNumber;
  final List<QuotationRow> listRows;
  final QuotationAdapterException? listError;
  final List<AdminBooking> bookingsRows;

  /// Every save call's `retryQuotationNo`, in order.
  final List<String?> saveRetries = [];
  int saveCalls = 0;

  @override
  Future<List<QuotationRow>> listQuotations() async {
    if (listError != null) throw listError!;
    return listRows;
  }

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async => [];

  @override
  Future<List<AdminBooking>> listBookings() async => bookingsRows;

  @override
  Future<QuotationSaveResult> saveQuotation(
    QuotationDraft draft, {
    String? retryQuotationNo,
  }) async {
    saveCalls++;
    saveRetries.add(retryQuotationNo);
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
  double discountValue = 0,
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

/// Fill one priced visa line through the UI: Visas step → Add Adult line
/// → Travellers 2 → Rate (SAR) 100 (SAR 200 total). The line fields carry
/// stable keys (`visa-<n>-pax`, `visa-<n>-rate`); the label sits ABOVE the
/// field, so the fields are found by key, not by label ancestry.
Future<void> _addPricedVisaLine(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Visas'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Visas'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Add Adult line'));
  await tester.pumpAndSettle();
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
  expect(travellers, findsOneWidget);
  expect(rate, findsOneWidget);
  await tester.enterText(travellers, '2');
  await tester.enterText(rate, '100');
  await tester.pumpAndSettle();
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

      await tester.ensureVisible(find.text('Payments & review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Payments & review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save quotation'));
      await tester.pumpAndSettle();

      expect(fake.saveCalls, 1);
      expect(
        find.text('Saved. Quotation number: MFLY-UMR-2026-0001'),
        findsOneWidget,
      );
    });

    testWidgets('Save failure shows the honest error, no success text',
        (tester) async {
      final fake =
          FakeQuotationAdapter(saveMode: SaveMode.fail);
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);

      await tester.ensureVisible(find.text('Payments & review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Payments & review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save quotation'));
      await tester.pumpAndSettle();

      expect(fake.saveCalls, 1);
      expect(find.textContaining('Not saved.'), findsOneWidget);
      expect(find.textContaining('Saved. Quotation number:'), findsNothing);
    });

    testWidgets(
        'upsert_failed offers a same-number retry that reuses the number',
        (tester) async {
      final fake = FakeQuotationAdapter(
        saveMode: SaveMode.upsertFailedThenSuccess,
      );
      await _pumpBuilder(tester, fake);
      await _addPricedVisaLine(tester);

      await tester.ensureVisible(find.text('Payments & review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Payments & review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save quotation'));
      await tester.pumpAndSettle();

      expect(find.text('Retry save with the SAME number'), findsOneWidget);
      await tester.ensureVisible(
        find.text('Retry save with the SAME number'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry save with the SAME number'));
      await tester.pumpAndSettle();

      expect(fake.saveCalls, 2);
      expect(fake.saveRetries[0], isNull);
      expect(fake.saveRetries[1], 'MFLY-UMR-2026-0007');
      expect(
        find.text('Saved. Quotation number: MFLY-UMR-2026-0001'),
        findsOneWidget,
      );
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
