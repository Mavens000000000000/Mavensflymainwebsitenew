// The Quotations section's data, for the composed frame only.
//
// Inside the real shell, Quotations always gets `LiveQuotationAdapter()`
// (admin_dashboard.dart builds `AdminQuotationModule(viewer: me)`), so
// offline it can only show its error state. The module has a public
// `adapter` constructor parameter (widgets/admin_quotation_button.dart),
// and the composed frame (frame.dart) passes this class through it. No
// seam is added to lib/ (D3-Q3 (a)).
//
// Pattern: `_GoldenFake` in test/phase1_goldens_test.dart, same members.
// Loading is a Completer that is never completed, so the list stays in
// its loading state for the whole shot (the table skeleton appears after
// 200 ms; the camera pumps 1,100 ms). Every write method refuses: the
// camera only ever looks.
import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart'
    show AdminBooking;
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart'
    show QuotationRow;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart'
    show QuotationStatus, VoucherScope;
import 'package:mavensfly/features/admin/quotation/document/document_models.dart'
    show DocumentTheme;
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';

/// What the fake adapter answers with.
enum ShotQuotationMode {
  /// Lists come back empty.
  empty,

  /// Lists never come back (a Completer that is never completed).
  loading,

  /// Lists fail with [ShotQuotationAdapter.error].
  error,

  /// Lists come back with the SAMPLE rows passed in.
  populated,
}

/// `QuotationAdapter` for the composed Quotations frame. Read-only.
class ShotQuotationAdapter implements QuotationAdapter {
  ShotQuotationAdapter({
    required this.mode,
    this.rows = const [],
    this.bookings = const [],
    FirebaseException? error,
  }) : error =
           error ??
           FirebaseException(
             plugin: 'cloud_firestore',
             code: 'unavailable',
             message:
                 'The service is currently unavailable. This is a '
                 'most likely a transient condition and may be corrected '
                 'by retrying with a backoff.',
           );

  final ShotQuotationMode mode;

  /// SAMPLE rows for [ShotQuotationMode.populated] (fixtures.dart).
  final List<QuotationRow> rows;
  final List<AdminBooking> bookings;

  /// The failure the error mode throws: by default Firestore's own
  /// `unavailable`, which is what a dropped connection reports.
  final FirebaseException error;

  final Completer<List<QuotationRow>> _listGate =
      Completer<List<QuotationRow>>();
  final Completer<List<AdminBooking>> _bookingsGate =
      Completer<List<AdminBooking>>();

  @override
  Future<List<QuotationRow>> listQuotations() => switch (mode) {
    ShotQuotationMode.empty => Future.value(const <QuotationRow>[]),
    ShotQuotationMode.loading => _listGate.future,
    ShotQuotationMode.error => Future<List<QuotationRow>>.error(error),
    ShotQuotationMode.populated => Future.value(rows),
  };

  @override
  Future<List<AdminBooking>> listBookings() => switch (mode) {
    ShotQuotationMode.empty => Future.value(const <AdminBooking>[]),
    ShotQuotationMode.loading => _bookingsGate.future,
    ShotQuotationMode.error => Future<List<AdminBooking>>.error(error),
    ShotQuotationMode.populated => Future.value(bookings),
  };

  @override
  Future<SavedQuotation?> getQuotation(String number) async => null;

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async =>
      const <MasterRow>[];

  @override
  Future<QuotationSaveResult> saveQuotation(
    QuotationDraft draft, {
    String? retryQuotationNo,
    void Function(QuotationSaveStage stage)? onStage,
  }) => _refuse('saveQuotation');

  @override
  Future<QuotationSaveResult> saveQuotationJson(
    Map<String, dynamic> quotationJson, {
    DocumentTheme theme = DocumentTheme.premium,
    String? retryQuotationNo,
  }) => _refuse('saveQuotationJson');

  @override
  Future<QuotationPdfResult> savePdfToDrive({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  }) => _refuse('savePdfToDrive');

  @override
  Future<QuotationVoucherResult> issueVoucher({
    required String quotationNo,
    required VoucherScope scope,
    required bool carriesAmounts,
  }) => _refuse('issueVoucher');

  @override
  Future<QuotationStatusResult> changeStatus({
    required String quotationNo,
    required QuotationStatus status,
  }) => _refuse('changeStatus');

  /// True: the masters tab shows its labelled-mock note, as it does in
  /// sheet mode today.
  @override
  bool get mastersIsMock => true;

  @override
  int get lastListSkipped => 0;

  @override
  int get lastBookingsSkipped => 0;

  Future<T> _refuse<T>(String what) => Future<T>.error(
    UnsupportedError(
      'ShotQuotationAdapter.$what: the screenshot camera never writes.',
    ),
  );
}
