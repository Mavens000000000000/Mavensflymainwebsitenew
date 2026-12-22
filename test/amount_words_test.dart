// Two small words the ledgers share (audit 29, accounts-E12 and E13).
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/format.dart';

void main() {
  test('an amount is found whichever way it is typed', () {
    for (final typed in [
      '215730', '215,730', 'Rs 215,730', 'rs. 215,730', 'PKR 215,730',
      '215,730/-', ' 215 730 ', '2157', '5,730', //
    ]) {
      expect(amountMatches(215730, typed), isTrue, reason: typed);
    }
    expect(amountMatches(45250.5, '45,250.50'), isTrue);
    expect(amountMatches(45250.5, '45,250.5'), isTrue);
  });

  test('words and other amounts do not match', () {
    for (final typed in ['', ',', 'rs', 'visa', '215,731', 'BP-215730']) {
      expect(amountMatches(215730, typed), isFalse, reason: '"$typed"');
    }
  });

  test('a balance says who owes whom', () {
    expect(partyBalanceWords(true, 50000), 'owes us');
    expect(partyBalanceWords(true, -50000), 'paid ahead');
    expect(partyBalanceWords(true, 0), 'settled');
    expect(partyBalanceWords(false, 50000), 'we owe');
    expect(partyBalanceWords(false, -50000), 'we paid ahead');
    expect(partyBalanceWords(false, 0), 'settled');
  });
}
