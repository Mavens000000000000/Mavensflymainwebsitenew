// A vendor's entries as his statement tells them, pinned by one table:
// tool/rules/fixtures/vendor-statement.json. This test holds the
// console's side (Accounts' own window); the server's side
// (functions/vendor-statement.js, for whoever the CEO gave vendor
// statements) reads the same file in tool/rules/vendorstatement.test.mjs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/ledger_entry_actions.dart';

final _table =
    json.decode(
          File('tool/rules/fixtures/vendor-statement.json').readAsStringSync(),
        )
        as Map<String, dynamic>;
final _invoices = [
  for (final m in (_table['invoices'] as Map).values)
    InvoiceDoc.fromMap('${(m as Map)['id']}', Map<String, dynamic>.from(m)),
];
const _vendor = Party(id: 'VE-1', name: 'ZZ Test Desk', type: 'vendor');

void main() {
  final entries = _table['entries'] as List;
  test('the table has every kind of entry', () {
    expect(entries.length, greaterThanOrEqualTo(24));
  });

  // The running balance stands beside each row: both papers need one order.
  test('the rows stand in the order of the table', () {
    final order = _table['order'] as Map<String, dynamic>;
    final rows = entryDisplayOrder([
      for (final e in (order['entries'] as List).cast<Map<String, dynamic>>())
        FinTxn.fromMap('${e['id']}', e),
    ]);
    expect([for (final t in rows) t.id], order['shown']);
  });

  for (final e in entries.cast<Map<String, dynamic>>()) {
    test('${e['about']}', () {
      final t = FinTxn.fromMap(
        'x',
        Map<String, dynamic>.from(e['entry'] as Map),
      );
      expect(partySignedAmount(_vendor, t), e['signed']);
      expect(costStatementDetails(t, _invoices), e['details']);
      final cost = t.refNo.contains('-COST-') ? costServiceOf(t) : '';
      expect(cost.isEmpty ? t.dept ?? '' : cost, e['service']);
    });
  }
}
