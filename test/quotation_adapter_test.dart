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

import 'dart:typed_data';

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

/// Fallback list source that counts its reads, so the gateway-list
/// tests can prove the fallback ran (or did not).
class CountingListSource implements QuotationListSource {
  CountingListSource(this.rows);

  final List<Map<String, dynamic>> rows;
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchRows() async {
    calls++;
    return rows;
  }
}

class FakeDocSource implements QuotationDocSource {
  FakeDocSource(this.docs);

  final Map<String, Map<String, dynamic>> docs;

  @override
  Future<Map<String, dynamic>?> fetchDoc(String number) async =>
      docs[number];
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

  group('QuotationDraft.toJson totals (Batch 3)', () {
    // Priced fixture (TEST values only — never real rates):
    //   hotel: 100 SAR × 2 rooms × 3 nights + 1 extra bed × 10 × 3 = 630
    //   visa: 50 × 2 pax = 100
    //   transport SAR: 200 × 1 = 200; transport PKR: 7700 ÷ 77 = 100
    //   service: 30 × 2 = 60
    //   gross = 1090 SAR = 83,930 PKR at ROE 77.
    QuotationDraft priced({
      DiscountType discountType = DiscountType.percentage,
      double? discountValue = 10,
    }) =>
        QuotationDraft(
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2c,
          header: const QuotationHeader(
            customer: 'Test Customer',
            adults: 2,
            preparedBy: 'Test Admin',
          ),
          hotels: [
            HotelLine(
              city: 'Makkah',
              hotel: 'TEST Hotel',
              rooms: 2,
              pax: 3,
              checkIn: DateTime(2026, 12, 1),
              checkOut: DateTime(2026, 12, 4),
              rateSar: 100,
              basis: RateBasis.perRoom,
              extraBeds: 1,
              extraBedRatePerNightSar: 10,
            ),
          ],
          visas: const [
            VisaLine(
                visaType: 'Umrah',
                duration: '30 days',
                category: 'Adult',
                pax: 2,
                rateSar: 50),
          ],
          transport: const [
            TransportLine(
                service: 'Transfer', route: 'JED-MAK', qty: 1, rate: 200),
            TransportLine(
                service: 'Transfer',
                route: 'MAK-MED',
                qty: 1,
                rate: 7700,
                currency: 'PKR'),
          ],
          services: const [
            ServiceLine(service: 'Ziyarat', qty: 2, rate: 30),
          ],
          payments: const [],
          roe: 77,
          discountType: discountType,
          discountValue: discountValue,
          theme: DocumentTheme.premium,
          language: DocumentLanguage.english,
          preparedBy: 'Test Admin',
        );

    test('sends the four computed totals (same grammar as the PDF)', () {
      final pricing =
          priced().toJson()['pricing'] as Map<String, dynamic>;
      expect(pricing['grossTotalSar'], closeTo(1090, 0.001));
      expect(pricing['grossTotalPkr'], closeTo(83930, 0.001));
      // 10% discount: net = 83,930 × 0.9 = 75,537 PKR = 981 SAR.
      expect(pricing['netTotalPkr'], closeTo(75537, 0.001));
      expect(pricing['netTotalSar'], closeTo(981, 0.001));
    });

    test('roundToTotal: net is the stated target total', () {
      final pricing = priced(
        discountType: DiscountType.roundToTotal,
        discountValue: 80000,
      ).toJson()['pricing'] as Map<String, dynamic>;
      expect(pricing['grossTotalPkr'], closeTo(83930, 0.001));
      expect(pricing['netTotalPkr'], closeTo(80000, 0.001));
    });

    test('D1: blank discount value travels as null + discBlank, '
        'net == gross (never NET 0)', () {
      final pricing = priced(
        discountType: DiscountType.roundToTotal,
        discountValue: null,
      ).toJson()['pricing'] as Map<String, dynamic>;
      expect(pricing['discountValue'], isNull);
      expect(pricing['discBlank'], isTrue);
      expect(pricing['netTotalPkr'], pricing['grossTotalPkr']);
      expect(pricing['netTotalPkr'], greaterThan(0));
    });

    test('D1: a typed value sends discBlank false', () {
      final pricing = priced().toJson()['pricing'] as Map<String, dynamic>;
      expect(pricing['discountValue'], 10);
      expect(pricing['discBlank'], isFalse);
    });

    test('D7: stored totals are rounded (PKR 0dp, SAR 2dp)', () {
      // Fractional fixture (TEST values only): one visa line at
      // 10.125 SAR × 1 pax, ROE 77 → gross SAR 10.125 (→ 10.13 at
      // 2dp), gross PKR 779.625 (→ 780 at 0dp). 10.125 and 779.625
      // are exact in binary, so the rounding is unambiguous.
      final draft = QuotationDraft(
        type: QuotationType.umrahFullPackage,
        clientType: QuotationClientType.b2c,
        header: const QuotationHeader(
          customer: 'Test Customer',
          adults: 1,
          preparedBy: 'Test Admin',
        ),
        hotels: const [],
        visas: const [
          VisaLine(visaType: 'Umrah', category: 'Adult', pax: 1,
              rateSar: 10.125),
        ],
        transport: const [],
        services: const [],
        payments: const [],
        roe: 77,
        discountType: DiscountType.none,
        discountValue: null,
        theme: DocumentTheme.premium,
        language: DocumentLanguage.english,
        preparedBy: 'Test Admin',
      );
      final pricing = draft.toJson()['pricing'] as Map<String, dynamic>;
      expect(pricing['grossTotalSar'], 10.13);
      expect(pricing['grossTotalPkr'], 780);
      expect(pricing['netTotalSar'], 10.13);
      expect(pricing['netTotalPkr'], 780);
    });

    test('unpriced draft sends honest zero totals (keys present)', () {
      final pricing =
          _draft().toJson()['pricing'] as Map<String, dynamic>;
      // _draft's hotel has no dates → 0 nights → 0 total.
      expect(pricing['grossTotalSar'], 0);
      expect(pricing['grossTotalPkr'], 0);
      expect(pricing['netTotalSar'], 0);
      expect(pricing['netTotalPkr'], 0);
    });
  });

