// Prices with halalas and cents (calculation audit, costing stream): a
// package priced USD 1,299.99 comes back from its export as 1299.99
// (COST-17). Made-up prices.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_packages.dart';

void main() {
  test('COST-17: an exported decimal price is a price on the way back in', () {
    expect(packagePriceProblem('1299.99'), isNull);
    expect(packagePriceProblem('1,299.99'), isNull);
    expect(packagePriceProblem('285000'), isNull);
    expect(packagePriceProblem('12.345'), contains('two decimal places'));
    expect(packagePriceProblem('abc'), isNotNull);
    expect(packagePriceProblem(''), isNotNull);
    final src =
        File('lib/features/admin/admin_packages.dart').readAsStringSync();
    // The import reads the price with the same parser as the editor.
    expect(src, contains("pricePkr: parseMoneyInput(r['Price PKR'] ?? '').value ?? 0"));
    expect(src, isNot(contains("int.tryParse((r['Price PKR']")));
    expect(src, contains('validator: packagePriceProblem'));
  });
}
