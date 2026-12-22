// Cancel + refund reversed the advance TWICE.
//
// Paid in full at invoicing, the customer has one receipt in the ledger:
// the `-ADV` voucher. Cancelling with a refund posted the refund (Dr AR,
// Cr Cash) and then voided every AUTO voucher under the invoice number —
// the -ADV receipt among them. The live ledger kept only the refund, so
// the customer's statement showed them OWING the money they had just
// been handed back, and Cash in Hand was short by the same amount.
//
// The lifecycle test in import_refund_test.dart covers the other shape,
// paid later through an MF-RCP- receipt that survives the void because
// it carries a different prefix. This is the shape it missed.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_cancel.dart';
import 'package:mavensfly/data/models/finance_models.dart';

const inv = 'MF-INV-260907-00012';

const id = 'inv1';

FinTxn entry(String refNo, String description,
        {VoucherType voucher = VoucherType.sale,
        String invoiceId = '',
        String offInvoice = '',
        bool voided = false}) =>
    FinTxn(
        voucher: voucher,
        date: DateTime(2026, 9, 7),
        debitAccountId: kAccountsReceivableId,
        creditAccountId: 'sales_umrah',
        amountPkr: 1000,
        refNo: refNo,
        description: description,
        invoiceId: invoiceId,
        offInvoice: offInvoice,
        voided: voided,
        createdBy: 'test');

bool goesAs(FinTxn t, {bool refund = true}) => voidsOnCancel(t,
    invoiceNumber: inv, invoiceId: id, refundPosted: refund);

bool goes(String refNo, String description, {bool refund = true}) =>
    goesAs(entry(refNo, description), refund: refund);

