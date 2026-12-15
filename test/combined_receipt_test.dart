// One payment over several invoices, and the statement that shows it.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';

InvoiceDoc _inv(String number,
        {String agentId = '', String name = 'Al Noor', String phone = '0300'}) =>
    InvoiceDoc(
        id: number,
        number: number,
        partyType: agentId.isEmpty ? 'b2c' : 'b2b',
        customerName: name,
        agentId: agentId,
        phone: phone,
        dept: 'visas',
        items: const [
          InvoiceItem(title: 'Umrah visa', unitPkr: 45000, details: [
            ItemDetail('Traveller', 'Ahmed Khan'),
            ItemDetail('Passport', 'AB1'),
          ]),
          InvoiceItem(title: 'Umrah visa', unitPkr: 45000, details: [
            ItemDetail('Traveller', 'Sara Khan'),
          ]),
          InvoiceItem(title: 'Umrah visa', unitPkr: 45000, details: [
            ItemDetail('Traveller', 'Omar Khan'),
          ]),
        ]);

void main() {
  test('a payment is shared oldest invoice first, never more than owed', () {
    expect(shareOldestFirst(100000, [45000, 45000, 45000]),
        [45000, 45000, 10000]);
    expect(shareOldestFirst(30000, [45000, 45000]), [30000, 0]);
    expect(shareOldestFirst(500000, [45000, 45000]), [45000, 45000]);
    expect(shareOldestFirst(0, [45000]), [0]);
    expect(shareOldestFirst(-5, [45000]), [0]);
  });

  test('invoices of one agent are one account; customers by name and phone',
      () {
    expect(receiptAccountKey(_inv('A', agentId: 'ag1')),
        receiptAccountKey(_inv('B', agentId: 'ag1', name: 'Other spelling')));
    expect(receiptAccountKey(_inv('A', name: 'Bilal ')),
        receiptAccountKey(_inv('B', name: 'bilal')));
    expect(receiptAccountKey(_inv('A', name: 'Bilal', phone: '0301')),
        isNot(receiptAccountKey(_inv('B', name: 'Bilal', phone: '0302'))));
  });

  test('the combined receipt prints as one document, a line per invoice', () {
    InvoiceDoc share(String inv, int pkr) => InvoiceDoc(
        number: 'R-$inv',
        kind: 'receipt',
        customerName: 'Al Noor',
        phone: '',
        dept: 'visas',
        items: [InvoiceItem(title: 'Payment against $inv', unitPkr: pkr)],
        paidPkr: pkr,
        notes: 'Combined receipt MF-CRV-1 · Ref: HBL-9',
        relatedNumber: inv,
        receiptGroup: 'MF-CRV-1');
    final doc = combinedReceiptDoc(
        'MF-CRV-1', [share('INV-1', 45000), share('INV-2', 10000)]);
    expect(doc.number, 'MF-CRV-1');
    expect(doc.kind, 'receipt');
    expect(doc.items.length, 2);
    expect(doc.totalPkr, 55000);
    expect(doc.relatedNumber, 'INV-1, INV-2');
    expect(doc.notes, 'Ref: HBL-9');
  });

  test('a statement names the travellers once, on the invoice line', () {
    final inv = _inv('MF-INV-20261215-0003');
    expect(statementPassengers(inv), 'Ahmed Khan, Sara Khan +1 more');
    expect(statementPassengers(null), '');
    final byNumber = {inv.number: inv};
    final sale = FinTxn(
        voucher: VoucherType.sale,
        date: DateTime(2026, 12, 15),
        debitAccountId: 'ar',
        creditAccountId: 'sales_visas',
        amountPkr: 135000,
        refNo: inv.number);
    final receipt = FinTxn(
        voucher: VoucherType.receipt,
        date: DateTime(2026, 12, 15),
        debitAccountId: 'bank',
        creditAccountId: 'ar',
        amountPkr: 45000,
        refNo: 'MF-RCP-20261215-0003-P45000',
        description: 'AUTO · Payment MF-INV-20261215-0003 — Al Noor via Bank '
            'Transfer · Receipt MF-CRV-261215-171428 · Ref: HBL-001');
    expect(statementInvoiceNo(sale, byNumber), inv.number);
    expect(statementInvoiceNo(receipt, byNumber), inv.number);
    expect(statementPayRef(receipt), 'MF-CRV-261215-171428 · HBL-001');
    expect(
        statementPayRef(FinTxn(
            voucher: VoucherType.receipt,
            date: DateTime(2026),
            debitAccountId: 'cash',
            creditAccountId: 'ar',
            amountPkr: 1,
            refNo: 'MF-RCP-1-P1',
            description: 'Payment in cash')),
        'MF-RCP-1-P1');
  });

  test('accounts carry a code that a picker shows before the name', () {
    expect(const Party(name: 'Al Noor', code: 'AG-0001').label,
        'AG-0001 · Al Noor');
    expect(const Party(name: 'Al Noor').label, 'Al Noor');
    expect(Party.fromMap('x', const {'name': 'V', 'code': 'VN-0003'}).toMap()['code'],
        'VN-0003');
    expect(const Party(name: 'V').toMap().containsKey('code'), isFalse);
  });
}
