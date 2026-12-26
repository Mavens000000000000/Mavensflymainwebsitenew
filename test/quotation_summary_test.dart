// The Summary of a quotation (owner, 23 December 2026): "every calculation,
// in riyals or in rupees, bold and white, in a bar of its own; per person,
// the total, the total in riyals, per person in riyals; the whole
// calculation said once."
//
// The figures: one table, tool/rules/fixtures/quotation-summary.json, holds
// the console's side (here) and the page behind Copy link
// (tool/rules/quotationsummary.test.mjs) together.
//
// The customer's paper: both formats, English and Urdu, read back from what
// they draw. Made-up people and hotels only.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/pdf_branding.dart' show mfNavy;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_pdf_fonts.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/document/quotation_pdf_premium.dart';
import 'package:mavensfly/features/admin/quotation/document/quotation_pdf_simple.dart';
import 'package:mavensfly/features/admin/quotation/document/quotation_summary.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';

import 'support/paper_words.dart';
import 'support/quotation_cases.dart';

double _net(QuotationDraft d) => buildQuotationPricing(
  hotels: d.hotels,
  visas: d.visas,
  transport: d.transport,
  services: d.services,
  roe: d.roe,
  discountType: d.discountType,
  discountValue: d.discountValue,
  payments: d.payments,
).netTotalPkr;

QuotationDocument _doc(QuotationDraft d) => buildQuotationDocumentFromDraft(
  d,
  quotationNo: caseNumber,
  terms: const ['This quotation is valid until the date shown above.'],
);

Future<Paper> _paper(QuotationDraft d) => readPaper(
  d.theme == DocumentTheme.simple
      ? buildSimpleQuotationDocument(_doc(d))
      : buildPremiumQuotationDocument(_doc(d)),
);

/// The line [word] stands on, as an English reader meets it.
String _lineOf(Paper p, PaperWord word) => ([
  for (final w in p.words)
    if (w.page == word.page && (w.y - word.y).abs() < 0.5) w,
]..sort((a, b) => a.left.compareTo(b.left))).map((w) => w.text).join(' ');

/// All the paper says, line by line.
String _words(Paper p) {
  final lines = <String>[];
  final seen = <String>{};
  for (final w in p.words) {
    if (seen.add('${w.page}/${w.y.toStringAsFixed(0)}')) {
      lines.add(_lineOf(p, w));
    }
  }
  return lines.join('\n');
}

/// [d] with other lines, payments or rate, and nothing taken off.
QuotationDraft _with(
  QuotationDraft d, {
  List<HotelLine>? hotels,
  List<ServiceLine>? services,
  List<QuotationPayment> payments = const [],
  double? roe,
}) => QuotationDraft(
  type: d.type,
  clientType: d.clientType,
  header: d.header,
  hotels: hotels ?? d.hotels,
  visas: d.visas,
  transport: d.transport,
  services: services ?? d.services,
  payments: payments,
  roe: roe ?? d.roe,
  discountType: DiscountType.none,
  discountValue: null,
  theme: d.theme,
  language: d.language,
  preparedBy: d.preparedBy,
);