  group('QuotationDraft.fromJson round-trip (reopen hydration)', () {
    // The Step E follow-up: reopening a saved quotation must rebuild
    // the SAME draft — fields, lines, pricing inputs, payments — so
    // totals and any re-rendered PDF carry the real numbers.
    QuotationDraft rich() => QuotationDraft(
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2b,
          header: QuotationHeader(
            customer: 'Round Trip Customer',
            contact: '0300-2222222',
            whatsapp: '0324-3333333',
            email: 'rt@example.com',
            nationality: 'Pakistani',
            city: 'Lahore',
            adults: 2,
            children: 1,
            infants: 1,
            takeOff: DateTime(2026, 12, 1),
            returnDate: DateTime(2026, 12, 15),
            preparedBy: 'Test Admin',
          ),
          hotels: [
            HotelLine(
              city: 'Makkah',
              hotel: 'TEST Hotel',
              stars: '5',
              metersFromHaram: '300',
              roomType: 'Quad',
              rooms: 1,
              pax: 4,
              checkIn: DateTime(2026, 12, 1),
              checkOut: DateTime(2026, 12, 8),
              rateSar: 250,
              basis: RateBasis.perRoom,
              extraBeds: 1,
              extraBedRatePerNightSar: 40,
            ),
          ],
          visas: const [
            VisaLine(
                visaType: 'Umrah Visa',
                duration: '90 days',
                category: 'Adult',
                pax: 2,
                rateSar: 500),
            VisaLine(
                visaType: 'Umrah Visa',
                duration: '90 days',
                category: 'Child',
                pax: 1,
                rateSar: 450),
          ],
          transport: [
            TransportLine(
              service: 'Airport transfer',
              route: 'JED-MAK',
              vehicle: 'GMC',
              date: DateTime(2026, 12, 1),
              basis: RateBasis.perVehicle,
              qty: 1,
              rate: 350,
              currency: 'SAR',
              category: 'Transport',
            ),
          ],
          services: [
            ServiceLine(
              service: 'Ziyarat Makkah',
              route: 'Makkah',
              details: 'Half day',
              travelClass: 'Economy',
              type: 'Tour',
              date: DateTime(2026, 12, 3),
              basis: RateBasis.perPerson,
              qty: 4,
              rate: 60,
              currency: 'SAR',
              category: 'Ziyarat',
            ),
          ],
          payments: [
            QuotationPayment(
              date: DateTime(2026, 11, 20),
              method: 'Bank transfer',
              reference: 'REF-1',
              amountPkr: 100000,
              recordedBy: 'Test Admin',
            ),
          ],
          roe: 78.5,
          discountType: DiscountType.percentage,
          discountValue: 10,
          theme: DocumentTheme.simple,
          language: DocumentLanguage.urdu,
          preparedBy: 'Test Admin',
          status: QuotationStatus.sent,
        );

    test('toJson -> fromJson -> toJson is identical (totals included)',
        () {
      final original = rich().toJson();
      final restored = QuotationDraft.fromJson(
        original,
        quotationNo: 'MFLY-UMR-2026-0352',
        theme: DocumentTheme.simple,
        language: DocumentLanguage.urdu,
      );
      expect(restored.toJson(), equals(original));
    });

    test('header, lines and payments survive with values intact', () {
      final restored = QuotationDraft.fromJson(
        rich().toJson(),
        quotationNo: 'MFLY-UMR-2026-0352',
      );
      expect(restored.header.quotationNo, 'MFLY-UMR-2026-0352');
      expect(restored.header.customer, 'Round Trip Customer');
      expect(restored.header.whatsapp, '0324-3333333');
      expect(restored.header.adults, 2);
      expect(restored.header.children, 1);
      expect(restored.header.infants, 1);
      expect(restored.header.takeOff, DateTime(2026, 12, 1));
      expect(restored.header.returnDate, DateTime(2026, 12, 15));
      expect(restored.hotels.single.hotel, 'TEST Hotel');
      expect(restored.hotels.single.nights, 7);
      expect(restored.hotels.single.extraBedRatePerNightSar, 40);
      expect(restored.visas.length, 2);
      expect(restored.visas[1].category, 'Child');
      expect(restored.transport.single.vehicle, 'GMC');
      expect(restored.services.single.details, 'Half day');
      expect(restored.payments.single.reference, 'REF-1');
      expect(restored.payments.single.amountPkr, 100000);
      expect(restored.roe, 78.5);
      expect(restored.discountType, DiscountType.percentage);
      expect(restored.discountValue, 10);
      expect(restored.status, QuotationStatus.sent);
      expect(restored.clientType, QuotationClientType.b2b);
    });

    test('D1: a blank discount value round-trips as blank', () {
      final json = rich().toJson();
      (json['pricing'] as Map<String, dynamic>)['discountValue'] = null;
      (json['pricing'] as Map<String, dynamic>)['discBlank'] = true;
      final restored = QuotationDraft.fromJson(
        json,
        quotationNo: 'MFLY-UMR-2026-0352',
      );
      expect(restored.discountValue, isNull);
    });

    test('D1: a stored typed 0 (older saves) is preserved, not blanked',
        () {
      final json = rich().toJson();
      (json['pricing'] as Map<String, dynamic>)['discountValue'] = 0;
      (json['pricing'] as Map<String, dynamic>)['discBlank'] = false;
      final restored = QuotationDraft.fromJson(
        json,
        quotationNo: 'MFLY-UMR-2026-0352',
      );
      expect(restored.discountValue, 0);
    });

    test('an empty payload parses to safe defaults, never throws', () {
      final restored = QuotationDraft.fromJson(
        const {},
        quotationNo: 'MFLY-UMR-2026-0001',
      );
      expect(restored.type, QuotationType.customOther);
      expect(restored.header.customer, '');
      expect(restored.hotels, isEmpty);
      expect(restored.roe, QuotationPricing.defaultRoe);
      expect(restored.discountType, DiscountType.none);
    });

    test('numeric strings from migration tooling still parse', () {
      final restored = QuotationDraft.fromJson(
        {
          'typeCode': 'UMR',
          'clientType': 'B2C',
          'customer': {'name': 'Stringy'},
          'trip': {'adults': '2'},
          'lines': {
            'visas': [
              {'visaType': 'Umrah', 'pax': '2', 'rateSar': '500.5'},
            ],
          },
          'pricing': {'roe': '77'},
          'status': 'Draft',
        },
        quotationNo: 'MFLY-UMR-2026-0002',
      );
      expect(restored.header.adults, 2);
      expect(restored.visas.single.rateSar, 500.5);
      expect(restored.roe, 77);
    });

    test('migrated blank rooms on a Per Room line reads as 1 room '
        '(sheet priced it as one room; MFLY-UMR-2026-0356)', () {
      final restored = QuotationDraft.fromJson(
        {
          'typeCode': 'UMR',
          'clientType': 'B2B',
          'customer': {'name': 'Gill Travel'},
          'trip': {'adults': 2, 'infants': 1},
          'lines': {
            'hotels': [
              {
                'hotel': 'Badar Al Massa',
                'city': 'Makkah',
                // Migration stored null for the sheet's blank Rooms
                // cell; the sheet's own line total was 290 x 5.
                'rooms': null,
                'pax': 2,
                'checkIn': '2026-12-06',
                'checkOut': '2026-12-11',
                'rateSar': 290,
                'basis': 'Per Room',
              },
            ],
          },
          'pricing': {'roe': 77},
          'status': 'Expired',
        },
        quotationNo: 'MFLY-UMR-2026-0356',
      );
      expect(restored.hotels.single.rooms, 1);
      expect(restored.hotels.single.nights, 5);
    });

    test('an explicitly stored rooms 0 stays 0 (typed in the builder)',
        () {
      final restored = QuotationDraft.fromJson(
        {
          'typeCode': 'UMR',
          'clientType': 'B2C',
          'customer': {'name': 'Zero Rooms'},
          'trip': {'adults': 2},
          'lines': {
            'hotels': [
              {
                'hotel': 'Some Hotel',
                'rooms': 0,
                'pax': 2,
                'rateSar': 100,
                'basis': 'Per Room',
              },
            ],
          },
          'pricing': {'roe': 77},
          'status': 'Draft',
        },
        quotationNo: 'MFLY-UMR-2026-0003',
      );
      expect(restored.hotels.single.rooms, 0);
    });
  });

