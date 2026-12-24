// The customer's quotation as a sheet of paper (24 December 2026): nothing
// stands outside its margins, an Urdu paper begins at the right, a quotation
// that fits one page takes one, and what costs in riyals has one name for one
// thing. Read back from what the papers draw (test/support/paper_words.dart).
// The figures of the Summary: test/quotation_summary_test.dart.
// Made-up people and hotels only.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/pdf_branding.dart' show mfNavy;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf_fonts.dart';
import 'package:mavensfly/features/admin/quotation/document/document_strings.dart';
import 'package:mavensfly/features/admin/quotation/document/quotation_pdf_premium.dart';
import 'package:mavensfly/features/admin/quotation/document/quotation_pdf_simple.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:pdf/pdf.dart';

import 'support/paper_words.dart';
import 'support/quotation_cases.dart';

const _terms = [
  'This quotation is valid until the date shown above; rates may change after '
      'expiry.',
  'Booking is confirmed only after the advance payment is received.',
  'Hotel rooms are subject to availability at the time of booking.',
  'Visa approval is at the discretion of the Saudi authorities.',
];
const _included = [
  'Umrah visa',
  'Visa insurance',
  'Processing by our own desk',
];

QuotationDraft _draft({
  QuotationType type = QuotationType.umrahFullPackage,
  DocumentTheme theme = DocumentTheme.premium,
  DocumentLanguage language = DocumentLanguage.english,
  List<HotelLine> hotels = const [],
  List<VisaLine> visas = const [],
  List<TransportLine> transport = const [],
  List<ServiceLine> services = const [],
}) => QuotationDraft(
  type: type,
  clientType: QuotationClientType.b2c,
  header: QuotationHeader(
    customer: 'Imaginary Family',
    contact: '0300 0000000',
    city: 'Lahore',
    adults: 3,
    takeOff: DateTime(2027, 2, 10),
    returnDate: DateTime(2027, 2, 20),
    validUntil: DateTime(2027, 1, 3),
    preparedBy: 'Imaginary Rep',
  ),
  hotels: hotels,
  visas: visas,
  transport: transport,
  services: services,
  payments: const [],
  roe: 76,
  discountType: DiscountType.none,
  discountValue: null,
  theme: theme,
  language: language,
  preparedBy: 'Imaginary Rep',
);

Future<Paper> _paper(QuotationDraft d, {bool withLists = true}) {
  final doc = buildQuotationDocumentFromDraft(
    d,
    quotationNo: caseNumber,
    terms: withLists ? _terms : const [],
    included: withLists ? _included : const [],
    excluded: withLists ? const ['Meals not mentioned'] : const [],
  );
  return readPaper(
    d.theme == DocumentTheme.simple
        ? buildSimpleQuotationDocument(doc)
        : buildPremiumQuotationDocument(doc),
  );
}

HotelLine _stay(String city, int from, int to) => HotelLine(
  city: city,
  hotel: 'Imaginary Inn $city',
  stars: '4 Star',
  metersFromHaram: '350 m',
  confirmationNo: 'HCN-2027-778812',
  mealPlan: 'Half board',
  roomType: 'Quad',
  rooms: 12,
  pax: 45,
  checkIn: DateTime(2027, 2, from),
  checkOut: DateTime(2027, 2, to),
  rateSar: 720,
);

const _visa = VisaLine(
  visaType: 'Umrah Visa',
  duration: '30 days',
  category: 'Adult',
  pax: 3,
  rateSar: 620,
);
const _ride = TransportLine(
  service: 'Private transport',
  route: 'JED - Makkah - JED',
  vehicle: 'Coaster',
  qty: 1,
  rate: 1750,
);

int _pages(Paper p) =>
    1 + p.words.map((w) => w.page).reduce((a, b) => a > b ? a : b);

/// How far apart the feet of the first two bars of the Summary stand.
double _barStep(Paper p) {
  final white = {
    for (final w in p.words)
      if (w.colour == '1.00 1.00 1.00' && w.size == 12.5) (w.page, w.y),
  }.toList();
  expect(white.length, greaterThanOrEqualTo(4), reason: 'four bars: $white');
  return white[0].$2 - white[1].$2;
}

