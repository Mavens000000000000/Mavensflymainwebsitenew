// Owner, 20 Dec: travel-agent statement PDF would not download or
// open. One invoice with many services made a table row taller than
// the page; MultiPage spun to its cap and died. Detail now continues
// on following rows.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/finance_models.dart';

StatementLine line(String details, {int i = 0}) => StatementLine(
  date: DateTime(2026, 12, 1),
  voucherLabel: 'Invoice',
  ref: 'MF-INV-$i',
  details: details,
  debit: 1000,
  credit: 0,
  balance: 1000,
);

Future<int> build(List<StatementLine> lines) async {
  final b = await buildPartyStatementPdfBytes(
    party: const Party(
      id: 'a1',
      name: 'Gill Travel / Tours',
      type: 'agent',
      phone: '0300',
    ),
    subHead: 'Receivable - Travel Agents',
    from: DateTime(2026, 1, 1),
    to: DateTime(2026, 12, 20),
    scopeLabel: 'All services',
    opening: 0,
    aging: const [0, 0, 0, 0],
    lines: lines,
  );
  return b.length;
}

void main() {
  test('huge single detail', () async {
    final details = [
      'Invoice',
      for (var i = 0; i < 200; i++)
        'Visa · Traveller $i · Passport AB$i · Calculation PKR 37,730 per person',
    ].join('\n');
    expect(await build([line(details)]), greaterThan(10000));
  });
  test('urdu emoji special', () async {
    // Urdu, arrows, symbols and an emoji still make a whole document
    // (it was a print of the size; the analyzer refuses print, 21 Dec).
    expect(
      await build([
        line('Invoice\nVisa · محمد احمد · Lahore → Jeddah · ★ ₹ ✈ 😀'),
      ]),
      greaterThan(10000),
    );
  });
  test('empty lines', () async {
    expect(await build([]), greaterThan(10000));
  });
}
