// `paidPkr` means two different things, and posting from it blindly
// doubled the cash.
//
// The editor writes `paidPkr` as "advance taken at invoicing", and
// `_postInvoiceLedger` backs that meaning with a `<number>-ADV` receipt
// voucher. Then `markInvoicePaid` posts a SEPARATE `RCP-…` receipt for
// the outstanding balance and overwrites `paidPkr` with the grand
// total. From that moment the field means "total received so far",
// while the -ADV voucher it is supposed to describe still stands at the
// original advance.
//
// Nothing reconciled the two. Re-saving a paid invoice — for a typo in
// the customer's name, say — re-posted the WHOLE invoice as an advance
// on top of the RCP receipt that had already recorded the same cash:
// Cash in Hand doubled, and the customer's receivable driven negative
// so their own statement claimed the agency owed them the full invoice
// back. autoPost could not dedupe it, because `-ADV` and `RCP-…` are
// different references.
//
// The bulk trigger was worse. `applyTaxSplitMigration` calls
// `_postInvoiceLedger` for every invoice in its plan, and `planTaxSplit`
// filters on kind, tax, cancelled, already-split and never-posted — NOT
// on paid. One press of "Re-post them" would have minted a duplicate
// full-total receipt for every already-paid taxed invoice at once.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/tax_split.dart';

InvoiceDoc inv({
  int unit = 100000,
  int tax = 0,
  int paid = 0,
  String status = 'unpaid',
  String number = 'MF-INV-260821-00001',
}) =>
    InvoiceDoc(
      id: 'i1',
      number: number,
      customerName: 'Ayesha Khan',
      phone: '03001234567',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: unit)],
      taxPkr: tax,
      paidPkr: paid,
      status: status,
    );

void main() {
  group('the advance is what was handed over AT INVOICING', () {
    test('an ordinary advance, nothing settled yet, is unchanged', () {
      // The overwhelmingly common case, and the one that must not move.
      final i = inv(unit: 100000, paid: 30000);
      expect(i.advanceGiven(0), 30000);
    });

    test('no advance at all stays zero', () {
      expect(inv(unit: 100000).advanceGiven(0), 0);
    });

    test('paid in full at invoicing, never marked paid — still an '
        'advance, because no receipt settled it', () {
      final i = inv(unit: 100000, paid: 100000, status: 'paid');
      expect(i.advanceGiven(0), 100000,
          reason: 'a genuine paid-on-the-spot invoice must still post '
              'its cash — a bare status check would have broken this');
    });

    test('advance, then marked paid: the advance survives the '
        'overwrite', () {
      // Raised at 100,000 with 30,000 down. markInvoicePaid receipts the
      // remaining 70,000 and sets paidPkr = 100,000.
      final after = inv(unit: 100000, paid: 100000, status: 'paid');
      expect(after.advanceGiven(70000), 30000,
          reason: 'the -ADV voucher must stay at the real advance, not '
              'be bumped to the grand total');
    });

    test('unpaid, then marked paid: there is NO advance, so the '
        'voucher gets retracted rather than posted', () {
      final after = inv(unit: 100000, paid: 100000, status: 'paid');
      expect(after.advanceGiven(100000), 0,
          reason: 'zero sends _postInvoiceLedger down the else branch, '
              'which voids any -ADV rather than posting one');
    });

    test('the double-count that was actually happening', () {
      // Before the fix the posting used doc.paidPkr directly.
      final after = inv(unit: 100000, paid: 100000, status: 'paid');
      const settledByReceipt = 100000;
      expect(after.paidPkr, 100000,
          reason: 'what the old code posted as a SECOND receipt');
      expect(after.advanceGiven(settledByReceipt), 0,
          reason: 'what it should always have posted');
      expect(settledByReceipt + after.paidPkr, 200000,
          reason: 'cash on a 100,000 invoice, and AR at −100,000');
    });

    test('receipts exceeding the paid figure clamp to zero, never '
        'negative', () {
      // A hand-edited invoice should post no advance rather than a
      // negative one, which would credit cash out of nowhere.
      expect(inv(unit: 100000, paid: 50000).advanceGiven(80000), 0);
    });

    test('a partial settlement leaves the rest as the advance', () {
      expect(inv(unit: 100000, paid: 90000).advanceGiven(40000), 50000);
    });
  });

  group('why the migration made this urgent', () {
    test('planTaxSplit includes PAID invoices — so Apply drove them '
        'all through the posting path at once', () {
      final paid = inv(
          unit: 100000, tax: 16000, paid: 116000, status: 'paid');
      final plan = planTaxSplit([paid],
          postedSalePkr: {paid.number: 116000}, hasTaxVoucher: {});
      expect(plan.count, 1,
          reason: 'a paid invoice is legitimately in scope for the tax '
              'split — its tax is in Sales like everyone else\'s. The '
              'defect was never that it is planned; it was that the '
              'posting path mis-read paidPkr once it got there.');
      // And with the fix, driving it through posts no second receipt:
      expect(paid.advanceGiven(116000), 0);
    });

    test('a cancelled invoice is still skipped', () {
      final c = inv(
          unit: 100000, tax: 16000, paid: 116000, status: 'cancelled');
      final plan = planTaxSplit([c],
          postedSalePkr: {c.number: 116000}, hasTaxVoucher: {});
      expect(plan.isEmpty, isTrue);
    });
  });
}
