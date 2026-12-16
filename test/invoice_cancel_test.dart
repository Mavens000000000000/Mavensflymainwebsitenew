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

bool goes(String refNo, String description, {bool refund = true}) =>
    voidsOnCancel(
        refNo: refNo,
        description: description,
        voided: false,
        invoiceNumber: inv,
        refundPosted: refund);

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
      expect(
          voidsOnCancel(
              refNo: inv,
              description: 'AUTO · Sale $inv',
              voided: true,
              invoiceNumber: inv,
              refundPosted: true),
          isFalse);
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
          isTrue);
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
      final live = [sale, advance, refund].where((t) => !voidsOnCancel(
          refNo: t.refNo,
          description: t.description,
          voided: false,
          invoiceNumber: inv,
          refundPosted: true));
      final ar = live.fold<num>(0, (n, t) => n + partySignedAmount(customer, t));
      expect(ar, 0,
          reason: 'before the fix the -ADV receipt was voided as well, '
              'and the statement showed a 300,000 debit for money that '
              'had just gone back');
    });

    test('and the cash drawer is back where it started', () {
      final live = [sale, advance, refund].where((t) => !voidsOnCancel(
          refNo: t.refNo,
          description: t.description,
          voided: false,
          invoiceNumber: inv,
          refundPosted: true));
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
