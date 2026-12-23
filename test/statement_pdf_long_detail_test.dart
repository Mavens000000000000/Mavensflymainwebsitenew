// Owner, 20 Dec: travel-agent statement PDF would not download or
// open. One invoice with many services made a table row taller than
// the page; MultiPage spun to its cap and died. Detail now continues
// on following rows. 22 Dec: the same for one sentence that names a whole
// group, a vendor's bill for 160 visas.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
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

const _vendor = Party(id: 'VE-1', name: 'ZZ Test Desk', type: 'vendor');

/// Made-up names of the length real ones have, no two alike.
String _traveller(int i) =>
    '${const ['Test', 'Sample', 'Example', 'Specimen'][i % 4]} Traveller '
    '${String.fromCharCodes([65 + i % 26, 97 + i ~/ 26 % 26, 97 + i ~/ 676])}';

/// The vendor's paper with one bill for [names], sold as one line of the
/// service form or, with [apart], as a line for each traveller and the cost
/// on the invoice as a whole. Its words by line, as a reader sees them; null
/// where pdftotext is missing.
Future<String?> _vendorPaper(List<String> names, {bool apart = false}) async {
  final invoice = InvoiceDoc(
      id: 'i1',
      number: 'MF-INV-1',
      customerName: 'Sample Agency',
      phone: '',
      dept: 'visas',
      items: apart
          ? [
              for (final n in names)
                InvoiceItem(
                    title: 'Umrah visa · $n',
                    unitPkr: 50050,
                    details: [ItemDetail('Traveller', n)]),
            ]
          : [
              visaLine(
                  visaType: 'Umrah Visa',
                  country: 'Saudi Arabia',
                  travellers: names.length,
                  travellerNames: names.join('\n'),
                  feePkr: 50050),
            ]);
  final bill = buildCostBill(
      invoice: invoice,
      n: 1,
      vendorId: _vendor.id,
      vendorName: _vendor.name,
      service: 'visas',
      amountPkr: 36190,
      by: 'acc@example.test',
      approved: true,
      now: DateTime(2026, 12, 22),
      note: apart ? '' : costLineTag(0, invoice.items.first.title));
  final pdf = await buildPartyStatementPdfBytes(
      party: _vendor,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
      scopeLabel: 'All services',
      opening: 0,
      aging: const [0, 0, 0, 0],
      lines: [
        StatementLine(
            date: DateTime(2026, 12, 22),
            voucherLabel: 'Vendor Bill',
            ref: bill.refNo,
            details: costStatementDetails(bill, [invoice]).join('\n'),
            debit: 0,
            credit: 36190,
            balance: -36190),
      ]);
  final f = File('${Directory.systemTemp.path}/vendor-paper-of-a-group.pdf')
    ..writeAsBytesSync(pdf);
  try {
    final r = Process.runSync('pdftotext', ['-raw', f.path, '-']);
    return r.exitCode == 0 ? '${r.stdout}' : null;
  } catch (_) {
    return null;
  } finally {
    f.deleteSync();
  }
}

void main() {
  for (final (many, apart) in [
    (160, false), (400, false), (1000, false), (160, true), //
  ]) {
    test(
        'a vendor\'s bill for a group of $many'
        '${apart ? ', a line for each,' : ' on one line'} prints, with '
        'every name', () async {
      final names = [for (var i = 0; i < many; i++) _traveller(i)];
      expect(names.toSet().length, many);
      final watch = Stopwatch()..start();
      final paper = await _vendorPaper(names, apart: apart);
      // It took half a minute to fail; now it is ready in under one second.
      expect(watch.elapsed, lessThan(const Duration(seconds: 15)));
      if (paper == null) return markTestSkipped('pdftotext is not installed');
      final words = paper.replaceAll(RegExp(r'\s+'), ' ');
      expect([for (final n in names) if (!words.contains(n)) n], isEmpty);
      expect(words, contains('PKR 36,190.'));
    });
  }

  test('a title stands before its own name, not behind the one before',
      () async {
    final paper = await _vendorPaper(const [
      'Mr. Test Traveller One', 'Mrs. Test Traveller Two', //
      'T. Traveller Three',
    ]);
    if (paper == null) return markTestSkipped('pdftotext is not installed');
    expect(
        paper.split('\n'),
        contains(startsWith('Visa — Umrah Visa · Saudi Arabia — '
            'Mr. Test Traveller One, Mrs. Test')));
    expect(paper, isNot(contains('Mrs.\n')));
    expect(paper, isNot(contains('T.\n')));
  });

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
