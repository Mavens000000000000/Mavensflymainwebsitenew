/// Phase 1 adapter tests — the quotation service against a FAKE
/// transport. No network, no Firestore, no token anywhere (the fake
/// answers with canned job results; the only token-shaped string in
/// this file is the placeholder, never a real value).
///
/// Covers the brief's five cases:
/// 1. save success (next → upsert, then a LOCAL render + store, one
///    number, one call chain — D-09, no server render);
/// 2. upsert failure after next (honest error + same-number retry);
/// 3. voucher refusal (reason verbatim, no number);
/// 4. status → booking (confirmed status returns a booking number);
/// 5. masters fetch failure (plain-words error, no invented rows).
/// Plus: draft JSON shape, save success with a failed PDF render
/// (warning, not failure), local amount-carrying voucher refusal,
/// list mapping incl. skipped unparseable rows, and the exception
/// job-document mapping.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';

/// Canned gateway answers, keyed by action. A handler may throw a
/// [QuotationAdapterException] to simulate a failed job.
class FakeQuotationTransport implements QuotationTransport {
  FakeQuotationTransport(this._answers);

  final Map<String, Map<String, dynamic> Function(Map<String, dynamic>)>
      _answers;

  /// Every (action, params) call, in order — the test asserts the chain.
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

class FakeListSource implements QuotationListSource {
  FakeListSource(this.rows);

  final List<Map<String, dynamic>> rows;

