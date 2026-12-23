// A vendor cost bill and its reversal carry the invoice in their
// reference (`<invoice>-COST-<n>` / `…-REV`), never as the reference
// itself — so the voucher PDF's Details used to come out empty apart
// from who entered it (owner screenshot 2026-12-19: voucher
// MF-INV-261219-112439-COST-8-REV, Gill Travel, kashif MTTL,
// SAR 1,410 @ 77 = Rs 108,570, Particulars only "Reversal of …").
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/voucher_pdf.dart';
import 'package:mavensfly/core/utils/format.dart';
import 'package:mavensfly/data/finance_providers.dart'
    show kAccountsPayableId;
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show voucherDetailLines;
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart'
    show InvoiceCostWriter, postServiceCostLinks;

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

class _Ledger implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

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

  // The Description of the Post window and of the CEO's sheet is written for
  // the customer, and a price of ours may stand in it (23 December).
  group('the Description written for the customer', () {
    const stay = InvoiceDoc(
      id: 'inv-desc',
      number: 'MF-INV-20261223-0001',
      customerName: 'Test Agent One',
      phone: '',
      dept: 'hotels',
      partyType: 'b2b',
      createdBy: 'acc@example.test',
      items: [
        InvoiceItem(
            title: 'Hotel · Sample Tower Makkah — Test Guest One',
            qty: 8,
            unitPkr: 36190,
            details: [
              ItemDetail('Guest name', 'Test Guest One'),
              ItemDetail('Hotel', 'Sample Tower Makkah'),
              ItemDetail('Check-in', '10 Jan 2027'),
              ItemDetail('Check-out', '14 Jan 2027'),
              ItemDetail('Rooms', '2'),
              ItemDetail('Rate basis', 'Per room per night'),
              ItemDetail('Calculation', 'SAR 470 × 2 rooms × 4 nights = '
                  'SAR 3,760 at 77 = PKR 289,520'),
              ItemDetail('Description', 'Agreed with Test Agent One: SAR 470 '
                  'a night, breakfast for four'),
            ]),
      ],
    );
    final bill = buildCostBill(
      invoice: stay,
      n: 1,
      vendorId: 'VE-1',
      vendorName: 'Test Vendor One',
      service: 'hotels',
      amountPkr: 246400,
      by: 'acc@example.test',
      approved: true,
      now: _now,
      note: '${costLineTag(0, stay.items[0].title)} — SAR 400 × 2 rooms × 4 '
          'nights = SAR 3,200 at 77 = PKR 246,400',
      currency: 'SAR',
      fxAmount: 3200,
      fxRate: 77,
    );

    test('is not on the vendor\'s voucher, nor on the one that takes his bill '
        'back; all the rest of the line is', () {
      final back = buildCostReversal(bill,
          by: 'acc@example.test', approved: true, now: _now);
      for (final txn in [bill, back]) {
        final text =
            voucherDetailLines(txn, const [stay], txns: [bill, back])
                .join('\n');
        expect(text, isNot(contains('Description')));
        expect(text, isNot(contains('470')));
        for (final fact in [
          'Guest name: Test Guest One', 'Hotel: Sample Tower Makkah',
          'Check-in: 10 Jan 2027', 'Check-out: 14 Jan 2027', 'Rooms: 2',
          'Rate basis: Per room per night', 'SAR 400 × 2 rooms × 4 nights', //
        ]) {
          expect(text, contains(fact));
        }
      }
      // The customer reads it on his invoice, as before.
      expect(stay.detailLines.join('\n'),
          contains('Description: Agreed with Test Agent One'));
    });

    test('his voucher as a paper', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final bytes = await buildVoucherPdfBytes(
        txn: bill,
        debitAccount: 'Cost of Sales — Hotels',
        creditAccount: 'Payable - Vendors',
        partyName: 'Test Vendor One',
        details: voucherDetailLines(bill, const [stay]),
      );
      testOutputFile('vendor-voucher/description.pdf').writeAsBytesSync(bytes);
      expect(bytes.length, greaterThan(1000));
    });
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

  // A bill entered as "SAR 160 × 2 rooms × 10 nights" printed "SAR 800
  // per person × 4 persons", and a stay of SAR 3,200.50 printed "SAR
  // 800.13 per person × 4 persons = SAR 3,200.50", which does not
  // multiply out (review of 22 December, MONEY-12).
  group('the Calculation is the working the cost was entered with', () {
    final stay = InvoiceDoc(
      id: 'inv-stay',
      number: 'MF-INV-STAY',
      customerName: 'Sample Agency',
      phone: '',
      dept: 'hotels',
      createdBy: 'acc@example.test',
      items: [
        hotelLine(
            hotel: 'Sample Hotel',
            city: 'Makkah',
            checkIn: DateTime(2027, 1, 10),
            checkOut: DateTime(2027, 1, 20),
            rooms: 2,
            guests: 4,
            ratePerNightPkr: 20000),
      ],
    );

    /// The bill of a hotel cost, posted by the invoice form's own poster.
    Future<FinTxn> bill(HotelRateMode mode, String currency, num rate,
        [double roe = 1]) async {
      final money = MoneyFormat();
      final total =
          hotelModeTotal(mode, rate, persons: 4, rooms: 2, nights: 10);
      final pkr = money2(total * roe);
      // The rupees of a foreign sum come before the brackets, as the
      // costing windows write them since the hotel ways of 22 Dec.
      final working = hotelModeCalculation(mode, currency, rate,
          persons: 4,
          rooms: 2,
          nights: 10,
          then: currency == 'PKR'
              ? ''
              : ' at ${money.format(roe)} = PKR ${money.format(pkr)}');
      final ledger = _Ledger();
      await postServiceCostLinks(
        writer: ledger,
        invoice: stay,
        invoiceId: stay.id,
        costs: [
          (
            link: (
              vendorId: 'VE-1',
              vendorName: 'ZZ Test Desk',
              service: 'hotels',
              currency: currency,
              fxAmount: currency == 'PKR' ? 0 : total,
              fxRate: roe,
              amountPkr: pkr,
              persons: 4,
              perPersonFx: rate,
              perPersonPkr: money2(rate * roe),
              perVehicle: false,
              working: working,
            ),
            lineIndex: 0,
          ),
        ],
        existingTxns: const [],
        by: 'acc@example.test',
        approved: true,
        now: _now,
      );
      return ledger.posted.single;
    }

    String calculation(FinTxn txn, [List<FinTxn> txns = const []]) =>
        voucherDetailLines(txn, [stay], txns: txns)
            .singleWhere((l) => l.startsWith('Calculation: '));

    test('per room, per person and night, or one total for the stay',
        () async {
      for (final (mode, currency, rate, roe, words) in [
        (
          HotelRateMode.perRoomNight, 'SAR', 160, 77.0,
          'SAR 160 × 2 rooms × 10 nights = SAR 3,200 at 77 = PKR 246,400'
        ),
        (
          HotelRateMode.perRoomNight, 'PKR', 9000, 1.0,
          'PKR 9,000 × 2 rooms × 10 nights = PKR 180,000'
        ),
        (
          HotelRateMode.perPerson, 'SAR', 80, 77.0,
          'SAR 80 per person × 4 persons × 10 nights = SAR 3,200 at 77 '
              '= PKR 246,400 (2 rooms)'
        ),
        (
          HotelRateMode.total, 'SAR', 3200.5, 76.35,
          'Total for the stay: SAR 3,200.50 at 76.35 = PKR 244,358.18 '
              '(10 nights × 2 rooms, 4 persons)'
        ),
        (
          HotelRateMode.total, 'PKR', 240000, 1.0,
          'Total for the stay: PKR 240,000 (10 nights × 2 rooms, '
              '4 persons)'
        ),
      ]) {
        final b = await bill(mode, currency, rate, roe);
        expect(calculation(b), 'Calculation: $words');
        // The entry that takes it back, as it is written today and as it
        // was before it carried the bill's words.
        final back = buildCostReversal(b,
            by: 'acc@example.test', approved: true, now: _now);
        expect(calculation(back), 'Calculation: $words');
        final old = FinTxn.fromMap('old',
            {...back.toMap(), 'description': 'Reversal of ${b.refNo}'});
        expect(calculation(old, [b, old]), 'Calculation: $words');
      }
    });

    test('while it comes to what the bill posts', () async {
      // The voucher editor changes the amount and leaves the words.
      final b = await bill(HotelRateMode.perRoomNight, 'SAR', 160, 77);
      final edited =
          FinTxn.fromMap('edited', {...b.toMap(), 'amountPkr': 250000});
      expect(
          calculation(edited),
          'Calculation: SAR 800 per person × 4 persons = SAR 3,200 at 77 '
          '= PKR 250,000');
      // Nor is a note of staff a working because it starts like one.
      for (final note in [
        'Total cost PKR , to be agreed',
        'Total cost PKR 9,000 less than last year',
      ]) {
        final noted = FinTxn.fromMap('noted', {
          ...b.toMap(),
          'description': 'Cost of invoice MF-INV-STAY — Hotel — ZZ Test Desk '
              '— Line 1: Hotel · Sample Hotel, Makkah — $note',
        });
        expect(
            calculation(noted),
            'Calculation: SAR 800 per person × 4 persons = SAR 3,200 at 77 '
            '= PKR 246,400');
      }
    });

    test('with its thousands parted, where the Posting Center left them out',
        () {
      const visa = InvoiceDoc(
        id: 'inv-visa',
        number: 'MF-INV-VISA',
        customerName: 'Sample Agency',
        phone: '',
        dept: 'visas',
        createdBy: 'acc@example.test',
        items: [
          InvoiceItem(
              title: 'Umrah visa — Test Traveller One',
              unitPkr: 50050,
              details: [ItemDetail('Passenger name', 'Test Traveller One')]),
        ],
      );
      final posted = FinTxn(
        voucher: VoucherType.bill,
        date: _now,
        debitAccountId: 'cos_visas',
        creditAccountId: kAccountsPayableId,
        amountPkr: 36190,
        partyId: 'VE-1',
        invoiceId: visa.id,
        description: 'Cost of invoice MF-INV-VISA — Line 1: Umrah visa — Test '
            'Traveller One — ZZ Test Desk — SAR 470 per person × 1 person = '
            'SAR 470 at 77 = PKR 36190 — Bill B-1',
        refNo: 'MF-INV-VISA-COST-1',
        currency: 'SAR',
        fxRate: 77,
        amountFx: 470,
      );
      expect(
          voucherDetailLines(posted, const [visa]),
          contains('Calculation: SAR 470 per person × 1 person = SAR 470 '
              'at 77 = PKR 36,190'));
    });
  });
}
