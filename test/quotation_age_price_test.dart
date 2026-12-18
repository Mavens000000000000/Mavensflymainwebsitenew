// Adults, children and infants at different rates are printed each
// with their own rate and subtotal; never the total divided equally.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';

void main() {
  test('the owner\'s example: 2 adults, 1 child, 1 infant', () {
    final a = ageBreakdown(const [], const [
      ServiceLine(service: 'Umrah package', basis: RateBasis.perAdult, qty: 2, rate: 150000, currency: 'PKR'),
      ServiceLine(service: 'Umrah package', basis: RateBasis.perChild, qty: 1, rate: 100000, currency: 'PKR'),
      ServiceLine(service: 'Umrah package', basis: RateBasis.perInfant, qty: 1, rate: 35000, currency: 'PKR'),
    ], 75);
    expect([for (final x in a) (x.label, x.qty, x.ratePkr, x.subtotalPkr)], [
      ('Adults', 2, 150000.0, 300000.0),
      ('Children', 1, 100000.0, 100000.0),
      ('Infants', 1, 35000.0, 35000.0),
    ]);
    expect(a.fold<double>(0, (s, x) => s + x.subtotalPkr), 435000);
    // Not 435,000 / 4 = 108,750 each.
    expect(a.any((x) => x.ratePkr == 108750), isFalse);
  });

  test('riyal lines convert at the ROE; one group alone is not by age', () {
    final a = ageBreakdown(const [
      VisaLine(visaType: 'Umrah', category: 'Adult', pax: 2, rateSar: 500),
      VisaLine(visaType: 'Umrah', category: 'Infant', pax: 1, rateSar: 100),
    ], const [], 75);
    expect([for (final x in a) x.subtotalPkr], [75000.0, 7500.0]);
    expect(
        ageBreakdown(const [], const [
          ServiceLine(basis: RateBasis.perAdult, qty: 2, rate: 5, currency: 'PKR'),
        ], 75),
        isEmpty);
  });
}
