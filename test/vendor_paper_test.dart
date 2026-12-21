// What a vendor may read about their own entries.
//
// From 19 to 22 December 2026 a vendor's statement (PDF, Excel, e-mail
// and WhatsApp) printed the whole invoice line behind each bill: the
// customer's name, the booking number, our selling price and rate, the
// travellers' passports and the desk's notes. These tests hold the two
// halves apart: the paper says the service and the vendor's own cost,
// our screen keeps the customer, the booking and the passports, and our
// selling price stands on neither.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/vendor_paper.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show voucherDetailLines;

const _no = 'MF-INV-261210-0042';

InvoiceDoc _invoice(List<InvoiceItem> items) => InvoiceDoc(
      id: 'inv42',
      number: _no,
      customerName: 'Sample Customer Xen',
      phone: '0300 0000003',
      dept: 'visas',
      bookingNumber: 'MF-BKG-261210-0007',
      items: items,
      createdAt: DateTime(2026, 12, 10),
    );

/// The line functions/service-posting.js writes for a riyal-priced visa.
const _posted = InvoiceItem(
    title: 'Umrah visa — Sample Traveller One',
    unitPkr: 45000,
    details: [
      ItemDetail('Passenger name', 'Sample Traveller One'),
      ItemDetail('Passport number', 'ZZ1000001'),
      ItemDetail('Nationality', 'Pakistani'),
      ItemDetail('Visa type', 'Umrah'),
      ItemDetail('Travel date', '2026-12-24'),
      ItemDetail('Return date', '2027-01-08'),
      ItemDetail('Priced at', 'SAR 600 at ROE 75'),
      ItemDetail('Description', 'Group leader is his brother'),
    ]);

/// A line of the invoice form with the rate sheet's price.
const _sheet = InvoiceItem(
    title: 'Umrah visa sheet rate',
    unitPkr: 49125,
    details: [
      ItemDetail('Rate', 'SAR 655'),
      ItemDetail('ROE', '1 SAR = PKR 75'),
    ]);

/// A booking's hotel, priced in riyals.
const _hotel = InvoiceItem(
    title: 'Hotel · Sample Inn · Makkah',
    unitPkr: 53250,
    details: [
      ItemDetail('Hotel', 'Sample Inn'),
      ItemDetail('City', 'Makkah'),
      ItemDetail('Check-in', '24 Dec 2026'),
      ItemDetail('Check-out', '28 Dec 2026'),
      ItemDetail('Nights', '4'),
      ItemDetail('Room type', 'Double'),
      ItemDetail('Hotel confirmation number', 'HCN123456789'),
      ItemDetail('Guests', 'Sample Traveller One (ZZ1000001), '
          'Sample Traveller Two'),
      ItemDetail('Calculation', 'SAR 710 per stay'),
      ItemDetail('Rate of exchange', 'SAR 1 = PKR 75 (SAR 710 = PKR 53,250)'),
      ItemDetail('Additional charges', 'PKR 1,500'),
      ItemDetail('Discount', 'PKR 500'),
      ItemDetail('Rupee price (not printed)', '53250|710'),
    ]);

/// Lines from before facts were kept: everything stands in the title.
const _old = InvoiceItem(
    title: 'Umrah Visa · Traveller 1 Sample Traveller Six · PP: ZZ1000006 · '
        'Gender: Male · DOB: 01 Jan 1990 · 15 days · Rs 45,000 (per person)',
    unitPkr: 45000);
const _typed =
    InvoiceItem(title: 'Umrah visa 3 pax Rs 45000 each', unitPkr: 135000);
const _sign =
    InvoiceItem(title: 'Umrah visa · 3 pax · \u20A8 45000', unitPkr: 135000);

FinTxn _bill(InvoiceItem item, int line, num sar, {String note = ''}) =>
    buildCostBill(
      invoice: _invoice(const []),
      n: line,
      vendorId: 'VN1',
      vendorName: 'Sample Vendor Zed',
      service: item.title.toLowerCase().contains('hotel') ? 'hotels' : 'visas',
      amountPkr: sar * 77,
      by: 'accounts@example.test',
      approved: true,
      now: DateTime(2026, 12, 11),
      currency: 'SAR',
      fxAmount: sar,
      fxRate: 77,
      invoiceId: 'inv42',
      note: [
        costLineTag(line - 1, item.title),
        'SAR $sar per person × 1 person = SAR $sar at 77 = PKR ${sar * 77}',
        if (note.isNotEmpty) note,
      ].join(' — '),
    );

/// Whatever must never reach a vendor.
const _secret = [
  'Sample Customer Xen', 'MF-BKG', '0300 0000003', // the customer
  'SAR 600', 'SAR 655', 'SAR 710', '53,250', '53250', '45,000', '45000',
  'ROE', 'Rate', 'Priced', 'Discount', 'Additional charges', 'per stay',
  'Calculation', // our price
  'ZZ1000001', 'ZZ1000006', 'Passport', 'PP:', 'Pakistani', 'Gender',
  'Male', 'DOB', '1990', // the passport
  'brother', 'Description', 'our margin', // the desk's notes
];

