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

  test('a statement printed in riyals divides every figure by the rate',
      () async {
    const agent = Party(id: 'a1', name: 'Karwan Travels Lahore', type: 'agent');
    final text = _words(
        await buildPartyStatementPdfBytes(
            party: agent,
            from: DateTime(2026, 12, 1),
            to: DateTime(2026, 12, 31),
            scopeLabel: 'All services',
            opening: 0,
            lines: [
              StatementLine(
                  date: DateTime(2026, 12, 14),
                  voucherLabel: 'Invoice',
                  ref: 'MF-INV-1',
                  details: 'Umrah',
                  debit: 1500000,
                  credit: 0,
                  balance: 1500000),
            ],
            aging: const [1500000, 0, 0, 0],
            docSettings: const {},
            printCurrency: 'SAR',
            printRate: 75),
        'stmt-sar.pdf');
    if (text == null) return;
    expect(text, contains('SAR 20,000'));
    expect(text, contains('Rs 75 per SAR 1'));
    expect(text, isNot(contains('1,500,000')));
  });
}