void main() {
  group('which of the invoice\'s own vouchers a cancellation voids', () {
    test('the sale goes', () {
      expect(goes(inv, 'AUTO · Sale $inv — Ayesha Khan'), isTrue);
    });
    test('the tax split goes with it', () {
      expect(goes('$inv-TAX', 'AUTO · Tax on $inv — Ayesha Khan'), isTrue);
    });
    test('a hand entry under the same number stays', () {
      expect(goes(inv, 'Adjustment agreed with customer'), isFalse);
    });
    test('the refund just posted stays', () {
      expect(goes('$inv-REFUND', 'AUTO · Refund — $inv Ayesha Khan'),
          isFalse);
    });
    test('an already-voided voucher is not voided again', () {
      expect(goesAs(entry(inv, 'AUTO · Sale $inv', voided: true)), isFalse);
    });
    test('the advance receipt STAYS when a refund is posted', () {
      // Real cash arrived and real cash went back. Both stand.
      expect(goes('$inv-ADV', 'AUTO · Advance on $inv — Ayesha Khan'),
          isFalse);
    });
    test('and goes when no refund is posted', () {
      // Nothing to net it against: an advance edited to zero, say.
      expect(
          goes('$inv-ADV', 'AUTO · Advance on $inv — Ayesha Khan',
              refund: false),
          isTrue);
    });
    test('another invoice\'s advance is never this invoice\'s business',
        () {
      // The prefix query cannot return it, but the rule must not depend
      // on that.
      expect(goes('MF-INV-260907-00013-ADV', 'AUTO · Advance on other'),
          isFalse);
      // One number, two invoices: from before numbers were given out one
      // by one.
      expect(goesAs(entry(inv, 'AUTO · Sale $inv', invoiceId: 'inv2')),
          isFalse);
    });
    test('the sale and the tax the server posted go too: it writes no '
        '"AUTO ·"', () {
      expect(goesAs(entry(inv, 'Invoice $inv — Ayesha Khan', invoiceId: id)),
          isTrue);
      expect(
          goesAs(entry('$inv-TAX', 'Tax on $inv — Ayesha Khan',
              voucher: VoucherType.journal, invoiceId: id)),
          isTrue);
    });
    test('a vendor\'s cost bill of the invoice stays: the vendor is owed', () {
      expect(
          goesAs(entry('$inv-COST-1', 'Cost of invoice $inv — Visa',
              voucher: VoucherType.bill, invoiceId: id)),
          isFalse);
      expect(
          goesAs(entry('$inv-COST-1-REV', 'Reversal of $inv-COST-1',
              voucher: VoucherType.journal, invoiceId: id)),
          isFalse);
    });
  });

  group('what a receipt holds in the ledger', () {
    const rcp = 'MF-RCP-260907-00012-P5000';
    FinTxn received(String ref, String words,
            {VoucherType voucher = VoucherType.receipt,
            String invoiceId = id,
            String offInvoice = ''}) =>
        entry(ref, words,
            voucher: voucher, invoiceId: invoiceId, offInvoice: offInvoice);
    List<String> own(List<FinTxn> txns) =>
        [for (final t in receiptsOwnEntries(rcp, txns)) t.description];

    test('its own entry, by its whole number', () {
      expect(
          own([
            received('$rcp-2', 'AUTO · another payment'),
            received('${rcp}0', 'AUTO · a bigger one'),
            received(rcp, 'AUTO · Payment $inv — Ayesha Khan via Cash'),
          ]),
          ['AUTO · Payment $inv — Ayesha Khan via Cash']);
    });
    test('one in riyals, with the exchange difference beside it', () {
      expect(
          own([
            received('FXD-$rcp', 'Exchange gain on $inv',
                voucher: VoucherType.journal),
            received(rcp, 'Payment $inv — Ayesha Khan via Cash: SAR 100'),
            received('FXD-$rcp', 'Exchange gain on another',
                voucher: VoucherType.journal, invoiceId: 'inv2'),
          ]),
          [
            'Payment $inv — Ayesha Khan via Cash: SAR 100',
            'Exchange gain on $inv',
          ]);
    });
    test('money on account that kept the number', () {
      expect(
          own([
            received(rcp, 'Payment on account', invoiceId: '', offInvoice: inv),
          ]),
          ['Payment on account']);
    });
    test('not what somebody typed against the number', () {
      expect(own([received(rcp, 'Slip of $rcp', invoiceId: '')]), isEmpty);
      expect(
          own([received(rcp, 'AUTO · x', voucher: VoucherType.journal)]),
          isEmpty);
    });
  });

  group('paid in full at invoicing, then cancelled with a refund', () {
    final customer = Party(name: 'Ayesha Khan', type: 'customer');
    FinTxn txn(VoucherType v, int amount, String debit, String credit,
            String refNo, String description) =>
        FinTxn(
            voucher: v,
            date: DateTime(2026, 9, 7),
            debitAccountId: debit,
            creditAccountId: credit,
            amountPkr: amount,
            refNo: refNo,
            description: description,
            partyId: 'p1',
            createdBy: 'test');
    // What _postInvoiceLedger posts for a 300,000 invoice paid at
    // invoicing, and what cancelInvoiceDoc posts on top — with the
    // descriptions autoPost really writes.
    final sale = txn(VoucherType.sale, 300000, kAccountsReceivableId,
        'sales_umrah', inv, 'AUTO · Sale $inv — Ayesha Khan');
    final advance = txn(VoucherType.receipt, 300000, kCashId,
        kAccountsReceivableId, '$inv-ADV', 'AUTO · Advance on $inv — Ayesha Khan');
    final refund = txn(VoucherType.payment, 300000, kAccountsReceivableId,
        kCashId, '$inv-REFUND', 'AUTO · Refund — $inv Ayesha Khan');

    test('the customer ends up owing nothing and owed nothing', () {
      final live = [sale, advance, refund].where((t) => !goesAs(t));
      final ar = live.fold<num>(0, (n, t) => n + partySignedAmount(customer, t));
      expect(ar, 0,
          reason: 'before the fix the -ADV receipt was voided as well, '
              'and the statement showed a 300,000 debit for money that '
              'had just gone back');
    });

    test('and the cash drawer is back where it started', () {
      final live = [sale, advance, refund].where((t) => !goesAs(t));
      num cash = 0;
      for (final t in live) {
        if (t.debitAccountId == kCashId) cash += t.amountPkr;
        if (t.creditAccountId == kCashId) cash -= t.amountPkr;
      }
      expect(cash, 0);
    });
  });

  group('the refund goes back the way the money came', () {
    test('a bank transfer is refunded from Bank', () {
      expect(cashAccountNameFor('bank transfer'), 'Bank Account');
      expect(cashAccountNameFor('Bank'), 'Bank Account');
      expect(cashAccountNameFor('card'), 'Bank Account');
    });
    test('cash, or nothing recorded, is refunded from the drawer', () {
      expect(cashAccountNameFor('cash'), 'Cash in Hand');
      expect(cashAccountNameFor(null), 'Cash in Hand');
      expect(cashAccountNameFor(''), 'Cash in Hand');
    });
  });
}
