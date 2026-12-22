// The lines a vendor's bill stands on, read from its note (the money
// review of the papers merge, 22 Dec): a note typed behind the working
// is no working; a bill finds its line when the Posting Center wrote
// "× 1 person", when the infant travelled free, when the hotel's name was
// completed after costing, and when one bill paid two lines of the same
// words; a bill without a working prints on the paper the per-person
// figure our screen derives; a payment method outside the old list stays
// on the paper; the Passenger column reads the lines as the details do;
// an advance is written as one on every tile of the PDF. Made-up data.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/vendor_paper.dart';

import 'support/pdf_text.dart';

const _vendor = 'Sample Vendor Zed';
const _ours = ['Sample Customer Xen', 'Sample Agency Yon'];

FinTxn _bill(String description,
        {String ref = 'MF-INV-1-COST-1',
        String invoiceId = 'inv1',
        String service = 'visas',
        String currency = 'SAR',
        num pkr = 108570,
        num fx = 1410,
        double rate = 77,
        String billedFor = ''}) =>
    FinTxn(
      id: ref,
      voucher: VoucherType.bill,
      date: DateTime(2026, 12, 20),
      debitAccountId: cosAccountFor(service),
      creditAccountId: kAccountsPayableId,
      amountPkr: pkr,
      partyId: 'v1',
      dept: service,
      invoiceId: invoiceId,
      refNo: ref,
      description: description,
      currency: currency,
      fxRate: rate,
      amountFx: fx,
      billedFor: billedFor,
      createdBy: 'test@example.com',
    );

const _working =
    'SAR 470 per person × 3 persons = SAR 1,410 at 77 = PKR 108,570';

const _three = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-1',
  partyType: 'b2c',
  customerName: 'Sample Customer Xen',
  phone: '0300 0000000',
  bookingNumber: 'MF-BKG-9',
  dept: 'visas',
  items: [
    InvoiceItem(
        title: 'Visa · Saudi Arabia · 3 adults',
        qty: 3,
        unitPkr: 37730,
        details: [
          ItemDetail('Travellers', '3'),
          ItemDetail(
              'Traveller 1', 'Sample Traveller One · Passport ZZ1000001 · M'),
          ItemDetail('Traveller 2', 'Sample Traveller Two'),
          ItemDetail('Traveller 3', 'Sample Traveller Three'),
        ]),
  ],
);

String _paper(FinTxn t, InvoiceDoc? invoice,
        {Iterable<FinTxn> costs = const []}) =>
    vendorPaperDetails(t,
        voucherLabel: 'Vendor Bill',
        invoice: invoice,
        costs: costs,
        vendor: _vendor,
        ourNames: _ours);

String _screen(FinTxn t, InvoiceDoc invoice,
        {Iterable<FinTxn> costs = const []}) =>
    costStatementDetails(t, [invoice], costs: costs).join('\n');

