// Which service of an invoice a vendor cost paid for: the console's half of
// one table (tool/rules/fixtures/cost-line-of-bill.json). The server's half
// is tool/rules/costplaces.test.mjs. The rule is asked itself, and so is
// every list and paper of the console that goes by it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/cost_places.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/dashboard/ceo_overview.dart';
import 'package:mavensfly/features/admin/uncosted_report.dart';

const _n = 'MF-INV-20261222-0001';

final _cases = [
  for (final c
      in (json.decode(
                File(
                  'tool/rules/fixtures/cost-line-of-bill.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>)['cases']
          as List)
    c as Map<String, dynamic>,
];

/// A case as the books hold it: the invoice, and its entries as they are
/// read from the database.
(InvoiceDoc, List<FinTxn>) _world(Map<String, dynamic> c) {
  final invoice = InvoiceDoc(
    id: 'inv1',
    number: _n,
    customerName: 'Sample Agency',
    phone: '',
    dept: '${c['dept'] ?? 'visas'}',
    items: [
      for (final t in c['lines'] as List)
        InvoiceItem(title: '$t', unitPkr: 45000),
    ],
  );
  final txns = <FinTxn>[];
  for (final e in (c['entries'] as List).cast<Map<String, dynamic>>()) {
    final ref = '$_n-${e['ref']}';
    final says = 'Cost of invoice $_n — ${e['says']}';
    Map<String, dynamic> entry(Map<String, dynamic> m) => {
      'date': '2026-12-22',
      'amountPkr': 36100,
      'partyId': e['vendor'] ?? 'V1',
      'dept': invoice.dept,
      'invoiceId': 'inv1',
      'approved': true,
      'voided': false,
      ...m,
    };
    txns.add(
      FinTxn.fromMap(
        ref,
        entry({
          'voucher': 'bill',
          'refNo': ref,
          'debitAccountId': 'cos_${e['service']}',
          'creditAccountId': 'ap',
          'description': says,
          'createdAt': e['at'] ?? '2026-12-22T09:00:00.000Z',
          if (e['voidedAt'] != null) ...{
            'voided': true,
            'voidedAt': e['voidedAt'],
          },
          if (e['replaces'] != null) 'replacesRef': '$_n-${e['replaces']}',
        }),
      ),
    );
    if (e['back'] == null) continue;
    txns.add(
      FinTxn.fromMap(
        '$ref-REV',
        entry({
          'voucher': 'journal',
          'refNo': '$ref-REV',
          'debitAccountId': 'ap',
          'creditAccountId': 'cos_${e['service']}',
          'description': 'Reversal of $ref — $says',
          'createdAt': '2026-12-22T13:00:00.000Z',
          'approved': e['back'] != 'waits',
          'voided': e['back'] == 'voided',
        }),
      ),
    );
  }
  return (invoice, txns);
}

String _short(String ref) => ref.substring(_n.length + 1);

void main() {
  test('the table has its cases', () {
    expect(_cases.length, greaterThanOrEqualTo(62));
  });

  for (final c in _cases) {
    test('${c['about']}', () {
      final (invoice, txns) = _world(c);
      final on = (c['on'] as Map).cast<String, dynamic>();
      final noCost = (c['noCost'] as List).cast<int>();
      final whole = (c['whole'] as List).cast<String>();
      final of = invoice.items.length;

      // The rule itself.
      final places = CostPlaces(invoice, invoiceCostLines(_n, txns));
      expect({
        for (final ref in on.keys)
          ref: [for (final i in places.linesOf('$_n-$ref')) i + 1],
      }, on);
      expect([for (final i in places.noCost) i + 1], noCost);
      expect({
        for (final l in places.whole) _short(l.bill.refNo),
      }, whole.toSet());

      // The list Missing costs and its count on the dashboard.
      final listed = uncostedInvoices([invoice], txns);
      expect(listed.isNotEmpty, c['missing']);
      expect([
        for (final r in listed)
          for (final i in r.missing) invoice.items.indexOf(i) + 1,
      ], c['missing'] as bool ? noCost : isEmpty);
      expect(
        CeoFigures(
          invoices: [invoice],
          txns: txns,
          accounts: const [],
          now: DateTime(2026, 12, 23),
        ).uncostedSales,
        c['missing'] as bool ? 1 : 0,
      );

      // The invoices list: `1/3`, and whether the profit is all of it.
      final costs = costLinesByInvoice(txns);
      expect(costProgress(invoice, costs[_n] ?? const []), (
        done: of - noCost.length,
        of: of,
      ));
      final profit = invoiceProfit(invoice, ledgerCostByInvoice(txns), costs);
      expect(profit?.partial, profit == null ? null : noCost.isNotEmpty);

      // The windows that must not take a second cost for a service.
      for (var i = 0; i < of; i++) {
        final standing = costingForLine(
          invoice,
          i,
          txns,
          vendorNameOf: (_) => 'Sample Visa Vendor',
          personsOf: (_) => 1,
        );
        expect(standing == null, noCost.contains(i + 1), reason: 'line $i');
      }
    });
  }

  test('an entry that cancels a bill is for the line of that bill', () {
    final (invoice, txns) = _world(
      _cases.firstWhere((c) => '${c['about']}'.startsWith('A bill without')),
    );
    final back = txns.firstWhere((t) => t.refNo.endsWith('-REV'));
    expect(costLinesOf(back, invoice, invoiceCostLines(_n, txns)), [1]);
    // Also where the bill itself is not in the list.
    expect(costLinesOf(back, invoice), [1]);
  });

  test('the vendor paper names the service of a bill without a number', () {
    final (invoice, txns) = _world(_cases[1]);
    final bill = txns.last;
    expect(bill.description, isNot(contains('Line ')));
    expect(costLinesOf(bill, invoice), [0]);
    // Its figures stand there with their commas, which the Posting Center
    // does not write.
    const working = 'PKR 36,100 per person × 1 person = PKR 36,100';
    expect(bill.description, endsWith(working.replaceAll(',', '')));
    expect(costStatementDetails(bill, [invoice]).skip(1), [
      'Umrah Visa — Test Traveller One',
      'Cost: $working',
    ]);
    expect(
      costEntryWords(bill),
      'Cost of invoice $_n — Umrah Visa — Test Traveller One — Sample Visa '
      'Vendor — $working',
    );
  });
}
