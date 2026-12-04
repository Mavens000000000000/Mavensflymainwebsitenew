/// Console redesign batch S1 — quotation safety repairs.
///
/// One test (or group) per repair, against a fake adapter and an
/// in-memory draft store: no network, no real localStorage.
///
///   * T1-T3   G04-P1 / G04-P2: the quotations list and the confirmed
///             bookings scroll to every row and the pager.
///
/// Every number, payload and price the fake returns is the fake's own;
/// nothing here changes what the console sends.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

// ── Fakes ────────────────────────────────────────────────────────────────

enum SaveMode { success, fail, upsertFailedThenSuccess }

class _Fake implements QuotationAdapter {
  _Fake({
    this.listRows = const [],
    this.bookingsRows = const [],
    this.saved = const {}, // ignore: unused_element_parameter
    this.saveMode = SaveMode.success, // ignore: unused_element_parameter
  });

  final List<QuotationRow> listRows;
  final List<AdminBooking> bookingsRows;

  /// What `getQuotation` returns, by number.
  final Map<String, SavedQuotation> saved;
  final SaveMode saveMode;

  int saveCalls = 0;
  int voucherCalls = 0;
  final List<String?> saveRetries = [];
  final List<QuotationDraft> savedDrafts = [];

  @override
  Future<List<QuotationRow>> listQuotations() async => listRows;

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
    return QuotationSaveResult(
      quotationNo: retryQuotationNo ?? 'MFLY-UMR-2026-0013',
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

Future<void> _scrollTo(WidgetTester tester, Finder target) =>
    tester.scrollUntilVisible(target, 200, scrollable: _vertical.first);

void main() {
  // Tables remember their page per state key (KP-025); every test
  // starts from a fresh memory.
  setUp(resetTableMemory);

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
}
