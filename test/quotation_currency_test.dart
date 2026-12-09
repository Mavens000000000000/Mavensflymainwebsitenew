// Multi-currency step 1, quotation money (design 6.1 and the two pure
// B2B checks of 6.4): every formula of design 2.3, the rounding rules,
// the routing of a line to the riyal side or to its own ROE, the PDF
// section rows, the invoice prefill of 2.13 and the payload of 2.12.
//
// All numbers are test inputs or hand-worked expectations, never real
// rates. Pure: no widgets, no network.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/rate_table.dart' show formatRate;
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';

const _since = '2026-12-07T05:05:00.000Z';

/// SAR 3,600: 1 room x 4 nights x 900.
HotelLine hotel3600() => HotelLine(
      city: 'Makkah',
      hotel: 'Test Hotel Makkah',
      roomType: 'Double',
      rooms: 1,
      checkIn: DateTime(2026, 12, 10),
      checkOut: DateTime(2026, 12, 14),
      rateSar: 900,
      basis: RateBasis.perRoom,
    );

const rupeeLine = TransportLine(
  service: 'Lahore pickup',
  route: 'LHE',
  qty: 1,
  rate: 150000,
  currency: 'PKR',
);

const usdLine = TransportLine(
  service: 'Dubai transfer',
  route: 'DXB',
  vehicle: 'Sedan',
  qty: 1,
  rate: 500,
  currency: 'USD',
);

const aedService = ServiceLine(
  service: 'Desert safari',
  route: 'Dubai',
  qty: 1,
  rate: 300,
  currency: 'AED',
);

QuotationDraft draft({
  List<HotelLine>? hotels,
  List<VisaLine> visas = const [],
  List<TransportLine> transport = const [],
  List<ServiceLine> services = const [],
  double roe = 76.5,
  DiscountType discountType = DiscountType.none,
  double? discountValue,
  QuotationClientType clientType = QuotationClientType.b2c,
  Map<String, double> currencyRoe = const {},
  Map<String, AgencyRoeSnapshot> agencyRoe = const {},
  BelowAgencyOk? belowAgencyOk,
  String customer = 'Ayesha Ali',
  String agentOrAgency = '',
  String agentCode = '',
}) =>
    QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: clientType,
      header: QuotationHeader(
        clientType: clientType,
        customer: customer,
        contact: '+92 300 1112222',
        adults: 2,
        agentOrAgency: agentOrAgency,
        agentCode: agentCode,
      ),
      hotels: hotels ?? [hotel3600()],
      visas: visas,
      transport: transport,
      services: services,
      payments: const [],
      roe: roe,
      discountType: discountType,
      discountValue: discountValue,
      theme: DocumentTheme.premium,
      language: DocumentLanguage.english,
      preparedBy: 'Test',
      currencyRoe: currencyRoe,
      agencyRoe: agencyRoe,
      belowAgencyOk: belowAgencyOk,
    );

QuotationPricing live(QuotationDraft d) => liveQuotationPricing(
      hotels: d.hotels,
      visas: d.visas,
      transport: d.transport,
      services: d.services,
      roe: d.roe,
      discountType: d.discountType,
      discountValue: d.discountValue,
      currencyRoe: d.currencyRoe,
    );

DocumentPriceSummary printed(QuotationDraft d) => buildQuotationPricing(
      hotels: d.hotels,
      visas: d.visas,
      transport: d.transport,
      services: d.services,
      roe: d.roe,
      discountType: d.discountType,
      discountValue: d.discountValue,
      payments: d.payments,
      currencyRoe: d.currencyRoe,
    );

/// Every figure of an on-screen pricing, in a fixed order.
List<Object> figures(QuotationPricing p) => [
      p.hotelSubtotalSar,
      p.visaSubtotalSar,
      p.transportSubtotalSar,
      p.otherSubtotalSar,
      p.grossTotalSar,
      p.sarInPkr,
      p.pkrItems,
      p.grossTotalPkr,
      p.grossTotalSarEquivalent,
      p.discountPkr,
      p.discountWasClamped,
      p.netTotalPkr,
      p.netTotalSar,
      [for (final c in p.otherCurrencies) '${c.code} ${c.subtotal} ${c.roe}'],
    ];

Map<String, dynamic> pricingOf(QuotationDraft d) =>
    d.toJson()['pricing'] as Map<String, dynamic>;

