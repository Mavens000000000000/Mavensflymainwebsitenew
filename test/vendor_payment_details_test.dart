// Owner, 26 Dec: the vendor PAYMENT voucher (MF-VPV-…) against a
// hotel COST-1 bill showed only "Entered by" in Details. A payment's
// own reference is its payment number; the bill stands in billId and
// in its words. Every door — PDF, popup, statement — now resolves
// through the settled bill and shows the entered detail.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/core/utils/export/voucher_pdf.dart';
import 'package:mavensfly/data/invoice_costs.dart'
    show linkedInvoiceOf, settledCostBillRef, staffCostDetails;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showVoucherDetail, voucherDetailLines;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart'
    show statementInvoiceNo;

import 'support/test_output.dart';

const _hotel = InvoiceItem(
  title: 'Hotel: Test Guest One, Sample Al Maqam Hotel, Makkah, 2026-12-23',
  qty: 1,
  unitPkr: 178640,
  details: [
    ItemDetail('Guest name', 'Test Guest One'),
    ItemDetail('Hotel', 'Sample Al Maqam Hotel'),
    ItemDetail('City', 'Makkah'),
    ItemDetail('Check-in', '2026-12-23'),
    ItemDetail('Check-out', '2026-12-27'),
    ItemDetail('Adults', '4'),
    ItemDetail('Room category', 'Quad'),
    ItemDetail('Priced at', 'SAR 2320 at ROE 77'),
  ],
);

const _inv = InvoiceDoc(
  id: 'inv-1',
  number: 'MF-INV-20261222-0011',
  customerName: 'Sample Travel Agent',
  phone: '',
  dept: 'hotels',
  partyType: 'b2b',
  serviceCategory: 'Hotel',
  items: [_hotel],
);

final _bill = FinTxn(
  id: 'bill-1',
  voucher: VoucherType.bill,
  date: DateTime(2026, 12, 22),
  debitAccountId: 'cos-hotels',
  creditAccountId: 'ap',
  amountPkr: 200200,
  currency: 'SAR',
  amountFx: 2600,
  fxRate: 77,
  partyId: 'vendor-1',
  refNo: 'MF-INV-20261222-0011-COST-1',
  description: 'Hotel cost',
);

// The owner's payment: SAR 2,600 at ROE 75.50 = PKR 196,300.
final _payment = FinTxn(
  id: 'pay-1',
  voucher: VoucherType.payment,
  date: DateTime(2026, 12, 22),
  debitAccountId: 'ap',
  creditAccountId: 'bank',
  amountPkr: 196300,
  currency: 'SAR',
  amountFx: 2600,
  fxRate: 75.5,
  partyId: 'vendor-1',
  dept: 'hotels',
  refNo: 'MF-VPV-261222-518701',
  description: 'Payment to Sample Vendor against '
      'MF-INV-20261222-0011-COST-1 · SAR 2600 at ROE 75.5 · settled · '
      'via Bank Transfer · Ref: 006099 · SAR 2600 Paid Against '
      'Test Guest One booking',
  billId: 'bill-1',
  payGroup: 'MF-VPV-261222-518701',
  createdBy: 'accounts@example.test',
  createdAt: DateTime(2026, 12, 22, 14, 24),
);

void main() {
  test('the payment resolves its bill and invoice', () {
    expect(settledCostBillRef(_payment, txns: [_bill]),
        'MF-INV-20261222-0011-COST-1');
    // Even with no loaded bill, its own words name it.
    expect(settledCostBillRef(_payment),
        'MF-INV-20261222-0011-COST-1');
    expect(linkedInvoiceOf(_payment, const [_inv], txns: [_bill])?.number,
        'MF-INV-20261222-0011');
    expect(
        statementInvoiceNo(_payment, {'MF-INV-20261222-0011': _inv}),
        'MF-INV-20261222-0011');
  });

  test('payment voucher Details carry every entered hotel fact', () {
    final text =
        voucherDetailLines(_payment, const [_inv], txns: [_bill]).join('\n');
    for (final fact in [
      'Against vendor bill MF-INV-20261222-0011-COST-1',
      'Against invoice MF-INV-20261222-0011',
      'Guest name: Test Guest One',
      'Hotel: Sample Al Maqam Hotel',
      'City: Makkah',
      'Check-in: 2026-12-23',
      'Check-out: 2026-12-27',
      'Nights: 4',
      'Adults: 4',
      'Room category: Quad',
      // Hand math: SAR 650 x 4 = SAR 2,600 at 75.50 = PKR 196,300.
      'SAR 650 per person × 4 persons = SAR 2,600 at 75.50 = PKR 196,300',
    ]) {
      expect(text, contains(fact), reason: fact);
    }
    // Vendor paper: selling never shows.
    expect(text, isNot(contains('Priced at')));
    expect(text, isNot(contains('178,640')));
    expect(text, isNot(contains('SAR 2320')));
  });

  test('statement narration names the settled bill and guest', () {
    final lines = staffCostDetails(_payment, const [_inv], txns: [_bill]);
    final text = lines.join('\n');
    expect(text, contains('Payment against vendor bill'));
    expect(text, contains('Test Guest One'));
    expect(text, contains('Paid:'));
    expect(text, contains('196,300'));
  });

  test('the payment voucher PDF builds for the screenshot', () async {
    final bytes = await buildVoucherPdfBytes(
      txn: _payment,
      debitAccount: 'Payable - Vendors',
      creditAccount: 'Sample Bank',
      partyName: 'Sample Vendor',
      details: voucherDetailLines(_payment, const [_inv], txns: [_bill]),
    );
    expect(bytes.length, greaterThan(1000));
    testOutputFile('vendor-payment-details/voucher.pdf')
        .writeAsBytesSync(bytes);
  });

  testWidgets('the payment popup shows the entered hotel detail',
      (tester) async {
    tester.view.physicalSize = const Size(1366, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        finTxnsProvider.overrideWith((ref) => Stream.value([_bill, _payment])),
        invoicesProvider.overrideWith((ref) => Stream.value(const [_inv])),
        partiesProvider.overrideWith((ref) => Stream.value(const [
              Party(
                  id: 'vendor-1',
                  name: 'Sample Vendor',
                  type: 'vendor',
                  phone: ''),
            ])),
        finAccountsProvider.overrideWith((ref) => Stream.value(const [
              FinAccount(
                  id: 'ap',
                  name: 'Payable - Vendors',
                  type: AccountType.liability),
              FinAccount(
                  id: 'bank', name: 'Sample Bank', type: AccountType.asset),
              FinAccount(
                  id: 'cos-hotels',
                  name: 'Cost of Sales Hotels',
                  type: AccountType.expense),
            ])),
        staffSelfProvider.overrideWith((ref) => Stream.value(
            const StaffMember(
                email: 'ceo@example.test',
                name: 'CEO',
                department: Department.superAdmin))),
        finPermsProvider.overrideWithValue(const FinanceUser(
            email: 'manager@example.test',
            admin: true,
            role: 'financeManager')),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showVoucherDetail(context, _payment),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    for (final fact in [
      'SERVICE DETAILS',
      'Test Guest One',
      'Sample Al Maqam Hotel',
      '2026-12-23',
      '2026-12-27',
      'Quad',
    ]) {
      expect(find.textContaining(fact), findsWidgets, reason: fact);
    }
    final boundary = tester
        .renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('vendor-payment-details/screenshots/01-payment-popup.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
