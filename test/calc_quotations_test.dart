// Quotation calculations: the audit findings QA-01..QA-14 that live in
// the Dart console, and the review findings QR-1, QR-3, QR-4 and QR-5 on
// their fixes, each pinned by a test that failed on the code before the
// fix. Made-up people and hotels only.
//
// The server side (QA-01/02 invoices and amends, QA-15, QA-16) is in
// tool/rules/calcquotations.test.mjs.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/quotation_link.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf_theme.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';
import 'package:mavensfly/features/admin/service_rate_picker.dart';

class _Fake implements QuotationAdapter {
  _Fake(this.masters, {this.saved});
  final Map<MasterKind, List<MasterRow>> masters;
  final SavedQuotation? saved;
  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async =>
      masters[kind] ?? const [];
  @override
  Future<List<QuotationRow>> listQuotations() async => const [];
  @override
  Future<SavedQuotation?> getQuotation(String number) async => saved;
  @override
  Future<List<AdminBooking>> listBookings() async => const [];
  @override
  Future<QuotationSaveResult> saveQuotation(QuotationDraft draft,
          {String? retryQuotationNo,
          void Function(QuotationSaveStage stage)? onStage}) async =>
      throw UnimplementedError();
  @override
  Future<QuotationSaveResult> saveQuotationJson(Map<String, dynamic> j,
          {DocumentTheme theme = DocumentTheme.premium,
          String? retryQuotationNo}) async =>
      throw UnimplementedError();
  @override
  Future<QuotationPdfResult> savePdfToDrive(
          {required String quotationNo,
          required DocumentTheme theme,
          required QuotationDraft draft,
          void Function(QuotationSaveStage stage)? onStage}) async =>
      throw UnimplementedError();
  @override
  Future<QuotationVoucherResult> issueVoucher(
          {required String quotationNo,
          required VoucherScope scope,
          required bool carriesAmounts}) async =>
      throw UnimplementedError();
  @override
  Future<QuotationStatusResult> changeStatus(
          {required String quotationNo,
          required QuotationStatus status}) async =>
      throw UnimplementedError();
  @override
  bool get mastersIsMock => false;
  @override
  int get lastListSkipped => 0;
  @override
  int get lastBookingsSkipped => 0;
}

/// Serves master rows the way the live gateway does, so a row goes
/// through the real mapping (LiveQuotationMastersSource).
class _Transport implements QuotationTransport {
  _Transport(this.rows);
  final Map<String, List<Map<String, dynamic>>> rows;
  @override
  Future<Map<String, dynamic>> call(
          String action, Map<String, dynamic> params) async =>
      {'rows': rows['${params['kind']}'] ?? const []};
}

Future<List<MasterRow>> _masters(MasterKind kind, String key,
        List<Map<String, dynamic>> rows) =>
    LiveQuotationMastersSource(_Transport({key: rows})).fetch(kind);

QuotationDraft _draft({
  QuotationType type = QuotationType.umrahFullPackage,
  required QuotationHeader header,
  List<HotelLine> hotels = const [],
  List<VisaLine> visas = const [],
  List<TransportLine> transport = const [],
  List<ServiceLine> services = const [],
  double roe = 77,
  DiscountType dt = DiscountType.none,
  double? dv,
}) =>
    QuotationDraft(
        type: type,
        clientType: QuotationClientType.b2c,
        header: header,
        hotels: hotels,
        visas: visas,
        transport: transport,
        services: services,
        payments: const [],
        roe: roe,
        discountType: dt,
        discountValue: dv,
        theme: DocumentTheme.premium,
        language: DocumentLanguage.english,
        preparedBy: 'Imaginary Rep');

final _header = QuotationHeader(
    customer: 'Imaginary Family',
    adults: 2,
    takeOff: DateTime(2027, 4, 10),
    returnDate: DateTime(2027, 4, 15),
    quotationNo: 'MFLY-UMR-2026-8801');

/// The document the saved-quotation path builds (Email, WhatsApp share,
/// list Download all use it).
QuotationDocument _savedDoc(QuotationDraft d) =>
    buildQuotationDocumentFromDraft(d, quotationNo: 'MFLY-UMR-2026-8801');

/// The words of a PDF, or null where pdftotext is not installed.
Future<String?> _pdfWords(QuotationDocument doc, String name) async {
  final bytes = await renderQuotationPdf(doc);
  final f = File('${Directory.systemTemp.path}/calc-quo-$name.pdf')
    ..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-layout', f.path, '-']);
    return r.exitCode == 0
        ? '${r.stdout}'.replaceAll(RegExp(r'[ \t]+'), ' ')
        : null;
  } catch (_) {
    return null;
  } finally {
    f.deleteSync();
  }
}

Future<void> _pumpBuilder(WidgetTester t, QuotationAdapter a, QuotationDraft d,
    {Future<FxStamp> Function(String)? dailyRate}) async {
  t.view.physicalSize = const Size(1600, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: AdminQuotationBuilder(
    viewer: const StaffMember(
        email: 'rep@example.test',
        name: 'Imaginary Rep',
        department: Department.superAdmin),
    header: d.header,
    type: d.type,
    adapter: a,
    initialDraft: d,
    initialStep: 2,
    loadAgents: () async => const [],
    dailyRate: dailyRate ??
        (c) async => FxStamp(currency: c, missing: true, message: 'none'),
  ))));
  await t.pumpAndSettle();
}

