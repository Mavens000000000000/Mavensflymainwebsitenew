import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/format.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

void main() {
  test('an amount box takes two decimal places and refuses a third', () {
    expect(parseMoneyInput('15,111.20').value, 15111.2);
    expect(parseMoneyInput('15111').value, 15111);
    expect(parseMoneyInput('15111.205').isValid, isFalse);
    expect(parseAmount('15,111.20'), 15111.2);
  });

  test('a whole amount prints as before; any other prints two places', () {
    expect(moneyPkr(15000), 'PKR 15,000');
    expect(moneyPkr(15111.2), 'PKR 15,111.20');
    expect(moneyPkr(-0.5), 'PKR -0.50');
  });

  test('sums do not drift: 0.1 + 0.2 is 0.3', () {
    expect(money2(0.1 + 0.2), 0.3);
    expect(money2(15000.0), 15000);
    expect(money2(15000.0) is int, isTrue);
  });

  test('an invoice line and a part payment keep their paisa', () {
    const item = InvoiceItem(title: 'Visa', qty: 3, unitPkr: 15111.2);
    expect(item.totalPkr, 45333.6);
    expect(
        paymentAmountError(
            amountPkr: 5000.75,
            totalPkr: 15111.2,
            paidPkr: 0,
            status: 'unpaid'),
        isNull);
    expect(
        paymentAmountError(
            amountPkr: 10110.46,
            totalPkr: 15111.2,
            paidPkr: 5000.75,
            status: 'partial'),
        isNotNull);
    expect(
        paymentAmountError(
            amountPkr: 10110.45,
            totalPkr: 15111.2,
            paidPkr: 5000.75,
            status: 'partial'),
        isNull);
    expect(instalmentReceiptNumber('MF-INV-1', 5000.75), 'MF-RCP-1-P5000.75');
  });
}