  @override
  Future<List<Map<String, dynamic>>> fetchRows() async => rows;
}

QuotationDraft _draft() => QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      header: const QuotationHeader(
        customer: 'Test Customer',
        contact: '0300-0000000',
        adults: 2,
        takeOff: null,
        returnDate: null,
        preparedBy: 'Test Admin',
      ),
      hotels: const [
        HotelLine(
            city: 'Makkah',
            hotel: 'Test Hotel',
            rooms: 1,
            pax: 2,
            rateSar: 100),
      ],
      visas: const [],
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

void main() {
  group('QuotationDraft.toJson', () {
    test('produces exactly the contract §3 shape, nothing invented', () {
      final json = _draft().toJson();
      expect(json['typeCode'], 'UMR');
      expect(json['clientType'], 'B2C');
      final customer = json['customer'] as Map<String, dynamic>;
      expect(customer['name'], 'Test Customer');
      expect(customer['contact'], '0300-0000000');
      expect(customer['whatsapp'], '');
      final trip = json['trip'] as Map<String, dynamic>;
      expect(trip['adults'], 2);
      expect(trip['takeOff'], '');
      expect(trip['preparedBy'], 'Test Admin');
      final lines = json['lines'] as Map<String, dynamic>;
      final hotels = lines['hotels'] as List;
      expect(hotels.length, 1);
      expect((hotels.first as Map)['hotel'], 'Test Hotel');
      expect((hotels.first as Map)['rateSar'], 100);
      expect((hotels.first as Map)['checkIn'], '');
      final pricing = json['pricing'] as Map<String, dynamic>;
      expect(pricing['roe'], 77);
      expect(pricing['discountType'], 'None');
      expect(json['status'], 'Draft');
      expect((json['payments'] as List).isEmpty, isTrue);
    });
  });

  group('saveQuotation', () {
    test('success: quotationSave, then a LOCAL render + quotationPdfStore',
        () async {
      final transport = FakeQuotationTransport({
        'quotationSave': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'snapshotId': 'snap-1',
            },
        'quotationPdfStore': (params) {
          expect(params['quotationNo'], 'MFLY-UMR-2026-0336');
          expect(params['theme'], 'premium');
          expect(params['fileName'], 'MFLY-UMR-2026-0336.pdf');
          expect((params['pdfBase64'] as String).startsWith('JVBERi'),
              isTrue);
          return {
            'quotationNo': 'MFLY-UMR-2026-0336',
            'pdfUrl': 'https://drive.google.com/test-pdf',
            'driveFileId': 'test-file-id',
          };
        },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      final result = await adapter.saveQuotation(_draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfUrl, 'https://drive.google.com/test-pdf');
      expect(result.driveFileId, 'test-file-id');
      expect(result.snapshotId, 'snap-1');
      expect(result.pdfError, isNull);
      // D-09: exactly two gateway calls, and the server NEVER renders.
      expect(transport.calls.map((c) => c.$1).toList(),
          ['quotationSave', 'quotationPdfStore']);
      final saveParams = transport.calls.first.$2;
      expect(saveParams['theme'], 'premium');
      expect(saveParams.containsKey('quotationNo'), isFalse);
      final quotation = saveParams['quotation'] as Map<String, dynamic>;
      expect(quotation['typeCode'], 'UMR');
    });

    test('upsert failure after next: honest error carries the number, '
        'retry reuses the SAME number', () async {
      const issued = 'MFLY-UMR-2026-0336';
      var attempts = 0;
      final transport = FakeQuotationTransport({
        'quotationSave': (params) {
          attempts++;
          if (attempts == 1) {
            // The server's upsert_failed: number issued, save failed.
            throw QuotationAdapterException(
              'Number $issued was issued but the save failed — the number '
              'is reserved, tap Retry save to try again with the SAME number.',
              code: 'upsert_failed',
              issuedNumber: issued,
            );
          }
          // Retry: the adapter must pass the SAME number back.
          expect(params['quotationNo'], issued);
          return {
            'quotationNo': issued,
          };
        },
        // D-09: the retry's landed save renders locally + stores.
        'quotationPdfStore': (_) => {
              'quotationNo': issued,
              'pdfUrl': 'https://drive.google.com/test-pdf',
            },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      late final QuotationAdapterException failure;
      try {
        await adapter.saveQuotation(_draft());
        fail('save should have thrown');
      } on QuotationAdapterException catch (e) {
        failure = e;
      }
      expect(failure.code, 'upsert_failed');
      expect(failure.issuedNumber, issued);
      expect(failure.message, contains(issued));
      expect(failure.message, contains('SAME number'));

      final retry = await adapter.saveQuotation(_draft(),
          retryQuotationNo: failure.issuedNumber);
      expect(retry.quotationNo, issued);
      expect(attempts, 2);
      // The retry carried the issued number; no second number was minted.
      expect(transport.calls[1].$2['quotationNo'], issued);
    });

    test('D-09: a stale server pdfError is superseded by the local render',
        () async {
      // An old server deploy still returns pdfError with the save.
      // The new server never renders, so saveQuotation ignores the
      // stale fields and renders + stores locally instead.
      final transport = FakeQuotationTransport({
        'quotationSave': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'pdfError': 'PDF renderer returned HTTP 500',
            },
        'quotationPdfStore': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'pdfUrl': 'https://drive.google.com/test-pdf',
              'driveFileId': 'test-file-id',
            },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      final result = await adapter.saveQuotation(_draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfUrl, 'https://drive.google.com/test-pdf');
      expect(result.pdfError, isNull);
    });

    test('saveQuotationJson passes a server pdfError through (old deploy)',
        () async {
      final transport = FakeQuotationTransport({
        'quotationSave': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'pdfError': 'PDF renderer returned HTTP 500',
            },
      });
      final adapter = LiveQuotationAdapter(transport: transport);
      final result =
          await adapter.saveQuotationJson(_draft().toJson());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfUrl, isNull);
      expect(result.pdfError, 'PDF renderer returned HTTP 500');
    });

    test('success without a number is a failure, never a displayable save',
        () async {
      final transport = FakeQuotationTransport({
        'quotationSave': (_) => {'pdfUrl': 'https://drive.google.com/x'},
      });
      final adapter = LiveQuotationAdapter(transport: transport);
      await expectLater(
        adapter.saveQuotation(_draft()),
        throwsA(isA<QuotationAdapterException>().having(
            (e) => e.code, 'code', 'number_not_issued')),
      );
    });
  });

  group('issueVoucher', () {
    test('refusal surfaces the reason verbatim and no number', () async {
      final transport = FakeQuotationTransport({
        'quotationVoucher': (_) {
          throw const QuotationAdapterException(
            'Voucher refused — financial wording found in "Total".',
            code: 'voucher_refused',
          );
        },
      });
      final adapter = LiveQuotationAdapter(transport: transport);
      await expectLater(
        adapter.issueVoucher(
            quotationNo: 'MFLY-UMR-2026-0336',
            scope: VoucherScope.full,
            carriesAmounts: false),
        throwsA(isA<QuotationAdapterException>()
            .having((e) => e.code, 'code', 'voucher_refused')
            .having((e) => e.message, 'message',
                'Voucher refused — financial wording found in "Total".')),
      );
      expect(transport.calls.length, 1);
      expect(transport.calls.first.$2['scope'], 'FULL');
    });

    test('amount-carrying view-model refuses BEFORE any call', () async {
      final transport = FakeQuotationTransport({
        'quotationVoucher': (_) => {'voucherNo': 'MFLY-VCH-2026-0001'},
      });
      final adapter = LiveQuotationAdapter(transport: transport);
      await expectLater(
        adapter.issueVoucher(
            quotationNo: 'MFLY-UMR-2026-0336',
            scope: VoucherScope.hotel,
            carriesAmounts: true),
        throwsA(isA<QuotationAdapterException>().having(
            (e) => e.code, 'code', 'voucher_amount_local')),
      );
      expect(transport.calls.isEmpty, isTrue);
    });

    test('success returns the real MFLY-VCH- number', () async {
      final transport = FakeQuotationTransport({
        'quotationVoucher': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'voucherNo': 'MFLY-VCH-2026-0016',
              'scope': 'FULL',
            },
      });
      final adapter = LiveQuotationAdapter(transport: transport);
      final result = await adapter.issueVoucher(
          quotationNo: 'MFLY-UMR-2026-0336',
          scope: VoucherScope.full,
          carriesAmounts: false);
      expect(result.voucherNo, 'MFLY-VCH-2026-0016');
      expect(result.scope, VoucherScope.full);
    });
  });

  group('changeStatus', () {
    test('confirmed status returns the booking number', () async {
      final transport = FakeQuotationTransport({
        'quotationStatus': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'status': 'Confirmed',
              'bookingNo': 'MFLY-BKG-2026-0042',
            },
      });
      final adapter = LiveQuotationAdapter(transport: transport);
      final result = await adapter.changeStatus(
          quotationNo: 'MFLY-UMR-2026-0336',
          status: QuotationStatus.confirmed);
      expect(result.bookingNo, 'MFLY-BKG-2026-0042');
      expect(result.status, QuotationStatus.confirmed);
      expect(transport.calls.first.$2['status'], 'Confirmed');
    });
  });

