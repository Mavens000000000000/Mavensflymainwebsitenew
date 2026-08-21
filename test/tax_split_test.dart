// Tax is not revenue, and moving it is not allowed to move anything
// else.
//
// An invoice charges `taxPkr` on top of its price. That is a government
// fee the agency collects and owes onward — never its income. The
// posting credited the whole `totalPkr` to `sales_<dept>`, so revenue
// was overstated by every rupee of tax ever charged, dept-wise profit
// and the P&L with it, and the balance sheet showed no liability at
// all. The seeded chart has carried a `taxes_payable` account since the
// finance module shipped, and nothing had ever posted to it.
//
// The two properties that matter most are asserted first and repeatedly:
// the CUSTOMER's position must not change by a rupee, and the migration
// must be safe to run twice.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/tax_split.dart';

InvoiceDoc inv({
  String id = 'i1',
  String number = 'MF-INV-260821-00001',
  String kind = 'invoice',
  String dept = 'umrah',
  int unit = 100000,
  int qty = 1,
  int tax = 0,
  int discount = 0,
  double discountPct = 0,
  int margin = 0,
  String status = 'unpaid',
}) =>
    InvoiceDoc(
      id: id,
      number: number,
      kind: kind,
      customerName: 'Ayesha Khan',
      phone: '03001234567',
      dept: dept,
      items: [InvoiceItem(title: 'Umrah package', qty: qty, unitPkr: unit)],
      taxPkr: tax,
      discountPkr: discount,
      discountPct: discountPct,
      marginPkr: margin,
      status: status,
    );

