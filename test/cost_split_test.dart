import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';

void main() {
  test('one bill shared over the lines adds up to the bill exactly', () {
    expect(splitCostTotal(100000, [36000, 36000, 36000]), [33333.34, 33333.33, 33333.33]);
    expect(splitCostTotal(90000, [100, 200]), [30000, 60000]);
    expect(splitCostTotal(10, [0, 0, 0]), [3.34, 3.33, 3.33]);
    expect(splitCostTotal(15111.20, [1, 1]), [7555.6, 7555.6]);
    expect(splitCostTotal(0, [1, 2]), [0, 0]);
    expect(splitCostTotal(7, [5, 0, 2]).fold<num>(0, (a, b) => a + b), 7);
    expect(splitCostTotal(7, [5, 0, 2])[1], 0);
  });
}
