// The vendor bill the Posting Center raises when a posted entry's cost is
// changed, or when its line goes to another invoice, is a bill like any
// other: Costs and vendors, the booking, the profit and the vendor's
// statement read it as they read one entered there.
//
// The bills are those of tool/rules/postingbill.fixtures.json. The server
// writes exactly them (tool/rules/postingedit.test.mjs); here the console
// reads them. Every name is made up.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

typedef _Map = Map<String, dynamic>;

/// The document the server writes, for one [bill] of the fixture.
FinTxn _raised(_Map bill, {required String invoice, required String vendor}) =>
    FinTxn.fromMap('${bill['refNo']}', {
      'voucher': 'bill',
      'date': '2026-12-22T09:00:00.000Z',
      'creditAccountId': 'ap',
      'partyId': vendor,
      'dept': 'visas',
      'invoiceId': invoice,
      'approved': true,
      'voided': false,
      ...bill,
    });

void main() {
  final cases = [
    for (final c in (json.decode(
        File('tool/rules/postingbill.fixtures.json').readAsStringSync())
            as _Map)['cases'] as List)
      Map<String, dynamic>.from(c as Map),
  ];

  test('there are cases to read', () => expect(cases, hasLength(3)));

  for (final c in cases) {
    group('${c['name']}:', () {
      final number = '${c['invoice']}';
      final line = (c['line'] as int) - 1;
      final cost = Map<String, dynamic>.from(c['cost'] as Map);
      final bill = _raised(Map<String, dynamic>.from(c['bill'] as Map),
          invoice: number, vendor: '${cost['vendorId']}');
      final title = '${c['title']}';
      final invoice = InvoiceDoc(
        id: number,
        number: number,
        customerName: 'Test Agent One',
        phone: '',
        dept: 'visas',
        partyType: 'b2b',
        items: [
          InvoiceItem(title: title, unitPkr: 45000, details: [
            ItemDetail('Traveller', title.split(' — ').last),
          ]),
        ],
        createdBy: 'accounts@example.test',
      );

      test('Costs and vendors lists it, under the line it is for', () {
        expect(invoiceCostLines(number, [bill]), hasLength(1));
        final on = costingForLine(invoice, line, [bill],
            service: 'visas',
            vendorNameOf: (_) => '${cost['vendorName']}',
            personsOf: (i) => i.qty);
        expect(on, isNotNull);
        expect(on!.totalPkr, cost['costPkr']);
        expect(on.currency, bill.currency);
        // Vendor, price for one and total, in the currency entered.
        expect(on.summary, '${cost['vendorName']} · ${c['working']}');
      });

      test('the profit counts it once', () {
        expect(ledgerCostByInvoice([bill]), {number: cost['costPkr']});
      });

      test("the vendor's statement names the service and the price, and "
          'never the customer or his price', () {
        expect(costWorkingWords(bill), c['working']);
        final says = costStatementDetails(bill, [invoice]);
        expect(says.first,
            'Vendor bill ${bill.refNo} · Against invoice $number');
        expect(says, contains('Cost: ${c['working']}'));
        expect(says.join(' '), isNot(contains('Test Agent One')));
        expect(says.join(' '), isNot(contains('45000')));
      });
    });
  }

  test('the bill as it was written before: no number, no line, rupees only. '
      'Such bills are in the books: they are found and counted all the same',
      () {
    final old = FinTxn.fromMap('MF-INV-9-COST-Eabc12345', const {
      'voucher': 'bill',
      'approved': true,
      'date': '2026-12-21T09:00:00.000Z',
      'debitAccountId': 'cos_visas',
      'creditAccountId': 'ap',
      'amountPkr': 32000,
      'partyId': 'V1',
      'invoiceId': 'MF-INV-9',
      'refNo': 'MF-INV-9-COST-Eabc12345',
      'description': 'Cost of invoice MF-INV-9 — Umrah visa — Test Traveller '
          'One — Test Vendor One — PKR 32000 per person × 1 person = PKR 32000',
    });
    expect(costLineIndexesOf(old.description), isEmpty);
    expect(invoiceCostLines('MF-INV-9', [old]).map((l) => l.bill.refNo),
        ['MF-INV-9-COST-Eabc12345']);
    expect(ledgerCostByInvoice([old]), {'MF-INV-9': 32000});
  });
}
