import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/receipt_edit_dialog.dart';

final _receipt = InvoiceDoc(
    id: 'MF-RCP-261214-723921',
    number: 'MF-RCP-261214-723921',
    kind: 'receipt',
    customerName: 'Azam Ali',
    phone: '0300',
    dept: 'ticketing',
    items: const [InvoiceItem(title: 'Air ticket', unitPkr: 85500)],
    paidPkr: 85500,
    status: 'paid',
    paidAt: DateTime(2026, 12, 14),
    paymentMethod: 'Bank Transfer',
    relatedNumber: 'MF-INV-261214-723921');

void main() {
  test('a corrected amount must be money, and never more than the invoice',
      () {
    String? e(int amount, {int old = 85500, int paid = 85500}) =>
        receiptEditError(
            amountPkr: amount,
            oldAmountPkr: old,
            totalPkr: 85500,
            paidPkr: paid);
    expect(e(0), contains('delete it'));
    expect(e(85500), isNull);
    expect(e(80000), isNull);
    expect(e(90000), contains('Rs 90,000 received on an invoice of Rs 85,500'));
    // Two receipts of 40,000 and 45,500: the first may grow only by
    // what is still outstanding (nothing).
    expect(e(40001, old: 40000, paid: 85500), isNotNull);
    expect(e(30000, old: 40000, paid: 85500), isNull);
  });

  test('settling after a receipt was corrected down takes a new number',
      () {
    expect(
        receiptNumberForSettling('MF-INV-20261215-0002', 855000,
            plainTaken: false),
        'MF-RCP-20261215-0002');
    expect(
        receiptNumberForSettling('MF-INV-20261215-0002', 855000,
            plainTaken: true),
        'MF-RCP-20261215-0002-P855000');
  });

  Future<Map<String, Object?>> open(WidgetTester t,
      {Future<void> Function()? onSave,
      InvoiceDoc? receipt,
      String? fixed}) async {
    final sent = <String, Object?>{};
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ReceiptEditDialog(
                receipt: receipt ?? _receipt,
                load: () async =>
                    (
                      amountPkr: 85500,
                      totalPkr: 85500,
                      paidPkr: 85500,
                      fixed: fixed
                    ),
                save: (
                    {required amountPkr,
                    required method,
                    required paidAt,
                    required reference}) async {
                  await onSave?.call();
                  sent.addAll({
                    'amount': amountPkr,
                    'method': method,
                    'reference': reference
                  });
                }))));
    await t.pumpAndSettle();
    return sent;
  }

  testWidgets('the form opens on what the ledger holds and saves the change',
      (t) async {
    final sent = await open(t);
    expect(find.text('Edit receipt MF-RCP-261214-723921'), findsOneWidget);
    expect(find.text('85500'), findsOneWidget);
    expect(find.text('Bank Transfer'), findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('receipt-edit-amount')), '80000');
    await t.enterText(
        find.byKey(const ValueKey('receipt-edit-reference')), 'TXN 44');
    await t.tap(find.byKey(const ValueKey('receipt-edit-save')));
    await t.pump();
    expect(sent, {'amount': 80000, 'method': 'Bank Transfer', 'reference': 'TXN 44'});
  });

  testWidgets('too much is refused on the form and nothing is saved',
      (t) async {
    final sent = await open(t);
    await t.enterText(
        find.byKey(const ValueKey('receipt-edit-amount')), '90000');
    await t.tap(find.byKey(const ValueKey('receipt-edit-save')));
    await t.pump();
    expect(find.byKey(const ValueKey('receipt-edit-error')), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('a refusal from the ledger is shown in its own words',
      (t) async {
    await open(t, onSave: () async => throw StateError('The period is closed.'));
    await t.tap(find.byKey(const ValueKey('receipt-edit-save')));
    await t.pump();
    await t.pump();
    expect(find.text('The period is closed.'), findsOneWidget);
  });

  testWidgets('a share of a combined receipt opens with its reference',
      (t) async {
    final sent = await open(t,
        receipt: InvoiceDoc.fromMap(_receipt.id, {
          ..._receipt.toMap(),
          'notes': 'Combined receipt MF-CRV-261214-0001 · Ref: TT-9 '
              '· Paid by: Nadia Gill',
        }));
    expect(find.text('TT-9'), findsOneWidget,
        reason: 'it opened empty, and the save took the reference away');
    await t.tap(find.byKey(const ValueKey('receipt-edit-save')));
    await t.pump();
    expect(sent['reference'], 'TT-9');
  });

  testWidgets('an amount that cannot be corrected says why, the rest can be '
      'saved', (t) async {
    final why = settledAmountText('MF-RCP-261214-723921', 'SAR');
    final sent = await open(t, fixed: why);
    expect(find.text(why), findsOneWidget);
    expect(
        t
            .widget<TextField>(
                find.byKey(const ValueKey('receipt-edit-amount')))
            .enabled,
        isFalse);
    await t.enterText(
        find.byKey(const ValueKey('receipt-edit-reference')), 'TXN 44');
    await t.tap(find.byKey(const ValueKey('receipt-edit-save')));
    await t.pump();
    expect(sent, {
      'amount': 85500,
      'method': 'Bank Transfer',
      'reference': 'TXN 44',
    });
  });
}
