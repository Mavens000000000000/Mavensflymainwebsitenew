import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

/// The words of a PDF, or null where pdftotext is not installed.
String? _words(List<int> bytes, String name) {
  final f = File('${Directory.systemTemp.path}/$name')..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-layout', f.path, '-']);
    return r.exitCode == 0 ? '${r.stdout}' : null;
  } catch (_) {
    return null;
  } finally {
    f.deleteSync();
  }
}

void main() {
  test('the statement PDF names the sub-head when it is given one', () async {
    const agent = Party(id: 'a1', name: 'Karwan Travels Lahore', type: 'agent');
    final lines = [
      StatementLine(
          date: DateTime(2026, 12, 14),
          voucherLabel: 'Invoice',
          ref: 'MF-INV-1',
          details: 'Umrah',
          debit: 1500000,
          credit: 0,
          balance: 1500000),
    ];
    Future<String?> pdf(String subHead) async => _words(
        await buildPartyStatementPdfBytes(
            party: agent,
            from: DateTime(2026, 12, 1),
            to: DateTime(2026, 12, 31),
            scopeLabel: 'All departments',
            opening: 0,
            lines: lines,
            aging: const [0, 0, 0, 0],
            docSettings: const {},
            subHead: subHead),
        'stmt.pdf');
    final withHead = await pdf('Receivable - Travel Agents');
    if (withHead == null) return markTestSkipped('pdftotext is not installed');
    expect(withHead, contains('Chart of Accounts: Receivable - Travel Agents'));
    expect(await pdf(''), isNot(contains('Chart of Accounts')));
  });

  test('a ticket invoice prints the city with its code', () async {
    final doc = InvoiceDoc(
        id: 'i1',
        number: 'MF-INV-261214-723921',
        customerName: 'Azam Ali',
        phone: '0300 0000000',
        dept: 'ticketing',
        createdAt: DateTime(2026, 12, 14),
        items: const [
          InvoiceItem(title: 'Air ticket · Azam Ali', unitPkr: 85500, details: [
            ItemDetail('Passenger', 'Azam Ali'),
            ItemDetail('Sector', 'ISB › BAH'),
          ]),
        ]);
    final words = _words(
        await buildInvoicePdfBytes(doc, docSettings: const {}), 'inv.pdf');
    if (words == null) return markTestSkipped('pdftotext is not installed');
    // A long sector may wrap inside its cell.
    final flat = words.replaceAll(RegExp(r'\s+'), ' ');
    expect(flat, contains('Islamabad (ISB) › Bahrain (BAH)'));
  });

  test('a SAR statement prints the actual SAR entries, no rupees',
      () async {
    // Owner, 22 Dec (Shah Sheraz DXB Visas): choosing SAR must show
    // the SAR entries as recorded — SAR 620 + SAR 95 = SAR 715 — and
    // no PKR figure anywhere. The old print divided the rupee ledger
    // by a typed "PKR per 1 SAR" rate.
    const vendor =
        Party(id: 'v1', name: 'Shah Sheraz DXB Visas', type: 'vendor');
    final lines = [
      StatementLine(
          date: DateTime(2026, 12, 19),
          voucherLabel: 'Vendor Bill',
          ref: 'MF-INV-20261219-0001-COST-9',
          details: 'Visit visa Dubai, 2 adults. SAR 310 x 2 = SAR 620 '
              '(PKR 47,740 @ 77)',
          debit: 47740,
          credit: 0,
          balance: 47740,
          fx: 620,
          fxBalance: 620,
          fxRate: 77),
      StatementLine(
          date: DateTime(2026, 12, 19),
          voucherLabel: 'Vendor Bill',
          ref: 'MF-INV-20261219-0001-COST-10',
          details: 'Visit visa Dubai, 1 infant. SAR 95 (PKR 7,315)',
          debit: 7315,
          credit: 0,
          balance: 55055,
          fx: 95,
          fxBalance: 715,
          fxRate: 77),
    ];
    final text = _words(
        await buildPartyStatementPdfBytes(
            party: vendor,
            from: DateTime(2026, 12, 1),
            to: DateTime(2026, 12, 31),
            scopeLabel: 'All services',
            opening: 0,
            lines: lines,
            aging: const [55055, 0, 0, 0],
            docSettings: const {},
            fx: FxStatement('SAR', 0, lines),
            printCurrency: 'SAR'),
        'stmt-sar.pdf');
    if (text == null) return;
    expect(text, contains('SAR 620'));
    expect(text, contains('SAR 95'));
    expect(text, contains('SAR 715'));
    expect(text, isNot(contains('47,740')));
    expect(text, isNot(contains('55,055')));
    expect(text, isNot(contains('PKR')));
    expect(text, isNot(contains('per SAR 1')));
  });
}