/// The one word on the paper that is [text]: the figure is said once.
PaperWord _once(Paper p, String text) {
  final found = [
    for (final w in p.words)
      if (w.text == text) w,
  ];
  expect(found, hasLength(1), reason: '"$text" is said once');
  return found.single;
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

  group('the table both sides are held to', () {
    test(
      'is there',
      () => expect(quotationCases.length, greaterThanOrEqualTo(40)),
    );
    for (final c in quotationCases) {
      test('${c['about']}', () {
        final d = openCase(c);
        final bars = [
          for (final b in c['bars'] as List) ('${b[0]}', '${b[1]}'),
        ];
        final net = _net(d);
        expect(
          net.round(),
          (c['doc'] as Map)['netTotalPkr'],
          reason: 'the table itself: the lines come to the saved total',
        );
        final fromLines = QuotationSummary.ofLines(
          header: d.header,
          hotels: d.hotels,
          visas: d.visas,
          transport: d.transport,
          services: d.services,
          netPkr: net,
          roe: d.roe,
          theme: d.theme,
        );
        final fromPaper = QuotationSummary.ofDocument(_doc(d));
        for (final s in [fromLines, fromPaper]) {
          expect(s.bars, bars);
          expect(s.rateText, c['rate']);
        }
      });
    }
  });

  test('a rate of nought gives no riyals, and nothing divides by it', () {
    final s = QuotationSummary.of(netPkr: 90000, roe: 0, sharedBy: 3);
    expect(s.bars, [
      ('Total amount', 'PKR 90,000'),
      ('Total per person (3 travellers)', 'PKR 30,000'),
    ]);
    expect(s.rateText, '');
  });

  test('the words of an e-mail: a figure a line, the rate last', () {
    expect(
      QuotationSummary.of(netPkr: 1250000, roe: 76, sharedBy: 5).words,
      'Total amount: PKR 1,250,000\n'
      'Total per person (5 travellers): PKR 250,000\n'
      'Total in SAR: SAR 16,447\n'
      'Per person in SAR: SAR 3,289\n'
      'Exchange rate: 1 SAR = PKR 76',
    );
    expect(
      QuotationSummary.of(
        netPkr: 590000,
        roe: 76,
        sharedBy: 5,
        inRiyals: false,
      ).words,
      'Total amount: PKR 590,000\n'
      'Total per person (5 travellers): PKR 118,000',
    );
  });

  for (final theme in DocumentTheme.values) {
    for (final language in DocumentLanguage.values) {
      test('the customer\'s paper, ${theme.label}, ${language.label}: four '
          'bars, one size, one edge, each figure once', () async {
        final p = await _paper(
          quotationOf(agreedCase, language: language, theme: theme),
        );
        final figures = [
          for (final f in ['1,250,000', '250,000', '16,447', '3,289'])
            _once(p, f),
        ];
        expect(
          {
            for (final w in figures)
              '${w.font} ${w.weight} ${w.size} ${w.colour}',
          },
          hasLength(1),
          reason: 'every figure in one letter, one size, one colour',
        );
        expect(figures.first.weight, greaterThanOrEqualTo(700), reason: 'bold');
        expect(
          figures.first.size,
          greaterThanOrEqualTo(12),
          reason: 'none of them is written small',
        );
        expect(figures.first.colour, '1.00 1.00 1.00', reason: 'white');
        expect(
          p.fills.where((f) => f == colourOf(mfNavy)),
          hasLength(4),
          reason: 'a navy bar each',
        );
        // The figures end at one edge: the right one in English, where the
        // currency stands before the figure; the left one in Urdu, where it
        // stands after it and the page is mirrored.
        if (language == DocumentLanguage.english) {
          final edge = figures.first.right;
          for (final w in figures) {
            expect(w.right, closeTo(edge, 0.6), reason: '$w');
          }
          expect({for (final w in figures) w.page}, hasLength(1));
        } else {
          double left(PaperWord w) => [
            for (final x in p.words)
              if (x.page == w.page && (x.y - w.y).abs() < 0.5) x.left,
          ].reduce((a, b) => a < b ? a : b);
          for (final w in figures) {
            expect(left(w), closeTo(left(figures.first), 1.2), reason: '$w');
          }
        }
        // The rate they were turned at: once, and not as 76.00.
        _once(p, '76');
        expect(p.words.where((w) => w.text == '76.00'), isEmpty);
      });
    }

    test('the paper in ${theme.label} says what each figure is', () async {
      final p = await _paper(quotationOf(agreedCase, theme: theme));
      expect(
        [
          for (final f in ['1,250,000', '250,000', '16,447', '3,289'])
            _lineOf(p, _once(p, f)),
        ],
        [
          'Total amount PKR 1,250,000',
          'Total per person (5 travellers) PKR 250,000',
          'Total in SAR SAR 16,447',
          'Per person in SAR SAR 3,289',
        ],
      );
      expect(_lineOf(p, _once(p, '76')), 'Exchange rate: 1 SAR = PKR 76');
      final words = _words(p);
      expect(words, isNot(contains('per person ·')));
      expect(words, isNot(contains('equivalent')));
      // What says more than the bars stays: how the total came about.
      expect(words, contains('1,260,080'));
      expect(words, contains('- PKR 10,080'));
    });
  }

  // Two lines are not two prices: the children of a family often pay what the
  // adults pay ("Same as adult" in the visa list).
  for (final theme in DocumentTheme.values) {
    test('${theme.label}: a family that pays one price has its price per '
        'person', () async {
      final p = await _paper(quotationOf(familyCase, theme: theme));
      final words = _words(p);
      expect(words, contains('Total amount PKR 807,880'));
      expect(words, contains('Total per person (4 travellers) PKR 201,970'));
      expect(words, contains('Total in SAR SAR 10,630'));
      expect(words, contains('Per person in SAR SAR 2,658'));
      expect(p.fills.where((f) => f == colourOf(mfNavy)), hasLength(4));
      if (theme == DocumentTheme.premium) {
        // What says more stays: the part of each group.
        expect(words, contains('Adults: 2 × PKR 47,120 = PKR 94,240'));
        expect(words, contains('Children: 2 × PKR 47,120 = PKR 94,240'));
      }
    });
  }

  for (final theme in DocumentTheme.values) {
    test('${theme.label}: rooms of three sizes on the same nights, and the '
        'price per person says that it is an average', () async {
      final words = _words(
        await _paper(
          quotationOf(
            'Rooms of three sizes on the same nights: the price per person is '
            'an average',
            theme: theme,
          ),
        ),
      );
      expect(words, contains('Average per person (9 travellers) PKR 207,776'));
      expect(words, contains('Average per person in SAR SAR 2,734'));
      expect(words, isNot(contains('Total per person')));
    });
  }

  group('a figure that may not be given is left out, never wrong', () {
    test(
      'priced by age: each group keeps its line, no price per person',
      () async {
        final p = await _paper(
          quotationOf(
            'Priced by age: adults, children and an '
            'infant pay different visas, so no one price per person',
          ),
        );
        final words = _words(p);
        expect(words, contains('Adults: 3 × PKR 47,120 = PKR 141,360'));
        expect(words, contains('Children: 2 × PKR 36,480 = PKR 72,960'));
        expect(words, contains('Infants: 1, not charged'));
        expect(words, contains('Other services and charges: PKR 1,024,480'));
        expect(words, contains('Total amount PKR 1,228,800'));
        expect(words, contains('Total in SAR SAR 16,168'));
        expect(words, isNot(contains('er person')));
        expect(p.fills.where((f) => f == colourOf(mfNavy)), hasLength(2));
      },
    );

    test('one traveller: the share is the total', () async {
      final p = await _paper(
        quotationOf('One traveller: the share is the total, said once'),
      );
      expect(_words(p), isNot(contains('er person')));
      expect(p.fills.where((f) => f == colourOf(mfNavy)), hasLength(2));
    });

    test('rupees only: no riyals and no rate, but in the Simple format, whose '
        'lines are all in riyals', () async {
      const air = 'Air tickets priced in rupees only: no riyals, no rate';
      final words = _words(await _paper(quotationOf(air)));
      expect(words, contains('Total amount PKR 590,000'));
      expect(words, contains('Total per person (5 travellers) PKR 118,000'));
      expect(words, isNot(contains('SAR')));
      final simple = _words(
        await _paper(quotationOf(air, theme: DocumentTheme.simple)),
      );
      expect(simple, contains('Total in SAR SAR 7,763'));
      expect(simple, contains('Per person in SAR SAR 1,553'));
    });
  });

  test(
    'riyals and rupees on one quotation: the two parts stay above the bars',
    () async {
      final words = _words(
        await _paper(quotationOf('Riyals and rupees on one quotation')),
      );
      expect(words, contains('Services priced in riyals SAR 16,580.00'));
      expect(words, contains('Services priced in rupees PKR 590,000'));
      expect(words, contains('Total amount PKR 1,850,080'));
      expect(words, contains('Total in SAR SAR 24,343'));
    },
  );

  test(
    'without a second currency or a discount nothing is said above the bars',
    () async {
      const plain =
          'The same without a discount: the riyals are the sum of the lines';
      final premium = _words(await _paper(quotationOf(plain)));
      expect(premium, isNot(contains('priced in')));
      expect(premium, isNot(contains('before discount')));
      final simple = _words(
        await _paper(quotationOf(plain, theme: DocumentTheme.simple)),
      );
      expect(simple, contains('VISA SUBTOTAL SAR 3,100.00'));
      expect(simple, isNot(contains('GROSS TOTAL')));
      expect(simple, isNot(contains('Discount')));
      expect(simple, isNot(contains('PKR 0')));
    },
  );

  test('money received stays, after the bars', () async {
    final c = quotationCase(agreedCase);
    final doc = json.decode(json.encode(c['doc'])) as Map<String, dynamic>;
    (doc['quotation'] as Map<String, dynamic>)['payments'] = [
      {
        'date': '2026-12-20',
        'method': 'Bank',
        'reference': 'TRX-1',
        'amountPkr': 300000,
        'recordedBy': 'Imaginary Rep',
      },
    ];
    for (final theme in DocumentTheme.values) {
      final p = await _paper(openCase({'doc': doc}, theme: theme));
      final words = _words(p);
      expect(words, contains('Total Received PKR 300,000'));
      expect(words, contains('Remaining Balance PKR 950,000'));
      _once(p, '1,250,000');
    }
  });

  // The total is made of lines, and each of them stands on the paper. The
  // Simple format in Urdu had two fixed pages: what found no room on the
  // first (the transport, the tickets) was not printed at all, and its price
  // was in the total.
  for (final theme in DocumentTheme.values) {
    for (final language in DocumentLanguage.values) {
      test('${theme.label}, ${language.label}: every service that is in the '
          'total stands on the paper with its price', () async {
        final p = await _paper(
          quotationOf(
            'Riyals and rupees on one quotation',
            theme: theme,
            language: language,
          ),
        );
        final said = {for (final w in p.words) w.text};
        expect(
          said,
          containsAll([
            ...['Makkah', '7,440.00', 'Madinah', '3,840.00'],
            ...['Visa', '3,100.00', 'transport,', '1,750.00'],
            ...['Ziyarat', '450.00', 'Air,', '590,000'],
          ]),
        );
      });
    }
  }

  test('Simple: under the riyals of a line priced in rupees stand its rupees, '
      'not the same riyals a second time', () async {
    final p = await _paper(
      quotationOf(
        'Riyals and rupees on one quotation',
        theme: DocumentTheme.simple,
      ),
    );
    expect(p.words.where((w) => w.text == '7763.16'), isEmpty);
    final riyals = p.words.firstWhere((w) => w.text == '7,763.16');
    final under = [
      for (final w in p.words)
        if (w.page == riyals.page &&
            w.text == '590,000' &&
            w.y < riyals.y &&
            w.y > riyals.y - 20)
          w,
    ];
    expect(under, hasLength(1));
    expect(under.single.right, closeTo(riyals.right, 1.2));
  });

  // A table taller than a page was never finished: the paper of a large
  // group did not come out at all.
  for (final language in DocumentLanguage.values) {
    test('Simple, ${language.label}: thirty tickets and fifteen payments, '
        'every one on the paper, and the Summary after them', () async {
      final p = await _paper(
        _with(
          quotationOf(
            'Air tickets priced in rupees only: no riyals, no rate',
            theme: DocumentTheme.simple,
            language: language,
          ),
          services: [
            for (var i = 0; i < 30; i++)
              ServiceLine(
                service: 'Imaginary Air S$i',
                route: 'LHE - JED - LHE',
                travelClass: 'Economy',
                basis: RateBasis.perTicket,
                qty: 5,
                rate: 1000.0 + i,
                currency: 'PKR',
              ),
          ],
          payments: [
            for (var i = 0; i < 15; i++)
              QuotationPayment(
                date: DateTime(2026, 12, 20),
                method: 'Bank',
                reference: 'TRX-$i',
                amountPkr: 2100.0 + i,
              ),
          ],
        ),
      );
      final said = {for (final w in p.words) w.text};
      expect(
        said,
        containsAll([
          for (var i = 0; i < 30; i++) 'S$i',
          for (var i = 0; i < 15; i++) '2,${100 + i}',
        ]),
      );
      // 5 × (30 × 1,000 + 435) = PKR 152,175, shared by five.
      final last = p.words.map((w) => w.page).reduce((a, b) => a > b ? a : b);
      expect(last, greaterThan(0));
      expect(_once(p, '152,175').page, last);
      expect(_once(p, '30,435').page, last);
    });
  }

  test('a quotation of one service is one page', () async {
    final d = quotationOf(
      'Air tickets priced in rupees only: no riyals, no rate',
    );
    final paper = buildPremiumQuotationDocument(
      buildQuotationDocumentFromDraft(
        d,
        quotationNo: caseNumber,
        terms: const [
          'This quotation is valid until the date shown above.',
          'Booking is confirmed only after the advance payment is received.',
          'Hotel rooms are subject to availability at the time of booking.',
          'Visa approval is at the discretion of the Saudi authorities.',
        ],
        included: const [
          '10 nights hotel stay in Makkah and Madinah',
          'Umrah visa',
          'Private transport for all sectors',
          'Ziyarat in Makkah and Madinah',
        ],
        excluded: const ['Meals not mentioned', 'Personal expenses'],
      ),
    );
    await paper.save();
    expect(paper.document.pdfPageList.pages, hasLength(1));
  });

  for (final language in DocumentLanguage.values) {
    test('crores and a long label, ${language.label}: every figure whole, on '
        'one line, inside the page', () async {
      const inf = 'An infant nobody charges is not counted';
      final small = quotationOf(
        inf,
        theme: DocumentTheme.premium,
        language: language,
      );
      final d = _with(
        small,
        hotels: [for (final h in small.hotels) h.copyWith(rateSar: 25000000)],
        roe: 77,
      );
      // 100,000,000 + 1,000 riyals at 77.
      final p = await _paper(d);
      for (final f in ['7,700,077,000', '3,850,038,500', '100,001,000']) {
        final w = p.words.lastWhere((w) => w.text == f);
        expect(w.left, greaterThan(28), reason: '$w');
        expect(w.right, lessThan(567), reason: '$w');
        final unit = p.words.where(
          (x) =>
              x.page == w.page &&
              (x.y - w.y).abs() < 0.5 &&
              ((x.left - w.right).abs() < 12 || (w.left - x.right).abs() < 12),
        );
        expect(unit, isNotEmpty, reason: 'its currency stands beside it: $w');
      }
    });
  }
}