/// Opens line [row], types [typed] into its name box and picks [pick].
Future<void> _pick(WidgetTester t, String row, String typed, String pick,
    {required String nameNow}) async {
  await t.tap(find.text(row));
  await t.pumpAndSettle();
  await t.enterText(
      find.widgetWithText(TextFormField, nameNow).first, typed);
  await t.pumpAndSettle();
  await t.tap(find.text(pick).last);
  await t.pumpAndSettle();
}

Set<String> _texts(WidgetTester t) =>
    t.allWidgets.whereType<Text>().map((x) => x.data ?? '').toSet();

/// One saved quotation on the list: its row, and its saved draft.
class _SavedRows extends UnconnectedQuotationAdapter {
  const _SavedRows(this.draft, this.status);
  final QuotationDraft draft;
  final QuotationStatus status;
  static const number = 'MFLY-UMR-2026-8801';
  @override
  Future<List<QuotationRow>> listQuotations() async => [
        QuotationRow(
            number: number,
            date: DateTime(2026, 12, 1),
            customer: 'Imaginary Family',
            type: draft.type,
            clientType: QuotationClientType.b2c,
            totalPax: draft.header.totalPax,
            netTotalPkr: 52440,
            status: status,
            preparedBy: 'Imaginary Rep')
      ];
  @override
  Future<SavedQuotation?> getQuotation(String number) async => SavedQuotation(
      number: number,
      draft: draft,
      status: status,
      customer: 'Imaginary Family',
      preparedBy: 'Imaginary Rep',
      theme: DocumentTheme.premium,
      pdfUrl: '',
      driveFileId: '');
}

