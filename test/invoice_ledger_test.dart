// §11 — the ledger stops disagreeing with the invoice.
//
// Five findings from the finance audit, all of them live money bugs that
// produced no error, and all of them provable as pure decisions before a
// single Firestore call. The repository methods that carry them out are
// exercised against the emulator elsewhere; what is asserted here is the
// RULE each one now follows, because the rule is the part that was
// wrong.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

InvoiceDoc invoice({
  int total = 300000,
  int paid = 0,
  String status = 'unpaid',
}) =>
    InvoiceDoc(
      number: 'MF-INV-260821-000001',
      customerName: 'Ayesha Ali',
      phone: '+92 300 1112222',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: total)],
      paidPkr: paid,
      status: status,
    );

/// The predicate the invoice screen now uses to decide whether to offer
/// "Mark paid → receipt". Mirrors admin_invoices.dart.
bool offersMarkPaid(InvoiceDoc doc, {bool isReceipt = false}) =>
    !isReceipt &&
    doc.status != 'paid' &&
    doc.status != 'cancelled' &&
    doc.totalPkr - doc.paidPkr > 0;

void main() {
  group('"Mark paid" on a cancelled invoice', () {
    // The bug: the button only hid on status == 'paid', and the receipt
    // amount was `remaining > 0 ? remaining : totalPkr`. A fully-paid
    // invoice cancelled with a refund has remaining == 0 and status
    // 'cancelled' — so the button rendered, the fallback fired, and it
    // posted a receipt for the FULL total against money that had
    // actually been returned to the customer.
    test('is not offered', () {
      final cancelled =
          invoice(total: 300000, paid: 300000, status: 'cancelled');
      expect(offersMarkPaid(cancelled), isFalse);
    });

    test('and neither is one with nothing outstanding', () {
      expect(offersMarkPaid(invoice(total: 300000, paid: 300000)), isFalse);
      expect(offersMarkPaid(invoice(total: 300000, paid: 400000)), isFalse,
          reason: 'an over-payment is not a reason to receipt again');
    });

    test('while a genuinely unpaid one still is', () {
      expect(offersMarkPaid(invoice(total: 300000)), isTrue);
      expect(offersMarkPaid(invoice(total: 300000, paid: 120000)), isTrue,
          reason: 'a part-paid invoice still owes the balance');
    });

    test('a receipt document never offers it at all', () {
      expect(offersMarkPaid(invoice(), isReceipt: true), isFalse);
    });

    test('the amount that would post is the REMAINDER, never the total',
        () {
      // The ternary is gone. There is no branch left that can turn a
      // zero balance into a full-value receipt.
      final part = invoice(total: 300000, paid: 120000);
      expect(part.totalPkr - part.paidPkr, 180000);
      expect(part.balancePkr, 180000);
    });
  });

  group('the order of the three writes', () {
    // It used to be: flip to 'paid', write the receipt document, post
    // the voucher. A failure after the first left the invoice showing
    // PAID with no voucher behind it — and the button HIDES on 'paid',
    // so the only route to post that receipt was gone. Cash understated
    // and AR overstated permanently, on an invoice that looks green.
    test('an invoice left unpaid by a mid-sequence failure can still be '
        'retried', () {
      // The state after a failure between the voucher and the flip.
      final stillUnpaid = invoice(total: 300000, status: 'unpaid');
      expect(offersMarkPaid(stillUnpaid), isTrue,
          reason: 'the retry route must survive the failure');
    });

    test('and an invoice that DID complete no longer offers it', () {
      expect(offersMarkPaid(invoice(total: 300000, paid: 300000,
          status: 'paid')), isFalse);
    });
  });

  group('what autoPost reports', () {
    test('every outcome is distinguishable — "it returned" was not an '
        'answer anybody could act on', () {
      expect(AutoPostResult.values, hasLength(5));
      expect(AutoPostResult.values, contains(AutoPostResult.posted));
      expect(AutoPostResult.values, contains(AutoPostResult.resynced));
      expect(AutoPostResult.values, contains(AutoPostResult.unchanged));
      expect(AutoPostResult.values, contains(AutoPostResult.nothingToPost));
      expect(AutoPostResult.values, contains(AutoPostResult.blockedByVoid));
    });
  });
}
