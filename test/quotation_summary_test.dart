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
      () => expect(quotationCases.length, greaterThanOrEqualTo(26)),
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
      expect(words, contains('Price in Saudi Riyal SAR 16,580.00'));
      expect(words, contains('Priced in rupees PKR 590,000'));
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
      expect(premium, isNot(contains('Price in Saudi Riyal')));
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
      final small = quotationOf(inf, language: language);
      final d = QuotationDraft(
        type: small.type,
        clientType: small.clientType,
        header: small.header,
        hotels: [for (final h in small.hotels) h.copyWith(rateSar: 25000000)],
        visas: small.visas,
        transport: small.transport,
        services: small.services,
        payments: const [],
        roe: 77,
        discountType: DiscountType.none,
        discountValue: null,
        theme: DocumentTheme.premium,
        language: language,
        preparedBy: small.preparedBy,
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