void main() {
  group('a note behind the working is no working', () {
    test('"Total cost agreed …" typed behind the working on a visa bill', () {
      final b = _bill('Cost of invoice MF-INV-1 — Visa — $_vendor — '
          'Line 1: Visa · Saudi Arabia · 3 adults — $_working — '
          'Total cost agreed with the vendor on the phone');
      expect(costWorkingWords(b), _working);
      final screen = _screen(b, _three);
      expect(screen, contains('Sample Traveller One'));
      expect(screen, contains('Cost: $_working'));
      expect(screen, isNot(contains('agreed with the vendor')));
      final paper = _paper(b, _three);
      expect(paper, contains('Sample Traveller One'));
      expect(paper, contains('Cost: $_working'));
      expect(paper, isNot(contains('agreed with the vendor')));
      expect(paper, isNot(contains('Sample Customer Xen')));
      expect(paper, isNot(contains('ZZ1000001')));
      // The standing cost on the invoice form says the same.
      final costing = costingForLine(_three, 0, [b],
          vendorNameOf: (_) => _vendor, personsOf: (i) => i.qty);
      expect(costing?.summary, contains('470 per person'));
      expect(costing?.summary, isNot(contains('agreed')));
    });

    test('"Total for the stay confirmed …" behind a room-night working', () {
      final b = _bill(
          'Cost of invoice MF-INV-1 — Hotel — $_vendor — '
          'Line 1: Hotel · Sample Inn · Double — '
          'PKR 9,000 × 1 room × 4 nights = PKR 36,000 — '
          'Total for the stay confirmed by the hotel',
          service: 'hotels',
          currency: 'PKR',
          pkr: 36000,
          fx: 0,
          rate: 1);
      expect(costWorkingWords(b), 'PKR 9,000 × 1 room × 4 nights = PKR 36,000');
    });

    test('the reason of a reversal is no working', () {
      final b = _bill('Cost of invoice MF-INV-1 — Visa — $_vendor — '
          'Line 1: Visa · Saudi Arabia · 3 adults — $_working');
      final rev = buildCostReversal(b,
          by: 'test@example.com',
          approved: true,
          now: DateTime(2026, 12, 21),
          reason: 'Total cost was wrong');
      expect(costWorkingWords(rev), _working);
      expect(_screen(rev, _three), contains('Cost: $_working'));
    });

    test('a total with its amount is still a working', () {
      for (final w in [
        'Total for the stay: SAR 2,000 (10 nights × 2 rooms, 4 persons)',
        'Total cost for the stay: PKR 240,000 (10 nights × 2 rooms, 4 persons)',
        'Total cost: PKR 36,000',
        'SAR 500 per person × 2 persons × 4 nights = SAR 4,000 at 75 = PKR 300,000',
      ]) {
        expect(isCostWorking(w), isTrue, reason: w);
      }
      for (final w in [
        'Total cost agreed with the vendor on the phone',
        'Total for the stay confirmed by the hotel',
        'Total cost was wrong',
        'Line 1: Visa · SAR 500 per person × 3 persons = SAR 1,500',
      ]) {
        expect(isCostWorking(w), isFalse, reason: w);
      }
    });
  });

  group('the bill finds its line', () {
    test('an old bill without billedFor: four travellers, the infant free',
        () {
      const inv = InvoiceDoc(
        id: 'inv1',
        number: 'MF-INV-1',
        partyType: 'b2c',
        customerName: 'Sample Customer Xen',
        phone: '0300 0000000',
        dept: 'visas',
        items: [
          InvoiceItem(
              title: 'Visa · Saudi Arabia · 3 adults + infant',
              qty: 4,
              unitPkr: 30000,
              details: [
                ItemDetail('Traveller 1', 'Sample Traveller One'),
                ItemDetail('Traveller 2', 'Sample Traveller Two'),
                ItemDetail('Traveller 3', 'Sample Traveller Three'),
                ItemDetail('Traveller 4', 'Sample Traveller Four'),
              ]),
        ],
      );
      final b = _bill('Cost of invoice MF-INV-1 — Visa — $_vendor — '
          'Line 1: Visa · Saudi Arabia · 3 adults + infant — $_working');
      expect(billedLinesOf(b, inv).single.sure, isTrue);
      expect(_screen(b, inv), contains('Sample Traveller Four'));
      expect(_paper(b, inv), contains('Sample Traveller Four'));
      expect(VendorBook([inv], [b]).passengers(b),
          'Sample Traveller One, Sample Traveller Two, '
          'Sample Traveller Three, Sample Traveller Four');
    });

    test('the hotel\'s name was completed after the cost was entered', () {
      const inv = InvoiceDoc(
        id: 'inv1',
        number: 'MF-INV-1',
        partyType: 'b2c',
        customerName: 'Sample Customer Xen',
        phone: '0300 0000000',
        dept: 'hotels',
        items: [
          InvoiceItem(
              title: 'Hotel · Sample Inn Makkah · Double',
              qty: 1,
              unitPkr: 60000,
              details: [
                ItemDetail('Hotel', 'Sample Inn Makkah'),
                ItemDetail('Check-in', '2026-12-24'),
                ItemDetail('Check-out', '2026-12-28'),
                ItemDetail('Nights', '4'),
                ItemDetail('Rooms', '1'),
                ItemDetail('Traveller 1', 'Sample Traveller One'),
                ItemDetail('Traveller 2', 'Sample Traveller Two'),
              ]),
        ],
      );
      final b = _bill(
          'Cost of invoice MF-INV-1 — Hotel — $_vendor — '
          'Line 1: Hotel · Sample Inn · Double — '
          'SAR 500 × 1 room × 4 nights = SAR 2,000 at 75 = PKR 150,000',
          service: 'hotels',
          pkr: 150000,
          fx: 2000,
          rate: 75);
      expect(billedLinesOf(b, inv).single.sure, isTrue);
      for (final words in [_screen(b, inv), _paper(b, inv)]) {
        expect(words, contains('Sample Traveller One'));
        expect(words, contains('2026-12-24'));
      }
      // Another hotel of the same city is not the same hotel.
      final other = _bill(
          'Cost of invoice MF-INV-1 — Hotel — $_vendor — '
          'Line 1: Hotel · Other Inn Makkah · Double — '
          'SAR 500 × 1 room × 4 nights = SAR 2,000 at 75 = PKR 150,000',
          service: 'hotels',
          pkr: 150000,
          fx: 2000,
          rate: 75);
      expect(billedLinesOf(other, inv).single.sure, isFalse);
      expect(_paper(other, inv), isNot(contains('Sample Traveller One')));
    });

    test('one bill for two lines of the same words', () {
      const inv = InvoiceDoc(
        id: 'inv1',
        number: 'MF-INV-1',
        partyType: 'b2c',
        customerName: 'Sample Customer Xen',
        phone: '0300 0000000',
        dept: 'visas',
        items: [
          InvoiceItem(
              title: 'Visa · Umrah Visa',
              qty: 2,
              unitPkr: 30000,
              details: [
                ItemDetail('Traveller 1', 'Sample Traveller One'),
                ItemDetail('Traveller 2', 'Sample Traveller Two'),
              ]),
          InvoiceItem(
              title: 'Visa · Umrah Visa',
              qty: 2,
              unitPkr: 30000,
              details: [
                ItemDetail('Traveller 1', 'Sample Traveller Three'),
                ItemDetail('Traveller 2', 'Sample Traveller Four'),
              ]),
        ],
      );
      final b = _bill(
          'Cost of invoice MF-INV-1 — Visa — $_vendor — '
          'Line 1: Visa · Umrah Visa — Line 2: Visa · Umrah Visa — '
          'PKR 10,000 per person × 4 persons = PKR 40,000',
          currency: 'PKR',
          pkr: 40000,
          fx: 0,
          rate: 1);
      final lines = billedLinesOf(b, inv);
      expect(lines.map((l) => l.sure), [true, true]);
      expect(lines.map((l) => l.item), inv.items);
      for (final words in [_screen(b, inv), _paper(b, inv)]) {
        expect(words, contains('Sample Traveller One'));
        expect(words, contains('Sample Traveller Three'));
      }
    });

    test('a Posting Center bill says "× 1 person" whatever the line holds',
        () {
      const inv = InvoiceDoc(
        id: 'inv1',
        number: 'MF-INV-1',
        partyType: 'b2c',
        customerName: 'Sample Customer Xen',
        phone: '0300 0000000',
        dept: 'hotels',
        items: [
          InvoiceItem(
              title: 'Hotel · Sample Inn · Triple',
              qty: 1,
              unitPkr: 180000,
              details: [
                ItemDetail('Check-in', '2026-12-24'),
                ItemDetail('Check-out', '2026-12-28'),
                ItemDetail('Nights', '4'),
                ItemDetail('Guest 1', 'Sample Traveller One'),
                ItemDetail('Guest 2', 'Sample Traveller Two'),
                ItemDetail('Guest 3', 'Sample Traveller Three'),
              ]),
        ],
      );
      final b = _bill(
          'Cost of invoice MF-INV-1 — Line 1: Hotel · Sample Inn · Triple — '
          '$_vendor — SAR 2,000 per person × 1 person = SAR 2,000 at 75 = '
          'PKR 150,000 — Bill 4521',
          service: 'hotels',
          pkr: 150000,
          fx: 2000,
          rate: 75);
      expect(billedLinesOf(b, inv).single.sure, isTrue);
      for (final words in [_screen(b, inv), _paper(b, inv)]) {
        expect(words, contains('Sample Traveller Three'));
        expect(words, contains('2026-12-28'));
      }
      expect(_paper(b, inv), contains('Bill 4521'));
    });

    test('two families with the same words, one line taken off: neither '
        'bill names the other\'s traveller', () {
      const inv = InvoiceDoc(
        id: 'inv1',
        number: 'MF-INV-1',
        partyType: 'b2c',
        customerName: 'Sample Customer Xen',
        phone: '0300 0000000',
        dept: 'visas',
        items: [
          InvoiceItem(
              title: 'Visa · Umrah Visa · 15 Days',
              qty: 1,
              unitPkr: 30000,
              details: [ItemDetail('Traveller 1', 'Sample Traveller Nine')]),
        ],
      );
      final a = _bill('Cost of invoice MF-INV-1 — Visa — $_vendor — '
          'Line 1: Visa · Umrah Visa · 15 Days — '
          'SAR 470 per person × 1 person = SAR 470 at 77 = PKR 36,190');
      final b = _bill(
          'Cost of invoice MF-INV-1 — Visa — $_vendor — '
          'Line 2: Visa · Umrah Visa · 15 Days — '
          'SAR 470 per person × 1 person = SAR 470 at 77 = PKR 36,190',
          ref: 'MF-INV-1-COST-2');
      expect(billedLinesOf(a, inv, costs: [a, b]).single.sure, isFalse);
      expect(_paper(a, inv, costs: [a, b]),
          isNot(contains('Sample Traveller Nine')));
      expect(_paper(a, inv, costs: [a, b]), contains('Visa · Umrah Visa'));
      final book = VendorBook([inv], [a, b]);
      expect(book.passengers(a), '');
      expect(book.paperWords(const Party(id: 'v1', name: _vendor, type: 'vendor'), a),
          isNot(contains('Sample Traveller Nine')));
    });
  });

  group('the paper', () {
    test('a bill without a working carries the figure our screen derives',
        () {
      final b = _bill(
          'Cost of invoice MF-INV-1 — Line 1: Visa · Saudi Arabia · 3 adults — '
          '$_vendor — Bill 4521');
      const derived =
          'Cost: SAR 470 per person × 3 persons = SAR 1,410 at 77 = PKR 108,570';
      expect(_screen(b, _three), contains(derived));
      final paper = _paper(b, _three);
      expect(paper, contains(derived));
      expect(paper, contains('Bill 4521'));
      expect(paper, contains('Sample Traveller One'));
      expect(paper, isNot(contains('ZZ1000001')));
    });

    test('a payment method outside the old list stays, a number or one of '
        'our names does not', () {
      FinTxn pay(String via) => FinTxn(
            id: 'p-$via',
            voucher: VoucherType.payment,
            date: DateTime(2026, 12, 22),
            debitAccountId: kAccountsPayableId,
            creditAccountId: 'bank',
            amountPkr: 37500,
            partyId: 'v1',
            refNo: 'MF-VPV-261222-0001',
            description: 'Payment to $_vendor against MF-INV-1-COST-1 · '
                'SAR 500 at ROE 75 · SAR 700 still outstanding · $via · '
                'Ref: TX1234567',
            currency: 'SAR',
            fxRate: 75,
            amountFx: 500,
            createdBy: 'test@example.com',
          );
      String paper(String via) => vendorPaperDetails(pay(via),
          voucherLabel: 'Vendor Payment', vendor: _vendor, ourNames: _ours);
      expect(paper('via JazzCash'), contains('via JazzCash'));
      expect(paper('via Bank transfer'), contains('via Bank transfer'));
      expect(paper('via Bank account 01234567'), isNot(contains('via ')));
      expect(paper('via Sample Customer Xen'), isNot(contains('via ')));
      expect(paper('via JazzCash'),
          'Payment to $_vendor against MF-INV-1-COST-1 · SAR 500 at 75 · '
          'SAR 700 still outstanding · via JazzCash · Ref: TX1234567');
    });

    test('an advance stands as one on every tile of the PDF', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const zed = Party(id: 'v1', name: _vendor, type: 'vendor');
      final bill = _bill(
          'Cost of invoice MF-INV-1 — Visa — $_vendor — '
          'Line 1: Visa · Saudi Arabia · 3 adults — $_working',
          currency: 'PKR',
          pkr: 10000,
          fx: 0,
          rate: 1);
      final paid = FinTxn(
        id: 'p1',
        voucher: VoucherType.payment,
        date: DateTime(2026, 12, 21),
        debitAccountId: kAccountsPayableId,
        creditAccountId: 'bank',
        amountPkr: 15000,
        partyId: 'v1',
        refNo: 'MF-VPV-261221-0001',
        description: 'Payment to $_vendor against MF-INV-1-COST-1 · via Cash',
        createdBy: 'test@example.com',
      );
      num balance = 0;
      final paper = pdfText(await buildPartyStatementPdfBytes(
          party: zed,
          from: DateTime(2026, 12),
          to: DateTime(2026, 12, 22),
          scopeLabel: 'All services',
          opening: 0,
          aging: const [0, 0, 0, 0],
          docSettings: const {},
          lines: [
            for (final t in [bill, paid])
              StatementLine(
                  date: t.date,
                  voucherLabel: statementVoucherLabel(zed, t),
                  ref: t.refNo,
                  details: t.description,
                  paperOf: () => vendorPaperDetails(t,
                      voucherLabel: statementVoucherLabel(zed, t),
                      invoice: _three,
                      vendor: _vendor),
                  debit: partySignedAmount(zed, t) > 0 ? t.amountPkr : 0,
                  credit: partySignedAmount(zed, t) < 0 ? t.amountPkr : 0,
                  balance: balance += partySignedAmount(zed, t)),
          ]));
      expect(paper, contains('Rs 5,000 advance with $_vendor'));
      expect(paper, contains('ADVANCE Rs 5,000'));
      expect(paper, isNot(contains('CLOSING Rs (5,000)')));
      expect(paper, isNot(contains('Sample Customer Xen')));
    });
  });
}
