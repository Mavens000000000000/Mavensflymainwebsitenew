import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/ledger_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<LedgerPdfLine> lines(int n, {bool balance = true}) => [
        for (var i = 0; i < n; i++)
          LedgerPdfLine(
              date: DateTime(2026, 12, 1 + i % 28),
              type: i.isEven ? 'Sale Invoice' : 'Customer Receipt',
              ref: 'MF-INV-2612-${1000 + i}',
              account: 'Accounts Receivable (Customers)',
              party: 'Hamza Tariq',
              description: 'Lahore to Jeddah return, two passengers',
              debit: i.isEven ? 185000 : 0,
              credit: i.isEven ? 0 : 100000,
              balance: balance ? 85000 * (i + 1) : null,
              status: i % 7 == 6 ? 'Awaiting approval' : 'Posted'),
      ];

  test('one account: a PDF with opening, running and closing balance',
      () async {
    final bytes = await buildLedgerPdfBytes(
        accountName: 'Accounts Receivable (Customers)',
        accountType: 'Asset',
        accountCode: 'ar',
        from: DateTime(2026, 12),
        to: DateTime(2026, 12, 31),
        opening: 12000,
        totalDebit: 185000,
        totalCredit: 100000,
        closing: 97000,
        printedBy: 'Nida Akram',
        lines: lines(2),
        docSettings: const {});
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(3000));
    await File('/tmp/ledger-one.pdf').writeAsBytes(bytes);
  });

  test('all accounts over many pages, and an empty ledger, both render',
      () async {
    final many = await buildLedgerPdfBytes(
        scope: 'All accounts',
        opening: 0,
        totalDebit: 9250000,
        totalCredit: 9250000,
        lines: lines(140, balance: false),
        docSettings: const {});
    expect(String.fromCharCodes(many.take(5)), '%PDF-');
    await File('/tmp/ledger-all.pdf').writeAsBytes(many);
    final none = await buildLedgerPdfBytes(
        opening: 0,
        totalDebit: 0,
        totalCredit: 0,
        lines: const [],
        docSettings: const {});
    expect(String.fromCharCodes(none.take(5)), '%PDF-');
  });
}
