// The per-row download button on the Vouchers register.
//
// The button itself is a dumb widget — the `export` permission gate
// lives in the tile that renders it — so it pumps here with no
// Riverpod and no Firestore. The tap is NOT exercised: on the web it
// downloads the file, and in a VM test the download stub hands the
// bytes to the platform share sheet, which has no plugin here. The
// render (tooltip + icon) is what proves the row exposes the action;
// the bytes it would download are proven by voucher_pdf_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/widgets/voucher_pdf_button.dart';

void main() {
  testWidgets('the voucher row exposes a download action', (tester) async {
    final txn = FinTxn(
      voucher: VoucherType.expense,
      date: DateTime(2026, 11, 16),
      debitAccountId: 'salaries_staff',
      creditAccountId: 'bank',
      amountPkr: 23330,
      refNo: 'MF-VCH-261116-528992',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VoucherPdfDownloadButton(
            txn: txn,
            debit: 'Salaries & Staff',
            credit: 'Bank Account',
          ),
        ),
      ),
    );
    expect(find.byTooltip('Download voucher PDF'), findsOneWidget);
    expect(find.byIcon(Icons.download), findsOneWidget);
  });
}