/// The native engine's write: `ref.set(doc, { merge: true })`
/// (functions/quotation-native.js:364). Maps merge key by key at every
/// depth; anything else (lists included) is replaced.
Map<String, dynamic> mergeLikeServer(
  Map<String, dynamic> stored,
  Map<String, dynamic> incoming,
) {
  final out = Map<String, dynamic>.from(stored);
  incoming.forEach((key, value) {
    final old = out[key];
    out[key] = value is Map<String, dynamic> && old is Map<String, dynamic>
        ? mergeLikeServer(old, value)
        : value;
  });
  return out;
}

/// A payload as Firestore hands it back: decoded JSON.
Map<String, dynamic> roundTripJson(Map<String, dynamic> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

void main() {
  group('riyal and rupee only (regression)', () {
    final d = draft(transport: const [rupeeLine]);

    test('hotel SAR 3,600 + PKR 150,000 at 76.50: gross and NET 425,400', () {
      final p = live(d);
      expect(p.otherCurrencies, isEmpty);
      expect(p.grossTotalPkr.round(), 425400);
      expect(p.netTotalPkr.round(), 425400);
      expect(p.sarInPkr.round() + p.pkrItems.round(), 425400);
      final pricing = pricingOf(d);
      expect(pricing['grossTotalSar'], 5560.78);
      expect(pricing['netTotalSar'], 5560.78);
      expect(pricing['grossTotalPkr'], 425400.0);
      expect(pricing['netTotalPkr'], 425400.0);
    });

    test('the pricing keys are exactly the ones saved before step 1', () {
      // The figures stored for this draft by the code before step 1
      // (test/fixtures/mc_saved_quotations.json, case 2).
      expect(pricingOf(d), {
        'roe': 76.5,
        'discountType': 'None',
        'discountValue': null,
        'discBlank': true,
        'grossTotalSar': 5560.78,
        'grossTotalPkr': 425400.0,
        'netTotalSar': 5560.78,
        'netTotalPkr': 425400.0,
      });
    });

    test('rates for codes no line uses change no figure, bit for bit', () {
      final withRates = live(draft(
        transport: const [rupeeLine],
        currencyRoe: const {'USD': 280, 'AED': 78},
      ));
      expect(figures(withRates), figures(live(d)));
      // Every discount type, too.
      for (final (type, value) in const [
        (DiscountType.percentage, 5.0),
        (DiscountType.sarAmount, 100.0),
        (DiscountType.pkrAmount, 1000.0),
        (DiscountType.roundToTotal, 420000.0),
      ]) {
        final a = draft(
          transport: const [rupeeLine],
          discountType: type,
          discountValue: value,
        );
        final b = draft(
          transport: const [rupeeLine],
          discountType: type,
          discountValue: value,
          currencyRoe: const {'USD': 280, 'AED': 78},
        );
        expect(figures(live(b)), figures(live(a)), reason: '$type');
        expect(pricingOf(b)['netTotalPkr'], pricingOf(a)['netTotalPkr']);
      }
    });
  });

  group('multi-currency (design 2.3)', () {
    QuotationDraft multi({
      DiscountType discountType = DiscountType.none,
      double? discountValue,
    }) =>
        draft(
          transport: const [rupeeLine, usdLine],
          services: const [aedService],
          currencyRoe: const {'USD': 280, 'AED': 78},
          discountType: discountType,
          discountValue: discountValue,
        );

    test('each foreign code converts at its own ROE', () {
      final p = live(multi());
      expect(
        [for (final c in p.otherCurrencies) (c.code, c.subtotal, c.roe)],
        [('USD', 500.0, 280.0), ('AED', 300.0, 78.0)],
      );
      expect([for (final c in p.otherCurrencies) c.inPkr], [140000.0, 23400.0]);
      expect(p.grossTotalPkr.round(), 588800);
      // The riyal side is the riyals and rupees only.
      expect(p.grossTotalSar, closeTo(5560.784313725, 1e-6));
      final pricing = pricingOf(multi());
      // Stored: the riyal equivalent of the whole gross, 588,800 / 76.5.
      expect(pricing['grossTotalSar'], 7696.73);
      expect(pricing['grossTotalPkr'], 588800.0);
      expect(pricing['netTotalPkr'], 588800.0);
    });

    test('5% discount: 29,440 off, NET 559,360, NET in riyals 7,311.90', () {
      final d = multi(discountType: DiscountType.percentage, discountValue: 5);
      final p = live(d);
      expect(p.discountPkr.round(), 29440);
      expect(p.netTotalPkr.round(), 559360);
      expect(pricingOf(d)['netTotalSar'], 7311.9);
      expect(pricingOf(d)['netTotalPkr'], 559360.0);
    });

    test('SAR Amount 100 is 100 x the riyal ROE: 7,650 off, NET 581,150', () {
      final p = live(
          multi(discountType: DiscountType.sarAmount, discountValue: 100));
      expect(p.discountPkr.round(), 7650);
      expect(p.netTotalPkr.round(), 581150);
    });

    test('Round To Total 580,000: 8,800 off, NET 580,000', () {
      final p = live(
          multi(discountType: DiscountType.roundToTotal, discountValue: 580000));
      expect(p.discountPkr.round(), 8800);
      expect(p.netTotalPkr.round(), 580000);
    });

    test('PKR Amount 1,000: NET 587,800', () {
      final p = live(
          multi(discountType: DiscountType.pkrAmount, discountValue: 1000));
      expect(p.netTotalPkr.round(), 587800);
    });

    test('a percentage above 100 is bounded as today: NET 0', () {
      final p = live(
          multi(discountType: DiscountType.percentage, discountValue: 150));
      expect(p.discountWasClamped, isTrue);
      expect(p.netTotalPkr, 0);
      expect(pricingOf(multi(
        discountType: DiscountType.percentage,
        discountValue: 150,
      ))['netTotalPkr'], 0.0);
    });

    test('stored grossTotalSar x roe == grossTotalPkr', () {
      final p = live(multi());
      expect(p.grossTotalSarEquivalent * p.roe, closeTo(p.grossTotalPkr, 1e-6));
    });
  });

  group('rounding (design 2.3)', () {
    test('USD 120.50 x 3 at 280.25: 101,310.375, only the total rounded', () {
      final d = draft(
        hotels: const [],
        transport: const [
          TransportLine(
            service: 'Coach',
            qty: 3,
            rate: 120.50,
            currency: 'USD',
          ),
        ],
        currencyRoe: const {'USD': 280.25},
      );
      final p = live(d);
      expect(p.otherCurrencies.single.subtotal, 361.5);
      expect(p.otherCurrencies.single.inPkr, 101310.375);
      expect(p.grossTotalPkr, 101310.375);
      expect(pricingOf(d)['grossTotalPkr'], 101310.0);
      expect(pricingOf(d)['netTotalPkr'], 101310.0);
    });

    test('USD 1.50 at 281: 421.5 rounds half away from zero to 422', () {
      final d = draft(
        hotels: const [],
        transport: const [
          TransportLine(service: 'Porter', qty: 1, rate: 1.5, currency: 'USD'),
        ],
        currencyRoe: const {'USD': 281},
      );
      expect(live(d).grossTotalPkr, 421.5);
      expect(pricingOf(d)['netTotalPkr'], 422.0);
    });

    test('a rate of 74.9235 is kept and printed as typed', () {
      final d = draft(transport: const [rupeeLine], roe: 74.9235);
      expect(pricingOf(d)['roe'], 74.9235);
      expect(formatRate(74.9235), '74.9235');
      final rows = buildQuotationSections(
        hotels: d.hotels,
        visas: d.visas,
        transport: d.transport,
        services: d.services,
        roe: d.roe,
      );
      expect(rows[1].lines.single.rateLabel, 'PKR 150000 @ 74.9235');
    });
  });

  group('routing (design 2.2, 2.3)', () {
    test('a USD line without an ROE counts as riyals, as today', () {
      final p = live(draft(hotels: const [], transport: const [usdLine]));
      expect(p.otherCurrencies, isEmpty);
      expect(p.transportSubtotalSar, 500);
      expect(p.grossTotalPkr, 500 * 76.5);
    });

    test('the same line with currencyRoe USD 280 converts at 280', () {
      final p = live(draft(
        hotels: const [],
        transport: const [usdLine],
        currencyRoe: const {'USD': 280},
      ));
      expect(p.transportSubtotalSar, 0);
      expect(p.otherCurrencies.single.code, 'USD');
      expect(p.grossTotalPkr, 140000);
    });

    test('a line stored as "usd" is a USD line (codes normalised)', () {
      final p = live(draft(
        hotels: const [],
        transport: const [
          TransportLine(service: 'Transfer', qty: 1, rate: 500, currency: 'usd'),
        ],
        services: const [
          ServiceLine(service: 'Tour', qty: 1, rate: 300, currency: ' aed '),
        ],
        currencyRoe: const {'USD': 280, 'AED': 78},
      ));
      expect([for (final c in p.otherCurrencies) c.code], ['USD', 'AED']);
      expect(p.grossTotalPkr, 163400);
    });

    test('an EUR line is always riyals; a PKR line never joins the others',
        () {
      final p = live(draft(
        hotels: const [],
        transport: const [
          TransportLine(service: 'Euro coach', qty: 1, rate: 100, currency: 'EUR'),
          rupeeLine,
        ],
        currencyRoe: const {'EUR': 300, 'PKR': 1, 'USD': 280},
      ));
      expect(p.otherCurrencies, isEmpty);
      expect(p.transportSubtotalSar, closeTo(100 + 150000 / 76.5, 1e-9));
    });

    test('foreignCurrenciesInUse: USD, AED, then others A-Z; blank names out',
        () {
      expect(
        foreignCurrenciesInUse(
          transport: const [
            TransportLine(service: 'G', qty: 1, rate: 1, currency: 'GBP'),
            TransportLine(service: 'E', qty: 1, rate: 1, currency: 'EUR'),
            TransportLine(service: 'U', qty: 1, rate: 1, currency: 'usd'),
            TransportLine(service: '  ', qty: 1, rate: 1, currency: 'CHF'),
          ],
          services: const [
            ServiceLine(service: 'A', qty: 1, rate: 1, currency: 'AED'),
            ServiceLine(service: 'P', qty: 1, rate: 1, currency: 'PKR'),
            ServiceLine(service: 'S', qty: 1, rate: 1, currency: 'SAR'),
          ],
        ),
        ['USD', 'AED', 'EUR', 'GBP'],
      );
    });

    test('a blank-name line is excluded from the totals and the codes', () {
      const blank = TransportLine(qty: 1, rate: 500, currency: 'USD');
      final p = live(draft(
        hotels: const [],
        transport: const [blank],
        currencyRoe: const {'USD': 280},
      ));
      expect(p.otherCurrencies, isEmpty);
      expect(p.grossTotalPkr, 0);
      expect(
        foreignCurrenciesInUse(transport: const [blank], services: const []),
        isEmpty,
      );
    });

    test('currenciesWithoutRoe lists dollar and dirham codes with no ROE', () {
      expect(
        currenciesWithoutRoe(
          transport: const [usdLine],
          services: const [
            aedService,
            ServiceLine(service: 'E', qty: 1, rate: 1, currency: 'EUR'),
          ],
          currencyRoe: const {'USD': 280},
        ),
        ['AED'],
      );
    });

    test('riyalLinesSubtotal: riyal lines and old foreign lines only', () {
      expect(
        riyalLinesSubtotal(
          hotels: [hotel3600()],
          visas: const [VisaLine(visaType: 'Umrah', pax: 2, rateSar: 500)],
          transport: const [
            rupeeLine,
            usdLine,
            TransportLine(service: 'Bus', qty: 1, rate: 100),
          ],
          services: const [
            aedService,
            ServiceLine(service: 'E', qty: 1, rate: 50, currency: 'EUR'),
          ],
          currencyRoe: const {'USD': 280},
        ),
        // 3,600 + 1,000 + 100 + AED 300 (no ROE) + EUR 50.
        5050,
      );
    });
  });

  group('PDF section rows (design 2.3)', () {
    test('USD 500 at 280 with R 76.50, beside an unchanged rupee row', () {
      final d = draft(
        transport: const [rupeeLine, usdLine],
        currencyRoe: const {'USD': 280},
      );
      final sections = buildQuotationSections(
        hotels: d.hotels,
        visas: d.visas,
        transport: d.transport,
        services: d.services,
        roe: d.roe,
        currencyRoe: d.currencyRoe,
      );
      final transport = sections[1];
      final rupee = transport.lines[0];
      final usd = transport.lines[1];
      expect(rupee.rateLabel, 'PKR 150000 @ 76.50');
      expect(usd.rateLabel, 'USD 500 @ 280');
      expect(usd.amountSar, closeTo(1830.065, 0.001));
      expect(usd.amountSar, 500 * 280 / 76.5);
      expect(usd.amountNote, 'PKR 140,000');
      expect(transport.subtotalSar, rupee.amountSar! + usd.amountSar!);
    });

    test('the rupee row prints the riyal ROE as before', () {
      String rupeeRow(double roe) => buildQuotationSections(
            hotels: const [],
            visas: const [],
            transport: const [rupeeLine],
            services: const [],
            roe: roe,
          ).single.lines.single.rateLabel;
      expect(rupeeRow(76.5), 'PKR 150000 @ 76.50');
      expect(rupeeRow(77), 'PKR 150000 @ 77');
      expect(rupeeRow(74.9235), 'PKR 150000 @ 74.9235');
    });

    test('an AED service row converts at its own ROE', () {
      final row = buildQuotationSections(
        hotels: const [],
        visas: const [],
        transport: const [],
        services: const [aedService],
        roe: 76.5,
        currencyRoe: const {'AED': 78},
      ).single.lines.single;
      expect(row.rateLabel, 'AED 300 @ 78');
      expect(row.amountNote, 'PKR 23,400');
      expect(row.amountSar, 300 * 78 / 76.5);
    });
  });

  test('the stored total always equals the printed total', () {
    for (final d in [
      draft(transport: const [rupeeLine]),
      draft(
        transport: const [rupeeLine, usdLine],
        services: const [aedService],
        currencyRoe: const {'USD': 280, 'AED': 78},
        discountType: DiscountType.percentage,
        discountValue: 5,
      ),
      draft(
        transport: const [usdLine],
        discountType: DiscountType.sarAmount,
        discountValue: 100,
      ),
      draft(
        transport: const [usdLine],
        services: const [aedService],
        currencyRoe: const {'USD': 280.25, 'AED': 78.0001},
        discountType: DiscountType.roundToTotal,
        discountValue: 300000,
        roe: 74.9235,
      ),
    ]) {
      final a = live(d);
      final b = printed(d);
      expect(b.grossTotalSar, a.grossTotalSar);
      expect(b.sarInPkr, a.sarInPkr);
      expect(b.grossTotalPkr, a.grossTotalPkr);
      expect(b.discountPkr, a.discountPkr);
      expect(b.netTotalPkr, a.netTotalPkr);
      expect(b.netTotalSar, a.netTotalSar);
      expect(
        [for (final c in b.otherCurrencies) '${c.code} ${c.subtotal} ${c.roe}'],
        [for (final c in a.otherCurrencies) '${c.code} ${c.subtotal} ${c.roe}'],
      );
    }
  });

  group('quotation to invoice (design 2.13)', () {
    test('the multi-currency example: each line at its own ROE', () {
      final d = draft(
        transport: const [rupeeLine, usdLine],
        services: const [aedService],
        currencyRoe: const {'USD': 280, 'AED': 78},
      );
      final inv = quotationToInvoicePrefill(d, quotationNo: 'MF-QTN-TEST-1');
      expect(inv.items.map((i) => i.unitPkr), [275400, 150000, 140000, 23400]);
      expect(inv.discountPkr, 0);
      expect(inv.totalPkr, inv.quotationNetPkr);
      expect(inv.totalPkr, 588800);
      expect(
        inv.notes,
        'Created from quotation MF-QTN-TEST-1 - ROE 1 SAR = PKR 76.50. '
        '1 USD = PKR 280. 1 AED = PKR 78.',
      );
    });

    test('with a discount the invoice still equals the NET', () {
      final d = draft(
        transport: const [rupeeLine, usdLine],
        services: const [aedService],
        currencyRoe: const {'USD': 280, 'AED': 78},
        discountType: DiscountType.percentage,
        discountValue: 5,
      );
      final inv = quotationToInvoicePrefill(d, quotationNo: 'MF-QTN-TEST-1');
      expect(inv.totalPkr, 559360);
      expect(inv.quotationNetPkr, 559360);
      expect(inv.discountPkr, 29440);
    });

    test('an old USD line without an ROE invoices at x 76.50, as today', () {
      final inv = quotationToInvoicePrefill(
        draft(transport: const [usdLine]),
        quotationNo: 'MF-QTN-TEST-1',
      );
      expect(inv.items.map((i) => i.unitPkr), [275400, 38250]);
      expect(
        inv.notes,
        'Created from quotation MF-QTN-TEST-1 - ROE 1 SAR = PKR 76.50.',
      );
    });

    test('the riyal ROE prints as typed: 74.9235 and 80', () {
      expect(
        quotationToInvoicePrefill(draft(roe: 74.9235), quotationNo: 'Q-1')
            .notes,
        'Created from quotation Q-1 - ROE 1 SAR = PKR 74.9235.',
      );
      expect(
        quotationToInvoicePrefill(draft(roe: 80), quotationNo: 'Q-1').notes,
        'Created from quotation Q-1 - ROE 1 SAR = PKR 80.',
      );
    });

    test('printed currency lines and the invoice: 422 + 116 under 537', () {
      final d = draft(
        hotels: const [],
        transport: const [
          TransportLine(service: 'Porter', qty: 1, rate: 1.5, currency: 'USD'),
        ],
        services: const [
          ServiceLine(service: 'Water', qty: 1, rate: 1.5, currency: 'AED'),
        ],
        roe: 77,
        currencyRoe: const {'USD': 281, 'AED': 77},
      );
      expect(pricingOf(d)['grossTotalPkr'], 537.0);
      final inv = quotationToInvoicePrefill(d, quotationNo: 'Q-2');
      // The remainder goes into the largest line (USD 421 there).
      expect(inv.items.map((i) => i.unitPkr), [421, 116]);
      expect(inv.totalPkr, 537);
    });
  });

  group('B2B with a dollar line (design 6.4)', () {
    QuotationDraft b2(QuotationClientType type) => draft(
          clientType: type,
          customer: 'Bilal Khan',
          agentOrAgency: type == QuotationClientType.b2b ? 'Al Noor Travels' : '',
          agentCode: type == QuotationClientType.b2b ? 'AGT-07' : '',
          transport: const [usdLine],
          currencyRoe: const {'USD': 280},
          discountType: DiscountType.percentage,
          discountValue: 5,
        );

    test('a B2B quotation prices exactly like the same B2C one', () {
      final b2b = b2(QuotationClientType.b2b);
      final b2c = b2(QuotationClientType.b2c);
      expect(figures(live(b2b)), figures(live(b2c)));
      expect(pricingOf(b2b), pricingOf(b2c));
      final pb = printed(b2b);
      final pc = printed(b2c);
      expect(pb.netTotalPkr, pc.netTotalPkr);
      expect(pb.grossTotalPkr, pc.grossTotalPkr);
    });

    test('the B2B invoice: the agency, the ROE sentence, the suffix, then '
        'the traveller and agent code', () {
      final inv = quotationToInvoicePrefill(
        b2(QuotationClientType.b2b),
        quotationNo: 'MF-QTN-TEST-2',
      );
      expect(inv.partyType, 'b2b');
      expect(inv.customerName, 'Al Noor Travels');
      expect(inv.agencyName, 'Al Noor Travels');
      expect(
        inv.notes,
        'Created from quotation MF-QTN-TEST-2 - ROE 1 SAR = PKR 76.50. '
        '1 USD = PKR 280. Traveller: Bilal Khan - Agent code: AGT-07.',
      );
      expect(inv.totalPkr, inv.quotationNetPkr);
    });
  });

  group('payload (design 2.12)', () {
    final full = draft(
      transport: const [usdLine],
      services: const [aedService],
      currencyRoe: const {'USD': 280, 'AED': 78},
      agencyRoe: const {
        'SAR': AgencyRoeSnapshot(roe: 76.5, since: _since),
        'USD': AgencyRoeSnapshot(roe: 286.5, since: _since),
        'AED': AgencyRoeSnapshot(roe: 78, since: _since),
      },
      belowAgencyOk: const BelowAgencyOk(
        byName: 'CEO',
        at: '2026-12-08T06:12:00.000Z',
        roes: {'USD': 280},
      ),
    );

    test('a riyal and rupee draft writes none of the three keys', () {
      final pricing = pricingOf(draft(transport: const [rupeeLine]));
      expect(pricing.containsKey('currencyRoe'), isFalse);
      expect(pricing.containsKey('agencyRoe'), isFalse);
      expect(pricing.containsKey('belowAgencyOk'), isFalse);
    });

    test('with them, the shape of design 2.12', () {
      expect(pricingOf(full), {
        'roe': 76.5,
        'discountType': 'None',
        'discountValue': null,
        'discBlank': true,
        // 3,600 x 76.5 + 140,000 + 23,400 = 438,800; / 76.5.
        'grossTotalSar': 5735.95,
        'grossTotalPkr': 438800.0,
        'netTotalSar': 5735.95,
        'netTotalPkr': 438800.0,
        'currencyRoe': {'USD': 280.0, 'AED': 78.0},
        'agencyRoe': {
          'SAR': {'roe': 76.5, 'since': _since},
          'USD': {'roe': 286.5, 'since': _since},
          'AED': {'roe': 78.0, 'since': _since},
        },
        'belowAgencyOk': {
          'byName': 'CEO',
          'at': '2026-12-08T06:12:00.000Z',
          'roes': {'USD': 280.0},
        },
      });
    });

    test('fromJson(toJson(x)) round-trips all three', () {
      final back = QuotationDraft.fromJson(
        roundTripJson(full.toJson()),
        quotationNo: 'MFLY-UMR-2026-0001',
      );
      expect(back.currencyRoe, {'USD': 280.0, 'AED': 78.0});
      expect(
        {for (final e in back.agencyRoe.entries) e.key: (e.value.roe, e.value.since)},
        {
          'SAR': (76.5, _since),
          'USD': (286.5, _since),
          'AED': (78.0, _since),
        },
      );
      expect(back.belowAgencyOk?.byName, 'CEO');
      expect(back.belowAgencyOk?.at, '2026-12-08T06:12:00.000Z');
      expect(back.belowAgencyOk?.roes, {'USD': 280.0});
      expect(back.toJson(), full.toJson());
    });

    test('junk values read as absent and never throw', () {
      for (final junk in <Object?>[
        'USD 280',
        [280],
        -1,
        0,
        {'USD': '280'},
        {'USD': -280},
        {'USD': [280]},
        {'USD': null},
        {'USD': double.nan},
        {'USD': double.infinity},
      ]) {
        final json = roundTripJsonSafe(full.toJson());
        final pricing = json['pricing'] as Map<String, dynamic>;
        pricing['currencyRoe'] = junk;
        pricing['agencyRoe'] = junk is Map
            ? {for (final e in junk.entries) e.key: {'roe': e.value, 'since': 5}}
            : junk;
        pricing['belowAgencyOk'] = junk;
        final back = QuotationDraft.fromJson(json, quotationNo: 'Q-1');
        expect(back.currencyRoe, isEmpty, reason: '$junk');
        expect(back.agencyRoe, isEmpty, reason: '$junk');
        expect(back.belowAgencyOk, isNull, reason: '$junk');
        // Priced as riyals, as a payload without the keys.
        expect(live(back).otherCurrencies, isEmpty);
      }
      // An OK whose roes hold junk, or nothing, is no OK.
      for (final roes in <Object?>[
        {'USD': 'x'},
        {'USD': -1},
        const <String, Object?>{},
        'USD',
      ]) {
        final json = roundTripJsonSafe(full.toJson());
        ((json['pricing'] as Map<String, dynamic>)['belowAgencyOk']
            as Map<String, dynamic>)['roes'] = roes;
        expect(
          QuotationDraft.fromJson(json, quotationNo: 'Q-1').belowAgencyOk,
          isNull,
          reason: '$roes',
        );
      }
      // A snapshot without its date, or with a text rate, is absent.
      final json = roundTripJsonSafe(full.toJson());
      (json['pricing'] as Map<String, dynamic>)['agencyRoe'] = {
        'SAR': {'roe': 76.5},
        'USD': {'roe': '286.5', 'since': _since},
        'AED': {'roe': 78, 'since': _since},
      };
      expect(
        QuotationDraft.fromJson(json, quotationNo: 'Q-1').agencyRoe.keys,
        ['AED'],
      );
    });

    test('the autosave store keeps all three through save and load', () {
      final slots = <String, String>{};
      final store = QuotationDraftStore(
        read: (k) => slots[k],
        write: (k, v) => slots[k] = v,
      );
      expect(store.save('Staff One', full, step: 3), isTrue);
      final back = store.load('Staff One')!.draft;
      expect(back.currencyRoe, full.currencyRoe);
      expect(back.agencyRoe.keys, full.agencyRoe.keys);
      expect(back.agencyRoe['USD']?.roe, 286.5);
      expect(back.agencyRoe['USD']?.since, _since);
      expect(back.belowAgencyOk?.roes, {'USD': 280.0});
      expect(back.belowAgencyOk?.byName, 'CEO');
      expect(live(back).netTotalPkr, live(full).netTotalPkr);
    });

    test('entries for a code no line uses are dropped on read', () {
      final json = roundTripJsonSafe(draft(transport: const [rupeeLine]).toJson());
      final pricing = json['pricing'] as Map<String, dynamic>;
      pricing['currencyRoe'] = {'USD': 280.0, 'AED': 78.0};
      pricing['agencyRoe'] = {
        'SAR': {'roe': 76.5, 'since': _since},
        'USD': {'roe': 286.5, 'since': _since},
      };
      final back = QuotationDraft.fromJson(json, quotationNo: 'Q-1');
      expect(back.currencyRoe, isEmpty);
      expect(back.agencyRoe.keys, ['SAR']);
      expect(live(back).grossTotalPkr.round(), 425400);
    });

    test('an owner OK whose roes differ from the loaded ROEs is dropped', () {
      final json = roundTripJsonSafe(full.toJson());
      ((json['pricing'] as Map<String, dynamic>)['currencyRoe']
          as Map<String, dynamic>)['USD'] = 279.5;
      expect(
        QuotationDraft.fromJson(json, quotationNo: 'Q-1').belowAgencyOk,
        isNull,
      );
      // The same OK still matching its ROE is kept.
      expect(
        QuotationDraft.fromJson(roundTripJsonSafe(full.toJson()),
                quotationNo: 'Q-1')
            .belowAgencyOk,
        isNotNull,
      );
      // An OK for SAR checks the riyal ROE.
      final sarOk = draft(
        transport: const [rupeeLine],
        roe: 76,
        agencyRoe: const {'SAR': AgencyRoeSnapshot(roe: 76.5, since: _since)},
        belowAgencyOk: const BelowAgencyOk(
          byName: 'CEO',
          at: '2026-12-08T06:12:00.000Z',
          roes: {'SAR': 76},
        ),
      );
      expect(
        QuotationDraft.fromJson(roundTripJsonSafe(sarOk.toJson()),
                quotationNo: 'Q-1')
            .belowAgencyOk
            ?.roes,
        {'SAR': 76.0},
      );
      final moved = roundTripJsonSafe(sarOk.toJson());
      (moved['pricing'] as Map<String, dynamic>)['roe'] = 76.25;
      expect(
        QuotationDraft.fromJson(moved, quotationNo: 'Q-1').belowAgencyOk,
        isNull,
      );
    });

    test('a store that merges like the server never brings a rate back', () {
      // Save 1: a USD 500 line at 280 (the agency ROE that day).
      final first = draft(
        transport: const [usdLine],
        currencyRoe: const {'USD': 280},
        agencyRoe: const {
          'SAR': AgencyRoeSnapshot(roe: 76.5, since: _since),
          'USD': AgencyRoeSnapshot(roe: 280, since: _since),
        },
      );
      var stored = roundTripJsonSafe(first.toJson());
      // Save 2: the line removed. The builder sends no USD rate for a
      // code no line uses, and the merge keeps the stored one.
      final second = draft(
        agencyRoe: const {
          'SAR': AgencyRoeSnapshot(roe: 76.5, since: _since),
        },
      );
      stored = mergeLikeServer(stored, roundTripJsonSafe(second.toJson()));
      final pricing = stored['pricing'] as Map<String, dynamic>;
      expect(pricing['currencyRoe'], {'USD': 280.0});
      expect((pricing['agencyRoe'] as Map)['USD'], {'roe': 280.0, 'since': _since});
      // Read back: the stale USD entries are gone.
      final reopened = QuotationDraft.fromJson(stored, quotationNo: 'Q-1');
      expect(reopened.currencyRoe, isEmpty);
      expect(reopened.agencyRoe.keys, ['SAR']);
      // A USD line added again is priced only at the rate the builder
      // gives it (today's agency ROE, 286.50, with a fresh snapshot):
      const later = '2026-12-09T05:05:00.000Z';
      final third = QuotationDraft(
        type: reopened.type,
        clientType: reopened.clientType,
        header: reopened.header,
        hotels: reopened.hotels,
        visas: reopened.visas,
        transport: const [usdLine],
        services: reopened.services,
        payments: reopened.payments,
        roe: reopened.roe,
        discountType: reopened.discountType,
        discountValue: reopened.discountValue,
        theme: reopened.theme,
        language: reopened.language,
        preparedBy: reopened.preparedBy,
        currencyRoe: {...reopened.currencyRoe, 'USD': 286.5},
        agencyRoe: {
          ...reopened.agencyRoe,
          'USD': const AgencyRoeSnapshot(roe: 286.5, since: later),
        },
      );
      stored = mergeLikeServer(stored, roundTripJsonSafe(third.toJson()));
      final last = QuotationDraft.fromJson(stored, quotationNo: 'Q-1');
      expect(last.currencyRoe, {'USD': 286.5});
      expect(last.agencyRoe['USD']?.roe, 286.5);
      expect(last.agencyRoe['USD']?.since, later);
      expect(live(last).otherCurrencies.single.inPkr, 500 * 286.5);
    });
  });
}

/// [roundTripJson], spelled out for the tests that edit the copy.
Map<String, dynamic> roundTripJsonSafe(Map<String, dynamic> m) =>
    roundTripJson(m);