  group('listBookings', () {
    test('maps rows; rows without dates are skipped, never invented',
        () async {
      final transport = FakeQuotationTransport({
        'quotationBookings': (_) => {
              'bookings': [
                {
                  'number': 'MFLY-BKG-2026-0042',
                  'quotationNo': 'MFLY-UMR-2026-0336',
                  'customer': 'Test Customer',
                  'type': 'UMR',
                  'clientType': 'B2C',
                  'totalPax': 2,
                  'takeOff': '2027-01-16',
                  'returnDate': '2027-01-23',
                  'status': 'Confirmed',
                },
                {
                  // No dates: must be skipped, not defaulted.
                  'number': 'MFLY-BKG-2026-0043',
                  'quotationNo': 'MFLY-UMR-2026-0337',
                  'customer': 'No Dates',
                  'type': 'UMR',
                  'clientType': 'B2C',
                  'totalPax': 1,
                  'status': 'Confirmed',
                },
              ],
            },
      });
      final adapter = LiveQuotationAdapter(transport: transport);
      final bookings = await adapter.listBookings();
      expect(bookings.length, 1);
      expect(bookings.first.number, 'MFLY-BKG-2026-0042');
      expect(bookings.first.takeOff, DateTime(2027, 1, 16));
      expect(adapter.lastBookingsSkipped, 1);
    });
  });

