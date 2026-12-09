// A supplier's quote, in rupees — or an honest refusal to guess.
//
// The bug these pin: a Makkah hotel quotes SAR 1,500 and the desk read
// the 1,500 as rupees. The customer was quoted applyMargin(1500, 10%) =
// PKR 1,650 for a stay costing PKR 111,000, and the vendor bill posted
// PKR 1,500 to Accounts Payable — short by PKR 109,500 on one booking.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/fx.dart';
import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/data/models/margin.dart';
import 'package:mavensfly/data/models/vendor.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';
import 'package:mavensfly/features/procurement/quote_comparison.dart';

VendorQuote q({
  String id = 'q1',
  String vendorId = 'v1',
  int rate = 0,
  int ratePkr = 0,
  String currency = 'PKR',
  bool available = true,
  String status = 'pending',
}) =>
    VendorQuote(
      id: id,
      requestNumber: 'MF-REQ-FX-1',
      vendorId: vendorId,
      vendorName: 'Supplier $vendorId',
      available: available,
      rate: rate,
      ratePkr: ratePkr,
      currency: currency,
      status: status,
    );

void main() {
  // SAR 74, as the Margins & currency dialog writes it into
  // settings/currencyRates. NOT settings/currency (lowercase, 74.5),
  // which is the storefront's table and runs the other way.
  const table = FxRates({'SAR': 74, 'USD': 278});

  group('costOf', () {
    test('a rupee quote is its own number, unconverted', () {
      final c = costOf(q(rate: 150000), table);
      expect(c, isA<CostInPkr>());
      expect((c as CostInPkr).pkr, 150000);
      expect(c.basis, FxBasis.native);
      expect(c.isConverted, isFalse);
    });

    test('a blank currency is not rupees — nobody knows it yet', () {
      // Decision 8: an empty Currency cell is never read as PKR. With no
      // pick and no usual currency behind it, the cost is unknown.
      final c = costOf(q(rate: 150000, currency: ''), table);
      expect(c, isA<CostUnknown>());
      expect((c as CostUnknown).why, UnknownCost.noCurrency);
    });

    test("the server's stamp wins over the live table", () {
      // Taken at pull time against the table as it stood then. Re-deriving
      // it later would restate a supplier's cost every time an admin
      // edits a rate.
      final c = costOf(q(rate: 1500, currency: 'SAR', ratePkr: 111000), table);
      expect((c as CostInPkr).pkr, 111000);
      expect(c.basis, FxBasis.stamped);
    });

    test('with no stamp, it converts from the table', () {
      final c = costOf(q(rate: 1500, currency: 'SAR'), table);
      expect((c as CostInPkr).pkr, 111000); // 1500 * 74
      expect(c.basis, FxBasis.converted);
      expect(c.rateUsed, 74);
    });

    test('a stamped ZERO falls through rather than winning', () {
      // vendor-pull.js:87 writes ratePkr = 0 for a currency its table
      // has no rate for. A zero there is the server failing to convert,
      // not a price.
      final c = costOf(q(rate: 1500, currency: 'SAR', ratePkr: 0), table);
      expect((c as CostInPkr).pkr, 111000);
      expect(c.basis, FxBasis.converted);
    });

    test('an unknown currency is UNKNOWN, never zero', () {
      final c = costOf(q(rate: 1500, currency: 'EUR'), table);
      expect(c, isA<CostUnknown>());
      expect((c as CostUnknown).why, UnknownCost.noFxRate);
      // The message names the currency and the next action, because "—"
      // in a price column starts a support conversation.
      expect(c.message, contains('EUR'));
      expect(c.message, contains('Currencies and rates'));
    });

    test('no number yet is not a zero either', () {
      final c = costOf(q(rate: 0, currency: 'SAR'), table);
      expect((c as CostUnknown).why, UnknownCost.notQuoted);
    });

    test('an empty table cannot convert, and says so', () {
      final c = costOf(q(rate: 1500, currency: 'SAR'), FxRates.empty);
      expect(c, isA<CostUnknown>());
    });

    test('a rupee quote still works with an empty table', () {
      expect(costOf(q(rate: 150000), FxRates.empty), isA<CostInPkr>());
    });
  });

  group('FxRates.fromSettings', () {
    test('upper-cases keys and drops non-positive rates', () {
      final r = FxRates.fromSettings({'sar': 74, 'usd': 0, 'aed': -1});
      expect(r.rateFor('SAR'), 74);
      expect(r.rateFor('USD'), isNull, reason: 'zero is a missing rate');
      expect(r.rateFor('AED'), isNull);
    });

    test('rupees are the base, always; a blank code has no rate', () {
      expect(FxRates.empty.rateFor('PKR'), 1);
      expect(FxRates.empty.rateFor(''), isNull);
    });

    test('a string rate from a hand-edited document still parses', () {
      expect(FxRates.fromSettings({'SAR': '74.5'}).rateFor('sar'), 74.5);
    });
  });

  group('the customer price', () {
    test('the margin applies to the CONVERTED cost, not the raw figure', () {
      // The whole bug in one assertion. 1,500 * 74 = 111,000, +10% =
      // 122,100 — not applyMargin(1500) = 1,650.
      final insights = compareQuotes(
        [q(rate: 1500, currency: 'SAR')],
        {'v1': const Vendor(id: 'v1', name: 'Supplier v1')},
        policy: const MarginPolicy(fallback: MarginRule(value: 10)),
        rates: table,
      );
      expect(insights.single.quotation.costPkr, 111000);
      expect(insights.single.quotation.sellingPkr, 122100);
    });

    test('a quote nobody can convert is priced at zero and FLAGGED', () {
      // Zero is what applyMargin does with an unknown; the flag is what
      // stops it being read as a price. The approval path refuses it
      // outright — see the desk.
      final insights = compareQuotes(
        [q(rate: 1500, currency: 'EUR')],
        {'v1': const Vendor(id: 'v1', name: 'Supplier v1')},
        rates: table,
      );
      expect(insights.single.flags.any((f) => f.contains('EUR')), isTrue);
    });

    test('a convertible foreign quote now JOINS the ranking', () {
      // It used to be held out of the cheapest/best-value race because
      // nobody could compare it. With a rate behind it, it is a real
      // rupee number and belongs in the race.
      final insights = compareQuotes(
        [
          q(id: 'cheap', vendorId: 'v1', rate: 1000, currency: 'SAR'),
          q(id: 'dear', vendorId: 'v2', rate: 200000),
        ],
        {
          'v1': const Vendor(id: 'v1', name: 'Supplier v1'),
          'v2': const Vendor(id: 'v2', name: 'Supplier v2'),
        },
        rates: table,
      );
      final cheap = insights.firstWhere((i) => i.quote.id == 'cheap');
      // 1000 * 74 = 74,000, against 200,000.
      expect(cheap.quotation.costPkr, 74000);
      expect(cheap.isCheapest, isTrue);
    });
  });

  group('desk metrics', () {
    test('lowest/highest are rupees, not whatever was typed', () {
      // `lowestQuotePkr` said PKR in its name and was computed over
      // q.rate with no currency test, so a SAR 1,500 bid became "the
      // lowest quote on the desk" beside PKR 150,000 ones.
      final m = deskMetrics(
        requests: const [],
        quotes: [
          q(id: 'a', rate: 1500, currency: 'SAR'), // = 111,000
          q(id: 'b', rate: 150000),
        ],
        rates: table,
      );
      expect(m.lowestQuotePkr, 111000);
      expect(m.highestQuotePkr, 150000);
    });

    test('a quote nobody can convert is left out, not counted as small', () {
      final m = deskMetrics(
        requests: const [],
        quotes: [
          q(id: 'a', rate: 5, currency: 'EUR'),
          q(id: 'b', rate: 150000),
        ],
        rates: table,
      );
      expect(m.lowestQuotePkr, 150000,
          reason: 'EUR 5 must not become the desk-wide low');
    });
  });
}
