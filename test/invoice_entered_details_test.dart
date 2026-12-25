// Owner, 25 Dec: an invoice line entered through Add entry titled
// itself with a comma summary, and the invoice dropped every fact
// the summary already ran together — guest, hotel, city and
// check-in never printed, only check-out, adults and room category
// did. The invoice now heads the line with its service and prints
// every entered fact labelled; the statement stays tidy.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/core/utils/export/voucher_pdf.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show voucherDetailLines;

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

void main() {
  test('a comma-summary hotel line keeps every entered fact', () {
    expect(_hotel.invoiceHeading, 'Hotel');
    expect(_hotel.invoiceDetails.map((d) => d.label), [
      'Guest name', 'Hotel', 'City', 'Check-in', 'Check-out',
      'Adults', 'Room category', 'Priced at',
    ]);
    expect(_hotel.calculationLabel,
        'Hotel — Sample Al Maqam Hotel, Makkah · Test Guest One');
    // Adults 4 is the party: the per-person share shows, and lands
    // on the line total exactly (44,660 x 4 = 178,640).
    expect(personsOnInvoiceLine(_hotel), 4);
    expect(perPersonCalculation(_hotel),
        contains('PKR 44,660 per person × 4 persons = PKR 178,640'));
  });

  test('posting-center titles head by service, facts intact', () {
    const visa = InvoiceItem(
      title: 'Umrah visa — Test Traveller One',
      unitPkr: 36500,
      details: [
        ItemDetail('Passenger name', 'Test Traveller One'),
        ItemDetail('Passport number', 'ZZ0000001'),
        ItemDetail('Visa type', 'Umrah'),
        ItemDetail('Travel date', '2027-01-15'),
        ItemDetail('Return date', '2027-01-30'),
      ],
    );
    expect(visa.invoiceHeading, 'Visa');
    expect(visa.invoiceDetails, hasLength(5));
    const ticket = InvoiceItem(
      title: 'Air ticket LHE-JED — Test Traveller One',
      unitPkr: 120000,
      details: [
        ItemDetail('Passenger name', 'Test Traveller One'),
        ItemDetail('Sector', 'LHE-JED'),
        ItemDetail('PNR', 'ABC123'),
        ItemDetail('Travel date', '2027-01-15'),
      ],
    );
    expect(ticket.invoiceHeading, 'Air ticket');
    expect(ticket.invoiceDetails, hasLength(4));
    // A service-form line keeps its own heading.
    const form = InvoiceItem(
      title: 'Hotel · Sample Towers, Makkah · Quad',
      unitPkr: 1,
      details: [ItemDetail('Hotel', 'Sample Towers')],
    );
    expect(form.invoiceHeading, 'Hotel');
  });

  test('the cost voucher shows every entered hotel fact, no selling',
      () {
    const inv = InvoiceDoc(
      id: 'inv-1',
      number: 'MF-INV-20261222-0011',
      customerName: 'Sample Travel Agent',
      phone: '',
      dept: 'hotels',
      partyType: 'b2b',
      serviceCategory: 'Hotel',
      items: [_hotel],
    );
    // No "Line n" tag in the description: the COST-1 reference names
    // the line (owner screenshot, 25 Dec: Particulars title alone,
    // check-out/room/adults/nights missing).
    final bill = FinTxn(
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 22),
      debitAccountId: 'cos-hotels',
      creditAccountId: 'vendor-bkt',
      amountPkr: 200200,
      currency: 'SAR',
      amountFx: 2600,
      fxRate: 77,
      refNo: 'MF-INV-20261222-0011-COST-1',
      description: 'Hotel cost',
    );
    final text = voucherDetailLines(bill, const [inv]).join('\n');
    for (final fact in [
      'Guest name: Test Guest One',
      'Hotel: Sample Al Maqam Hotel',
      'City: Makkah',
      'Check-in: 2026-12-23',
      'Check-out: 2026-12-27',
      'Nights: 4',
      'Adults: 4',
      'Room category: Quad',
    ]) {
      expect(text, contains(fact), reason: fact);
    }
    // Vendor paper: our selling price never shows.
    expect(text, isNot(contains('Priced at')));
    expect(text, isNot(contains('178,640')));
    expect(text, isNot(contains('SAR 2320')));
    // Statement/voucher line for the same comma-summary item.
    expect(_hotel.statementLine, contains('Guest name: Test Guest One'));
    expect(_hotel.statementLine, contains('Check-out: 2026-12-27'));
  });

  test('the cost voucher PDF builds for the screenshot', () async {
    const inv = InvoiceDoc(
      id: 'inv-1',
      number: 'MF-INV-20261222-0011',
      customerName: 'Sample Travel Agent',
      phone: '',
      dept: 'hotels',
      partyType: 'b2b',
      serviceCategory: 'Hotel',
      items: [_hotel],
    );
    final bill = FinTxn(
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 22),
      debitAccountId: 'cos-hotels',
      creditAccountId: 'vendor-bkt',
      amountPkr: 200200,
      currency: 'SAR',
      amountFx: 2600,
      fxRate: 77,
      refNo: 'MF-INV-20261222-0011-COST-1',
      description: 'Hotel cost',
    );
    final bytes = await buildVoucherPdfBytes(
      txn: bill,
      debitAccount: 'Cost of Sales Hotels',
      creditAccount: 'Sample Vendor',
      partyName: 'Sample Vendor',
      details: voucherDetailLines(bill, const [inv]),
    );
    expect(bytes.length, greaterThan(1000));
    testOutputFile('invoice-entered-details/voucher.pdf')
        .writeAsBytesSync(bytes);
  });

  test('the invoice PDF builds and is written for the screenshot',
      () async {
    final doc = InvoiceDoc(
      number: 'MF-INV-20261222-0011',
      customerName: 'Sample Travel Agent',
      phone: '+92 300 0000000',
      dept: 'hotels',
      partyType: 'b2b',
      serviceCategory: 'Hotel',
      createdAt: DateTime(2026, 12, 22),
      items: const [_hotel],
    );
    final bytes = await buildInvoicePdfBytes(doc);
    expect(bytes.length, greaterThan(1000));
    final file = testOutputFile('invoice-entered-details/invoice.pdf');
    file.writeAsBytesSync(bytes);
    expect(File(file.path).existsSync(), isTrue);
  });
}