  group('listQuotations', () {
    test('maps mirror rows; unparseable rows are skipped and counted',
        () async {
      final adapter = LiveQuotationAdapter(
        listSource: FakeListSource([
          {
            'number': 'MFLY-UMR-2026-0336',
            'date': '2026-11-10',
            'customer': 'Test Customer',
            'type': 'UMR',
            'clientType': 'B2C',
            'totalPax': 2,
            'netTotalPkr': 500000,
            'status': 'Draft',
            'preparedBy': 'Test Admin',
          },
          {
            // Unknown type code: skipped, never defaulted.
            'number': 'MFLY-XXX-2026-0001',
            'date': '2026-11-10',
            'customer': 'Bad Row',
            'type': 'XXX',
            'clientType': 'B2C',
            'totalPax': 1,
            'netTotalPkr': 0,
            'status': 'Draft',
            'preparedBy': 'Test Admin',
          },
        ]),
      );
      final rows = await adapter.listQuotations();
      expect(rows.length, 1);
      expect(rows.first.number, 'MFLY-UMR-2026-0336');
      expect(rows.first.netTotalPkr, 500000);
      expect(adapter.lastListSkipped, 1);
    });
  });

  group('getMasters', () {
    test('mock source is labelled and returns sample rows at rate 0',
        () async {
      final adapter = LiveQuotationAdapter();
      expect(adapter.mastersIsMock, isTrue);
      final rows = await adapter.getMasters(MasterKind.hotel);
      expect(rows.isNotEmpty, isTrue);
      expect(rows.first.name, contains('SAMPLE'));
      expect(rows.first.rateB2CAdult, 0);
    });

    test('masters fetch failure throws plain-words, no invented rows',
        () async {
      final transport = FakeQuotationTransport({
        'quotationMasters': (_) {
          throw const QuotationAdapterException(
            'Masters need the approved script update — showing the local '
            'copy for now.',
            code: 'masters_deploy_gated',
          );
        },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        mastersSource: LiveQuotationMastersSource(transport),
      );
      expect(adapter.mastersIsMock, isFalse);
      await expectLater(
        adapter.getMasters(MasterKind.hotel),
        throwsA(isA<QuotationAdapterException>().having(
            (e) => e.code, 'code', 'masters_deploy_gated')),
      );
    });
  });

  group('savePdfToDrive', () {
    test('renders locally and stores via quotationPdfStore', () async {
      final transport = FakeQuotationTransport({
        'quotationPdfStore': (params) {
          expect(params['quotationNo'], 'MFLY-UMR-2026-0336');
          expect(params['theme'], 'simple');
          expect(params['fileName'], 'MFLY-UMR-2026-0336.pdf');
          expect(
              (params['pdfBase64'] as String).startsWith('JVBERi'), isTrue);
          return {
            'quotationNo': 'MFLY-UMR-2026-0336',
            'pdfUrl': 'https://drive.google.com/test-pdf',
            'driveFileId': 'test-file-id',
          };
        },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      final result = await adapter.savePdfToDrive(
        quotationNo: 'MFLY-UMR-2026-0336',
        theme: DocumentTheme.simple,
        draft: _draft(),
      );
      expect(result.pdfUrl, 'https://drive.google.com/test-pdf');
      expect(result.driveFileId, 'test-file-id');
      expect(transport.calls.length, 1);
      expect(transport.calls.first.$1, 'quotationPdfStore');
    });
  });

  group('QuotationAdapterException.fromJob', () {
    test('recovers code + issuedNumber from the job document', () {
      const issued = 'MFLY-UMR-2026-0336';
      final e = QuotationAdapterException.fromJob({
        'error': 'Number $issued was issued but the save failed.',
        'code': 'upsert_failed',
        'issuedNumber': issued,
      }, 'fallback');
      expect(e.code, 'upsert_failed');
      expect(e.issuedNumber, issued);
      expect(e.message, contains(issued));
    });
  });

  group('UnconnectedQuotationAdapter', () {
    test('every call throws plain-words, nothing claimed', () async {
      const adapter = UnconnectedQuotationAdapter();
      await expectLater(
        adapter.saveQuotation(_draft()),
        throwsA(isA<QuotationAdapterException>()));
      await expectLater(
        adapter.listQuotations(),
        throwsA(isA<QuotationAdapterException>()));
    });
  });
}
