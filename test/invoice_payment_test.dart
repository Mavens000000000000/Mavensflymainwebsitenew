// M9 — instalment receipts: the pure rules behind "Record payment".
//
// The repository method (AdminRepo.recordInvoicePayment) is exercised
// against Firestore elsewhere; what is asserted here is the arithmetic
// each instalment relies on — the reference scheme, the amount
// refusals, and the amount-derived status — because those are the
// parts that silently double-post or over-receipt when wrong.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';

InvoiceDoc invoice({
  int total = 100000,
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

void main() {
  group('instalment receipt references', () {
    test('derive from the invoice RCP number and cumulative paid', () {
      expect(instalmentReceiptNumber('MF-INV-260821-000001', 40000),
          'MF-RCP-260821-000001-P40000');
      expect(instalmentReceiptNumber('MF-INV-260821-000001', 65000),
          'MF-RCP-260821-000001-P65000');
    });

    test('every instalment gets a distinct reference', () {
      // autoPost re-syncs (overwrites) a voucher posted under an
      // existing (refNo, voucher) pair — two instalments sharing one
      // reference would leave only the latest amount in the ledger.
      final refs = {
        instalmentReceiptNumber('MF-INV-260821-000001', 40000),
        instalmentReceiptNumber('MF-INV-260821-000001', 65000),
        instalmentReceiptNumber('MF-INV-260821-000001', 100000),
      };
      expect(refs, hasLength(3));
    });

    test('a retry of the same instalment recomputes the same reference',
        () {
      // The cumulative figure after the payment is what a retry sees
      // again (the invoice has not been updated yet), so the retry
      // re-syncs its own voucher instead of posting a second one.
      expect(instalmentReceiptNumber('MF-INV-260821-000001', 40000),
          instalmentReceiptNumber('MF-INV-260821-000001', 40000));
    });

    test('the prefix every instalment of one invoice shares', () {
      expect(instalmentRefPrefix('MF-INV-260821-000001'),
          'MF-RCP-260821-000001-P');
      expect(
          instalmentReceiptNumber('MF-INV-260821-000001', 40000)
              .startsWith(instalmentRefPrefix('MF-INV-260821-000001')),
          isTrue);
    });
  });

  group('payment amount refusals', () {
    test('a part payment within the balance is allowed', () {
      expect(
          paymentAmountError(
              amountPkr: 40000,
              totalPkr: 100000,
              paidPkr: 0,
              status: 'unpaid'),
          isNull);
    });

    test('more than the outstanding amount is refused', () {
      expect(
          paymentAmountError(
              amountPkr: 40000,
              totalPkr: 100000,
              paidPkr: 65000,
              status: 'partial'),
          isNotNull,
          reason: 'outstanding is 35,000 — 40,000 would over-receipt');
    });

    test('exactly the outstanding amount is allowed', () {
      expect(
          paymentAmountError(
              amountPkr: 35000,
              totalPkr: 100000,
              paidPkr: 65000,
              status: 'partial'),
          isNull);
    });

    test('zero and negative amounts are refused', () {
      expect(
          paymentAmountError(
              amountPkr: 0, totalPkr: 100000, paidPkr: 0, status: 'unpaid'),
          isNotNull);
      expect(
          paymentAmountError(
              amountPkr: -5000,
              totalPkr: 100000,
              paidPkr: 0,
              status: 'unpaid'),
          isNotNull);
    });

    test('a cancelled invoice takes no payment', () {
      expect(
          paymentAmountError(
              amountPkr: 10000,
              totalPkr: 100000,
              paidPkr: 0,
              status: 'cancelled'),
          isNotNull);
    });

    test('a settled invoice takes no further payment', () {
      expect(
          paymentAmountError(
              amountPkr: 10000,
              totalPkr: 100000,
              paidPkr: 100000,
              status: 'paid'),
          isNotNull);
    });
  });

  group('the hand-math case: 100,000 paid as 40,000 + 25,000 + 35,000', () {
    test('outstanding and status follow the amounts at each step', () {
      var doc = invoice(total: 100000);
      expect(doc.balancePkr, 100000);

      // First instalment: 40,000.
      expect(
          paymentAmountError(
              amountPkr: 40000,
              totalPkr: doc.totalPkr,
              paidPkr: doc.paidPkr,
              status: doc.status),
          isNull);
      var paidAfter = doc.paidPkr + 40000;
      expect(
          statusAfterPayment(
              totalPkr: doc.totalPkr,
              paidAfterPkr: paidAfter,
              status: doc.status),
          'partial');
      doc = invoice(total: 100000, paid: paidAfter, status: 'partial');
      expect(doc.balancePkr, 60000);

      // Second instalment: 25,000 › 65,000 received, 35,000 owed.
      expect(
          paymentAmountError(
              amountPkr: 25000,
              totalPkr: doc.totalPkr,
              paidPkr: doc.paidPkr,
              status: doc.status),
          isNull);
      paidAfter = doc.paidPkr + 25000;
      expect(paidAfter, 65000);
      expect(
          statusAfterPayment(
              totalPkr: doc.totalPkr,
              paidAfterPkr: paidAfter,
              status: doc.status),
          'partial');
      doc = invoice(total: 100000, paid: paidAfter, status: 'partial');
      expect(doc.balancePkr, 35000);

      // Final instalment: 35,000 settles it.
      expect(
          paymentAmountError(
              amountPkr: 35000,
              totalPkr: doc.totalPkr,
              paidPkr: doc.paidPkr,
              status: doc.status),
          isNull);
      paidAfter = doc.paidPkr + 35000;
      expect(paidAfter, 100000);
      expect(
          statusAfterPayment(
              totalPkr: doc.totalPkr,
              paidAfterPkr: paidAfter,
              status: doc.status),
          'paid');
      doc = invoice(total: 100000, paid: paidAfter, status: 'paid');
      expect(doc.balancePkr, 0);
    });

    test('cancelled is never resurrected by amounts', () {
      expect(
          statusAfterPayment(
              totalPkr: 100000, paidAfterPkr: 100000, status: 'cancelled'),
          'cancelled');
    });
  });
}