void main() {
  group('the invoice knows what it actually earned', () {
    test('revenue is the total less the tax', () {
      final i = inv(unit: 100000, tax: 16000);
      expect(i.totalPkr, 116000, reason: 'what the customer owes');
      expect(i.revenuePkr, 100000, reason: 'what the agency earned');
    });

    test('with no tax the two are the same number', () {
      final i = inv(unit: 100000);
      expect(i.revenuePkr, i.totalPkr);
    });

    test('the discount stays INSIDE revenue — it is a trade discount, '
        'not an expense', () {
      // A discount on a package price is how the price was arrived at.
      // Revenue net of it is correct, and splitting it out the way tax
      // is split would be inventing an accounting policy nobody asked
      // for.
      final i = inv(unit: 100000, discount: 10000, tax: 16000);
      expect(i.totalPkr, 106000);
      expect(i.revenuePkr, 90000);
    });

    test('margin is revenue too — it is the agency service charge', () {
      final i = inv(unit: 100000, margin: 5000, tax: 16000);
      expect(i.revenuePkr, 105000);
    });

    test('and the two legs together still equal the total, which is '
        'the whole reason the customer never notices', () {
      for (final i in [
        inv(unit: 100000, tax: 16000),
        inv(unit: 250000, tax: 1, discount: 5000),
        inv(unit: 90000, discountPct: 12.5, tax: 4321, margin: 777),
        inv(unit: 1, tax: 0),
      ]) {
        expect(i.revenuePkr + i.taxPkr, i.totalPkr,
            reason: 'AR is debited once for revenue and once for tax; '
                'if these do not add up the customer balance moves');
      }
    });
  });

  group('the dry run says what would change', () {
    test('an invoice posted at the full total is picked up', () {
      final i = inv(unit: 100000, tax: 16000);
      final plan = planTaxSplit([i],
          postedSalePkr: {i.number: 116000}, hasTaxVoucher: {});
      expect(plan.count, 1);
      final s = plan.steps.single;
      expect(s.targetSalePkr, 100000);
      expect(s.revenueMovedPkr, 16000);
      expect(s.taxPkr, 16000);
      expect(plan.revenueMovedPkr, 16000);
      expect(plan.taxPostedPkr, 16000);
    });

    test('an invoice with no tax is counted and left alone', () {
      final i = inv(unit: 100000);
      final plan = planTaxSplit([i],
          postedSalePkr: {i.number: 100000}, hasTaxVoucher: {});
      expect(plan.isEmpty, isTrue);
      expect(plan.noTax, 1);
    });

    test('an invoice ALREADY split is counted, not re-posted — which '
        'is what makes the migration safe to run twice', () {
      final i = inv(unit: 100000, tax: 16000);
      final plan = planTaxSplit([i],
          postedSalePkr: {i.number: 100000},
          hasTaxVoucher: {i.number});
      expect(plan.isEmpty, isTrue);
      expect(plan.alreadyCorrect, 1);
      expect(plan.revenueMovedPkr, 0);
    });

    test('a cancelled invoice is skipped WITH the reason, because its '
        'vouchers are voided and re-posting would resurrect them', () {
      final i = inv(unit: 100000, tax: 16000, status: 'cancelled');
      final plan = planTaxSplit([i],
          postedSalePkr: {i.number: 116000}, hasTaxVoucher: {});
      expect(plan.isEmpty, isTrue);
      expect(plan.skipped.single.number, i.number);
      expect(plan.skipped.single.why, contains('cancelled'));
    });

    test('an invoice that never posted at all is NAMED, not guessed at',
        () {
      final i = inv(unit: 100000, tax: 16000);
      final plan =
          planTaxSplit([i], postedSalePkr: {}, hasTaxVoucher: {});
      expect(plan.isEmpty, isTrue);
      expect(plan.skipped.single.why, contains('no sale voucher'));
    });

    test('a RECEIPT is not an invoice and carries no revenue', () {
      // A receipt moves cash against a receivable the invoice already
      // raised. Splitting one would post the same tax a second time.
      final r = inv(kind: 'receipt', unit: 100000, tax: 16000);
      final plan = planTaxSplit([r],
          postedSalePkr: {r.number: 116000}, hasTaxVoucher: {});
      expect(plan.isEmpty, isTrue);
      expect(plan.noTax, 0, reason: 'not counted as a taxless invoice '
          'either — it is simply not in scope');
      expect(plan.skipped, isEmpty);
    });

    test('a partly-corrected voucher is still repaired, and the reason '
        'quotes both numbers', () {
      final i = inv(unit: 100000, tax: 16000);
      final plan = planTaxSplit([i],
          postedSalePkr: {i.number: 110000}, hasTaxVoucher: {});
      expect(plan.count, 1);
      expect(plan.steps.single.reason, contains('110000'));
      expect(plan.steps.single.reason, contains('100000'));
    });

    test('the biggest correction is listed first — a person reading a '
        'dry run reads the top of it', () {
      final small = inv(id: 'a', number: 'MF-INV-A', tax: 1000);
      final big = inv(id: 'b', number: 'MF-INV-B', tax: 90000);
      final mid = inv(id: 'c', number: 'MF-INV-C', tax: 5000);
      final plan = planTaxSplit([small, big, mid], postedSalePkr: {
        'MF-INV-A': small.totalPkr,
        'MF-INV-B': big.totalPkr,
        'MF-INV-C': mid.totalPkr,
      }, hasTaxVoucher: {});
      expect(plan.steps.map((s) => s.number).toList(),
          ['MF-INV-B', 'MF-INV-C', 'MF-INV-A']);
    });

    test('the effect is broken down per department, because "revenue '
        'drops by 480,000" is not a sentence anyone signs off blind',
        () {
      final plan = planTaxSplit([
        inv(id: 'a', number: 'MF-INV-A', dept: 'umrah', tax: 10000),
        inv(id: 'b', number: 'MF-INV-B', dept: 'umrah', tax: 5000),
        inv(id: 'c', number: 'MF-INV-C', dept: 'ticketing', tax: 2000),
      ], postedSalePkr: {
        'MF-INV-A': 110000,
        'MF-INV-B': 105000,
        'MF-INV-C': 102000,
      }, hasTaxVoucher: {});
      expect(plan.byDept, {'umrah': 15000, 'ticketing': 2000});
    });

    test('nothing to do is an empty plan, not a crash', () {
      final plan =
          planTaxSplit([], postedSalePkr: {}, hasTaxVoucher: {});
      expect(plan.isEmpty, isTrue);
      expect(plan.revenueMovedPkr, 0);
      expect(plan.byDept, isEmpty);
    });

    test('and running the plan a second time finds nothing left', () {
      // The state after a successful migration, fed back in.
      final i = inv(unit: 100000, tax: 16000);
      final after = planTaxSplit([i],
          postedSalePkr: {i.number: i.revenuePkr},
          hasTaxVoucher: {i.number});
      expect(after.isEmpty, isTrue);
      expect(after.skipped, isEmpty);
    });
  });
}
