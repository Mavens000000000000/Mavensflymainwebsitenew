// '25,000.00' posted as PKR 2,500,000.
//
// The visa import stripped every non-digit before parsing, so the two
// decimals every currency cell exports with became two more digits on
// the sale — revenue, the customer's receivable and their statement all
// a hundred times too big, and because the import reference is stable a
// corrected re-import was reported as "already imported" and skipped.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/format.dart';

void main() {
  group('what a spreadsheet exports', () {
    test('a plain figure', () => expect(parsePkr('25000'), 25000));
    test('grouped', () => expect(parsePkr('25,000'), 25000));
    test('two decimals of zero — the default currency format', () {
      expect(parsePkr('25,000.00'), 25000);
      expect(parsePkr('25000.0'), 25000);
    });
    test('with the unit written in', () {
      expect(parsePkr('PKR 25,000'), 25000);
      expect(parsePkr('Rs. 25,000/-'), 25000);
      expect(parsePkr(' Rs 1,250,000 '), 1250000);
    });
  });

  group('what is refused, row by row', () {
    test('paisa are kept; a third decimal place is a row to reject', () {
      expect(parsePkr('12500.50'), 12500.5);
      expect(parsePkr('12,500.05'), 12500.05);
      expect(parsePkr('15,111.20'), 15111.2);
      expect(parsePkr('12500.505'), isNull);
    });
    test('a negative is not a sale', () {
      expect(parsePkr('-25000'), isNull);
      expect(parsePkr('(25,000)'), isNull);
    });
    test('no digits at all', () {
      expect(parsePkr(''), isNull);
      expect(parsePkr('   '), isNull);
      expect(parsePkr('n/a'), isNull);
      expect(parsePkr('PKR'), isNull);
    });
    test('two decimal points is not a number', () {
      expect(parsePkr('1.000.000'), isNull);
    });
  });
}