void _clean(String paper) {
  for (final s in _secret) {
    expect(paper, isNot(contains(s)), reason: '"$s" is on the paper:\n$paper');
  }
}

String _paper(FinTxn t, InvoiceDoc? inv) =>
    vendorPaperDetails(t, voucherLabel: 'Vendor Bill', invoice: inv);

void main() {
  final inv = _invoice(const [_posted, _sheet, _hotel, _old, _typed]);

  test('a bill on paper: the service and the vendor\'s own cost, nothing of '
      'ours', () {
    final visa = _paper(_bill(_posted, 1, 500, note: 'our margin 7000'), inv);
    _clean(visa);
    expect(visa, contains('Against invoice $_no'));
    expect(visa, contains('Umrah visa — Sample Traveller One'));
    expect(visa, contains('Travel date: 2026-12-24'));
    expect(visa, contains('Return date: 2027-01-08'));
    expect(visa, contains('Cost: SAR 500 per person × 1 person = SAR 500 at '
        '77 = PKR 38500'));

    final hotel = _paper(_bill(_hotel, 3, 520), inv);
    _clean(hotel);
    for (final s in [
      'Hotel: Sample Inn', 'City: Makkah', 'Check-in: 24 Dec 2026',
      'Check-out: 28 Dec 2026', 'Nights: 4', 'Room type: Double',
      'Confirmation: HCN123456789', // the vendor's own number stays
      'Sample Traveller One, Sample Traveller Two', 'Cost: SAR 520',
    ]) {
      expect(hotel, contains(s));
    }

    final sheet = _paper(_bill(_sheet, 2, 510), inv);
    _clean(sheet);
    expect(sheet, contains('Umrah visa sheet'));
  });

  test('older lines keep their facts in the title: names and days go out, '
      'passport and price do not', () {
    final old = _paper(_bill(_old, 4, 470), inv);
    _clean(old);
    expect(old, contains('Sample Traveller Six'));
    expect(old, contains('15 days'));

    final typed = _paper(_bill(_typed, 5, 480), inv);
    _clean(typed);
    expect(typed, contains('Umrah visa 3 pax'));

    final sign = _paper(_bill(_sign, 1, 480), _invoice(const [_sign]));
    _clean(sign);
    expect(sign, contains('3 pax'));
  });

  test('a fact nobody has named for the vendor stays in the house', () {
    const later = InvoiceItem(title: 'Umrah visa', unitPkr: 1, details: [
      ItemDetail('Visa type', 'Umrah'),
      ItemDetail('Commission agreed', '12 percent'),
      ItemDetail('Customer mobile', '0300 0000009'),
    ]);
    final paper = _paper(_bill(later, 1, 500), _invoice(const [later]));
    expect(paper, contains('Umrah visa'));
    expect(paper, isNot(contains('Commission')));
    expect(paper, isNot(contains('0300')));
  });

  test('the bill is matched by title: after a line was taken off, nobody '
      'else\'s service is printed', () {
    const other = InvoiceItem(
        title: 'Umrah visa — Sample Traveller Nine',
        unitPkr: 1,
        details: [ItemDetail('Passenger name', 'Sample Traveller Nine')]);
    // The bill was entered for line 1; line 1 is another traveller now.
    final bill = _bill(_posted, 1, 500);
    final moved = _paper(bill, _invoice(const [other, _posted]));
    expect(moved, contains('Sample Traveller One'));
    expect(moved, isNot(contains('Nine')));
    // Taken off altogether: the service as the bill names it, no name.
    final gone = _paper(bill, _invoice(const [other]));
    expect(gone, isNot(contains('Nine')));
    expect(gone, contains('Umrah visa'));
    expect(gone, contains('Cost: SAR 500'));
    // No invoice at hand at all.
    final none = _paper(bill, null);
    _clean(none);
    expect(none, contains('Against invoice $_no'));
    expect(none, contains('Umrah visa'));
  });

  test('a reversal, a bill of the Posting Center\'s correction, and the '
      'vendor\'s own bill number', () {
    final bill = _bill(_posted, 1, 500);
    final back = buildCostReversal(bill,
        by: 'accounts@example.test',
        approved: true,
        now: DateTime(2026, 12, 12),
        reason: 'our margin was wrong');
    final paper = _paper(back, inv);
    _clean(paper);
    expect(paper, contains('Reversal of ${bill.refNo}'));
    expect(paper, contains('Sample Traveller One'));

    final corrected = FinTxn(
        voucher: VoucherType.bill,
        date: DateTime(2026, 12, 12),
        debitAccountId: 'cos_visas',
        creditAccountId: 'ap',
        amountPkr: 38000,
        partyId: 'VN1',
        invoiceId: _no,
        refNo: '$_no-COST-Eabc123',
        description: 'Cost of invoice $_no — ${_posted.title} — '
            'Sample Vendor Zed — PKR 38000 per person × 1 person = PKR 38000 '
            '— Bill ZED-889');
    final p = _paper(corrected, inv);
    _clean(p);
    expect(p, contains('Travel date: 2026-12-24'));
    expect(p, contains('Bill ZED-889'));
    expect(p, contains('Cost: PKR 38000 per person × 1 person'));
  });

  test('a payment keeps its words and its bank reference; a passport typed '
      'into it does not go out', () {
    FinTxn pay(String words) => FinTxn(
        voucher: VoucherType.payment,
        date: DateTime(2026, 12, 13),
        debitAccountId: 'ap',
        creditAccountId: 'bank',
        amountPkr: 38000,
        partyId: 'VN1',
        refNo: 'MF-VPV-261213-0001',
        description: words);
    const words = 'Payment to Sample Vendor Zed against $_no-COST-1 · settled '
        '· via Bank · Ref: TX1234567';
    expect(vendorPaperDetails(pay(words), voucherLabel: 'Payment'), words);
    final typed = vendorPaperDetails(
        pay('Visa fee, passport no. ZZ1000001, paid in cash'),
        voucherLabel: 'Payment');
    expect(typed, isNot(contains('ZZ1000001')));
    expect(typed, contains('Visa fee'));
    expect(typed, contains('paid in cash'));
    expect(vendorPaperDetails(pay(''), voucherLabel: 'Payment'), 'Payment');
  });

  test('our own screen keeps customer, booking and passport, and never '
      'shows our selling price', () {
    for (final (item, line) in [(_posted, 1), (_sheet, 2), (_hotel, 3)]) {
      final screen = costStatementDetails(_bill(item, line, 500), [inv])
          .join('\n');
      expect(screen, contains('Sample Customer Xen'));
      expect(screen, contains('Booking MF-BKG-261210-0007'));
      for (final s in ['SAR 600', 'SAR 655', 'SAR 710', '53,250', 'ROE',
        'Discount', 'Additional charges', '53250|710']) {
        expect(screen, isNot(contains(s)), reason: screen);
      }
    }
    final visa = costStatementDetails(_bill(_posted, 1, 500), [inv]).join('\n');
    expect(visa, contains('Passport: ZZ1000001'));
    expect(visa, contains('Description: Group leader is his brother'));
  });

  test('the bill\'s own voucher keeps passengers, customer and booking '
      '(owner, 19 Dec), at the cost', () {
    final lines = voucherDetailLines(_bill(_posted, 1, 500), [inv]).join('\n');
    expect(lines, contains('Customer: Sample Customer Xen'));
    expect(lines, contains('Booking: MF-BKG-261210-0007'));
    expect(lines, contains('Passport number: ZZ1000001'));
    expect(lines, contains('Calculation: SAR 500 per person'));
    for (final s in ['SAR 600', 'Priced', 'brother']) {
      expect(lines, isNot(contains(s)));
    }
    final old = _bill(_old, 4, 470, note: 'Bill ZED-890');
    expect(voucherDetailLines(old, [inv]).join('\n'),
        isNot(contains('45,000')));
    final said = costNarration(old);
    expect(said, isNot(contains('45,000')));
    expect(said, contains('PP: ZZ1000006'));
    expect(said, contains('SAR 470 per person × 1 person'));
    expect(said, contains('Bill ZED-890'));
  });

  test('the PDF speaks to a vendor: paid, not received; the title is the '
      'service', () {
    final (title, body) = statementEntryNarrative(
        _paper(_bill(_hotel, 3, 520), inv),
        voucherLabel: 'Vendor Bill',
        amount: 40040,
        partyName: 'Sample Vendor Zed',
        toVendor: true);
    expect(title, 'Hotel stay');
    _clean(body);
    expect(body, contains('stayed at Sample Inn in Makkah in double rooms'));
    expect(body, contains('Against invoice $_no'));

    final (paidTitle, paid) = statementEntryNarrative(
        'Payment to Sample Vendor Zed against $_no-COST-1 · settled',
        voucherLabel: 'Vendor Payment',
        amount: -38000,
        partyName: 'Sample Vendor Zed',
        toVendor: true);
    expect(paidTitle, 'Payment made');
    expect(paid, contains('against $_no-COST-1'));
    expect(paid, isNot(contains('received')));
    // A customer's paper is what it was.
    final (custTitle, cust) = statementEntryNarrative(
        'Payment received — Sample Bank · Ref: 77',
        voucherLabel: 'Receipt',
        amount: -5000,
        partyName: 'Sample Customer Xen');
    expect(custTitle, 'Payment received');
    expect(cust, contains('was received'));
  });

  test('the e-mail to a vendor says what we owe', () {
    final mail = defaultDocEmailMessage(DocEmailKind.customerStatement,
        customerName: 'Sample Vendor Zed',
        dueText: 'Rs 38,500',
        dueLabel: 'Balance we owe you');
    expect(mail, contains('Balance we owe you: Rs 38,500.'));
    expect(mail, isNot(contains('Balance due')));
    expect(
        defaultDocEmailMessage(DocEmailKind.customerStatement,
            dueText: 'Rs 1'),
        contains('Balance due: Rs 1.'));
  });
}
