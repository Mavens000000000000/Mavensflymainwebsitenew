// A vendor cost bill and its reversal carry the invoice in their
// reference (`<invoice>-COST-<n>` / `…-REV`), never as the reference
// itself — so the voucher PDF's Details used to come out empty apart
// from who entered it (owner screenshot 2026-12-19: voucher
// MF-INV-261219-112439-COST-8-REV, Gill Travel, kashif MTTL,
// SAR 1,410 @ 77 = Rs 108,570, Particulars only "Reversal of …").
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/voucher_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart'
    show kAccountsPayableId;
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show voucherDetailLines;

import 'support/test_output.dart';

const _invoice = InvoiceDoc(
  id: 'inv-gill',
  number: 'MF-INV-261219-112439',
  customerName: 'Gill Travel',
  phone: '',
  dept: 'accounts',
  partyType: 'b2b',
  bookingNumber: 'MF-BKG-261219-112439',
  items: [
    InvoiceItem(
        title: 'Visa · Umrah Visa · Saudia · 15 Days',
        qty: 3,
        unitPkr: 37730,
        details: [
          ItemDetail('Traveller 1', 'Test Traveller One · Passport ZZ0000001 '
              '· Female · Pakistani'),
          ItemDetail('Traveller 2', 'Test Traveller Two · Passport ZZ0000002 '
              '· Female · Pakistani'),
          ItemDetail('Traveller 3', 'Test Traveller Three · Passport ZZ0000003 '
              '· Male · Pakistani'),
          ItemDetail('Duration', '15 Days'),
          ItemDetail('Calculation', 'PKR 37,730 per person × 3 persons = PKR 113,190'),
        ]),
    InvoiceItem(
        title: 'Visa · Dubai Visa · UAE · 30 Days · 2 adults',
        qty: 2,
        unitPkr: 25025,
        details: [ItemDetail('Duration', '30 Days')]),
    InvoiceItem(
        title: 'Hotel · Badar Al Maasa, Makkah · Double · 3 guests',
        unitPkr: 130900,
        details: [
          ItemDetail('Check-in', '6 Dec 2026'),
          ItemDetail('Check-out', '11 Dec 2026'),
          ItemDetail('Guests', 'Test Traveller One, Test Traveller Two, '
              'Test Traveller Three'),
        ]),
    InvoiceItem(
        title: 'Air ticket · Test Traveller One · Airblue (PA) · '
            'Lahore (LHE) › Jeddah (JED) · Economy · 6 Dec 2026',
        unitPkr: 115115,
        details: [
          ItemDetail('Passenger name', 'Test Traveller One'),
          ItemDetail('Sector', 'LHE › JED'),
        ]),
  ],
  createdBy: 'ceo@example.test',
);

final _now = DateTime.utc(2026, 12, 19, 2, 19);

FinTxn _bill() => buildCostBill(
      invoice: _invoice,
      n: 8,
      vendorId: 'VE-kashif',
      vendorName: 'kashif MTTL',
      service: 'visas',
      amountPkr: 108570,
      by: 'ceo@example.test',
      approved: true,
      now: _now,
      note: costLineTag(0, _invoice.items[0].title),
      currency: 'SAR',
      fxAmount: 1410,
      fxRate: 77,
    );

