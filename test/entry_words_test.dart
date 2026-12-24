// Every staff-facing sentence of Release 3 (EntryWords in
// lib/data/ledger_entry.dart; brief P14, design C-5, G9, L-1, OVERLAP C2 and
// C3, the lead's decisions of 23 Dec): each one renders, with no arrow
// glyph and no empty slot, amounts as "Rs 150,000", and the sentences the
// lead fixed word for word. Started by builder N inside ledger_entry_test;
// its own file since the Data builder's words joined.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/ledger_entry.dart';

void main() {
  group('EntryWords (P14)', () {
    const ref = 'JV-261215-000001';
    const invoice = 'MF-INV-261201-0002';
    final rendered = <String>[
      EntryWords.voidTitle(ref),
      EntryWords.voidOneLine(150000),
      EntryWords.line('Dr', 'Office Rent', 150000, party: 'Sample Agency'),
      EntryWords.voidWhole(2, [EntryWords.line('Dr', 'Rent', 150000)]),
      EntryWords.voidRemaining(1, 3, ref, const ['• Cr Bank Rs 150,000']),
      EntryWords.voidAllButton(10),
      EntryWords.voidRemainingButton(1),
      EntryWords.voidRemainingButton(2),
      EntryWords.reconciledVoid(ref),
      EntryWords.waitingVoid(ref),
      EntryWords.receiptVoid(
        invoice: invoice,
        paidPkr: 150000,
        newPaidPkr: 110000,
        balancePkr: 40000,
      ),
      EntryWords.receiptVoidPaidStays(invoice, 150000),
      EntryWords.withExchangeLine('FXD-MF-RCP-261218-1002-F1'),
      EntryWords.receiptVoided('MF-RCP-261201-0002-P40000', invoice, 150000),
      EntryWords.combinedTitle('MF-CRV-261222-000001'),
      EntryWords.shareLine(invoice, 150000, 100000),
      EntryWords.combinedVoid(3, [
        EntryWords.shareLine(invoice, 150000, 100000),
      ]),
      EntryWords.shareVoidedBefore('MF-RCP-261222-0003-P50000', invoice),
      EntryWords.combinedTooMany('MF-CRV-261222-000001', 30, const [
        'MF-INV-1',
      ]),
      // A payment of which a part stays on the account (23 Dec).
      EntryWords.receiptVoidOnAccount(150000),
      EntryWords.receiptVoidOnAccount(150000, party: 'Sample Agency'),
      EntryWords.onAccountLine(150000, party: 'Sample Agency'),
      EntryWords.onAccountLine(150000, party: 'Sample Agency', waiting: true),
      EntryWords.onAccountVoidedBefore('MF-CRV-261222-000001'),
      EntryWords.combinedVoid(
        1,
        [EntryWords.onAccountLine(150000, waiting: true)],
        onAccount: 1,
        amountPkr: 150000,
        waiting: 'MF-CRV-261222-000001',
      ),
      EntryWords.combinedVoid(
        2,
        [EntryWords.onAccountLine(150000)],
        before: 1,
        onAccount: 1,
        amountPkr: 150000,
      ),
      EntryWords.combinedTooMany('MF-CRV-261222-000001', 30, [
        EntryWords.onAccountShare('MF-CRV-261222-000001'),
      ], onAccount: true),
      EntryWords.voidPartsButton(3),
      EntryWords.unvoidOnAccount(150000, party: 'Sample Agency'),
      EntryWords.onAccountVoided('MF-CRV-261222-000001', 150000),
      EntryWords.nowPaid(invoice, 150000),
      // The window of the payment, and its line in a list.
      EntryWords.voidPaymentButton,
      EntryWords.unvoidPaymentButton,
      EntryWords.editPaymentButton,
      EntryWords.editWhich(EntryKind.combinedReceipt),
      EntryWords.editWhich(EntryKind.vendorPayment),
      EntryWords.paymentIsVoid(canUnvoid: true),
      EntryWords.paymentIsVoid(canUnvoid: false),
      EntryWords.whoUnvoids,
      EntryWords.cannotVoidHereTitle('$invoice-ADV'),
      EntryWords.advanceRefused(invoice),
      EntryWords.advanceAppliedExtra(invoice),
      EntryWords.permissionRefused(invoice),
      EntryWords.paymentPermissionRefused('MF-CRV-261222-000001', [
        invoice,
        'MF-INV-261201-0003',
      ]),
      EntryWords.paperRefused('MF-CRV-261222-000001'),
      EntryWords.twoInvoices(invoice, ref),
      EntryWords.twoInvoicesEdit(invoice),
      EntryWords.invoiceUnreadable(invoice),
      EntryWords.sharedNumber,
      EntryWords.tooManyLines(30),
      EntryWords.closedMonthTitle('November 2026'),
      EntryWords.closedMonth(
        'November 2026',
        ref,
        EntryWords.verb(EntryAction.voidEntry),
      ),
      EntryWords.newDateClosed('November 2026'),
      EntryWords.disagreesWithRate(
        ref: ref,
        currency: 'SAR',
        amountFx: 1000,
        fxRate: 75,
        impliedPkr: 75000,
        amountPkr: 150000,
      ),
      EntryWords.changedWhileOpen(ref),
      EntryWords.paidFloor(
        ref: ref,
        invoice: invoice,
        appliedPkr: 150000,
        afterPkr: 100000,
      ),
      EntryWords.denied,
      EntryWords.approveTitle(ref),
      EntryWords.approveAllButton(2),
      EntryWords.approveOneLine('Journal', 150000),
      EntryWords.approveWhole(2, EntryKind.journalVoucher, 150000),
      EntryWords.approveHalfVoided(1, 2, ref),
      EntryWords.unvoidTitle(ref),
      EntryWords.unvoidPaymentTitle(ref),
      EntryWords.unvoidAllButton(2),
      EntryWords.unvoidAllButton(2, parts: true),
      EntryWords.unvoidOneLine(150000),
      EntryWords.unvoidWhole(2),
      EntryWords.unvoidWhole(2, parts: true),
      EntryWords.unvoidWaiting(1),
      EntryWords.unvoidWaiting(2, parts: true),
      EntryWords.unvoidReceiptPaid(invoice, 110000, 150000),
      EntryWords.unvoidReceiptCancelled(invoice, 110000, 150000),
      EntryWords.unvoidOtherAccount(
        invoice: invoice,
        ref: ref,
        amountPkr: 150000,
      ),
      EntryWords.unvoidOtherAccount(
        invoice: invoice,
        ref: ref,
        amountPkr: 150000,
        stands: 'Sample Agency',
        party: 'Sample Travels',
      ),
      EntryWords.unvoidPaidNotLowered(invoice, 150000),
      EntryWords.unvoidBeforeTracking(invoice),
      EntryWords.unvoidWouldPassTotal(
        invoice: invoice,
        paidPkr: 150000,
        totalPkr: 150000,
        ref: ref,
        wouldBePkr: 190000,
      ),
      EntryWords.hiddenCancelled('sale', invoice),
      EntryWords.hiddenReplacedBill('Posted entry edited: rate'),
      EntryWords.hiddenCorrected('$ref-C1'),
      EntryWords.hiddenAutomatic('tax on $invoice reduced to zero'),
      EntryWords.editTitle(ref),
      EntryWords.wholeVoucherBox(ref, 2, EntryKind.journalVoucher),
      EntryWords.wholeVoucherBox(
        'MF-VPV-261220-000005',
        3,
        EntryKind.vendorPayment,
      ),
      EntryWords.narrationSaved(ref),
      EntryWords.costPointer('$invoice-COST-1', invoice),
      EntryWords.linesUnread(ref),
      EntryWords.editIntro(ref, '$ref-C1'),
      EntryWords.amountLabel('SAR'),
      EntryWords.rateKept('SAR', 77, 95, 7315),
      EntryWords.reconciledCorrect(ref),
      EntryWords.saved(ref),
      EntryWords.corrected(ref, '$ref-C1'),
      EntryWords.alreadyCorrected(ref, '$ref-C1'),
      EntryWords.correctionNarration(ref, 'Hotel deposit'),
      EntryWords.outOfBalanceVoid(1, 2),
      EntryWords.outOfBalanceVoid(2, 3),
      EntryWords.outOfBalance(150000, 100000),
      EntryWords.voidedBy('accounts', DateTime(2026, 12, 16)),
      EntryWords.enteredOn(DateTime(2026, 12, 16, 9, 5)),
      EntryWords.reason('tax reduced to zero'),
      EntryWords.voidReceiptHeading,
      EntryWords.voidReceiptNote,
      EntryWords.activityVoided(ref, 2, 150000),
      EntryWords.activityUnvoided(ref, 2),
      EntryWords.activityApproved(ref, 1),
      EntryWords.activityEdited(ref, 'date and narration'),
      EntryWords.activityCorrected(ref, '$ref-C1', 150000, 100000),
      EntryWords.fromStatementOf('Sample Agency'),
      EntryWords.fromGeneralLedger,
      EntryWords.pairLine(
        'Bank Account',
        'Accounts Receivable',
        150000,
        party: 'Sample Agency',
        bill: '$invoice-COST-1',
      ),
      EntryWords.voidWhole(2, [
        EntryWords.line('Dr', 'Rent', 150000),
      ], waiting: true),
      EntryWords.alreadyVoid(ref),
      EntryWords.receiptVoidCancelled(invoice, 150000, 110000),
      EntryWords.receiptInvoiceGone(invoice),
      EntryWords.refundStands(invoice, 150000),
      EntryWords.cannotChangeHereTitle(ref),
      EntryWords.nothingToApprove(ref),
      EntryWords.nothingToUnvoid(ref),
      EntryWords.unvoidInvoiceGone(invoice),
      EntryWords.unvoidPermissionRefused(invoice),
      EntryWords.unvoidPaymentPermissionRefused('MF-CRV-261222-000001', [
        invoice,
        'MF-INV-261201-0003',
      ]),
      EntryWords.unvoidPaperRefused('MF-CRV-261222-000001'),
    ];
    test('every sentence renders, with no arrow glyph and no empty slot', () {
      for (final s in rendered) {
        expect(s, isNotEmpty);
        expect(s.contains('\u2192'), isFalse, reason: s);
        expect(s.contains('null'), isFalse, reason: s);
      }
    });
    test('amounts read "Rs 150,000"', () {
      final withMoney = rendered.where((s) => s.contains('150000'));
      expect(withMoney, isEmpty, reason: 'an amount without separators');
      expect(
        rendered.where((s) => s.contains('Rs 150,000')).length,
        greaterThan(15),
      );
      expect(EntryWords.rs(6000.5), 'Rs 6,000.50');
    });
    test('the sentences the lead fixed on 23 Dec', () {
      expect(
        EntryWords.tooManyLines(30),
        'This entry has 30 lines; up to $kEntryVoidMaxLines can be voided '
        'at once today. Ask the CEO.',
      );
      // The sentence names the action that refused (screens review SCR-5):
      // Approve and Un-void do not say "voided".
      expect(
        EntryWords.tooManyLines(
          30,
          max: 24,
          verb: EntryWords.verb(EntryAction.approveEntry),
        ),
        'This entry has 30 lines; up to 24 can be approved at once today. '
        'Ask the CEO.',
      );
      expect(
        EntryWords.tooManyLines(
          30,
          max: 24,
          verb: EntryWords.verb(EntryAction.unvoidEntry),
        ),
        'This entry has 30 lines; up to 24 can be un-voided at once today. '
        'Ask the CEO.',
      );
      expect(
        EntryWords.unvoidBeforeTracking(invoice),
        'Paid on $invoice was not changed: this receipt was voided before '
        "the books tracked it. Check the invoice's Paid by hand.",
      );
      expect(
        EntryWords.permissionRefused(invoice),
        contains('Accounts Manager'),
      );
      expect(
        EntryWords.closedMonth('November 2026', ref, 'voided'),
        'November 2026 is closed, so $ref cannot be voided. Ask the CEO to '
        'reopen the month. Nothing was changed.',
      );
      expect(EntryWords.voidAllButton(10), 'Void all 10 lines');
      expect(EntryWords.voidRemainingButton(1), 'Void the remaining 1 line');
      expect(
        EntryWords.outOfBalanceVoid(1, 2),
        'Out of balance: 1 of 2 lines is void',
      );
      expect(EntryWords.verb(EntryAction.unvoidEntry), 'un-voided');
      expect(EntryWords.verb(EntryAction.correct), 'changed');
      // An un-void that is refused is titled as a refusal, not as the
      // question (screens review SCR-5).
      expect(
        EntryWords.cannotUnvoidHereTitle(ref),
        '$ref cannot be un-voided here',
      );
      expect(EntryWords.unvoidTitle(ref), 'Un-void $ref?');
    });
    test('a payment is one payment in every sentence: its parts, never lines '
        'or shares, and every invoice of it in a refusal', () {
      const paid = 'MF-CRV-261222-000001';
      List<String> on(int n) => [
        for (var i = 1; i <= n; i++) 'MF-INV-261201-000$i',
      ];
      expect(EntryWords.voidPartsButton(3), 'Void all 3 parts');
      expect(EntryWords.unvoidAllButton(3, parts: true), 'Un-void all 3 parts');
      expect(EntryWords.unvoidPaymentTitle(paid), 'Un-void payment $paid?');
      expect(
        EntryWords.paymentPermissionRefused(paid, on(3)),
        '$paid: voiding this payment also lowers Paid on 3 invoices '
        '(MF-INV-261201-0001, MF-INV-261201-0002, MF-INV-261201-0003), and '
        'your account may not change invoices. Ask the CEO or the Accounts '
        'Manager. Nothing was changed.',
      );
      expect(
        EntryWords.unvoidPaymentPermissionRefused(paid, on(1)),
        startsWith(
          '$paid: un-voiding this payment also raises Paid on '
          'MF-INV-261201-0001, and',
        ),
      );
      expect(
        EntryWords.paymentPermissionRefused(paid, on(9)),
        contains('9 invoices ('),
      );
      expect(
        EntryWords.paymentPermissionRefused(paid, on(9)),
        contains('MF-INV-261201-0006 and 3 more), and'),
      );
    });
    test('the day and the minute an entry was made', () {
      expect(
        EntryWords.enteredOn(DateTime(2026, 12, 24, 9, 5)),
        '24 Dec 2026, 09:05',
      );
    });
    test('the size guard is a named constant the words use', () {
      expect(kEntryVoidMaxLines, greaterThanOrEqualTo(2));
      // Money review M2: every journal the console can post must be
      // voidable, approvable and recoverable whole. The journal screen's
      // own cap on one posting (admin_journal.dart) is the floor of the
      // guard; the transaction then takes the lines and one activity
      // document within its 500 writes.
      final journalScreen = File(
        'lib/features/admin/admin_journal.dart',
      ).readAsStringSync();
      final cap = RegExp(
        r'_lines\.length > (\d+)',
      ).firstMatch(journalScreen)?.group(1);
      expect(cap, isNotNull, reason: 'the journal screen names its cap');
      expect(kEntryVoidMaxLines, greaterThanOrEqualTo(int.parse(cap!)));
      expect(kEntryVoidMaxLines + 1, lessThanOrEqualTo(500));
      // A combined receipt's share costs three writes.
      expect(kEntryVoidMaxShares * 3 + 1, lessThanOrEqualTo(500));
      expect((kEntryVoidMaxShares + 1) * 3 + 1, greaterThan(500));
      expect(kJournalEntryWindow, const Duration(minutes: 10));
      expect(kCombinedReceiptMark, '· Receipt MF-CRV-');
      expect(addressLocalPart('accounts@example.test'), 'accounts');
      expect(addressLocalPart('accounts'), 'accounts');
    });
    test('a rate prints as a person writes it', () {
      expect(EntryWords.rate(75), '75');
      expect(EntryWords.rate(75.0), '75');
      expect(EntryWords.rate(77.5), '77.5');
      expect(EntryWords.rate(281.35), '281.35');
      expect(
        EntryWords.rateKept('SAR', 75.0, 1000, 75000),
        'Rate 75 kept: SAR 1,000 = Rs 75,000',
      );
      expect(
        EntryWords.disagreesWithRate(
          ref: ref,
          currency: 'SAR',
          amountFx: 1000,
          fxRate: 75.0,
          impliedPkr: 75000,
          amountPkr: 150000,
        ),
        startsWith('$ref records SAR 1,000 at 75 = Rs 75,000, but'),
      );
    });
    test(
      'the sentences that answer a stale screen name what was not changed',
      () {
        for (final s in [
          EntryWords.alreadyVoid(ref),
          EntryWords.nothingToApprove(ref),
          EntryWords.nothingToUnvoid(ref),
          EntryWords.refundStands(invoice, 150000),
        ]) {
          expect(
            s,
            contains(ref == invoice ? invoice : RegExp('$ref|$invoice')),
          );
          expect(
            s,
            anyOf(contains('Nothing was changed'), startsWith('Not voided')),
          );
        }
      },
    );
  });
}
