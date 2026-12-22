// Receipt numbers never repeat (rule R11): the rules by themselves.
//
// Which number a payment takes, when a number that is taken belongs to
// this very payment (it stopped half-way), and every place that reads the
// invoice back out of a receipt's number.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';

const _p = 'MF-RCP-1-P50000';

void main() {
  /// The number a payment of 50,000 takes, and how. [uncounted] is what the
  /// ledger holds that Paid does not count; asking for it when there is
  /// nothing to decide is a fault.
  Future<(String, ReceiptNumberUse)> ask(List<HeldReceipt> held,
      {num amount = 50000,
      List<String> wanted = const [_p],
      num? uncounted}) async {
    final at = await receiptNumberFor(
        wanted: wanted,
        held: held,
        amountPkr: amount,
        uncountedPkr: () async => uncounted ?? (throw StateError('not asked')));
    return (at.number, at.use);
  }

  const free = ReceiptNumberUse.free;
  const again = ReceiptNumberUse.again;

  group('the number a payment takes', () {
    test('its own, when nothing holds it', () async {
      expect(await ask(const []), (_p, free));
      expect(
          await ask(const [
            HeldReceipt('MF-RCP-1-P40000', amountPkr: 40000),
            // Another figure, not a later number of this one.
            HeldReceipt('MF-RCP-1-P500000', amountPkr: 450000),
            HeldReceipt('MF-RCP-1-P50000.5', amountPkr: 10000.5),
            HeldReceipt('MF-RCP-1-F1', amountPkr: 9000),
          ]),
          (_p, free));
    });

    test('the next one, when another payment holds it', () async {
      expect(await ask(const [HeldReceipt(_p, amountPkr: 40000)]),
          ('$_p-2', free));
      expect(
          await ask(const [
            HeldReceipt(_p, amountPkr: 40000),
            HeldReceipt('$_p-3', amountPkr: 7000),
            HeldReceipt('$_p-2', amountPkr: 5000),
          ]),
          ('$_p-4', free));
      expect(
          await ask([
            const HeldReceipt(_p, amountPkr: 40000),
            for (var i = 2; i <= 10; i++)
              HeldReceipt('$_p-$i', amountPkr: 1000),
          ]),
          ('$_p-11', free),
          reason: 'by number, not by letters: -10 comes after -9');
    });

    test('never one that was voided, whatever Paid says', () async {
      expect(await ask(const [HeldReceipt(_p, voided: true)]), ('$_p-2', free));
      // The same amount and details: still not.
      expect(await ask(const [HeldReceipt(_p, voided: true, same: true)]),
          ('$_p-2', free));
      // Two entries under one number, one of them voided.
      expect(
          await ask(const [HeldReceipt(_p, amountPkr: 50000, voided: true)]),
          ('$_p-2', free));
    });

    test('not one that only a receipt document holds, nor one of another '
        'invoice with the same number', () async {
      expect(await ask(const [HeldReceipt(_p, same: true)]), ('$_p-2', free));
      expect(
          await ask(const [
            HeldReceipt(_p, amountPkr: 50000, ours: false, documented: false),
          ]),
          ('$_p-2', free));
    });

    test('the settling receipt tries the plain number first', () async {
      const wanted = ['MF-RCP-1', 'MF-RCP-1-P90000'];
      expect(await ask(const [], wanted: wanted), ('MF-RCP-1', free));
      expect(
          await ask(const [HeldReceipt('MF-RCP-1-P40000', amountPkr: 40000)],
              wanted: wanted),
          ('MF-RCP-1', free));
      expect(
          await ask(const [HeldReceipt('MF-RCP-1', voided: true)],
              wanted: wanted),
          ('MF-RCP-1-P90000', free));
      expect(
          await ask(const [
            HeldReceipt('MF-RCP-1', amountPkr: 40000),
            HeldReceipt('MF-RCP-1-P90000', voided: true),
          ], wanted: wanted),
          ('MF-RCP-1-P90000-2', free));
    });
  });

  group('a payment that stopped half-way takes its own number again', () {
    const stopped = HeldReceipt(_p, amountPkr: 50000, documented: false);

    test('the same amount, no receipt document, and Paid does not count it',
        () async {
      expect(await ask(const [stopped], uncounted: 50000), (_p, again));
      expect(
          await ask(const [
            HeldReceipt(_p, amountPkr: 10000),
            HeldReceipt('$_p-2', amountPkr: 50000, documented: false),
          ], uncounted: 50000),
          ('$_p-2', again));
    });

    test('Paid counts it (typed in by hand): another payment', () async {
      expect(await ask(const [stopped], uncounted: 0), ('$_p-2', free));
    });

    test('an advance never posted, or a voided receipt still in Paid, hides '
        'it: finished, not posted twice', () async {
      expect(await ask(const [stopped], uncounted: -100000), (_p, again));
      expect(
          await ask(const [
            HeldReceipt('MF-RCP-1-P20000', voided: true),
            stopped,
          ], uncounted: 0),
          (_p, again));
    });

    test('found under another number, when the invoice moved on since',
        () async {
      const earlier = HeldReceipt('MF-RCP-1-P30000',
          amountPkr: 50000, documented: false);
      expect(await ask(const [earlier], uncounted: 50000),
          ('MF-RCP-1-P30000', again));
      // Only as much as Paid leaves out.
      expect(await ask(const [earlier], uncounted: 0), (_p, free));
      expect(await ask(const [earlier], uncounted: 20000), (_p, free));
      // One with its receipt document is finished.
      expect(
          await ask(const [HeldReceipt('MF-RCP-1-P30000', amountPkr: 50000)]),
          (_p, free));
    });

    test('with its receipt document (an earlier version): only under this '
        'very number, for exactly the money Paid leaves out', () async {
      const written = HeldReceipt(_p, amountPkr: 50000, same: true);
      expect(await ask(const [written], uncounted: 50000), (_p, again));
      expect(await ask(const [written], uncounted: 0), ('$_p-2', free));
      expect(await ask(const [written], uncounted: 70000), ('$_p-2', free));
    });

    test('and with other details nobody but the clerk can tell', () async {
      const other = HeldReceipt(_p, amountPkr: 50000);
      expect(await ask(const [other], uncounted: 50000),
          (_p, ReceiptNumberUse.unclear));
      expect(await ask(const [other], uncounted: 0), ('$_p-2', free));
    });
  });

  group('one and the same payment', () {
    InvoiceDoc r({
      String method = 'Bank Transfer',
      DateTime? at,
      String notes = 'Ref: HBL-1',
      String payer = '',
      String group = '',
      String currency = 'PKR',
      num fx = 0,
    }) =>
        InvoiceDoc(
            number: 'MF-RCP-1',
            customerName: 'Gill Travel',
            phone: '',
            dept: 'umrah',
            items: const [],
            paymentMethod: method,
            paidAt: at ?? DateTime(2026, 12, 21, 9),
            notes: notes,
            payerName: payer,
            receiptGroup: group,
            currency: currency,
            totalFx: fx);

    test('the same day, method, payer, currency and reference', () {
      expect(samePayment(r(), r(at: DateTime(2026, 12, 21, 18))), isTrue);
      // As it comes back from the database: in UTC.
      expect(samePayment(r(), r(at: DateTime(2026, 12, 21, 9).toUtc())), isTrue);
      for (final other in [
        r(method: 'Cash'),
        r(at: DateTime(2026, 12, 22, 9)),
        r(notes: 'Ref: HBL-2'),
        r(notes: ''),
        r(payer: 'Bilal'),
        r(currency: 'USD', fx: 100),
        r(group: 'MF-CRV-1'),
      ]) {
        expect(samePayment(r(), other), isFalse);
      }
    });

    test('two shares of combined receipts, whatever their number', () {
      expect(
          samePayment(
              r(group: 'MF-CRV-1', notes: 'Combined receipt MF-CRV-1 · Ref: X'),
              r(group: 'MF-CRV-2', notes: 'Combined receipt MF-CRV-2 · Ref: X')),
          isTrue);
      expect(
          samePayment(r(group: 'MF-CRV-1', notes: 'Combined receipt MF-CRV-1'),
              r(group: 'MF-CRV-2', notes: 'Combined receipt MF-CRV-2 · Ref: X')),
          isFalse);
    });
  });

  group('the invoice is read back out of every receipt number', () {
    const inv = 'MF-INV-261219-0001';
    const rcp = 'MF-RCP-261219-0001';
    const numbers = [
      rcp,
      '$rcp-P40000',
      '$rcp-P40000.5',
      '$rcp-P40000-2',
      '$rcp-P40000.5-13',
    ];
    InvoiceDoc doc(String number, {String kind = 'receipt', String? of}) =>
        InvoiceDoc(
            id: number,
            number: number,
            kind: kind,
            customerName: 'Gill Travel',
            phone: '',
            dept: 'umrah',
            items: const [],
            relatedNumber: of);

    test('by the one parser', () {
      for (final n in numbers) {
        expect(invoiceNumberFromReceipt(n), inv, reason: n);
      }
      expect(invoiceNumberFromReceipt('MF-RCP-B2B-261219-0001-P5-2'),
          'MF-INV-B2B-261219-0001');
    });

    test('for the Invoices list, with or without the link', () {
      for (final n in numbers) {
        expect(invoiceNumberOfReceipt(doc(n)), inv, reason: n);
        expect(invoiceNumberOfReceipt(doc(n, of: 'MF-INV-X')), 'MF-INV-X');
      }
      expect(receiptsByInvoice([for (final n in numbers) doc(n)]).keys, [inv]);
    });

    test('for the statement and the ledger', () {
      final byNumber = {inv: doc(inv, kind: 'invoice')};
      for (final n in numbers) {
        final t = FinTxn(
            voucher: VoucherType.receipt,
            date: DateTime(2026, 12, 21),
            debitAccountId: 'bank',
            creditAccountId: 'ar',
            amountPkr: 1,
            refNo: n);
        expect(statementInvoiceNo(t, byNumber), inv, reason: n);
        expect(ledgerInvoiceOf(t), inv, reason: n);
      }
    });

    test('and is settled money by the prefix the console and the server ask '
        'for', () {
      for (final n in numbers.skip(1)) {
        expect(n.startsWith(instalmentRefPrefix(inv)), isTrue, reason: n);
      }
    });
  });

  test('the words are plain, and none of them has an arrow the console '
      'cannot print', () {
    final all = [
      voidedReceiptText(_p),
      takenReceiptText(_p),
      paidMovedText('MF-INV-1', 250000, 100000),
      uncountedReceiptText(_p, 50000, 'MF-INV-1', 0),
      shareAlreadyPostedText('MF-INV-1', _p, 40000),
    ];
    for (final s in all) {
      expect(s, contains('othing was posted'));
      expect(s.runes, isNot(contains(0x2192)));
      expect(s, isNot(contains('PKR')));
    }
  });
}