void main() {
  test('a cost bill voucher shows its invoice, booking and service', () {
    final lines = voucherDetailLines(_bill(), const [_invoice]);
    final text = lines.join('\n');
    expect(text, contains('Against invoice MF-INV-261219-112439'));
    expect(text, contains('Customer: Gill Travel'));
    expect(text, contains('Booking: MF-BKG-261219-112439'));
    expect(text, contains('Umrah Visa'));
    // Owner rule: the vendor bill carries ONLY the costed service
    // line in full — passengers and facts — at the cost amount.
    // The invoice's other services never appear on this vendor's bill.
    expect(text, contains('Test Traveller One'));
    expect(text, contains('Test Traveller Two'));
    expect(text, contains('Test Traveller Three'));
    // The whole register record prints on the vendor bill: passport
    // and gender, not the name alone (owner, 19 Dec evening).
    expect(text, contains('ZZ0000001'));
    expect(text, contains('Female'));
    expect(text, contains('ZZ0000003'));
    expect(text, contains('Male'));
    expect(text, isNot(contains('Dubai Visa')));
    expect(text, isNot(contains('Shah Sheraz')));
    expect(text, isNot(contains('Badar Al Maasa')));
    expect(text, isNot(contains('Air ticket')));
    expect(text, isNot(contains('Airblue')));
    // No selling price or price calculation on the vendor bill.
    expect(text, isNot(contains('37,730')));
    expect(
        text,
        contains('Calculation: SAR 470 per person × 3 persons '
            '= SAR 1,410 at 77 = PKR 108,570'));
    expect(text, isNot(contains('113,190')));
    expect(text, isNot(contains('115,115')));
    expect(text, isNot(contains('25,025')));
  });

  test('an old reversal (reference only) still shows the cost detail',
      () {
    final bill = _bill();
    // As written before reversals carried the bill's words.
    final rev = FinTxn(
      voucher: VoucherType.journal,
      date: _now,
      debitAccountId: kAccountsPayableId,
      creditAccountId: bill.debitAccountId,
      amountPkr: bill.amountPkr,
      partyId: bill.partyId,
      dept: bill.dept,
      invoiceId: bill.invoiceId,
      description: 'Reversal of ${bill.refNo}',
      refNo: '${bill.refNo}-REV',
      currency: 'SAR',
      fxRate: 77,
      amountFx: 1410,
      createdBy: 'ceo@example.test',
      createdAt: _now,
    );
    final text =
        voucherDetailLines(rev, const [_invoice], txns: [bill, rev])
            .join('\n');
    expect(text, contains('Against invoice MF-INV-261219-112439'));
    expect(text, contains('Cost of invoice MF-INV-261219-112439'));
    expect(text, contains('kashif MTTL'));
    expect(text, contains('Customer: Gill Travel'));
    expect(text, contains('Umrah Visa'));
    expect(text, isNot(contains('Dubai Visa')));
    expect(text, isNot(contains('Badar Al Maasa')));
    expect(text, isNot(contains('Air ticket')));
  });

  test('sample vendor voucher renders only the costed service', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final bill = _bill();
    final bytes = await buildVoucherPdfBytes(
      txn: bill,
      debitAccount: 'Cost of Sales — Visas',
      creditAccount: 'Payable - Vendors',
      partyName: 'kashif MTTL',
      details: voucherDetailLines(bill, const [_invoice]),
    );
    final dir = testOutputDir('vendor-cost-fix-2026-12-19');
    File('${dir.path}/sample-vendor-voucher-gill-travel.pdf')
        .writeAsBytesSync(bytes);
    expect(bytes.length, greaterThan(1000));
  });

  test('a hotel bill repeats its own working as the calculation line, '
      'never a per-person rate worked back from the sum', () {
    // Costs and vendors wrote the vendor's room rate: that is what the
    // paper shows the vendor, not SAR 7,500 shared over 3 persons.
    const working =
        'SAR 50 × 15 rooms × 10 nights = SAR 7,500 at 75 = PKR 562,500';
    final bill = buildCostBill(
      invoice: _invoice,
      n: 9,
      vendorId: 'VE-ZZ',
      vendorName: 'ZZ Test Hotel Desk',
      service: 'hotels',
      amountPkr: 562500,
      by: 'ceo@example.test',
      approved: true,
      now: _now,
      note: '${costLineTag(2, _invoice.items[2].title)} — $working',
      currency: 'SAR',
      fxAmount: 7500,
      fxRate: 75,
    );
    final text = voucherDetailLines(bill, const [_invoice]).join('\n');
    expect(text, contains('Calculation: $working'));
    expect(text, isNot(contains('per person ×')));
    expect(text, contains('Badar Al Maasa'));
    expect(text, isNot(contains('Umrah Visa')));
    // Its reversal, which only refers to the bill, repeats the same.
    final rev = buildCostReversal(bill,
        by: 'ceo@example.test', approved: true, now: _now);
    final revText =
        voucherDetailLines(rev, const [_invoice], txns: [bill, rev])
            .join('\n');
    expect(revText, contains('Calculation: $working'));
  });

  test('a new reversal carries the bill words in its own description',
      () {
    final rev = buildCostReversal(_bill(),
        by: 'ceo@example.test',
        approved: true,
        now: _now);
    expect(rev.description,
        startsWith('Reversal of MF-INV-261219-112439-COST-8'));
    expect(rev.description, contains('Cost of invoice'));
    expect(rev.description, contains('Umrah Visa'));
    expect(rev.description, contains('kashif MTTL'));
  });
}
