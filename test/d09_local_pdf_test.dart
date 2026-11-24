/// D-09 tests — local Dart PDF rendering for the web admin's quotation
/// flow (owner decision 2026-11-10: remove the server render, use local
/// rendering). No network, no Firestore, no token anywhere: the fake
/// transport answers with canned job results and records every action.
///
/// Covers the brief's four cases:
/// (a) a saved quotation renders locally to a valid PDF — `%PDF`
///     header AND byte length above the script's 12,000-byte sanity
///     threshold (`MFLY_STOREPDF_MIN_BYTES`), both themes;
/// (b) the save flow completes with ZERO server-render calls — the
///     fake records every gateway action and the test asserts no
///     `premiumPdf` / `quotationPdf` ever appears;
/// (c) store wiring — the adapter sends pdfBase64 + fileName to
///     `quotationPdfStore` and attaches the returned pdfUrl/driveFileId;
/// (d) render/store failure → the save stands with pdfError set.
///
/// Plus: the draft→document build (real vs sample banner gating,
/// journey lines, pricing) and the `savePdfToDrive` export path.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf.dart';
import 'package:mavensfly/features/admin/quotation/document/document_samples.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';

/// Canned gateway answers, keyed by action. Records every call, in
/// order — the tests assert the chain (and what never appears in it).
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

/// A priced, dated draft: 1 hotel line (SAR 100 × 1 room × 5 nights =
/// SAR 500) + 1 visa line (SAR 100 × 2 = SAR 200) + 1 transport line
/// (SAR 250) → gross SAR 950, net PKR 73,150 at ROE 77.
QuotationDraft _d09Draft({DocumentTheme theme = DocumentTheme.premium}) =>
    QuotationDraft(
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
      transport: const [
        TransportLine(
          service: 'Airport Transfer',
          route: 'Jeddah Airport - Makkah',
          qty: 1,
          rate: 250,
          currency: 'SAR',
        ),
      ],
      services: const [],
      payments: const [],
      roe: 77,
      discountType: DiscountType.none,
      discountValue: 0,
      theme: theme,
      language: DocumentLanguage.english,
      preparedBy: 'Test Admin',
    );

/// A fuller, realistic draft for the byte-size tests: 2 hotels, 2 visa
/// lines, 2 transport lines, 1 service line, 2 payments, real terms.
/// Gross SAR 3,160 → net PKR 243,320 at ROE 77.
QuotationDraft _fullDraft({DocumentTheme theme = DocumentTheme.premium}) =>
    QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2c,
      header: QuotationHeader(
        customer: 'Test Customer',
        contact: '0300-0000000',
        adults: 2,
        children: 1,
        takeOff: DateTime(2026, 12, 1),
        returnDate: DateTime(2026, 12, 15),
        preparedBy: 'Test Admin',
      ),
      hotels: [
        HotelLine(
          city: 'Makkah',
          hotel: 'Test Hotel Makkah',
          rooms: 1,
          pax: 2,
          rateSar: 100,
          checkIn: DateTime(2026, 12, 1),
          checkOut: DateTime(2026, 12, 6),
        ),
        HotelLine(
          city: 'Madinah',
          hotel: 'Test Hotel Madinah',
          rooms: 1,
          pax: 3,
          rateSar: 150,
          checkIn: DateTime(2026, 12, 1),
          checkOut: DateTime(2026, 12, 5),
        ),
      ],
      visas: const [
        VisaLine(visaType: 'Umrah Visa', pax: 2, rateSar: 100),
        VisaLine(visaType: 'Umrah Visa', pax: 1, rateSar: 100),
      ],
      transport: const [
        TransportLine(
          service: 'Airport Transfer',
          route: 'Jeddah Airport - Makkah',
          qty: 1,
          rate: 250,
          currency: 'SAR',
        ),
        TransportLine(
          service: 'Intercity Transfer',
          route: 'Madinah - Makkah',
          qty: 1,
          rate: 510,
          currency: 'SAR',
        ),
      ],
      services: const [
        ServiceLine(
          service: 'Outbound Flight',
          route: 'LHE - JED',
          qty: 2,
          rate: 500,
          currency: 'SAR',
        ),
      ],
      payments: [
        QuotationPayment(
          date: DateTime(2026, 11, 10),
          method: 'Bank transfer',
          reference: 'REF-1',
          amountPkr: 50000,
        ),
      ],
      roe: 77,
      discountType: DiscountType.none,
      discountValue: 0,
      theme: theme,
      language: DocumentLanguage.english,
      preparedBy: 'Test Admin',
    );

