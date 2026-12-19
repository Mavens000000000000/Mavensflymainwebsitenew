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
        title: 'Visa · Umrah Visa · Saudia · 15 Days · kashif MTTL',
        qty: 3,
        unitPkr: 37730,
        details: [
          ItemDetail('Traveller 1', 'Adeeba Shahzad · Passport SP5168311 '
              '· Female · Pakistani'),
          ItemDetail('Traveller 2', 'Rameen Shahzad · Passport VJ5169181 '
              '· Female · Pakistani'),
          ItemDetail('Traveller 3', 'Shahzad Ahmad · Passport JW1185071 '
              '· Male · Pakistani'),
          ItemDetail('Duration', '15 Days'),
          ItemDetail('Calculation', 'PKR 37,730 per person × 3 persons = PKR 113,190'),
        ]),
    InvoiceItem(
        title: 'Visa · Dubai Visa · UAE · 30 Days · 2 adults · '
            'Shah Sheraz DXB VISAS',
        qty: 2,
        unitPkr: 25025,
        details: [ItemDetail('Duration', '30 Days')]),
    InvoiceItem(
        title: 'Hotel · Badar Al Maasa, Makkah · Double · 3 guests',
        unitPkr: 130900,
        details: [
          ItemDetail('Check-in', '6 Dec 2026'),
          ItemDetail('Check-out', '11 Dec 2026'),
          ItemDetail('Guests', 'Adeeba Shahzad, Rameen Shahzad, '
              'Shahzad Ahmad'),
        ]),
    InvoiceItem(
        title: 'Air ticket · Adeeba Shahzad · Airblue (PA) · '
            'Lahore (LHE) › Jeddah (JED) · Economy · 6 Dec 2026',
        unitPkr: 115115,
        details: [
          ItemDetail('Passenger name', 'Adeeba Shahzad'),
          ItemDetail('Sector', 'LHE › JED'),
        ]),
  ],
  createdBy: 'mavensflytravelandtours@gmail.com',
);

final _now = DateTime.utc(2026, 12, 19, 2, 19);

FinTxn _bill() => buildCostBill(
      invoice: _invoice,
      n: 8,
      vendorId: 'VE-kashif',
      vendorName: 'kashif MTTL',
      service: 'visas',
      amountPkr: 108570,
      by: 'mavensflytravelandtours@gmail.com',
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
    expect(text, contains('Adeeba Shahzad'));
    expect(text, contains('Rameen Shahzad'));
    expect(text, contains('Shahzad Ahmad'));
    // The whole register record prints on the vendor bill: passport
    // and gender, not the name alone (owner, 19 Dec evening).
    expect(text, contains('SP5168311'));
    expect(text, contains('Female'));
    expect(text, contains('JW1185071'));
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
      createdBy: 'mavensflytravelandtours@gmail.com',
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
    final dir = Directory('../vendor-cost-fix-2026-12-19')
      ..createSync(recursive: true);
    File('${dir.path}/sample-vendor-voucher-gill-travel.pdf')
        .writeAsBytesSync(bytes);
    expect(bytes.length, greaterThan(1000));
  });

  test('a new reversal carries the bill words in its own description',
      () {
    final rev = buildCostReversal(_bill(),
        by: 'mavensflytravelandtours@gmail.com',
        approved: true,
        now: _now);
    expect(rev.description,
        startsWith('Reversal of MF-INV-261219-112439-COST-8'));
    expect(rev.description, contains('Cost of invoice'));
    expect(rev.description, contains('Umrah Visa'));
    expect(rev.description, contains('kashif MTTL'));
  });
}