void main() {
  setUpAll(() async {
    await DocPdfFonts.init(
      (name) async => File(
        name.startsWith('google:')
            ? 'assets/google_fonts/${name.substring(7)}'
            : 'assets/pdf/$name',
      ).readAsBytesSync(),
    );
    expect(DocPdfFonts.ready, isTrue, reason: '${DocPdfFonts.initError}');
  });

  // The Urdu paper set the facts of a line in one row that ran on past the
  // right margin: with a confirmation number and meals on it, the day of
  // arrival stood outside the sheet and was not printed at all.
  group('nothing stands outside the margins:', () {
    final group = ServiceLine(
      service: 'Imaginary Air XY 123',
      route: 'LHE - JED - LHE',
      travelClass: 'Premium Economy',
      date: DateTime(2027, 2, 10),
      basis: RateBasis.perTicket,
      qty: 45,
      rate: 118333.33,
      currency: 'PKR',
    );
    for (final theme in DocumentTheme.values) {
      for (final language in DocumentLanguage.values) {
        final side = theme == DocumentTheme.premium
            ? 30.0
            : language == DocumentLanguage.urdu
            ? 14.0
            : 20.0;
        for (final (what, d) in [
          (
            'a stay with every fact filled in',
            _draft(
              theme: theme,
              language: language,
              hotels: [_stay('Makkah', 10, 15), _stay('Madinah', 15, 20)],
              visas: const [_visa],
              transport: const [_ride],
            ),
          ),
          (
            'hotels in four cities',
            _draft(
              theme: theme,
              language: language,
              hotels: [
                _stay('Makkah', 10, 13),
                _stay('Madinah', 13, 15),
                _stay('Jeddah', 15, 17),
                _stay('Taif', 17, 20),
              ],
            ),
          ),
          (
            'group tickets',
            _draft(
              type: QuotationType.groupTicket,
              theme: theme,
              language: language,
              services: [group],
            ),
          ),
          (
            'a tour',
            _draft(
              type: QuotationType.tourPackage,
              theme: theme,
              language: language,
              services: [group.copyWith(service: 'Imaginary valley tour')],
            ),
          ),
        ]) {
          test('${theme.label}, ${language.label}, $what', () async {
            final p = await _paper(d);
            final outside = [
              for (final w in p.words)
                if (w.left < side - 1 ||
                    w.right > PdfPageFormat.a4.width - side + 1)
                  w,
            ];
            expect(outside, isEmpty);
          });
        }
      }
    }
  });

  test('Premium, Urdu: every heading stands at the right, where a reader '
      'starts', () async {
    final ur = DocStrings(DocumentLanguage.urdu);
    final p = await _paper(
      _draft(
        language: DocumentLanguage.urdu,
        hotels: [_stay('Makkah', 10, 15)],
        visas: const [_visa],
      ),
    );
    // "ACCOMMODATION" has the nights beside it, "VISA" stands alone. Where
    // the word stands a second time (in a sentence) it is smaller.
    for (final kicker in ['ACCOMMODATION', 'VISA']) {
      final drawn = p.words.where((w) => w.text == ur.kicker(kicker)).toList()
        ..sort((a, b) => b.size.compareTo(a.size));
      expect(drawn, isNotEmpty, reason: 'no heading ${ur.kicker(kicker)}');
      expect(
        drawn.first.right,
        closeTo(PdfPageFormat.a4.width - 30, 1.5),
        reason: '$kicker: ${drawn.first}',
      );
    }
  });

  // A visa for a family went out on two pages, the second with nothing but
  // "Questions? Call or WhatsApp us".
  group('a short quotation is one page, with three included lines and four '
      'terms:', () {
    final short = {
      'a visa in riyals': (DocumentTheme t) =>
          _draft(theme: t, visas: const [_visa]),
      'one hotel': (DocumentTheme t) =>
          _draft(theme: t, hotels: [_stay('Makkah', 10, 15)]),
      'a ride': (DocumentTheme t) => _draft(theme: t, transport: const [_ride]),
      'tickets in riyals': (DocumentTheme t) => _draft(
        theme: t,
        services: const [
          ServiceLine(
            service: 'Imaginary Air, return',
            route: 'LHE - JED - LHE',
            basis: RateBasis.perTicket,
            qty: 3,
            rate: 1550,
          ),
        ],
      ),
    };
    for (final theme in DocumentTheme.values) {
      for (final MapEntry(key: what, value: draft) in short.entries) {
        test('${theme.label}, $what', () async {
          final p = await _paper(draft(theme));
          expect(_pages(p), 1);
          // Nothing was left out for it: four bars with their letters, the
          // rate, every term, and the way to reach the desk.
          expect(p.fills.where((f) => f == colourOf(mfNavy)), hasLength(4));
          final said = {for (final w in p.words) w.text};
          expect(
            said,
            containsAll(
              [
                ...['76', 'insurance', 'expiry.', 'received.', 'authorities.'],
                if (theme == DocumentTheme.premium) ...[
                  ...['Questions?', '03115166057', '03700752804', 'voucher'],
                  'mavensflytravelandtours@gmail.com',
                ],
              ].where(
                (word) =>
                    theme == DocumentTheme.premium ||
                    // The Simple format has no list of what is included.
                    word != 'insurance',
              ),
            ),
          );
        });
      }
    }

    test('its bars keep their letters and stand apart, and a paper with room '
        'keeps its air', () async {
      final d = _draft(visas: const [_visa]);
      final tight = _barStep(await _paper(d));
      final airy = _barStep(await _paper(d, withLists: false));
      // The letters are 12.5 points high; a bar is never thinner than one
      // and a half of them.
      expect(tight, inInclusiveRange(19, 27));
      expect(airy, greaterThan(tight + 5));
    });

    test('a long quotation is not set tighter: a page more or less says '
        'nothing there', () async {
      final p = await _paper(
        _draft(
          transport: [
            for (var i = 0; i < 60; i++)
              TransportLine(service: 'Ride $i', qty: 1, rate: 100.0 + i),
          ],
        ),
      );
      expect(_pages(p), greaterThan(4));
      expect(_barStep(p), greaterThan(28));
    });
  });

  // "Price in Saudi Riyal SAR 16,580.00" stood above "Total in SAR SAR
  // 24,343": two prices in riyals, and the customer asked which one is his.
  for (final language in DocumentLanguage.values) {
    test('riyals and rupees on one quotation, ${language.label}: the part is '
        'not called like the whole', () async {
      final s = DocStrings(language);
      final p = await _paper(
        quotationOf('Riyals and rupees on one quotation', language: language),
        withLists: false,
      );
      String lineOf(String figure) {
        final at = p.words.firstWhere((w) => w.text == figure);
        final line = [
          for (final w in p.words)
            if (w.page == at.page && (w.y - at.y).abs() < 0.5) w,
        ]..sort((a, b) => a.left.compareTo(b.left));
        return line.map((w) => w.text).join(' ');
      }

      expect(
        lineOf('16,580.00'),
        contains(s.pick('Services priced in riyals', 'ریال والی سروسز')),
      );
      final rupees = [
        for (final w in p.words)
          if (w.text == '590,000') w,
      ];
      expect(rupees, hasLength(2), reason: 'the ticket line, and the part');
      expect(
        [
          for (final w in p.words)
            if (w.page == rupees.last.page && (w.y - rupees.last.y).abs() < 0.5)
              w,
        ].map((w) => w.text).join(' '),
        contains(
          s.pick('Services priced in rupees', 'روپے والی سروسز').split(' ')[1],
        ),
      );
      expect(
        [for (final w in p.words) w.text].join(' '),
        isNot(contains('Price in Saudi Riyal')),
      );
    });
  }
}