const _realTerms = [
  'This quotation is valid until the date shown above.',
  'Booking is confirmed only after the advance payment is received.',
  'Hotel rooms are subject to availability at the time of booking.',
  'Flight fares are live and may change until tickets are issued.',
  'Visa approval is at the discretion of the Saudi authorities.',
  'Cancellations follow airline, hotel and embassy policies.',
];

const _realIncluded = [
  'Hotel stay as listed',
  'Umrah visa with permit',
  'Private airport transfers',
  'Return air tickets',
  'Ziyarat in Madinah and Makkah',
];

const _realExcluded = [
  'Personal expenses and shopping',
  'Meals not mentioned in the package',
  'Travel insurance',
  'Anything not listed under included',
];

bool _isPdf(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x25 && // %
    bytes[1] == 0x50 && // P
    bytes[2] == 0x44 && // D
    bytes[3] == 0x46; // F

void main() {
  group('D-09 (a) local render', () {
    test('premium theme renders a valid PDF above 12,000 bytes', () async {
      final doc = buildQuotationDocumentFromDraft(
        _fullDraft(theme: DocumentTheme.premium),
        quotationNo: 'MFLY-UMR-2026-0336',
        terms: _realTerms,
        included: _realIncluded,
        excluded: _realExcluded,
      );
      final bytes = await renderQuotationPdf(doc);
      // Exact sizes, for the D-09 report. Test env = the live env here:
      // the brand PDF fonts are NOT bundled (no assets/pdf in the tree
      // or the mirror's pubspec), so both render with the pdf package's
      // built-in fallback fonts — the sizes below are the live sizes,
      // not a test-only artefact. See D-09-O2 in the D-09 report.
      // ignore: avoid_print
      print('D-09 premium bytes: ${bytes.length}');
      expect(_isPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(12000));
    });

    test('simple theme renders a valid PDF above 12,000 bytes', () async {
      final doc = buildQuotationDocumentFromDraft(
        _fullDraft(theme: DocumentTheme.simple),
        quotationNo: 'MFLY-UMR-2026-0336',
        terms: _realTerms,
        included: _realIncluded,
        excluded: _realExcluded,
      );
      final bytes = await renderQuotationPdf(doc);
      // ignore: avoid_print
      print('D-09 simple bytes: ${bytes.length}');
      expect(_isPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(12000));
    });

    test('minimal simple draft renders a valid PDF (size recorded)', () async {
      // D-09-O2 edge: a 3-line simple quotation renders validly but
      // SMALL — measured 11,212 bytes with fallback fonts, below the
      // server's 12,000-byte floor, so it would fail to store until the
      // brand fonts are bundled. The render itself is valid; only the
      // size is short. This test pins the measurement, not the floor.
      final doc = buildQuotationDocumentFromDraft(
        _d09Draft(theme: DocumentTheme.simple),
        quotationNo: 'MFLY-UMR-2026-0336',
      );
      final bytes = await renderQuotationPdf(doc);
      // ignore: avoid_print
      print('D-09 minimal-simple bytes: ${bytes.length}');
      expect(_isPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(0));
    });

    test('themes render distinct documents (parity, not one layout)',
        () async {
      const number = 'MFLY-UMR-2026-0336';
      final premiumBytes = await renderQuotationPdf(
        buildQuotationDocumentFromDraft(_d09Draft(),
            quotationNo: number),
      );
      final simpleBytes = await renderQuotationPdf(
        buildQuotationDocumentFromDraft(
            _d09Draft(theme: DocumentTheme.simple),
            quotationNo: number),
      );
      expect(_isPdf(premiumBytes), isTrue);
      expect(_isPdf(simpleBytes), isTrue);
      expect(premiumBytes, isNot(simpleBytes));
    });
  });

  group('D-09 document build (real vs sample)', () {
    test('a saved number makes the document real (no SAMPLE banner)',
        () {
      final doc = buildQuotationDocumentFromDraft(
        _d09Draft(),
        quotationNo: 'MFLY-UMR-2026-0336',
      );
      expect(doc.isSample, isFalse);
      expect(doc.quotationNo, 'MFLY-UMR-2026-0336');
    });

    test('fromBuilder: empty number is a sample, a number is real', () {
      final draft = _d09Draft();
      final unsaved = QuotationDocument.fromBuilder(
        theme: draft.theme,
        language: draft.language,
        company: const DocumentCompany(),
        type: draft.type,
        header: draft.header,
        pricing: const DocumentPriceSummary(),
        sections: const [],
        terms: const [],
      );
      expect(unsaved.isSample, isTrue);
      final saved = QuotationDocument.fromBuilder(
        theme: draft.theme,
        language: draft.language,
        company: const DocumentCompany(),
        type: draft.type,
        header: draft.header.copyWith(quotationNo: 'MFLY-UMR-2026-0336'),
        pricing: const DocumentPriceSummary(),
        sections: const [],
        terms: const [],
      );
      expect(saved.isSample, isFalse);
    });

    test('the Phase 6 sample documents stay samples', () {
      expect(samplePremiumQuotation().isSample, isTrue);
      expect(sampleSimpleQuotation().isSample, isTrue);
    });

    test('sections, pricing and journey lines come from the draft', () {
      final doc = buildQuotationDocumentFromDraft(
        _d09Draft(),
        quotationNo: 'MFLY-UMR-2026-0336',
      );
      expect(doc.sections.length, 3);
      expect(doc.sections.map((s) => s.title).toList(),
          ['Accommodation', 'Visa', 'Ground Transport']);
      expect(doc.pricing.grossTotalSar, 950);
      expect(doc.pricing.netTotalPkr, 73150);
      expect(doc.journeyTitle, '14 days · 2 travellers');
      expect(doc.journeyRoute, 'Jeddah Airport - Makkah');
      expect(doc.customer, 'Test Customer');
      expect(doc.preparedBy, 'Test Admin');
    });

    test('settings terms flow into the document when supplied', () {
      final doc = buildQuotationDocumentFromDraft(
        _d09Draft(),
        quotationNo: 'MFLY-UMR-2026-0336',
        terms: const ['Term one.', 'Term two.'],
        included: const ['Stay included.'],
      );
      expect(doc.terms, ['Term one.', 'Term two.']);
      expect(doc.included, ['Stay included.']);
      expect(doc.excluded, isEmpty);
    });
  });

  group('D-09 (b) save flow: zero server renders', () {
    test('save calls exactly quotationSave then quotationPdfStore',
        () async {
      final transport = _FakeTransport({
        'quotationSave': (_) => {'quotationNo': 'MFLY-UMR-2026-0336'},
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
      final result = await adapter.saveQuotation(_d09Draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      final actions = transport.calls.map((c) => c.$1).toList();
      expect(actions, ['quotationSave', 'quotationPdfStore']);
      expect(actions.contains('premiumPdf'), isFalse);
      expect(actions.contains('quotationPdf'), isFalse);
    });
  });

  group('D-09 (c) store wiring', () {
    test('quotationPdfStore gets pdfBase64 + fileName; links attach',
        () async {
      late final Map<String, dynamic> storeParams;
      final transport = _FakeTransport({
        'quotationSave': (_) => {'quotationNo': 'MFLY-UMR-2026-0336'},
        'quotationPdfStore': (params) {
          storeParams = Map<String, dynamic>.from(params);
          return {
            'quotationNo': 'MFLY-UMR-2026-0336',
            'pdfUrl': 'https://drive.google.com/test-pdf',
            'driveFileId': 'test-file-id',
            'theme': 'premium',
          };
        },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      final result = await adapter.saveQuotation(_d09Draft());
      expect(result.pdfUrl, 'https://drive.google.com/test-pdf');
      expect(result.driveFileId, 'test-file-id');
      expect(result.pdfError, isNull);
      expect(storeParams['quotationNo'], 'MFLY-UMR-2026-0336');
      expect(storeParams['theme'], 'premium');
      expect(storeParams['fileName'], 'MFLY-UMR-2026-0336.pdf');
      final b64 = storeParams['pdfBase64'] as String;
      // Plain base64, no data-URI prefix (the script rejects one).
      expect(b64.startsWith('data:'), isFalse);
      final bytes = base64Decode(b64);
      expect(_isPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(12000));
    });

    test('simple theme stores with theme simple', () async {
      late final Map<String, dynamic> storeParams;
      final transport = _FakeTransport({
        'quotationSave': (_) => {'quotationNo': 'MFLY-UMR-2026-0336'},
        'quotationPdfStore': (params) {
          storeParams = Map<String, dynamic>.from(params);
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
      final result =
          await adapter.saveQuotation(_d09Draft(theme: DocumentTheme.simple));
      expect(result.pdfUrl, 'https://drive.google.com/test-pdf');
      expect(storeParams['theme'], 'simple');
    });
  });

  group('D-09 (d) render/store failure: save stands, pdfError set', () {
    test('render failure → save stands with pdfError, no store call',
        () async {
      final transport = _FakeTransport({
        'quotationSave': (_) => {'quotationNo': 'MFLY-UMR-2026-0336'},
        'quotationPdfStore': (_) => {
              'quotationNo': 'MFLY-UMR-2026-0336',
              'pdfUrl': 'https://drive.google.com/test-pdf',
            },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
        pdfRenderer: (_) async =>
            throw Exception('simulated render failure'),
      );
      final result = await adapter.saveQuotation(_d09Draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfUrl, isNull);
      expect(result.pdfError, isNotNull);
      expect(result.pdfError, contains('could not be rendered'));
      expect(
          transport.calls.map((c) => c.$1).toList(), ['quotationSave']);
    });

    test('store failure → save stands with pdfError', () async {
      final transport = _FakeTransport({
        'quotationSave': (_) => {'quotationNo': 'MFLY-UMR-2026-0336'},
        'quotationPdfStore': (_) {
          throw const QuotationAdapterException(
            'The PDF may already be stored but the reply was lost — '
            'check the Drive PDF folder before tapping Save PDF to Drive '
            'again.',
            code: 'pdf_store_failed',
          );
        },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      final result = await adapter.saveQuotation(_d09Draft());
      expect(result.quotationNo, 'MFLY-UMR-2026-0336');
      expect(result.pdfUrl, isNull);
      expect(result.pdfError, contains('already be stored'));
    });
  });

  group('D-09 savePdfToDrive', () {
    test('renders from the draft and stores (no quotationPdf call)',
        () async {
      final transport = _FakeTransport({
        'quotationPdfStore': (params) {
          expect(params['fileName'], 'MFLY-UMR-2026-0336.pdf');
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
        theme: DocumentTheme.premium,
        draft: _d09Draft(),
      );
      expect(result.pdfUrl, 'https://drive.google.com/test-pdf');
      expect(result.driveFileId, 'test-file-id');
      expect(transport.calls.map((c) => c.$1).toList(),
          ['quotationPdfStore']);
    });

    test('store failure surfaces as the export error (code kept)',
        () async {
      final transport = _FakeTransport({
        'quotationPdfStore': (_) {
          throw const QuotationAdapterException(
            'The PDF data is not valid — render again and tap Save PDF '
            'to Drive.',
            code: 'invalid_pdf',
          );
        },
      });
      final adapter = LiveQuotationAdapter(
        transport: transport,
        docSettingsLoader: () async => null,
      );
      await expectLater(
        adapter.savePdfToDrive(
          quotationNo: 'MFLY-UMR-2026-0336',
          theme: DocumentTheme.premium,
          draft: _d09Draft(),
        ),
        throwsA(isA<QuotationAdapterException>().having(
            (e) => e.code, 'code', 'invalid_pdf')),
      );
    });
  });
}