/// The quotation's badges: invoiced or not. Nothing else is asked.
class _Link implements QuotationLinkApi {
  _Link({required this.invoiced});
  final bool invoiced;
  @override
  Future<Map<String, QuotationBadges>> badges(List<String> numbers) async => {
        _SavedRows.number: invoiced
            ? const QuotationBadges({
                'quotation': 'Confirmed',
                'invoice': 'Invoiced',
              }, invoiceNumber: 'MF-INV-20261201-0001')
            : const QuotationBadges({
                'quotation': 'Sent',
                'invoice': 'Not invoiced',
              }),
      };
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// The travellers a "per person" figure is shared over for [d].
int _sharedBy(QuotationDraft d) => perPersonTravellers(d.header,
    hotels: d.hotels,
    visas: d.visas,
    transport: d.transport,
    services: d.services);

void main() {
  group('QA-03 a hotel rate in rupees stays in rupees', () {
    testWidgets('picking a PKR hotel rate prices the line in PKR',
        (t) async {
      final d = _draft(type: QuotationType.hotel, header: _header, hotels: [
        HotelLine(
            hotel: 'Imaginary Lodge',
            rooms: 1,
            pax: 2,
            checkIn: DateTime(2027, 4, 10),
            checkOut: DateTime(2027, 4, 12)),
      ]);
      final rows = await _masters(MasterKind.hotel, 'hotel', [
        {
          'name': 'Imaginary Lodge Murree',
          'city': 'Murree',
          'roomType': 'Double',
          'b2cAdult': 15000,
          'currency': 'PKR',
          'basis': 'Per Room',
        },
      ]);
      await _pumpBuilder(t, _Fake({MasterKind.hotel: rows}), d);
      await _pick(t, '1. Imaginary Lodge', 'Imaginary Lodge M',
          'Imaginary Lodge Murree',
          nameNow: 'Imaginary Lodge');
      final texts = _texts(t);
      expect(texts, contains('PKR 30,000'),
          reason: '15,000 x 1 room x 2 nights is Rs 30,000');
      expect(texts.any((s) => s.startsWith('SAR 30,000')), isFalse,
          reason: 'never SAR 30,000 (Rs 2,310,000 at 77)');
    });

    test('a rupee hotel is Rs 30,000 in the totals, the PDF and the invoice',
        () {
      final h = HotelLine(
          hotel: 'Imaginary Lodge Murree',
          currency: 'PKR',
          rooms: 1,
          pax: 2,
          rateSar: 15000,
          checkIn: DateTime(2027, 4, 10),
          checkOut: DateTime(2027, 4, 12));
      final p = liveQuotationPricing(
          hotels: [h],
          visas: const [],
          transport: const [],
          services: const [],
          roe: 77,
          discountType: DiscountType.none,
          discountValue: null);
      expect(p.netTotalPkr.round(), 30000);
      final line = buildQuotationSections(
              hotels: [h],
              visas: const [],
              transport: const [],
              services: const [],
              roe: 77)
          .single
          .lines
          .single;
      expect(line.rateLabel, 'PKR 15,000 @ 77');
      expect(line.detail, contains('PKR 15000 × 1 room × 2 nights = PKR 30000'));
      final inv = quotationToInvoicePrefill(
          _draft(type: QuotationType.hotel, header: _header, hotels: [h]),
          quotationNo: 'MFLY-HTL-2026-8802');
      expect(inv.items.single.unitPkr, 30000);
      expect(inv.currency, 'PKR');
    });

    test('a SAR hotel saves exactly as before; a rupee one carries PKR', () {
      Map<String, dynamic> hotelJson(HotelLine h) =>
          ((_draft(header: _header, hotels: [h]).toJson()['lines']
                  as Map)['hotels'] as List)
              .single as Map<String, dynamic>;
      final sar = hotelJson(const HotelLine(hotel: 'A', rateSar: 450));
      expect(sar.containsKey('currency'), isFalse);
      final pkr =
          hotelJson(const HotelLine(hotel: 'B', rateSar: 9000, currency: 'PKR'));
      expect(pkr['currency'], 'PKR');
      final back = QuotationDraft.fromJson(
          _draft(header: _header, hotels: const [
            HotelLine(hotel: 'B', rateSar: 9000, currency: 'PKR'),
            HotelLine(hotel: 'A', rateSar: 450),
          ]).toJson(),
          quotationNo: 'X');
      expect([for (final h in back.hotels) h.currency], ['PKR', 'SAR']);
    });
  });

  group('QA-04 a rate in dollars or dirhams', () {
    final usd = [
      {
        'name': 'Imaginary Shuttle Baku',
        'route': 'GYD-Hotel',
        'vehicle': 'Van',
        'b2cAdult': 100,
        'currency': 'USD',
      },
    ];
    final d = _draft(
        type: QuotationType.transportZiyarat,
        header: _header,
        transport: const [TransportLine(service: 'Imaginary Shuttle', qty: 1)]);

    testWidgets('is turned into rupees at its Daily ROE', (t) async {
      final rows = await _masters(MasterKind.transport, 'transport', usd);
      await _pumpBuilder(t, _Fake({MasterKind.transport: rows}), d,
          dailyRate: (c) async =>
              FxStamp(currency: c, rate: '280', source: 'daily'));
      await _pick(t, '1. Imaginary Shuttle', 'Imaginary Shuttle B',
          'Imaginary Shuttle Baku',
          nameNow: 'Imaginary Shuttle');
      expect(t.takeException(), isNull);
      final texts = _texts(t);
      expect(texts, contains('PKR 28,000'), reason: 'USD 100 at 280');
      expect(texts.any((s) => s.contains('1 USD = PKR 280')), isTrue);
      expect(texts.any((s) => s.startsWith('USD 100') || s == 'SAR 100'),
          isFalse);
    });

    // Only a login that may add a rate is sent to Daily ROE Management.
    for (final (who, mayAdd, way) in [
      ('a selling desk', false, 'Type the price in SAR or PKR, or ask the '
          'accounts manager or the CEO to add the USD rate.'),
      ('one who may add it', true, 'Add the USD rate there, or type the '
          'price in SAR or PKR.'),
    ]) {
      testWidgets('is refused in plain words when Daily ROE has none: $who',
          (t) async {
        final rows = await _masters(MasterKind.transport, 'transport', usd);
        await _pumpBuilder(t, _Fake({MasterKind.transport: rows}), d,
            dailyRate: (c) async => FxStamp(
                currency: c,
                missing: true,
                message: 'none',
                canManage: mayAdd));
        await _pick(t, '1. Imaginary Shuttle', 'Imaginary Shuttle B',
            'Imaginary Shuttle Baku',
            nameNow: 'Imaginary Shuttle');
        expect(t.takeException(), isNull);
        final texts = _texts(t);
        expect(
            texts,
            contains('This rate is in USD. Daily ROE Management has no USD '
                'rate, so the price was not filled in. $way'));
        expect(texts.any((s) => s.contains('100')), isFalse,
            reason: 'the dollar figure is not filled in as a price');
      });
    }

    testWidgets('a line saved in USD opens without a crash and asks for SAR or PKR',
        (t) async {
      final saved = _draft(
          type: QuotationType.transportZiyarat,
          header: _header,
          transport: const [
            TransportLine(
                service: 'Imaginary Shuttle', qty: 1, rate: 100, currency: 'USD')
          ]);
      await _pumpBuilder(t, _Fake(const {}), saved);
      await t.tap(find.text('1. Imaginary Shuttle'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(
          _texts(t).any((s) => s.startsWith('This line is in USD. A quotation '
              'is priced in SAR or PKR')),
          isTrue);
    });

    test('Save stays off while a line is in another currency', () {
      expect(
          quotationHasOtherCurrency(transport: const [
            TransportLine(service: 'Shuttle', qty: 1, rate: 100, currency: 'USD')
          ], services: const []),
          isTrue);
      expect(
          quotationHasOtherCurrency(transport: const [
            TransportLine(service: 'Shuttle', qty: 1, rate: 100, currency: 'PKR')
          ], services: const [
            ServiceLine(service: 'Tour', qty: 1, rate: 100)
          ]),
          isFalse);
    });
  });

  group('QA-05 a hotel rate per person', () {
    testWidgets('prices by travellers, not by rooms', (t) async {
      final d = _draft(type: QuotationType.hotel, header: _header, hotels: [
        HotelLine(
            hotel: 'Imaginary Quad',
            rooms: 1,
            pax: 4,
            checkIn: DateTime(2027, 5, 1),
            checkOut: DateTime(2027, 5, 6)),
      ]);
      final rows = await _masters(MasterKind.hotel, 'hotel', [
        {
          'name': 'Imaginary Quad Sharing Makkah',
          'city': 'Makkah',
          'roomType': 'Quad',
          'b2cAdult': 150,
          'currency': 'SAR',
          'basis': 'Per Person',
        },
      ]);
      await _pumpBuilder(t, _Fake({MasterKind.hotel: rows}), d);
      await _pick(t, '1. Imaginary Quad', 'Imaginary Quad S',
          'Imaginary Quad Sharing Makkah',
          nameNow: 'Imaginary Quad');
      expect(_texts(t), contains('SAR 3,000'),
          reason: '150 x 4 travellers x 5 nights');
    });

    test('the rate basis read from Service Rate Management', () {
      expect(hotelBasisOf('Per Person'), RateBasis.perPerson);
      expect(hotelBasisOf('per pax'), RateBasis.perPerson);
      expect(hotelBasisOf('Per Room'), RateBasis.perRoom);
      expect(hotelBasisOf(''), isNull);
    });

    // QR-4: one hotel rate is priced the same way on a quotation and on
    // an invoice: the invoice rate picker's rule ("a room rate by rooms
    // and nights, any other hotel rate by people and nights").
    test('QR-4 one rule with the invoice rate picker', () {
      for (final b in [
        'Per Person', 'Per Room', 'Quad', 'Double', 'Triple', 'Sharing',
        'Per Night', 'Per Bed', 'per pax', 'Room Only',
        'Per Room Per Night', 'Per Person Per Night', 'PER ROOM',
      ]) {
        final invoice = rateBasisId('hotel', b);
        expect(hotelBasisOf(b) == RateBasis.perRoom, invoice.startsWith('room'),
            reason: '"$b": the invoice picker prices it "$invoice"');
      }
    });

    testWidgets('QR-4 a "Sharing" rate prices by travellers, as on an invoice',
        (t) async {
      final d = _draft(type: QuotationType.hotel, header: _header, hotels: [
        HotelLine(
            hotel: 'Imaginary Share',
            rooms: 1,
            pax: 4,
            checkIn: DateTime(2027, 5, 2),
            checkOut: DateTime(2027, 5, 7)),
      ]);
      final rows = await _masters(MasterKind.hotel, 'hotel', [
        {
          'name': 'Imaginary Share Makkah',
          'city': 'Makkah',
          'roomType': 'Quad',
          'b2cAdult': 150,
          'currency': 'SAR',
          'basis': 'Sharing',
        },
      ]);
      await _pumpBuilder(t, _Fake({MasterKind.hotel: rows}), d);
      await _pick(t, '1. Imaginary Share', 'Imaginary Share M',
          'Imaginary Share Makkah',
          nameNow: 'Imaginary Share');
      final texts = _texts(t);
      expect(texts, contains('SAR 3,000'),
          reason: '150 x 4 travellers x 5 nights, as the invoice picker');
      expect(texts, isNot(contains('SAR 750')));
    });
  });

  group('QA-06 the saved, emailed and shared PDF', () {
    final owner = _draft(
        header: _header.copyWith(adults: 2, children: 1, infants: 1),
        services: const [
          ServiceLine(
              service: 'Umrah package',
              basis: RateBasis.perAdult,
              qty: 2,
              rate: 150000,
              currency: 'PKR'),
          ServiceLine(
              service: 'Umrah package',
              basis: RateBasis.perChild,
              qty: 1,
              rate: 100000,
              currency: 'PKR'),
          ServiceLine(
              service: 'Umrah package',
              basis: RateBasis.perInfant,
              qty: 1,
              rate: 35000,
              currency: 'PKR'),
        ]);

    test('carries the same prices by age as the builder', () async {
      QuotationDocument? captured;
      await renderSavedQuotationPdf(
        _Fake(const {},
            saved: SavedQuotation(
                number: 'MFLY-UMR-2026-8801',
                draft: owner,
                status: QuotationStatus.sent,
                customer: 'Imaginary Family',
                preparedBy: 'Imaginary Rep',
                theme: DocumentTheme.premium,
                pdfUrl: '',
                driveFileId: '')),
        'MFLY-UMR-2026-8801',
        docSettingsLoader: () async => const {},
        pdfRenderer: (doc) async {
          captured = doc;
          return renderQuotationPdf(doc);
        },
      );
      final builder = ageBreakdown(owner.visas, owner.services, owner.roe);
      expect([for (final a in captured!.byAge) a.describe((v) => '$v')],
          [for (final a in builder) a.describe((v) => '$v')]);
      expect(captured!.byAge, hasLength(3));
      final words = await _pdfWords(captured!, 'qa06');
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(words, contains('Adults: 2 × PKR 150,000 = PKR 300,000'));
      expect(words, contains('Infants: 1 × PKR 35,000 = PKR 35,000'));
      expect(words, isNot(contains('108,750')));
    });
  });

  group('QA-07 "Other services" is never the discount', () {
    test('by-age lines, other services and the discount add up', () async {
      final d = _draft(
          header: _header.copyWith(adults: 2, children: 1),
          visas: const [
            VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500),
            VisaLine(visaType: 'Umrah Visa', category: 'Child', pax: 1, rateSar: 300),
          ],
          dt: DiscountType.pkrAmount,
          dv: 20000);
      final words = await _pdfWords(_savedDoc(d), 'qa07');
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(words, isNot(contains('Other services')),
          reason: 'visas only: nothing else to list, and never "PKR - 20,000"');
      expect(words, contains('Adults: 2 × PKR 38,500 = PKR 77,000'));
    });

    test('with a hotel, Other services is the hotel, before discount',
        () async {
      final d = _draft(
          header: _header.copyWith(adults: 3, children: 2),
          visas: const [
            VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 3, rateSar: 450),
            VisaLine(visaType: 'Umrah Visa', category: 'Child', pax: 2, rateSar: 280),
          ],
          hotels: [
            HotelLine(
                hotel: 'Imaginary Inn Makkah',
                rooms: 1,
                pax: 5,
                rateSar: 300,
                checkIn: DateTime(2027, 4, 10),
                checkOut: DateTime(2027, 4, 14)),
          ],
          roe: 76,
          dt: DiscountType.percentage,
          dv: 10);
      final words = await _pdfWords(_savedDoc(d), 'qa07b');
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(words, contains('Other services and charges: PKR 91,200'));
    });
  });

  group('QA-08 free infants', () {
    test('an infant visa at 0 is listed as not charged, nobody divided',
        () async {
      final d = _draft(
          header: _header.copyWith(adults: 2, infants: 1),
          visas: const [
            VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500),
            VisaLine(visaType: 'Umrah Visa', category: 'Infant', pax: 1, rateSar: 0),
          ]);
      final a = ageBreakdown(d.visas, d.services, 77);
      expect([for (final x in a) x.describe((v) => v.toStringAsFixed(0))], [
        'Adults: 2 × PKR 38500 = PKR 77000',
        'Infants: 1, not charged',
      ]);
      final words = await _pdfWords(_savedDoc(d), 'qa08');
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(words, isNot(contains('25,667')));
      // The two adults pay one price, and it is theirs alone.
      expect(words,
          contains('Total per person (2 travellers, infants not counted)'));
      expect(words, contains('PKR 38,500'));
    });

    test('infants nobody charges are not counted per person', () async {
      final d = _draft(
          header: _header.copyWith(adults: 2, infants: 1),
          visas: const [
            VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500),
          ]);
      expect(_sharedBy(d), 2);
      final words = await _pdfWords(_savedDoc(d), 'qa08b');
      if (words == null) return markTestSkipped('pdftotext is not installed');
      // The summary's bar: its name, its figure and nobody else's.
      expect(words,
          contains('Total per person (2 travellers, infants not counted)'));
      expect(words, contains('PKR 38,500'));
    });

    // QR-1: a line priced per traveller that covers more travellers
    // than the adults and children covers the infants: they pay, so
    // they are counted.
    test('QR-1 a Per Person line that covers the infant counts the infant',
        () async {
      final d = _draft(
          header: _header.copyWith(adults: 2, infants: 1),
          services: const [
            ServiceLine(
                service: 'Imaginary Umrah package',
                basis: RateBasis.perPerson,
                qty: 3,
                rate: 100000,
                currency: 'PKR'),
          ]);
      expect(_sharedBy(d), 3);
      final words = await _pdfWords(_savedDoc(d), 'qr1');
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(words, contains('Total per person (3 travellers)'));
      expect(words, contains('PKR 100,000'));
      expect(words, isNot(contains('150,000')));
      expect(words, isNot(contains('infants not')));
    });

    test('QR-1 every per-traveller line that covers the infant counts', () {
      final h = _header.copyWith(adults: 2, infants: 1);
      int by(QuotationDraft d) => _sharedBy(d);
      // A ticket each, the infant's included.
      expect(
          by(_draft(header: h, services: const [
            ServiceLine(
                service: 'Imaginary Air',
                basis: RateBasis.perTicket,
                qty: 3,
                rate: 60000,
                currency: 'PKR'),
          ])),
          3);
      // A Per Person transport line for all three.
      expect(
          by(_draft(header: h, transport: const [
            TransportLine(
                service: 'Imaginary Coach',
                basis: RateBasis.perPerson,
                qty: 3,
                rate: 50),
          ])),
          3);
      // A Per Person hotel for three guests.
      expect(
          by(_draft(header: h, hotels: [
            HotelLine(
                hotel: 'Imaginary Inn',
                basis: RateBasis.perPerson,
                rooms: 1,
                pax: 3,
                rateSar: 100,
                checkIn: DateTime(2027, 4, 10),
                checkOut: DateTime(2027, 4, 12)),
          ])),
          3);
      // A per-room hotel and a per-vehicle bus charge nobody per head:
      // the infant pays nothing on them and is not counted.
      expect(
          by(_draft(header: h, hotels: [
            HotelLine(
                hotel: 'Imaginary Inn',
                rooms: 1,
                pax: 3,
                rateSar: 300,
                checkIn: DateTime(2027, 4, 10),
                checkOut: DateTime(2027, 4, 12)),
          ], transport: const [
            TransportLine(service: 'Imaginary Bus', qty: 1, rate: 400),
          ])),
          2);
      // Per Person for the two adults only: the infant is not in it.
      expect(
          by(_draft(header: h, services: const [
            ServiceLine(
                service: 'Imaginary package',
                basis: RateBasis.perPerson,
                qty: 2,
                rate: 100000,
                currency: 'PKR'),
          ])),
          2);
    });
  });

  test('QA-09 the RATE column shows the rate, not the line total', () {
    final s = buildQuotationSections(
        hotels: const [],
        visas: const [],
        transport: const [
          TransportLine(
              service: 'Ziyarat bus', basis: RateBasis.perVehicle, qty: 4, rate: 300)
        ],
        services: const [
          ServiceLine(
              service: 'PIA LHE-JED', qty: 2, rate: 85000, currency: 'PKR')
        ],
        roe: 77);
    expect(s[0].lines.single.rateLabel, 'SAR 300');
    expect(s[0].lines.single.amountSar, 1200);
    expect(s[1].lines.single.rateLabel, 'PKR 85,000 @ 77');
  });

  test('QA-10 a nameless line is left out by age as in the totals', () {
    const services = [
      ServiceLine(service: 'Umrah package', basis: RateBasis.perAdult, qty: 2, rate: 150000, currency: 'PKR'),
      ServiceLine(service: '', basis: RateBasis.perAdult, qty: 2, rate: 10000, currency: 'PKR'),
      ServiceLine(service: 'Umrah package', basis: RateBasis.perChild, qty: 1, rate: 100000, currency: 'PKR'),
    ];
    final a = ageBreakdown(const [], services, 77);
    final p = liveQuotationPricing(
        hotels: const [],
        visas: const [],
        transport: const [],
        services: services,
        roe: 77,
        discountType: DiscountType.none,
        discountValue: null);
    expect(a.first.subtotalPkr, 300000);
    // 300,000 + 100,000: the by-age lines add up to the total.
    expect(a.fold<double>(0, (s, x) => s + x.subtotalPkr),
        closeTo(p.grossTotalPkr, 0.01));
    expect(p.grossTotalPkr.round(), 400000);
  });

  test('QA-11 an add-on for one adult is its own part, not an average', () {
    final a = ageBreakdown(const [
      VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500),
      VisaLine(visaType: 'Umrah Visa', category: 'Child', pax: 1, rateSar: 300),
    ], const [
      ServiceLine(service: 'Taif tour', basis: RateBasis.perAdult, qty: 1, rate: 20000, currency: 'PKR'),
    ], 77);
    String money(double v) => v.toStringAsFixed(0);
    expect(a.first.describe(money),
        'Adults: 2 × PKR 38500 + 1 × PKR 20000 = PKR 97000');
    expect(a.first.describe(money), isNot(contains('48500')));
    expect(a[1].describe(money), 'Children: 1 × PKR 23100 = PKR 23100');
  });

  test('QA-12 every Calculation on the invoice comes to its line', () {
    final d = _draft(
        type: QuotationType.umrahVisa,
        header: _header.copyWith(adults: 3, children: 2),
        visas: const [
          VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 3, rateSar: 485),
          VisaLine(visaType: 'Umrah Visa', category: 'Child', pax: 2, rateSar: 310),
        ],
        roe: 76.35);
    final p = quotationToInvoicePrefill(d, quotationNo: 'MFLY-VSA-2026-8812');
    expect(p.totalPkr, p.quotationNetPkr);
    final money = RegExp(r'PKR ([\d,]+(?:\.\d+)?)');
    num read(String s) => num.parse(s.replaceAll(',', ''));
    for (final i in p.items) {
      final calc =
          i.details.singleWhere((x) => x.label == 'Calculation').value;
      final figures = [for (final m in money.allMatches(calc)) read(m[1]!)];
      final times = RegExp(r'^(\d+) × ').firstMatch(calc);
      if (times != null) {
        // "n × PKR each ... = PKR amount" multiplies out exactly.
        expect(int.parse(times[1]!) * figures.first, figures.last, reason: calc);
        expect(figures.last, i.unitPkr, reason: calc);
      } else {
        // Otherwise it says the line's amount and "about" each.
        expect(figures.first, i.unitPkr, reason: calc);
        expect(calc, contains('about'));
      }
    }
  });

  // QR-5: the PDF's by-age line follows the invoice's QA-12 rule: a
  // product is printed only when it multiplies out to the subtotal.
  group('QR-5 the PDF by-age line', () {
    const visas = [
      VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 3, rateSar: 485),
      VisaLine(visaType: 'Umrah Visa', category: 'Child', pax: 2, rateSar: 310),
    ];

    test('multiplies out, or says what the group comes to', () {
      final a = ageBreakdown(visas, const [], 76.35);
      final lines = [for (final x in a) x.describe(pdfMoney0, cents: pdfMoney)];
      expect(lines, [
        // 3 × SAR 485 at 76.35 = PKR 111,089.25: "3 × PKR 37,030"
        // would be 111,090.
        'Adults: 3, PKR 111,089 in all (about PKR 37,030 each)',
        // 2 × SAR 310 at 76.35 = 2 × PKR 23,668.50 = PKR 47,337.
        'Children: 2 × PKR 23,668.50 = PKR 47,337',
      ]);
      // Every "n × PKR rate = PKR subtotal" printed multiplies out.
      final times = RegExp(r'^\w+: (\d+) × PKR ([\d,.]+) = PKR ([\d,]+)$');
      for (final s in lines) {
        final m = times.firstMatch(s);
        if (m == null) continue;
        num read(String v) => num.parse(v.replaceAll(',', ''));
        expect(int.parse(m[1]!) * read(m[2]!), read(m[3]!), reason: s);
      }
    });

    test('a group in parts says each part, about where it must', () {
      final a = ageBreakdown(const [
        VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 485),
        VisaLine(visaType: 'Umrah Visa', category: 'Child', pax: 1, rateSar: 300),
      ], const [
        ServiceLine(
            service: 'Taif trip',
            basis: RateBasis.perAdult,
            qty: 1,
            rate: 18000,
            currency: 'PKR'),
      ], 76.35);
      final adults = a.first.describe(pdfMoney0, cents: pdfMoney);
      expect(adults,
          endsWith('in all (2 at about PKR 37,030 each, 1 at PKR 18,000 each)'));
      expect(adults, isNot(contains('×')));
      // Whole rupees still print as a sum.
      final whole = ageBreakdown(const [
        VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500),
        VisaLine(visaType: 'Umrah Visa', category: 'Child', pax: 1, rateSar: 300),
      ], const [
        ServiceLine(
            service: 'Taif trip',
            basis: RateBasis.perAdult,
            qty: 1,
            rate: 20000,
            currency: 'PKR'),
      ], 77);
      expect(whole.first.describe(pdfMoney0, cents: pdfMoney),
          'Adults: 2 × PKR 38,500 + 1 × PKR 20,000 = PKR 97,000');
    });

    test('the emailed PDF prints no product that does not multiply out',
        () async {
      final d = _draft(
          type: QuotationType.umrahVisa,
          header: _header.copyWith(adults: 3, children: 2),
          visas: visas,
          roe: 76.35);
      final words = await _pdfWords(_savedDoc(d), 'qr5');
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(words, isNot(contains('3 × PKR 37,030')));
      expect(words, isNot(contains('2 × PKR 23,669')));
      expect(words, contains('Children: 2 × PKR 23,668.50 = PKR 47,337'));
      expect(words.replaceAll(RegExp(r'\s+'), ' '),
          contains('PKR 111,089 in all'));
    });
  });

  // QR-3: a quotation saved with a line in dollars or dirhams is never
  // confirmed or its invoice updated as if the line were in riyals.
  group('QR-3 a saved line in another currency is not invoiced', () {
    final usd = _draft(header: _header, roe: 76, transport: const [
      TransportLine(
          service: 'Imaginary Coach', qty: 3, rate: 180, currency: 'AED'),
    ], services: const [
      ServiceLine(
          service: 'Imaginary Desert Tour', qty: 2, rate: 75, currency: 'USD'),
    ]);

    test('the refusal names the line and its currency', () {
      expect(quotationInvoiceRefusal(usd),
          startsWith('The line "Imaginary Coach" is in AED. A quotation is '
              'priced in SAR or PKR'));
      // SAR, PKR and blank are fine; an unpriced line does not matter.
      expect(
          quotationInvoiceRefusal(_draft(header: _header, transport: const [
            TransportLine(service: 'Bus', qty: 1, rate: 300),
            TransportLine(service: 'Car', qty: 1, rate: 9000, currency: 'PKR'),
            TransportLine(service: 'Van', qty: 0, rate: 100, currency: 'USD'),
          ], services: const [
            ServiceLine(service: 'Tour', qty: 1, rate: 50, currency: ''),
          ])),
          isNull);
    });

    for (final (status, action) in [
      (QuotationStatus.sent, 'Confirm quotation'),
      (QuotationStatus.confirmed, 'Update invoice'),
    ]) {
      testWidgets('from the quotations list: $action is refused', (t) async {
        t.view.physicalSize = const Size(2200, 1100);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final link = _Link(invoiced: status == QuotationStatus.confirmed);
        await t.pumpWidget(ProviderScope(
          overrides: [
            quotationLinkApiProvider.overrideWithValue(link),
            invoicesProvider
                .overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
          ],
          child: MaterialApp(
              home: Scaffold(
                  body: AdminQuotationList(
                      viewer: const StaffMember(
                          email: 'rep@example.test',
                          name: 'Imaginary Rep',
                          department: Department.sales),
                      adapter: _SavedRows(usd, status),
                      draftStore: QuotationDraftStore(),
                      linkApi: link))),
        ));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('More actions'));
        await t.pumpAndSettle();
        await t.tap(find.text(action));
        await t.pumpAndSettle();
        expect(
            find.textContaining('The line "Imaginary Coach" is in AED. A '
                'quotation is priced in SAR or PKR'),
            findsOneWidget);
        expect(find.text('Confirm and raise invoice'), findsNothing);
        expect(find.byKey(const ValueKey('quotation-amend-dialog')),
            findsNothing);
      });
    }
  });

  group('QA-01/QA-02 the invoice currency', () {
    test('one rupee line: a rupee invoice, its SAR line at the ROE', () {
      final d = _draft(header: _header, visas: const [
        VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500),
      ], services: const [
        ServiceLine(service: 'PIA LHE-JED', qty: 2, rate: 85000, currency: 'PKR'),
      ]);
      final p = quotationToInvoicePrefill(d, quotationNo: 'MFLY-UMR-2026-8803');
      expect(p.currency, 'PKR');
      expect(p.totalSar, 0);
      expect(p.totalPkr, 247000);
      final visa = p.items.firstWhere((i) => i.title.startsWith('Visa'));
      expect(visa.unitPkr, 77000);
      expect(
          visa.details.any((x) =>
              x.label == 'Priced in SAR' && x.value == 'SAR 1,000 at ROE 77'),
          isTrue);
      final ticket = p.items.firstWhere((i) => i.title.startsWith('Service'));
      expect(ticket.unitPkr, 170000);
      expect(ticket.details.any((x) => x.label == 'Priced in SAR'), isFalse);
    });

    test('all riyals: a SAR invoice at the quotation\'s ROE', () {
      final d = _draft(header: _header, visas: const [
        VisaLine(visaType: 'Umrah Visa', category: 'Adult', pax: 2, rateSar: 500),
      ], roe: 75.5);
      final p = quotationToInvoicePrefill(d, quotationNo: 'MFLY-UMR-2026-8804');
      expect(p.currency, 'SAR');
      expect(p.roe, 75.5);
      expect(p.totalSar, 1000);
      expect(p.totalPkr, 75500);
    });
  });

  test('QA-14 nights are counted by calendar date', () {
    // A 47-hour stay across a clock change is still two nights.
    final h = HotelLine(
        hotel: 'Imaginary',
        rooms: 1,
        rateSar: 100,
        checkIn: DateTime(2027, 3, 27, 1),
        checkOut: DateTime(2027, 3, 29));
    expect(h.nights, 2);
    expect(hotelLineTotalSar(h), 200);
    // And in the browser's own zone (run under TZ=Europe/London too).
    final plain = HotelLine(
        hotel: 'Imaginary',
        rooms: 1,
        rateSar: 100,
        checkIn: DateTime(2027, 3, 27),
        checkOut: DateTime(2027, 3, 29));
    expect(plain.nights, 2);
    expect(calendarDaysBetween(DateTime(2027, 3, 29), DateTime(2027, 3, 27)), -2);
  });

  // Release 23 review, minor 4b: the builder said "Daily ROE of today"
  // also when no rate was saved today and a 40-day-old one was used.
  // It names the rate's day now and warns when it is not today's. Only
  // a NEW quotation reads Daily ROE (a draft keeps its own rate), so
  // the builder is opened fresh here and walked to its Price summary.
  group('the ROE box says which day its Daily ROE is of', () {
    Future<void> pumpNew(
        WidgetTester t, Future<FxStamp> Function(String) dailyRate) async {
      t.view.physicalSize = const Size(1600, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final mem = <String, String>{};
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: AdminQuotationBuilder(
        viewer: const StaffMember(
            email: 'rep@example.test',
            name: 'Imaginary Rep',
            department: Department.superAdmin),
        header: const QuotationHeader(preparedBy: 'Imaginary Rep'),
        adapter: _Fake({}),
        draftStore: QuotationDraftStore(
            read: (k) => mem[k], write: (k, v) => mem[k] = v),
        loadAgents: () async => const [],
        dailyRate: dailyRate,
      ))));
      await t.pumpAndSettle();
      await t.tap(find.text('Price summary'));
      await t.pumpAndSettle();
      expect(_texts(t), contains('ROE (1 SAR = PKR)'),
          reason: 'the Price summary step is open');
    }

    testWidgets('today\'s rate: "Daily ROE of today", and no warning',
        (t) async {
      await pumpNew(
          t,
          (c) async => FxStamp(
              currency: c,
              rate: '280',
              source: 'daily',
              rateDate: pkDayOf(DateTime.now())));
      final texts = _texts(t);
      expect(texts,
          contains('Daily ROE of today. Per quotation — freezes on save.'));
      expect(texts.any((s) => s.startsWith('No Daily ROE is saved for today')),
          isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('an older rate is named with its day, with a warning',
        (t) async {
      await pumpNew(
          t,
          (c) async => FxStamp(
              currency: c, rate: '280', source: 'daily', rateDate: '2026-11-12'));
      final texts = _texts(t);
      expect(
          texts,
          contains(
              'Daily ROE of 12 Nov 2026. Per quotation — freezes on save.'));
      expect(
          texts,
          contains('No Daily ROE is saved for today. The newest one, of '
              '12 Nov 2026, is in the box: check it before saving.'));
      expect(texts.any((s) => s.contains('Daily ROE of today')), isFalse);
      expect(t.takeException(), isNull);
    });
  });
}