  group('getQuotation (reopen read)', () {
    Map<String, dynamic> nativeDoc() => {
          'number': 'MFLY-UMR-2026-0352',
          'date': '2026-11-28',
          'customer': 'TEST WALKTHROUGH',
          'type': 'UMR',
          'clientType': 'B2C',
          'totalPax': 2,
          'netTotalPkr': 336105,
          'status': 'Confirmed',
          'preparedBy': 'Test Admin',
          'theme': 'simple',
          'pdfUrl': 'https://drive.example/MFLY-UMR-2026-0352.pdf',
          'driveFileId': 'file-352',
          'quotation': _draft().toJson(),
        };

    test('native doc hydrates a full draft + PDF pointer', () async {
      final adapter = LiveQuotationAdapter(
        docSource: FakeDocSource({'MFLY-UMR-2026-0352': nativeDoc()}),
      );
      final saved = await adapter.getQuotation('MFLY-UMR-2026-0352');
      expect(saved, isNotNull);
      expect(saved!.hasFullRecord, isTrue);
      expect(saved.draft!.header.quotationNo, 'MFLY-UMR-2026-0352');
      expect(saved.draft!.header.customer, 'Test Customer');
      expect(saved.draft!.hotels.single.hotel, 'Test Hotel');
      expect(saved.status, QuotationStatus.confirmed);
      expect(saved.theme, DocumentTheme.simple);
      expect(saved.pdfUrl, 'https://drive.example/MFLY-UMR-2026-0352.pdf');
      expect(saved.driveFileId, 'file-352');
    });

    test('summary-only mirror doc returns draft: null (honest)',
        () async {
      final doc = nativeDoc()..remove('quotation');
      final adapter = LiveQuotationAdapter(
        docSource: FakeDocSource({'MFLY-UMR-2026-0352': doc}),
      );
      final saved = await adapter.getQuotation('MFLY-UMR-2026-0352');
      expect(saved, isNotNull);
      expect(saved!.hasFullRecord, isFalse);
      expect(saved.draft, isNull);
      // The summary + PDF pointer still read back.
      expect(saved.customer, 'TEST WALKTHROUGH');
      expect(saved.pdfUrl, 'https://drive.example/MFLY-UMR-2026-0352.pdf');
    });

    test('missing document reads null', () async {
      final adapter = LiveQuotationAdapter(docSource: FakeDocSource({}));
      expect(await adapter.getQuotation('MFLY-UMR-2026-9999'), isNull);
    });
  });

  group('saveQuotation', () {
    test('success: quotationSave only — no render, no store '
        '(Drive removed 2026-12-05)', () async {
      final transport = FakeQuotationTransport({
        'quotationSave': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'snapshotId': 'snap-1',
            },
        // No quotationPdfStore handler: if the adapter still tried
        // to store, the fake would throw and this test would fail.
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      final result = await adapter.saveQuotation(_draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      // PDFs are download/print only now: a save carries no link.
      expect(result.pdfUrl, isNull);
      expect(result.driveFileId, isNull);
      expect(result.snapshotId, 'snap-1');
      expect(result.pdfError, isNull);
      // Exactly one gateway call: the save itself.
      expect(transport.calls.map((c) => c.$1).toList(), ['quotationSave']);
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

    test('a stale server pdfError is ignored — no render, no store',
        () async {
      // An old server deploy still returns pdfError with the save.
      // Since the 2026-12-05 Drive removal the save neither renders
      // nor stores, so the stale fields are simply ignored.
      final transport = FakeQuotationTransport({
        'quotationSave': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'pdfError': 'PDF renderer returned HTTP 500',
            },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      final result = await adapter.saveQuotation(_draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfUrl, isNull);
      expect(result.pdfError, isNull);
      expect(transport.calls.map((c) => c.$1).toList(), ['quotationSave']);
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

    test('payload fallbacks: totals/pax/customer read from the full '
        'record when summary fields are zero or missing', () async {
      // A doc written before the Batch 3 totals landed (or by a
      // totals-less re-save): summary netTotalPkr/totalPax are 0,
      // but the stored payload carries the real figures.
      final payload = _draft().toJson();
      (payload['pricing'] as Map<String, dynamic>)['netTotalPkr'] = 336105;
      final adapter = LiveQuotationAdapter(
        listSource: FakeListSource([
          {
            'number': 'MFLY-UMR-2026-0352',
            'date': '2026-11-28',
            'customer': '',
            'type': 'UMR',
            'clientType': 'B2C',
            'totalPax': 0,
            'netTotalPkr': 0,
            'status': 'Confirmed',
            'preparedBy': 'Test Admin',
            'pdfUrl': 'https://drive.example/352.pdf',
            'driveFileId': 'file-352',
            'theme': 'simple',
            'quotation': payload,
          },
        ]),
      );
      final rows = await adapter.listQuotations();
      expect(rows.length, 1);
      expect(rows.first.netTotalPkr, 336105);
      expect(rows.first.totalPax, 2);
      expect(rows.first.customer, 'Test Customer');
      expect(rows.first.status, QuotationStatus.confirmed);
      expect(rows.first.pdfUrl, 'https://drive.example/352.pdf');
      expect(rows.first.driveFileId, 'file-352');
      expect(rows.first.theme, DocumentTheme.simple);
    });

    test('summary fields win over the payload when present', () async {
      final payload = _draft().toJson();
      (payload['pricing'] as Map<String, dynamic>)['netTotalPkr'] = 1;
      final adapter = LiveQuotationAdapter(
        listSource: FakeListSource([
          {
            'number': 'MFLY-UMR-2026-0353',
            'date': '2026-11-28',
            'customer': 'Summary Customer',
            'type': 'UMR',
            'clientType': 'B2C',
            'totalPax': 5,
            'netTotalPkr': 999,
            'status': 'Draft',
            'preparedBy': 'Test Admin',
            'quotation': payload,
          },
        ]),
      );
      final rows = await adapter.listQuotations();
      expect(rows.first.netTotalPkr, 999);
      expect(rows.first.totalPax, 5);
      expect(rows.first.customer, 'Summary Customer');
    });
  });

  group('GatewayQuotationListSource (summary projection)', () {
    Map<String, dynamic> summaryRow(String number) => {
          'number': number,
          'date': '2026-11-28',
          'customer': 'Test Customer',
          'type': 'UMR',
          'clientType': 'B2C',
          'totalPax': 2,
          'netTotalPkr': 500000,
          'status': 'Draft',
          'preparedBy': 'Test Admin',
          'theme': 'premium',
          'pdfUrl': '',
          'driveFileId': '',
          'updatedAt': '2026-11-28T10:00:00.000Z',
        };

    test('gateway rows are used; fallback never read', () async {
      final fallback = CountingListSource([summaryRow('FALLBACK')]);
      final source = GatewayQuotationListSource(
        transport: FakeQuotationTransport({
          'quotationList': (_) => {
                'quotations': [summaryRow('MFLY-UMR-2026-0001')],
              },
        }),
        fallback: fallback,
      );
      final rows = await source.fetchRows();
      expect(rows.single['number'], 'MFLY-UMR-2026-0001');
      expect(fallback.calls, 0);
    });

    test('gateway failure falls back to the full read (sheet mode)',
        () async {
      final fallback = CountingListSource([summaryRow('FALLBACK')]);
      final source = GatewayQuotationListSource(
        transport: FakeQuotationTransport({
          'quotationList': (_) {
            throw const QuotationAdapterException(
                'unsupported action: quotationList');
          },
        }),
        fallback: fallback,
      );
      final rows = await source.fetchRows();
      expect(rows.single['number'], 'FALLBACK');
      expect(fallback.calls, 1);
    });

    test('malformed gateway answer falls back, never partial rows',
        () async {
      for (final bad in <Map<String, dynamic>>[
        {'quotations': 'not-a-list'},
        {
          'quotations': ['not-a-map']
        },
        {'wrongKey': []},
      ]) {
        final fallback = CountingListSource([summaryRow('FALLBACK')]);
        final source = GatewayQuotationListSource(
          transport: FakeQuotationTransport({
            'quotationList': (_) => bad,
          }),
          fallback: fallback,
        );
        final rows = await source.fetchRows();
        expect(rows.single['number'], 'FALLBACK', reason: '$bad');
        expect(fallback.calls, 1, reason: '$bad');
      }
    });

    test('legitimately empty gateway answer stays empty', () async {
      final fallback = CountingListSource([summaryRow('FALLBACK')]);
      final source = GatewayQuotationListSource(
        transport: FakeQuotationTransport({
          'quotationList': (_) => {'quotations': <dynamic>[]},
        }),
        fallback: fallback,
      );
      expect(await source.fetchRows(), isEmpty);
      expect(fallback.calls, 0);
    });

    test('summary rows map through listQuotations unchanged', () async {
      final adapter = LiveQuotationAdapter(
        listSource: GatewayQuotationListSource(
          transport: FakeQuotationTransport({
            'quotationList': (_) => {
                  'quotations': [summaryRow('MFLY-UMR-2026-0007')],
                },
          }),
          fallback: CountingListSource(const []),
        ),
      );
      final rows = await adapter.listQuotations();
      expect(rows.single.number, 'MFLY-UMR-2026-0007');
      expect(rows.single.netTotalPkr, 500000);
      expect(rows.single.preparedBy, 'Test Admin');
      expect(adapter.lastListSkipped, 0);
    });
  });

  group('renderSavedQuotationPdf (list-row on-demand render)', () {
    Map<String, dynamic> savedDoc({bool withPayload = true}) => {
          'number': 'MFLY-UMR-2026-0352',
          'customer': 'Test Customer',
          'status': 'Draft',
          'preparedBy': 'Test Admin',
          'theme': 'simple',
          'pdfUrl': '',
          'driveFileId': '',
          if (withPayload) 'quotation': _draft().toJson(),
        };

    test('renders the saved draft in its saved theme', () async {
      QuotationDocument? seen;
      final adapter = LiveQuotationAdapter(
        docSource: FakeDocSource({'MFLY-UMR-2026-0352': savedDoc()}),
      );
      final (bytes, title) = await renderSavedQuotationPdf(
        adapter,
        'MFLY-UMR-2026-0352',
        docSettingsLoader: () async => null,
        pdfRenderer: (doc) async {
          seen = doc;
          return Uint8List.fromList([37, 80, 68, 70]);
        },
      );
      expect(bytes, [37, 80, 68, 70]);
      expect(title, 'MFLY-UMR-2026-0352-Test Customer');
      expect(seen?.quotationNo, 'MFLY-UMR-2026-0352');
      expect(seen?.theme, DocumentTheme.simple);
      expect(seen?.isSample, isFalse);
    });

    test('summary-only record refuses in plain words', () async {
      final adapter = LiveQuotationAdapter(
        docSource:
            FakeDocSource({'MFLY-UMR-2026-0352': savedDoc(withPayload: false)}),
      );
      await expectLater(
        renderSavedQuotationPdf(adapter, 'MFLY-UMR-2026-0352',
            docSettingsLoader: () async => null,
            pdfRenderer: (_) async => Uint8List(0)),
        throwsA(isA<QuotationAdapterException>()
            .having((e) => e.code, 'code', 'summary_only')),
      );
    });

    test('missing quotation refuses in plain words', () async {
      final adapter = LiveQuotationAdapter(docSource: FakeDocSource({}));
      await expectLater(
        renderSavedQuotationPdf(adapter, 'MFLY-UMR-2026-9999',
            docSettingsLoader: () async => null,
            pdfRenderer: (_) async => Uint8List(0)),
        throwsA(isA<QuotationAdapterException>()
            .having((e) => e.code, 'code', 'quotation_not_found')),
      );
    });
  });

  group('getMasters', () {
    test('sheet mode (deploy-gated) serves labelled mock rows', () async {
      // The default source is this exact fallback chain on the
      // gateway transport; the fake stands in for the sheet engine's
      // "unsupported action" answer.
      final transport = FakeQuotationTransport({
        'quotationMasters': (_) {
          throw const QuotationAdapterException(
              'unsupported action: quotationMasters');
        },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        mastersSource: FallbackQuotationMastersSource(
            live: LiveQuotationMastersSource(transport)),
      );
      final rows = await adapter.getMasters(MasterKind.hotel);
      expect(rows.isNotEmpty, isTrue);
      expect(rows.first.name, contains('SAMPLE'));
      expect(rows.first.rateB2CAdult, 0);
      expect(adapter.mastersIsMock, isTrue);
    });

    test('native mode serves real rows, not labelled mock', () async {
      final transport = FakeQuotationTransport({
        'quotationMasters': (_) => {
              'kind': 'hotel',
              'rows': [
                {'name': 'TEST Hotel', 'city': 'Makkah', 'b2cAdult': 100},
              ],
            },
      });
      final source = FallbackQuotationMastersSource(
          live: LiveQuotationMastersSource(transport));
      final adapter = LiveQuotationAdapter(
        transport: transport,
        mastersSource: source,
      );
      final rows = await adapter.getMasters(MasterKind.hotel);
      expect(rows.single.name, 'TEST Hotel');
      expect(rows.single.rateB2CAdult, 100);
      expect(source.isMock, isFalse);
      expect(adapter.mastersIsMock, isFalse);
    });

    test('non-gated failure propagates — never silently mock', () async {
      final transport = FakeQuotationTransport({
        'quotationMasters': (_) {
          throw const QuotationAdapterException('gateway down',
              code: 'quotation_failed');
        },
      });
      final source = FallbackQuotationMastersSource(
          live: LiveQuotationMastersSource(transport));
      await expectLater(
        source.fetch(MasterKind.hotel),
        throwsA(isA<QuotationAdapterException>().having(
            (e) => e.code, 'code', 'quotation_failed')),
      );
    });

    test('transport picker merges transport + ziyarat server kinds',
        () async {
      final transport = FakeQuotationTransport({
        'quotationMasters': (params) {
          switch (params['kind']) {
            case 'transport':
              return {
                'kind': 'transport',
                'rows': [
                  {
                    'name': 'TEST Transfer',
                    'route': 'JED-MAK',
                    'vehicle': 'Bus',
                    'b2cAdult': 200,
                  },
                ],
              };
            case 'ziyarat':
              return {
                'kind': 'ziyarat',
                'rows': [
                  {
                    'name': 'TEST Ziyarat',
                    'route': 'Makkah',
                    'vehicle': 'Van',
                    'b2cAdult': 80,
                  },
                ],
              };
            default:
              return {'kind': params['kind'], 'rows': []};
          }
        },
      });
      final source = LiveQuotationMastersSource(transport);
      final rows = await source.fetch(MasterKind.transport);
      expect(rows.length, 2);
      expect(rows[0].name, 'TEST Transfer');
      expect(rows[1].name, 'TEST Ziyarat');
      expect(rows.every((r) => r.kind == MasterKind.transport), isTrue);
      expect(transport.calls.map((c) => c.$2['kind']).toList(),
          ['transport', 'ziyarat']);
      // Other kinds stay a single 1:1 call.
      await source.fetch(MasterKind.hotel);
      expect(transport.calls.last.$2['kind'], 'hotel');
      expect(transport.calls.length, 3);
    });

    test('masters fetch failure throws plain-words, no invented rows',
        () async {
      final transport = FakeQuotationTransport({
        'quotationMasters': (_) {
          throw const QuotationAdapterException(
            'The saved rates could not be loaded from the console. '
            'Showing the local copy for now.',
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
    test('refuses with pdf_store_disabled (Drive removed 2026-12-05)',
        () async {
      final transport = FakeQuotationTransport({});
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      await expectLater(
        adapter.savePdfToDrive(
          quotationNo: 'MFLY-UMR-2026-0336',
          theme: DocumentTheme.simple,
          draft: _draft(),
        ),
        throwsA(isA<QuotationAdapterException>()
            .having((e) => e.code, 'code', 'pdf_store_disabled')),
      );
      // Nothing reached the gateway: no render, no store call.
      expect(transport.calls, isEmpty);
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
