// Release 3, the plans of lib/data/ledger_entry.dart: what Void, Approve,
// Un-void and Edit do to a whole entry, or why they refuse (design R-3 to
// R-6, L-1, OVERLAP C1 to C4, the lead's decisions of 23 Dec; brief P5 to
// P9). Pure: every case is arithmetic on FinTxn rows and invoice documents,
// with the entry found by ledgerEntryOf as the screens will find it.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

const kJv = 'JV-261215-000001';
const kInv = 'MF-INV-261201-0002';
const kRcp = 'MF-RCP-261201-0002-P40000';

FinTxn row(
  String id,
  VoucherType voucher,
  String refNo, {
  String dr = 'rent',
  String cr = 'jclear',
  num amountPkr = 50000,
  String? party,
  String? invoiceId,
  String payGroup = '',
  bool voided = false,
  String voidReason = '',
  bool approved = true,
  DateTime? date,
  String currency = 'PKR',
  double fxRate = 1,
  num amountFx = 0,
  bool reconciled = false,
  String description = '',
  List<({String invoiceNumber, num amountPkr})> allocations = const [],
  num? paidLoweredPkr,
  String offInvoice = '',
}) => FinTxn(
  id: id,
  voucher: voucher,
  date: date ?? DateTime.utc(2026, 12, 15, 5),
  createdAt: DateTime.utc(2026, 12, 15, 5),
  debitAccountId: dr,
  creditAccountId: cr,
  amountPkr: amountPkr,
  refNo: refNo,
  partyId: party,
  invoiceId: invoiceId,
  payGroup: payGroup,
  voided: voided,
  voidReason: voidReason,
  approved: approved,
  currency: currency,
  fxRate: fxRate,
  amountFx: amountFx,
  reconciled: reconciled,
  description: description,
  invoiceAllocations: allocations,
  paidLoweredPkr: paidLoweredPkr,
  offInvoice: offInvoice,
);

InvoiceDoc invoice(
  String number, {
  String id = 'inv-2',
  String status = 'partial',
  num paidPkr = 40000,
  num totalPkr = 100000,
  String kind = 'invoice',
  String? relatedNumber,
  String receiptGroup = '',
}) => InvoiceDoc(
  id: id,
  number: number,
  kind: kind,
  status: status,
  paidPkr: paidPkr,
  relatedNumber: relatedNumber,
  receiptGroup: receiptGroup,
  customerName: 'Test Traveller One',
  phone: '',
  dept: 'umrah',
  items: [InvoiceItem(title: 'Umrah package', unitPkr: totalPkr)],
);

/// A receipt document, keyed by its number.
InvoiceDoc receiptDoc(String number, String of, {String group = ''}) => invoice(
  number,
  id: number,
  kind: 'receipt',
  status: 'paid',
  relatedNumber: of,
  receiptGroup: group,
  paidPkr: 40000,
  totalPkr: 40000,
);

/// The two rows of a journal from New Voucher.
List<FinTxn> jv({bool bVoided = false, bool approved = true}) => [
  row('a', VoucherType.journal, kJv, approved: approved),
  row(
    'b',
    VoucherType.journal,
    kJv,
    dr: 'jclear',
    cr: 'bank',
    voided: bVoided,
    approved: approved,
  ),
];

LedgerEntry entryOf(
  FinTxn pressed,
  List<FinTxn> all, [
  List<InvoiceDoc> docs = const [],
]) => ledgerEntryOf(pressed, all, docs);

EntryGo go(EntryPlan p) {
  expect(p, isA<EntryGo>(), reason: p is EntryRefused ? p.message : '$p');
  return p as EntryGo;
}

EntryRefused refused(EntryPlan p, EntryRefusal why) {
  expect(p, isA<EntryRefused>(), reason: p is EntryGo ? p.message : '$p');
  final r = p as EntryRefused;
  expect(r.why, why, reason: r.message);
  return r;
}

void main() {
  group('planVoid: journals, sales and vendor payments (R-3, P5)', () {
    test('a 2-line journal pressed on the bank side: every line listed, '
        'all voided together', () {
      final lines = jv();
      final plan = go(planVoid(entryOf(lines[1], lines)));
      expect(plan.lines.map((t) => t.id), ['a', 'b']);
      expect(plan.title, 'Void $kJv?');
      expect(
        plan.message,
        'This voids the whole entry: all 2 lines.\n'
        '• Dr rent Rs 50,000\n'
        '• Cr bank Rs 50,000\n'
        'They leave every balance, statement and report but stay visible '
        'for the audit trail. Entries are voided, never deleted.',
      );
      expect(plan.confirmLabel, 'Void all 2 lines');
      expect(plan.activity, 'Voucher $kJv voided (2 lines, Rs 50,000)');
      expect(plan.receipts, isEmpty);
      expect(plan.destructive, isTrue);
      expect(plan.action, EntryAction.voidEntry);
    });
    test('the half state the old one-line Void left: the remaining line '
        'goes, and the words say so', () {
      final lines = [
        row('a', VoucherType.journal, kJv),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          amountPkr: 30000,
          voided: true,
        ),
        row(
          'c',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'cash',
          amountPkr: 20000,
        ),
      ];
      final plan = go(planVoid(entryOf(lines[0], lines)));
      expect(plan.lines.map((t) => t.id), ['a', 'c']);
      expect(
        plan.message,
        startsWith(
          '1 of 3 lines of $kJv are already void. Voiding now '
          'takes out the rest, so the entry is void as a whole:\n'
          '• Dr rent Rs 50,000\n• Cr cash Rs 20,000',
        ),
      );
      expect(plan.confirmLabel, 'Void the remaining 2 lines');
    });
    test('a journal waiting for approval: G9 words, and still every line', () {
      final lines = jv(approved: false);
      final plan = go(planVoid(entryOf(lines[0], lines)));
      expect(plan.lines, hasLength(2));
      expect(plan.message, contains('count nowhere yet'));
      expect(plan.message, isNot(contains('leave every balance')));
      final one = row(
        'x',
        VoucherType.expense,
        'MF-VCH-1',
        dr: 'office',
        cr: 'cash',
        approved: false,
      );
      final single = go(planVoid(entryOf(one, [one])));
      expect(single.message, EntryWords.waitingVoid('MF-VCH-1'));
      expect(single.confirmLabel, 'Void entry');
    });
    test('one hand-posted line: today\'s words, "Void entry"', () {
      final one = row(
        'x',
        VoucherType.expense,
        'MF-VCH-1',
        dr: 'office',
        cr: 'cash',
        amountPkr: 4500,
        reconciled: true,
      );
      final plan = go(planVoid(entryOf(one, [one])));
      expect(plan.title, 'Void MF-VCH-1?');
      expect(
        plan.message,
        '${EntryWords.voidOneLine(4500)}\n\n'
        '${EntryWords.reconciledVoid('MF-VCH-1')}',
      );
      expect(plan.confirmLabel, 'Void entry');
      expect(plan.activity, 'Voucher MF-VCH-1 voided (1 line, Rs 4,500)');
    });
    test('a sale with its tax (LINK-03 (d)): both lines, both sides named', () {
      final sale = row(
        's',
        VoucherType.sale,
        'MF-INV-261202-0001',
        dr: 'ar',
        cr: 'sales',
        amountPkr: 100000,
        party: 'c1',
        invoiceId: 'inv-1',
      );
      final tax = row(
        't',
        VoucherType.journal,
        'MF-INV-261202-0001-TAX',
        dr: 'sales',
        cr: 'taxes_payable',
        amountPkr: 5000,
        party: 'c1',
        invoiceId: 'inv-1',
      );
      final plan = go(
        planVoid(
          entryOf(
            sale,
            [sale, tax],
            [invoice('MF-INV-261202-0001', id: 'inv-1')],
          ),
        ),
      );
      expect(plan.lines.map((t) => t.id), ['s', 't']);
      expect(plan.message, contains('all 2 lines.'));
      expect(plan.message, contains('• Dr ar · Cr sales Rs 100,000 (c1)'));
      expect(plan.message, contains('• Dr sales · Cr taxes_payable Rs 5,000'));
      expect(plan.confirmLabel, 'Void all 2 lines');
      expect(plan.receipts, isEmpty, reason: 'a sale moves no Paid');
      expect(plan.activity, contains('Rs 105,000'));
    });
    test('a sale whose tax the system took off: the sale alone, one-line '
        'words, not the half-voided ones', () {
      final sale = row(
        's',
        VoucherType.sale,
        'MF-INV-261210-0006',
        dr: 'ar',
        cr: 'sales',
        amountPkr: 60000,
        party: 'c6',
        invoiceId: 'inv-6',
      );
      final tax = row(
        't',
        VoucherType.journal,
        'MF-INV-261210-0006-TAX',
        dr: 'sales',
        cr: 'taxes_payable',
        amountPkr: 3000,
        party: 'c6',
        invoiceId: 'inv-6',
        voided: true,
        voidReason: 'tax on MF-INV-261210-0006 reduced to zero',
      );
      final e = entryOf(
        sale,
        [sale, tax],
        [invoice('MF-INV-261210-0006', id: 'inv-6')],
      );
      expect(e.kind, EntryKind.saleWithTax);
      final plan = go(planVoid(e));
      expect(plan.lines.map((t) => t.id), ['s']);
      expect(plan.message, EntryWords.voidOneLine(60000));
      expect(plan.confirmLabel, 'Void entry');
    });
    test('a vendor payment: both shares and the exchange line go together '
        '(LINK-03 (e))', () {
      final s1 = row(
        's1',
        VoucherType.payment,
        'MF-VPV-1-1',
        dr: 'ap',
        cr: 'bank',
        amountPkr: 76000,
        party: 'v1',
        payGroup: 'MF-VPV-1',
      );
      final s2 = row(
        's2',
        VoucherType.payment,
        'MF-VPV-1-2',
        dr: 'ap',
        cr: 'bank',
        amountPkr: 152000,
        party: 'v1',
        payGroup: 'MF-VPV-1',
      );
      final fx = row(
        's2fx',
        VoucherType.journal,
        'MF-VPV-1-2-FX',
        dr: 'fx_loss',
        cr: 'ap',
        amountPkr: 5000,
        party: 'v1',
        payGroup: 'MF-VPV-1',
      );
      final plan = go(planVoid(entryOf(s1, [s1, s2, fx])));
      expect(plan.lines.map((t) => t.id), ['s1', 's2', 's2fx']);
      expect(plan.title, 'Void MF-VPV-1?');
      expect(plan.confirmLabel, 'Void all 3 lines');
      // 76,000 and 152,000 were paid; the exchange line is not money.
      expect(plan.activity, 'Voucher MF-VPV-1 voided (3 lines, Rs 228,000)');
    });
    test('every line already void: refused, nothing to do', () {
      final lines = [
        row('a', VoucherType.journal, kJv, voided: true),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          voided: true,
        ),
      ];
      final r = refused(
        planVoid(entryOf(lines[0], lines)),
        EntryRefusal.allVoid,
      );
      expect(r.message, '$kJv is already void. Nothing was changed.');
    });
  });

  group('planVoid: refusals before any write (R-3, C1, C2, decision 4)', () {
    test(
      'D6 first: a line with money applied to a live invoice is refused '
      'with Release 2\'s words; applied only to a cancelled invoice is not',
      () {
        final onAccount = row(
          'v',
          VoucherType.receipt,
          'MF-VCH-261220-000077',
          dr: 'bank',
          cr: 'ar_agents',
          amountPkr: 150000,
          party: 'AG1',
          allocations: const [
            (invoiceNumber: 'MF-INV-261219-0001', amountPkr: 150000),
          ],
        );
        final live = invoice(
          'MF-INV-261219-0001',
          id: 'i19',
          status: 'partial',
        );
        final r = refused(
          planVoid(entryOf(onAccount, [onAccount]), invoices: [live]),
          EntryRefusal.applied,
        );
        expect(r.message, contains('cannot be voided yet'));
        expect(r.message, contains('applied to invoice MF-INV-261219-0001'));
        final cancelled = invoice(
          'MF-INV-261219-0001',
          id: 'i19',
          status: 'cancelled',
        );
        go(planVoid(entryOf(onAccount, [onAccount]), invoices: [cancelled]));
        // The whole entry: the allocation on a journal's second line counts.
        final a = row('a', VoucherType.journal, kJv);
        final b = row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'ar_agents',
          party: 'AG1',
          allocations: const [
            (invoiceNumber: 'MF-INV-261219-0001', amountPkr: 50000),
          ],
        );
        refused(
          planVoid(entryOf(a, [a, b]), invoices: [live]),
          EntryRefusal.applied,
        );
      },
    );
    test('the advance is never voided by hand, with or without applied money '
        '(OVERLAP C2)', () {
      final adv = row(
        'adv',
        VoucherType.receipt,
        '$kInv-ADV',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 30000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      final e = entryOf(adv, [adv], [invoice(kInv)]);
      final plain = refused(planVoid(e), EntryRefusal.advance);
      expect(plain.title, '$kInv-ADV cannot be voided here');
      expect(plain.message, EntryWords.advanceRefused(kInv));
      expect(plain.message, isNot(contains('Take off')));
      final applied = refused(
        planVoid(e, appliedPkr: {kInv: 150000}),
        EntryRefusal.advance,
      );
      expect(applied.message, contains('Take off'));
      // Also when the applied money is only in the ledger list.
      final onAccount = row(
        'v',
        VoucherType.receipt,
        'MF-VCH-1',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 150000,
        allocations: const [(invoiceNumber: kInv, amountPkr: 150000)],
      );
      final fromLedger = refused(
        planVoid(e, appliedPkr: null, all: [adv, onAccount]),
        EntryRefusal.advance,
      );
      expect(fromLedger.message, contains('Take off'));
    });
    test('a closed month refuses in words; a void line dated in the closed '
        'month does not block voiding the live ones', () {
      final lines = jv();
      final r = refused(
        planVoid(entryOf(lines[0], lines), closedThrough: '2026-12'),
        EntryRefusal.closedMonth,
      );
      expect(r.title, 'December 2026 is closed');
      expect(
        r.message,
        'December 2026 is closed, so $kJv cannot be voided. Ask the CEO to '
        'reopen the month. Nothing was changed.',
      );
      go(planVoid(entryOf(lines[0], lines), closedThrough: '2026-11'));
      final half = [
        row('a', VoucherType.journal, kJv),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          voided: true,
          date: DateTime.utc(2026, 11, 20),
        ),
      ];
      go(planVoid(entryOf(half[0], half), closedThrough: '2026-11'));
    });
    test('a line that disagrees with its rate: the database would refuse, '
        'so the plan says it first', () {
      final bad = row(
        'x',
        VoucherType.bill,
        'MF-VCH-261210-000031',
        dr: 'cos_hotels',
        cr: 'ap',
        amountPkr: 150000,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
      );
      final r = refused(
        planVoid(entryOf(bad, [bad])),
        EntryRefusal.disagreesWithRate,
      );
      expect(
        r.message,
        'MF-VCH-261210-000031 records SAR 1,000 at 75 = Rs 75,000, but its '
        'rupee amount is Rs 150,000. The database refuses any change to it '
        'until the two agree. Tell the Finance Manager. Nothing was changed.',
      );
      // A receipt on an invoice that was read: the same, after the invoice
      // checks; one that agrees within a rupee passes.
      final receipt = row(
        'r',
        VoucherType.receipt,
        'MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 76000,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        invoiceId: 'inv-1002',
      );
      final inv = invoice('MF-INV-261218-1002', id: 'inv-1002', paidPkr: 76000);
      refused(
        planVoid(entryOf(receipt, [receipt], [inv]), all: [receipt]),
        EntryRefusal.disagreesWithRate,
      );
      final fine = row(
        'r',
        VoucherType.receipt,
        'MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 75000.6,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        invoiceId: 'inv-1002',
      );
      go(planVoid(entryOf(fine, [fine], [inv]), all: [fine]));
    });
    test('more lines than the size guard: refused in the lead\'s words', () {
      final lines = [
        row('a', VoucherType.journal, kJv),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          amountPkr: 20000,
        ),
        row(
          'c',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'cash',
          amountPkr: 30000,
        ),
      ];
      final r = refused(
        planVoid(entryOf(lines[0], lines), maxLines: 2),
        EntryRefusal.tooManyLines,
      );
      expect(
        r.message,
        'This entry has 3 lines; up to 2 can be voided at once today. Ask '
        'the CEO.',
      );
      go(planVoid(entryOf(lines[0], lines), maxLines: 3));
      expect(kEntryVoidMaxLines, greaterThanOrEqualTo(3));
    });
  });

  group('planVoid: a receipt on an invoice lowers Paid (L-1, P8, LINK-04)', () {
    final rcp = row(
      'r',
      VoucherType.receipt,
      kRcp,
      dr: 'bank',
      cr: 'ar',
      amountPkr: 40000,
      party: 'c',
      invoiceId: 'inv-2',
      description: 'AUTO · Instalment on $kInv (cheque)',
    );

    test('the audit\'s sequence: the only receipt of a Rs 100,000 invoice '
        'paid Rs 40,000 goes back to Rs 0, unpaid, with the mark', () {
      final inv = invoice(kInv, paidPkr: 40000);
      final plan = go(planVoid(entryOf(rcp, [rcp], [inv]), all: [rcp]));
      expect(plan.lines.map((t) => t.id), ['r']);
      final c = plan.receipts.single;
      expect(c.lineId, 'r');
      expect(c.receiptNumber, '', reason: 'no receipt document was loaded');
      expect((c.invoiceId, c.invoiceNumber), ('inv-2', kInv));
      expect((c.paidBefore, c.paidAfter), (40000, 0));
      expect((c.statusBefore, c.statusAfter), ('partial', 'unpaid'));
      expect(c.documentStatus, 'cancelled');
      expect(c.markPkr, 40000);
      expect(c.movedPkr, -40000);
      expect(plan.title, 'Void $kRcp?');
      expect(
        plan.message,
        'Use this for a returned cheque, or money that never arrived. $kInv '
        'goes back from Rs 40,000 to Rs 0 paid, with Rs 100,000 to pay. The '
        'receipt stays in the Register, struck through.\n\nIf only the '
        'amount is wrong, use Edit receipt instead.',
      );
      expect(plan.confirmLabel, 'Void receipt');
    });
    test('the receipt document is marked when it is known', () {
      final doc = receiptDoc(kRcp, kInv);
      final e = entryOf(rcp, [rcp], [invoice(kInv, paidPkr: 40000), doc]);
      expect(e.receiptDoc?.number, kRcp);
      final c = go(planVoid(e, all: [rcp])).receipts.single;
      expect(c.receiptNumber, kRcp);
    });
    test('variant 1: an old receipt with no invoiceId and no document is '
        'found by the RCP to INV guess and voided the same way', () {
      final old = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        description: 'AUTO · Instalment on $kInv (cheque)',
      );
      final e = entryOf(old, [old], [invoice(kInv, paidPkr: 40000)]);
      expect(e.invoiceClaim?.basis, ClaimBasis.receiptNumberGuess);
      expect(e.invoice?.id, 'inv-2');
      final c = go(planVoid(e, all: [old])).receipts.single;
      expect((c.paidBefore, c.paidAfter, c.markPkr), (40000, 0, 40000));
      expect(c.receiptNumber, '', reason: 'no document to mark');
    });
    test('variant 2: the invoice outside the loaded list is read first; '
        'unread it refuses, read it plans; a failed read refuses', () {
      final unread = entryOf(rcp, [rcp]);
      expect(unread.claimsUnreadInvoice, isTrue);
      final r = refused(
        planVoid(unread, all: [rcp]),
        EntryRefusal.invoiceUnreadable,
      );
      expect(
        r.message,
        'Could not check invoice $kInv. Nothing was changed. Try again.',
      );
      final read = withInvoice(unread, invoice(kInv, paidPkr: 40000));
      expect(go(planVoid(read, all: [rcp])).receipts.single.paidAfter, 0);
      // The applied money could not be read: refused too.
      refused(
        planVoid(read, all: [rcp], appliedPkr: null),
        EntryRefusal.invoiceUnreadable,
      );
    });
    test('two invoices carry the number and the line names none by id: '
        'refused', () {
      final old = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
      );
      final e = entryOf(
        old,
        [old],
        [invoice(kInv, id: 'a'), invoice(kInv, id: 'b')],
      );
      expect(e.invoiceDoubled, isTrue);
      final r = refused(planVoid(e, all: [old]), EntryRefusal.invoiceDoubled);
      expect(r.message, EntryWords.twoInvoices(kInv, kRcp));
    });
    test(
      'variant 4: a cancelled invoice: Paid goes down, the status stays '
      'cancelled; while its refund stands the void is refused (decision 2)',
      () {
        final inv = invoice(kInv, paidPkr: 40000, status: 'cancelled');
        final plan = go(planVoid(entryOf(rcp, [rcp], [inv]), all: [rcp]));
        final c = plan.receipts.single;
        expect((c.paidAfter, c.statusAfter), (0, 'cancelled'));
        expect(plan.message, contains('its status stays cancelled'));
        expect(plan.message, isNot(contains('to pay')));
        final refund = row(
          'ref',
          VoucherType.payment,
          '$kInv-REFUND',
          dr: 'ar',
          cr: 'bank',
          amountPkr: 40000,
          party: 'c',
          invoiceId: 'inv-2',
          date: DateTime.utc(2026, 12, 16),
          description: 'AUTO · Refund — $kInv',
        );
        final r = refused(
          planVoid(entryOf(rcp, [rcp, refund], [inv]), all: [rcp, refund]),
          EntryRefusal.refundStands,
        );
        expect(
          r.message,
          'Not voided: $kInv was cancelled and this Rs 40,000 was paid back on '
          '16 Dec 2026 (entry $kInv-REFUND). Money that was paid back stays in '
          'the books.',
        );
        final told = refused(
          planVoid(entryOf(rcp, [rcp], [inv]), all: [rcp], refundStands: true),
          EntryRefusal.refundStands,
        );
        expect(told.message, EntryWords.refundStands(kInv, 40000));
      },
    );
    test(
      'probe T18 (money review M4): money paid on account and applied with '
      'Excess Amount to an invoice that was then cancelled and paid back: '
      'the on-account receipt is not voided while the refund stands; once '
      'the refund is void, it is',
      () {
        final onAccount = row(
          'oa',
          VoucherType.receipt,
          'MF-RCP-261220-0007',
          dr: 'bank',
          cr: 'ar_agents',
          amountPkr: 20000,
          party: 'AG9',
          offInvoice: 'MF-INV-261220-0007',
          allocations: const [(invoiceNumber: kInv, amountPkr: 11000.5)],
        );
        final cancelled = invoice(kInv, paidPkr: 11000.5, status: 'cancelled');
        FinTxn refund({bool voided = false}) => row(
          'ref',
          VoucherType.payment,
          '$kInv-REFUND',
          dr: 'ar_agents',
          cr: 'bank',
          amountPkr: 11000.5,
          party: 'AG9',
          invoiceId: 'inv-2',
          voided: voided,
          date: DateTime.utc(2026, 12, 16),
          description: 'AUTO · Refund — $kInv',
        );
        final standing = refund();
        final r = refused(
          planVoid(
            entryOf(onAccount, [onAccount, standing]),
            invoices: [cancelled],
            all: [onAccount, standing],
          ),
          EntryRefusal.refundStands,
        );
        expect(
          r.message,
          'Not voided: $kInv was cancelled and this Rs 11,000.50 was paid back '
          'on 16 Dec 2026 (entry $kInv-REFUND). Money that was paid back stays '
          'in the books.',
        );
        // The refund itself voided: nothing holds the receipt any more.
        final gone = refund(voided: true);
        final plan = go(
          planVoid(
            entryOf(onAccount, [onAccount, gone]),
            invoices: [cancelled],
            all: [onAccount, gone],
          ),
        );
        expect(plan.lines.map((t) => t.id), ['oa']);
        // An allocation to an invoice that still stands is Release 2's D6
        // refusal, as before.
        refused(
          planVoid(
            entryOf(onAccount, [onAccount]),
            invoices: [invoice(kInv, paidPkr: 11000.5, status: 'partial')],
            all: [onAccount],
          ),
          EntryRefusal.applied,
        );
      },
    );
    test('variant 5: a login that may void but not change invoices is '
        'refused before trying, in the lead\'s words', () {
      final r = refused(
        planVoid(
          entryOf(rcp, [rcp], [invoice(kInv)]),
          all: [rcp],
          canEditInvoices: false,
        ),
        EntryRefusal.permission,
      );
      expect(r.message, EntryWords.permissionRefused(kInv));
      expect(r.message, contains('the CEO or the Accounts Manager'));
      // A journal moves no invoice: the same login voids it.
      final lines = jv();
      go(planVoid(entryOf(lines[0], lines), canEditInvoices: false));
    });
    test('Paid that never counted the receipt stays; Paid already lowered by '
        'hand stops at what the books hold', () {
      // Paid 100,000 is held by other receipts: this one was never in it.
      final other = row(
        'o',
        VoucherType.receipt,
        'MF-RCP-261201-0002-P100000',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 100000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      final plan = go(
        planVoid(
          entryOf(rcp, [rcp, other], [invoice(kInv, paidPkr: 100000)]),
          all: [rcp, other],
        ),
      );
      final c = plan.receipts.single;
      expect((c.paidBefore, c.paidAfter, c.markPkr), (100000, 100000, 0));
      expect(c.statusAfter, 'paid');
      expect(plan.message, contains('does not count this receipt'));
      // Paid typed down to 60,000 already, 60,000 of other receipts stand.
      final held = row(
        'o',
        VoucherType.receipt,
        'MF-RCP-261201-0002-P60000',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 60000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      final stops = go(
        planVoid(
          entryOf(rcp, [rcp, held], [invoice(kInv, paidPkr: 60000)]),
          all: [rcp, held],
        ),
      ).receipts.single;
      expect((stops.paidAfter, stops.markPkr), (60000, 0));
    });
    test('money applied with Excess Amount stays counted (OVERLAP C3): the '
        'normal case and the limit case under L-1', () {
      final inv = invoice(
        'MF-INV-261219-0001',
        id: 'i1',
        paidPkr: 250000,
        totalPkr: 300000,
      );
      final r = row(
        'r',
        VoucherType.receipt,
        'MF-RCP-261219-0001-P100000',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 100000,
        party: 'AG1',
        invoiceId: 'i1',
      );
      final onAccount = row(
        'v',
        VoucherType.receipt,
        'MF-VCH-261220-000077',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 150000,
        party: 'AG1',
        allocations: const [
          (invoiceNumber: 'MF-INV-261219-0001', amountPkr: 150000),
        ],
      );
      final normal = go(
        planVoid(
          entryOf(r, [r, onAccount], [inv]),
          all: [r, onAccount],
          appliedPkr: {'MF-INV-261219-0001': 150000},
        ),
      ).receipts.single;
      expect(
        (normal.paidAfter, normal.statusAfter, normal.markPkr),
        (150000, 'partial', 100000),
      );
      // Paid saved earlier at 200,000: it stops at the applied money.
      final limit = go(
        planVoid(
          entryOf(
            r,
            [r, onAccount],
            [
              invoice(
                'MF-INV-261219-0001',
                id: 'i1',
                paidPkr: 200000,
                totalPkr: 300000,
              ),
            ],
          ),
          all: [r, onAccount],
          appliedPkr: {'MF-INV-261219-0001': 150000},
        ),
      ).receipts.single;
      expect((limit.paidAfter, limit.markPkr), (150000, 50000));
      // Paid already below the applied money (typed down by hand before
      // there was Take off): the lower limit refuses (C3's words).
      final floor = refused(
        planVoid(
          entryOf(
            r,
            [r, onAccount],
            [
              invoice(
                'MF-INV-261219-0001',
                id: 'i1',
                paidPkr: 100000,
                totalPkr: 300000,
              ),
            ],
          ),
          all: [r, onAccount],
          appliedPkr: {'MF-INV-261219-0001': 150000},
        ),
        EntryRefusal.paidFloor,
      );
      expect(floor.message, contains('Rs 150,000 applied with Excess Amount'));
      expect(floor.message, contains('Excess Amount › Take off'));
    });
    test('a Mark paid receipt after an advance: the line\'s amount comes off, '
        'not the document\'s total', () {
      final adv = row(
        'adv',
        VoucherType.receipt,
        '$kInv-ADV',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 30000,
        party: 'c',
        invoiceId: 'inv-2',
        description: 'AUTO · Advance',
      );
      final settle = row(
        'r',
        VoucherType.receipt,
        'MF-RCP-261201-0002',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 70000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      final c = go(
        planVoid(
          entryOf(settle, [adv, settle], [invoice(kInv, paidPkr: 100000)]),
          all: [adv, settle],
        ),
      ).receipts.single;
      expect((c.paidBefore, c.paidAfter, c.markPkr), (100000, 30000, 70000));
      expect(c.statusAfter, 'partial');
    });
    test('the riyal receipt with its exchange line (P2): both lines, Paid '
        'Rs 75,000 to 0, the mark on the receipt line', () {
      final r = row(
        'rcp_1002',
        VoucherType.receipt,
        'MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 75000,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
      );
      final fxd = row(
        'fxd_1002',
        VoucherType.journal,
        'FXD-MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'fx_gain',
        amountPkr: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
      );
      final inv = invoice(
        'MF-INV-261218-1002',
        id: 'inv-1002',
        paidPkr: 75000,
        totalPkr: 75000,
        status: 'paid',
      );
      for (final pressed in [r, fxd]) {
        final plan = go(
          planVoid(entryOf(pressed, [r, fxd], [inv]), all: [r, fxd]),
        );
        expect(plan.lines.map((t) => t.id), [
          'rcp_1002',
          'fxd_1002',
        ], reason: pressed.id);
        final c = plan.receipts.single;
        expect(c.lineId, 'rcp_1002');
        expect((c.paidAfter, c.statusAfter, c.markPkr), (0, 'unpaid', 75000));
        expect(plan.message, contains('goes back from Rs 75,000 to Rs 0 paid'));
        expect(
          plan.message,
          contains(
            'Its exchange line FXD-MF-RCP-261218-1002-F1 is voided with it.',
          ),
        );
        expect(plan.confirmLabel, 'Void receipt');
      }
    });
    test('the pre-R3 half state: the receipt voided by a person, its '
        'exchange line live: Void on the line finishes the entry and says '
        'Paid was not lowered then', () {
      final r = row(
        'rcp_1002',
        VoucherType.receipt,
        'MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 75000,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
        voided: true,
      );
      final fxd = row(
        'fxd_1002',
        VoucherType.journal,
        'FXD-MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'fx_gain',
        amountPkr: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
      );
      final inv = invoice(
        'MF-INV-261218-1002',
        id: 'inv-1002',
        paidPkr: 75000,
        totalPkr: 75000,
        status: 'paid',
      );
      final plan = go(planVoid(entryOf(fxd, [r, fxd], [inv]), all: [r, fxd]));
      expect(plan.lines.map((t) => t.id), ['fxd_1002']);
      expect(plan.receipts, isEmpty, reason: 'the receipt is void already');
      expect(
        plan.message,
        contains('1 of 2 lines of MF-RCP-261218-1002-F1 are already void'),
      );
      expect(
        plan.message,
        contains(
          "MF-RCP-261218-1002-F1 was voided before and MF-INV-261218-1002's "
          'Paid was not lowered then',
        ),
      );
      expect(plan.confirmLabel, 'Void the remaining 1 line');
    });
    test('the claimed invoice does not exist any more: the line and its '
        'document are voided, no Paid to lower, the mark is 0', () {
      final doc = receiptDoc(kRcp, kInv);
      final e = withInvoice(entryOf(rcp, [rcp], [doc]), null);
      final plan = go(planVoid(e, all: [rcp]));
      final c = plan.receipts.single;
      expect((c.invoiceId, c.receiptNumber, c.markPkr), ('', kRcp, 0));
      expect(c.documentStatus, 'cancelled');
      expect(plan.message, contains('no longer exists'));
    });
    test('a hand receipt voucher on no invoice: a plain void, nothing beside '
        'the line', () {
      final hand = row(
        'v',
        VoucherType.receipt,
        'MF-VCH-261220-000077',
        dr: 'bank',
        cr: 'ar_agents',
        amountPkr: 150000,
        party: 'AG1',
        description: 'Deposit for $kInv',
      );
      final plan = go(planVoid(entryOf(hand, [hand])));
      expect(plan.receipts, isEmpty);
      expect(plan.message, EntryWords.voidOneLine(150000));
      expect(plan.confirmLabel, 'Void entry');
    });
  });

  group('planVoid: a combined receipt (L-1 variant 3, decision 4)', () {
    const group = 'MF-CRV-261222-000001';
    List<FinTxn> shares() => [
      for (final (n, inv) in ['3', '4', '5'].indexed)
        row(
          's$inv',
          VoucherType.receipt,
          'MF-RCP-261222-000$inv-P${(n + 1) * 10000}',
          dr: 'bank',
          cr: 'ar',
          amountPkr: (n + 1) * 10000,
          party: 'AG1',
          invoiceId: 'inv-$inv',
          description:
              'AUTO · Payment on MF-INV-261222-000$inv · Receipt $group',
        ),
    ];
    InvoiceDoc invOf(String n, {num paid = 60000}) => invoice(
      'MF-INV-261222-000$n',
      id: 'inv-$n',
      paidPkr: paid,
      totalPkr: 100000,
    );
    Map<String, ShareDocs> docsFor(
      List<FinTxn> lines, {
      Set<String> skip = const {},
    }) => {
      for (final t in lines)
        if (!skip.contains(t.id))
          t.id: ShareDocs(
            invoice: invOf(t.id.substring(1), paid: t.amountPkr + 20000),
            receiptDoc: receiptDoc(
              t.refNo,
              'MF-INV-261222-000${t.id.substring(1)}',
              group: group,
            ),
          ),
    };

    test('every share, its document and its invoice\'s Paid in one plan', () {
      final lines = shares();
      final pressed = lines[1];
      final e = entryOf(pressed, lines, [
        invOf('4', paid: 40000),
        receiptDoc(pressed.refNo, 'MF-INV-261222-0004', group: group),
      ]);
      expect(e.kind, EntryKind.combinedReceipt);
      final plan = go(
        planVoid(
          e,
          all: lines,
          shares: docsFor(lines, skip: {'s4'}),
        ),
      );
      expect(plan.lines.map((t) => t.id), ['s3', 's4', 's5']);
      expect(plan.receipts, hasLength(3));
      expect(plan.title, 'Void payment $group?');
      expect(
        plan.message,
        contains(
          'This payment of Rs 60,000 was shared over 3 invoices. All 3 shares are voided together:',
        ),
      );
      expect(
        plan.message,
        contains('MF-INV-261222-0003: paid Rs 30,000 › Rs 20,000'),
      );
      expect(
        plan.message,
        contains('MF-INV-261222-0004: paid Rs 40,000 › Rs 20,000'),
      );
      expect(
        plan.message,
        contains('MF-INV-261222-0005: paid Rs 50,000 › Rs 20,000'),
      );
      expect(plan.confirmLabel, 'Void all 3 shares');
      for (final c in plan.receipts) {
        expect(c.documentStatus, 'cancelled');
        expect(c.receiptNumber, isNotEmpty);
        expect(c.markPkr, greaterThan(0));
      }
    });
    test('a share whose documents were not read refuses the whole plan', () {
      final lines = shares();
      final e = entryOf(lines[1], lines, [invOf('4', paid: 40000)]);
      refused(
        planVoid(
          e,
          all: lines,
          shares: docsFor(lines, skip: {'s4', 's5'}),
        ),
        EntryRefusal.invoiceUnreadable,
      );
    });
    test('more shares than the guard: the pressed share alone, the others '
        'named; a share voided before is left as it is and said', () {
      final lines = shares();
      final e = entryOf(lines[1], lines, [invOf('4', paid: 40000)]);
      final plan = go(
        planVoid(
          e,
          all: lines,
          shares: docsFor(lines, skip: {'s4'}),
          maxLines: 2,
        ),
      );
      expect(plan.lines.map((t) => t.id), ['s4']);
      expect(plan.receipts.single.lineId, 's4');
      expect(plan.title, 'Void ${lines[1].refNo}?');
      expect(plan.message, contains('only this share is voided now'));
      expect(plan.message, contains('MF-INV-261222-0003, MF-INV-261222-0005'));
      expect(plan.confirmLabel, 'Void receipt');
      final before = [
        row(
          's3',
          VoucherType.receipt,
          lines[0].refNo,
          dr: 'bank',
          cr: 'ar',
          amountPkr: 10000,
          party: 'AG1',
          invoiceId: 'inv-3',
          voided: true,
          description: lines[0].description,
        ),
        lines[1],
        lines[2],
      ];
      final e2 = entryOf(lines[1], before, [invOf('4', paid: 40000)]);
      final p2 = go(
        planVoid(
          e2,
          all: before,
          shares: docsFor(before, skip: {'s4'}),
        ),
      );
      expect(p2.lines.map((t) => t.id), ['s4', 's5']);
      expect(
        p2.message,
        contains(
          'This payment of Rs 60,000 was shared over 3 invoices. The 2 shares that are left are voided together:',
        ),
      );
      expect(
        p2.message,
        contains(
          "${lines[0].refNo} was voided before and MF-INV-261222-0003's Paid was not lowered then",
        ),
      );
      expect(p2.confirmLabel, 'Void all 2 shares');
    });
  });

  group('planApprove (R-4, P6)', () {
    test('both pending lines of a journal: one write, the words name the '
        'journal and its debit total', () {
      final lines = jv(approved: false);
      final plan = go(planApprove(entryOf(lines[0], lines)));
      expect(plan.lines.map((t) => t.id), ['a', 'b']);
      expect(plan.title, 'Approve $kJv?');
      expect(
        plan.message,
        'All 2 lines of this journal (Rs 50,000) will count in balances and reports.',
      );
      expect(plan.confirmLabel, 'Approve all 2 lines');
      expect(plan.activity, 'Voucher $kJv approved (2 lines)');
      expect(plan.destructive, isFalse);
      expect(plan.action, EntryAction.approveEntry);
    });
    test('one pending line: today\'s words', () {
      final one = row(
        'x',
        VoucherType.expense,
        'MF-VCH-1',
        dr: 'office',
        cr: 'cash',
        amountPkr: 4500,
        approved: false,
      );
      final plan = go(planApprove(entryOf(one, [one])));
      expect(
        plan.message,
        'Expense of Rs 4,500 will count in balances and reports.',
      );
      expect(plan.confirmLabel, 'Approve');
    });
    test('more pending lines than the guard: refused in words that say '
        '"approved", not "voided" (SCR-5)', () {
      final lines = [
        row('a', VoucherType.journal, kJv, approved: false),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          amountPkr: 20000,
          approved: false,
        ),
        row(
          'c',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'cash',
          amountPkr: 30000,
          approved: false,
        ),
      ];
      final r = refused(
        planApprove(entryOf(lines[0], lines), maxLines: 2),
        EntryRefusal.tooManyLines,
      );
      expect(r.title, 'Approve $kJv?');
      expect(
        r.message,
        'This entry has 3 lines; up to 2 can be approved at once today. Ask '
        'the CEO.',
      );
      go(planApprove(entryOf(lines[0], lines), maxLines: 3));
    });
    test('a line a person voided refuses: approving the rest would post half '
        'an entry', () {
      final lines = [
        row('a', VoucherType.journal, kJv, approved: false),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          voided: true,
        ),
      ];
      final r = refused(
        planApprove(entryOf(lines[0], lines)),
        EntryRefusal.halfVoided,
      );
      expect(r.message, EntryWords.approveHalfVoided(1, 2, kJv));
    });
    test(
      'a pending sale whose tax the system took off is approved on its own',
      () {
        final sale = row(
          's',
          VoucherType.sale,
          'MF-INV-261210-0006',
          dr: 'ar',
          cr: 'sales',
          amountPkr: 60000,
          party: 'c6',
          invoiceId: 'inv-6',
          approved: false,
        );
        final tax = row(
          't',
          VoucherType.journal,
          'MF-INV-261210-0006-TAX',
          dr: 'sales',
          cr: 'taxes_payable',
          amountPkr: 3000,
          party: 'c6',
          invoiceId: 'inv-6',
          voided: true,
          voidReason: 'tax on MF-INV-261210-0006 reduced to zero',
        );
        final plan = go(planApprove(entryOf(sale, [sale, tax])));
        expect(plan.lines.map((t) => t.id), ['s']);
        expect(
          plan.message,
          'Sale Invoice of Rs 60,000 will count in balances and reports.',
        );
      },
    );
    test('a vendor share and its exchange line are approved together '
        '(LINK-03 (e)); nothing pending refuses', () {
      final s1 = row(
        's1',
        VoucherType.payment,
        'MF-VPV-1-1',
        dr: 'ap',
        cr: 'bank',
        amountPkr: 157000,
        party: 'v',
        payGroup: 'MF-VPV-1',
        approved: false,
      );
      final fx = row(
        'fx',
        VoucherType.journal,
        'MF-VPV-1-1-FX',
        dr: 'fx_loss',
        cr: 'ap',
        amountPkr: 5000,
        party: 'v',
        payGroup: 'MF-VPV-1',
        approved: false,
      );
      final plan = go(planApprove(entryOf(s1, [s1, fx])));
      expect(plan.lines.map((t) => t.id), ['s1', 'fx']);
      expect(
        plan.message,
        'All 2 lines of this payment (Rs 157,000) will count in balances and reports.',
      );
      final done = jv();
      final r = refused(
        planApprove(entryOf(done[0], done)),
        EntryRefusal.nothingToDo,
      );
      expect(
        r.message,
        'Nothing on $kJv is waiting for approval. Nothing was changed.',
      );
    });
    test('a closed month refuses, in words', () {
      final lines = jv(approved: false);
      final r = refused(
        planApprove(entryOf(lines[0], lines), closedThrough: '2026-12'),
        EntryRefusal.closedMonth,
      );
      expect(r.message, contains('cannot be approved'));
    });
  });

  group('planUnvoid (R-5, L-1, decisions 3 and D23; P7, P8)', () {
    test('more voided lines than the guard: refused in words that say '
        '"un-voided", not "voided" (SCR-5)', () {
      final lines = [
        row('a', VoucherType.journal, kJv, voided: true),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          amountPkr: 20000,
          voided: true,
        ),
        row(
          'c',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'cash',
          amountPkr: 30000,
          voided: true,
        ),
      ];
      final r = refused(
        planUnvoid(entryOf(lines[0], lines), maxLines: 2),
        EntryRefusal.tooManyLines,
      );
      expect(r.title, '$kJv cannot be un-voided here');
      expect(
        r.message,
        'This entry has 3 lines; up to 2 can be un-voided at once today. '
        'Ask the CEO.',
      );
      go(planUnvoid(entryOf(lines[0], lines), maxLines: 3));
    });
    test(
      'the sale of a cancelled invoice: hidden, the reason for the VOID box',
      () {
        final sale = row(
          's',
          VoucherType.sale,
          kInv,
          dr: 'ar',
          cr: 'sales',
          amountPkr: 100000,
          party: 'c',
          invoiceId: 'inv-2',
          voided: true,
        );
        final cancelled = invoice(kInv, status: 'cancelled');
        final plan = planUnvoid(entryOf(sale, [sale], [cancelled]));
        expect(plan, isA<EntryHidden>());
        expect(
          (plan as EntryHidden).reason,
          EntryWords.hiddenCancelled('sale', kInv),
        );
        final tax = row(
          't',
          VoucherType.journal,
          '$kInv-TAX',
          dr: 'sales',
          cr: 'taxes_payable',
          amountPkr: 5000,
          party: 'c',
          invoiceId: 'inv-2',
          voided: true,
        );
        expect(
          (planUnvoid(entryOf(tax, [sale, tax], [cancelled])) as EntryHidden)
              .reason,
          EntryWords.hiddenCancelled('tax', kInv),
        );
        final adv = row(
          'adv',
          VoucherType.receipt,
          '$kInv-ADV',
          dr: 'bank',
          cr: 'ar',
          amountPkr: 30000,
          party: 'c',
          invoiceId: 'inv-2',
          voided: true,
        );
        expect(
          (planUnvoid(entryOf(adv, [adv], [cancelled])) as EntryHidden).reason,
          EntryWords.hiddenCancelled('advance', kInv),
        );
        // Not cancelled: allowed.
        go(planUnvoid(entryOf(sale, [sale], [invoice(kInv)])));
        // Not in the list: the button shows, the press reads it first.
        go(planUnvoid(entryOf(sale, [sale])));
      },
    );
    test('the refund, the cost bill and the cost reversal of a cancelled '
        'invoice keep Un-void (D23)', () {
      final cancelled = invoice(kInv, status: 'cancelled');
      final refund = row(
        'r',
        VoucherType.payment,
        '$kInv-REFUND',
        dr: 'ar',
        cr: 'bank',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
      );
      go(planUnvoid(entryOf(refund, [refund], [cancelled])));
      final bill = row(
        'b',
        VoucherType.bill,
        '$kInv-COST-1',
        dr: 'cos_hotels',
        cr: 'ap',
        amountPkr: 60000,
        party: 'v',
        voided: true,
      );
      go(planUnvoid(entryOf(bill, [bill], [cancelled])));
      final rev = row(
        'v',
        VoucherType.journal,
        '$kInv-COST-1-REV',
        dr: 'ap',
        cr: 'cos_hotels',
        amountPkr: 60000,
        party: 'v',
        voided: true,
      );
      go(planUnvoid(entryOf(rev, [rev], [cancelled])));
    });
    test('lines the system took off are hidden with their reason', () {
      final bill = row(
        'b',
        VoucherType.bill,
        '$kInv-COST-1',
        dr: 'cos_hotels',
        cr: 'ap',
        amountPkr: 60000,
        party: 'v',
        voided: true,
        voidReason: 'Posted entry edited: rate',
      );
      expect(
        (planUnvoid(entryOf(bill, [bill])) as EntryHidden).reason,
        EntryWords.hiddenReplacedBill('Posted entry edited: rate'),
      );
      final corrected = row(
        'x',
        VoucherType.expense,
        'MF-VCH-1',
        dr: 'office',
        cr: 'cash',
        voided: true,
        voidReason: 'Corrected by MF-VCH-1-C1',
      );
      expect(
        (planUnvoid(entryOf(corrected, [corrected])) as EntryHidden).reason,
        EntryWords.hiddenCorrected('MF-VCH-1-C1'),
      );
      final tax = row(
        't',
        VoucherType.journal,
        '$kInv-TAX',
        dr: 'sales',
        cr: 'taxes_payable',
        amountPkr: 3000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
        voidReason: 'tax on $kInv reduced to zero',
      );
      expect(
        (planUnvoid(entryOf(tax, [tax])) as EntryHidden).reason,
        EntryWords.hiddenAutomatic('tax on $kInv reduced to zero'),
      );
    });
    test('a sale a person voided beside a tax the system took off: allowed, '
        'and only the sale is written', () {
      final sale = row(
        's',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales',
        amountPkr: 100000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
      );
      final tax = row(
        't',
        VoucherType.journal,
        '$kInv-TAX',
        dr: 'sales',
        cr: 'taxes_payable',
        amountPkr: 3000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
        voidReason: 'tax on $kInv reduced to zero',
      );
      final plan = go(planUnvoid(entryOf(sale, [sale, tax], [invoice(kInv)])));
      expect(plan.lines.map((t) => t.id), ['s']);
      expect(plan.message, EntryWords.unvoidOneLine(100000));
      expect(plan.confirmLabel, 'Un-void entry');
      expect(plan.activity, 'Voucher $kInv un-voided (1 line)');
    });
    test('a whole journal comes back together; a plain one-line void too', () {
      final lines = [
        row('a', VoucherType.journal, kJv, voided: true),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          voided: true,
        ),
      ];
      final plan = go(planUnvoid(entryOf(lines[1], lines)));
      expect(plan.lines.map((t) => t.id), ['a', 'b']);
      expect(plan.title, 'Un-void $kJv?');
      expect(plan.message, EntryWords.unvoidWhole(2));
      expect(plan.confirmLabel, 'Un-void all 2 lines');
      expect(plan.action, EntryAction.unvoidEntry);
      expect(plan.receipts, isEmpty);
    });
    test('a receipt voided by Release 3 raises Paid by its mark and removes '
        'it; the document comes back as paid', () {
      final r = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
        paidLoweredPkr: 40000,
      );
      final doc = receiptDoc(kRcp, kInv);
      final plan = go(
        planUnvoid(
          entryOf(r, [r], [invoice(kInv, paidPkr: 0, status: 'unpaid'), doc]),
          all: [r],
        ),
      );
      final c = plan.receipts.single;
      expect((c.paidBefore, c.paidAfter), (0, 40000));
      expect((c.statusBefore, c.statusAfter), ('unpaid', 'partial'));
      expect(
        (c.documentStatus, c.receiptNumber, c.markPkr),
        ('paid', kRcp, null),
      );
      expect(plan.message, contains('$kInv goes from Rs 0 to Rs 40,000 paid'));
    });
    test('refused when Paid would pass the total (paid again since)', () {
      final r = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
        paidLoweredPkr: 40000,
      );
      final again = refused(
        planUnvoid(
          entryOf(r, [r], [invoice(kInv, paidPkr: 100000, status: 'paid')]),
          all: [r],
        ),
        EntryRefusal.paidWouldPassTotal,
      );
      expect(
        again.message,
        '$kInv shows Rs 100,000 of Rs 100,000 paid. Un-voiding $kRcp would '
        'make it Rs 140,000, more than the invoice. If this money did '
        'arrive, post it as a receipt on the account and use Excess Amount.',
      );
    });
    test('voided before Release 3 (no mark): Paid stays and the words say '
        'so (decision 3); a mark of 0 says Paid was not lowered', () {
      final old = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
      );
      final plan = go(
        planUnvoid(
          entryOf(old, [old], [invoice(kInv, paidPkr: 0, status: 'unpaid')]),
        ),
      );
      final c = plan.receipts.single;
      expect((c.paidBefore, c.paidAfter, c.statusAfter), (0, 0, 'unpaid'));
      expect(c.documentStatus, 'paid');
      expect(plan.message, contains(EntryWords.unvoidBeforeTracking(kInv)));
      final zero = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
        paidLoweredPkr: 0,
      );
      final p0 = go(
        planUnvoid(entryOf(zero, [zero], [invoice(kInv, paidPkr: 100000)])),
      );
      expect(p0.receipts.single.paidAfter, 100000);
      expect(
        p0.message,
        contains(EntryWords.unvoidPaidNotLowered(kInv, 100000)),
      );
    });
    test('a receipt of a cancelled invoice comes back; the status stays '
        'cancelled', () {
      final r = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
        paidLoweredPkr: 40000,
      );
      final c = go(
        planUnvoid(
          entryOf(r, [r], [invoice(kInv, paidPkr: 0, status: 'cancelled')]),
        ),
      ).receipts.single;
      expect((c.paidAfter, c.statusAfter), (40000, 'cancelled'));
    });
    test('the riyal receipt and its exchange line come back together, Paid '
        'with them (P2); the pre-R3 half state brings the receipt alone back '
        'and Paid stays', () {
      final r = row(
        'rcp_1002',
        VoucherType.receipt,
        'MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 75000,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
        voided: true,
        paidLoweredPkr: 75000,
      );
      final fxd = row(
        'fxd_1002',
        VoucherType.journal,
        'FXD-MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'fx_gain',
        amountPkr: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
        voided: true,
      );
      final inv = invoice(
        'MF-INV-261218-1002',
        id: 'inv-1002',
        paidPkr: 0,
        totalPkr: 75000,
        status: 'unpaid',
      );
      final plan = go(planUnvoid(entryOf(fxd, [r, fxd], [inv])));
      expect(plan.lines.map((t) => t.id), ['rcp_1002', 'fxd_1002']);
      expect(plan.receipts.single.paidAfter, 75000);
      expect(plan.receipts.single.statusAfter, 'paid');
      final half = row(
        'rcp_1002',
        VoucherType.receipt,
        'MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 75000,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
        voided: true,
      );
      final liveFxd = row(
        'fxd_1002',
        VoucherType.journal,
        'FXD-MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'fx_gain',
        amountPkr: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
      );
      final p = go(
        planUnvoid(
          entryOf(
            half,
            [half, liveFxd],
            [
              invoice(
                'MF-INV-261218-1002',
                id: 'inv-1002',
                paidPkr: 75000,
                totalPkr: 75000,
                status: 'paid',
              ),
            ],
          ),
        ),
      );
      expect(p.lines.map((t) => t.id), ['rcp_1002']);
      expect(p.receipts.single.paidAfter, 75000);
      expect(p.message, contains('voided before the books tracked it'));
    });
    test('refusals: the pressed line is live; a closed month; a login that '
        'may not change invoices while Paid must move; an unread invoice', () {
      final live = jv();
      refused(planUnvoid(entryOf(live[0], live)), EntryRefusal.nothingToDo);
      final lines = [
        row('a', VoucherType.journal, kJv, voided: true),
        row(
          'b',
          VoucherType.journal,
          kJv,
          dr: 'jclear',
          cr: 'bank',
          voided: true,
        ),
      ];
      final r = refused(
        planUnvoid(entryOf(lines[0], lines), closedThrough: '2026-12'),
        EntryRefusal.closedMonth,
      );
      expect(r.message, contains('cannot be un-voided'));
      final rcp = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
        voided: true,
        paidLoweredPkr: 40000,
      );
      final perm = refused(
        planUnvoid(
          entryOf(rcp, [rcp], [invoice(kInv, paidPkr: 0)]),
          canEditInvoices: false,
        ),
        EntryRefusal.permission,
      );
      expect(perm.message, EntryWords.unvoidPermissionRefused(kInv));
      go(planUnvoid(entryOf(lines[0], lines), canEditInvoices: false));
      refused(planUnvoid(entryOf(rcp, [rcp])), EntryRefusal.invoiceUnreadable);
    });
  });

  group('editRouteOf (R-6, P9, decision 5)', () {
    test('a journal: narration only, the box names Journal Voucher', () {
      final lines = jv();
      final r = editRouteOf(entryOf(lines[1], lines));
      expect(r.kind, EditRouteKind.narrationOnly);
      expect(r.label, 'Edit entry');
      expect(r.title, 'Edit $kJv');
      expect(
        r.message,
        EntryWords.wholeVoucherBox(kJv, 2, EntryKind.journalVoucher),
      );
      expect(r.message, contains('Journal Voucher'));
    });
    test('a payment group names Pay a vendor', () {
      final s1 = row(
        's1',
        VoucherType.payment,
        'MF-VPV-1-1',
        dr: 'ap',
        cr: 'bank',
        payGroup: 'MF-VPV-1',
      );
      final s2 = row(
        's2',
        VoucherType.payment,
        'MF-VPV-1-2',
        dr: 'ap',
        cr: 'bank',
        payGroup: 'MF-VPV-1',
      );
      final r = editRouteOf(entryOf(s1, [s1, s2]));
      expect(r.kind, EditRouteKind.narrationOnly);
      expect(r.message, contains('Pay a vendor'));
    });
    test('one hand-posted line, rupees or riyals: the one-line editor', () {
      final pkr = row(
        'x',
        VoucherType.expense,
        'MF-VCH-1',
        dr: 'office',
        cr: 'cash',
      );
      final r = editRouteOf(entryOf(pkr, [pkr]));
      expect(
        (r.kind, r.label, r.title),
        (EditRouteKind.oneLine, 'Edit entry', 'Edit MF-VCH-1'),
      );
      final sar = row(
        'y',
        VoucherType.bill,
        'MF-VCH-2',
        dr: 'cos_hotels',
        cr: 'ap',
        amountPkr: 7315,
        currency: 'SAR',
        fxRate: 77,
        amountFx: 95,
      );
      expect(editRouteOf(entryOf(sar, [sar])).kind, EditRouteKind.oneLine);
    });
    test('a void pressed line: no Edit', () {
      final gone = row(
        'x',
        VoucherType.expense,
        'MF-VCH-1',
        dr: 'office',
        cr: 'cash',
        voided: true,
      );
      expect(editRouteOf(entryOf(gone, [gone])).kind, EditRouteKind.none);
    });
    test('a receipt whose document the loaded list does not hold still '
        'routes to the receipt editor (SCR-9): the press reads it', () {
      final r = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      final route = editRouteOf(entryOf(r, [r], [invoice(kInv)]));
      expect(
        (route.kind, route.label),
        (EditRouteKind.receiptEditor, 'Edit receipt'),
      );
      // The advance of an invoice has no receipt document: the invoice's.
      final adv = row(
        'adv',
        VoucherType.receipt,
        '$kInv-ADV',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 30000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      expect(
        editRouteOf(entryOf(adv, [adv], [invoice(kInv)])).kind,
        EditRouteKind.invoiceEditor,
      );
    });
    test('a receipt with a document: the receipt editor, riyal or rupee, '
        'from the exchange line too', () {
      final r = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        amountPkr: 40000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      final doc = receiptDoc(kRcp, kInv);
      final route = editRouteOf(entryOf(r, [r], [invoice(kInv), doc]));
      expect(
        (route.kind, route.label),
        (EditRouteKind.receiptEditor, 'Edit receipt'),
      );
      final riyal = row(
        'rcp_1002',
        VoucherType.receipt,
        'MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 75000,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
      );
      final fxd = row(
        'fxd_1002',
        VoucherType.journal,
        'FXD-MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'fx_gain',
        amountPkr: 1000,
        party: 'c2',
        invoiceId: 'inv-1002',
      );
      final docs = [
        invoice('MF-INV-261218-1002', id: 'inv-1002'),
        receiptDoc('MF-RCP-261218-1002-F1', 'MF-INV-261218-1002'),
      ];
      expect(
        editRouteOf(entryOf(riyal, [riyal, fxd], docs)).kind,
        EditRouteKind.receiptEditor,
      );
      expect(
        editRouteOf(entryOf(fxd, [riyal, fxd], docs)).kind,
        EditRouteKind.receiptEditor,
      );
    });
    test('an invoice line: the invoice editor, also outside the list once it '
        'is read; "Edit entry" until then', () {
      final sale = row(
        's',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales',
        amountPkr: 100000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      final inList = editRouteOf(entryOf(sale, [sale], [invoice(kInv)]));
      expect(
        (inList.kind, inList.label),
        (EditRouteKind.invoiceEditor, 'Edit invoice'),
      );
      final unread = editRouteOf(entryOf(sale, [sale]));
      expect(
        (unread.kind, unread.label),
        (EditRouteKind.invoiceEditor, 'Edit entry'),
      );
      final read = editRouteOf(
        withInvoice(entryOf(sale, [sale]), invoice(kInv)),
      );
      expect(read.label, 'Edit invoice');
      final gone = editRouteOf(withInvoice(entryOf(sale, [sale]), null));
      expect(
        gone.kind,
        EditRouteKind.oneLine,
        reason: 'no invoice exists any more',
      );
      final adv = row(
        'adv',
        VoucherType.receipt,
        '$kInv-ADV',
        dr: 'bank',
        cr: 'ar',
        amountPkr: 30000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      expect(
        editRouteOf(entryOf(adv, [adv], [invoice(kInv)])).kind,
        EditRouteKind.invoiceEditor,
      );
      final tax = row(
        't',
        VoucherType.journal,
        '$kInv-TAX',
        dr: 'sales',
        cr: 'taxes_payable',
        amountPkr: 5000,
        party: 'c',
        invoiceId: 'inv-2',
      );
      expect(
        editRouteOf(entryOf(tax, [sale, tax], [invoice(kInv)])).kind,
        EditRouteKind.invoiceEditor,
      );
    });
    test('a cost bill keeps the invoice editor (decision 5); a cost reversal '
        'points to the cost desk', () {
      final bill = row(
        'b',
        VoucherType.bill,
        '$kInv-COST-1',
        dr: 'cos_hotels',
        cr: 'ap',
        amountPkr: 60000,
        party: 'v',
      );
      final r = editRouteOf(entryOf(bill, [bill], [invoice(kInv)]));
      expect((r.kind, r.label), (EditRouteKind.invoiceEditor, 'Edit invoice'));
      final rev = row(
        'v',
        VoucherType.journal,
        '$kInv-COST-1-REV',
        dr: 'ap',
        cr: 'cos_hotels',
        amountPkr: 60000,
        party: 'v',
      );
      final desk = editRouteOf(entryOf(rev, [rev], [invoice(kInv)]));
      expect(desk.kind, EditRouteKind.costDesk);
      expect(desk.title, 'Change this cost on its invoice');
      expect(desk.message, EntryWords.costPointer('$kInv-COST-1-REV', kInv));
    });
    test('two invoices carry the number: refused with the Edit words', () {
      final sale = row(
        's',
        VoucherType.sale,
        kInv,
        dr: 'ar',
        cr: 'sales',
        amountPkr: 100000,
        party: 'c',
      );
      final r = editRouteOf(
        entryOf(sale, [sale], [invoice(kInv, id: 'a'), invoice(kInv, id: 'b')]),
      );
      expect(r.kind, EditRouteKind.refused);
      expect(r.title, '$kInv cannot be changed here');
      expect(r.message, EntryWords.twoInvoicesEdit(kInv));
    });
  });

  group('buildCorrection (D8, C4, P9)', () {
    final old = <String, dynamic>{
      'voucher': 'bill',
      'date': '2026-12-10T05:00:00.000Z',
      'debitAccountId': 'cos_hotels',
      'creditAccountId': 'ap',
      'amountPkr': 7315,
      'currency': 'SAR',
      'fxRate': 77,
      'amountFx': 95,
      'partyId': 'v1',
      'refNo': 'MF-VCH-261210-000031',
      'description': 'Hotel deposit',
      'approved': true,
      'voided': false,
      'reconciled': true,
      'createdBy': 'first@example.test',
      'createdAt': '2026-12-10T05:00:00.000Z',
      'attachmentData': 'data:application/pdf;base64,AAAA',
      'attachmentName': 'deposit.pdf',
      'invoiceAllocations': [
        {'invoiceNumber': 'MF-INV-X', 'amountPkr': 150000},
      ],
    };
    test('SAR 95 at 77 corrected to SAR 100: Rs 7,700, the rate kept, so '
        'fxAgrees holds', () {
      final copy = buildCorrection(
        old,
        oldId: 'old1',
        newRef: 'MF-VCH-261210-000031-C1',
        date: DateTime.utc(2026, 12, 11, 5),
        narration: 'Hotel deposit',
        amountPkr: 7700,
        amountFx: 100,
        approved: true,
        by: 'accounts@example.test',
      );
      expect(copy['amountPkr'], 7700);
      expect(copy['amountFx'], 100);
      expect(copy['fxRate'], 77);
      expect(copy['currency'], 'SAR');
      expect(copy['refNo'], 'MF-VCH-261210-000031-C1');
      expect(copy['date'], '2026-12-11T05:00:00.000Z');
      expect(
        copy['description'],
        'Correction of MF-VCH-261210-000031: Hotel deposit',
      );
      expect(copy['voided'], false);
      expect(copy['approved'], true);
      expect(copy['reconciled'], false, reason: 'the copy needs ticking again');
      expect(copy['createdBy'], 'accounts@example.test');
      expect(
        copy['attachmentData'],
        isNull,
        reason: 'the bytes go to blob/main',
      );
      expect(copy['attachmentName'], 'deposit.pdf');
      expect(
        copy['invoiceAllocations'],
        old['invoiceAllocations'],
        reason: 'C4: the allocations move to the copy',
      );
      expect(copy.containsKey('voidReason'), isFalse);
      expect(copy.containsKey('voidedBy'), isFalse);
      expect(copy.containsKey('payGroup'), isFalse);
      // The original is untouched.
      expect(old['refNo'], 'MF-VCH-261210-000031');
      expect(old['amountPkr'], 7315);
    });
    test('approved: approved line + approver true; pending line + approver '
        'false; approved line + non-approver false', () {
      Map<String, dynamic> copy(bool oldApproved, bool canApprove) =>
          buildCorrection(
            {...old, 'approved': oldApproved},
            oldId: 'old1',
            newRef: 'X-C1',
            date: DateTime.utc(2026, 12, 11),
            narration: 'n',
            amountPkr: 8000,
            amountFx: 100,
            approved: oldApproved && canApprove,
            by: 'a',
          );
      expect(copy(true, true)['approved'], true);
      expect(copy(false, true)['approved'], false);
      expect(copy(true, false)['approved'], false);
      // Held to the old line even when the caller passes true.
      expect(
        buildCorrection(
          {...old, 'approved': false},
          oldId: 'o',
          newRef: 'X-C1',
          date: DateTime.utc(2026, 12, 11),
          narration: 'n',
          amountPkr: 8000,
          amountFx: 100,
          approved: true,
          by: 'a',
        )['approved'],
        false,
      );
    });
    test('a rupee line: the typed rupees; a payment share\'s payGroup becomes '
        'the new reference; the void fields are dropped', () {
      final copy = buildCorrection(
        {
          'voucher': 'payment',
          'date': '2026-12-20T06:00:00.000Z',
          'debitAccountId': 'ap',
          'creditAccountId': 'bank',
          'amountPkr': 76000,
          'currency': 'PKR',
          'refNo': 'MF-VPV-261220-000005-1',
          'payGroup': 'MF-VPV-261220-000005',
          'billId': 'bill-a',
          'description': 'Payment share 1',
          'voided': true,
          'voidReason': 'x',
          'voidedBy': 'y',
          'voidedAt': 'z',
          'paidLoweredPkr': 0,
          'approved': true,
        },
        oldId: 'vp5-1',
        newRef: 'MF-VPV-261220-000005-1-C1',
        date: DateTime.utc(2026, 12, 20, 6),
        narration: 'Payment share 1',
        amountPkr: 75000.5,
        approved: true,
        by: 'a',
      );
      expect(copy['amountPkr'], 75000.5);
      expect(copy['payGroup'], 'MF-VPV-261220-000005-1-C1');
      expect(copy['billId'], 'bill-a');
      for (final k in [
        'voidReason',
        'voidedBy',
        'voidedAt',
        'paidLoweredPkr',
      ]) {
        expect(copy.containsKey(k), isFalse, reason: k);
      }
      expect(copy['voided'], false);
    });
  });

  group('the closed month, as the planners take it', () {
    test('closedThroughOf reads settings/books as the server writes it', () {
      expect(
        closedThroughOf({'closedUntilIso': '2026-12-31T19:00:00.000Z'}),
        '2026-12',
      );
      expect(
        closedThroughOf({'closedUntilIso': '2026-11-30T19:00:00.000Z'}),
        '2026-11',
      );
      expect(closedThroughOf({'closedUntilIso': ''}), '');
      expect(closedThroughOf(null), '');
      expect(closedThroughOf({'other': 1}), '');
    });
    test('closedMonthAmong names the first closed month, in words', () {
      final lines = jv();
      expect(closedMonthAmong(lines, ''), isNull);
      expect(closedMonthAmong(lines, '2026-11'), isNull);
      expect(closedMonthAmong(lines, '2026-12'), 'December 2026');
      expect(closedMonthAmong(lines, '2027-01'), 'December 2026');
      expect(inClosedMonth(DateTime.utc(2026, 12, 15), '2026-12'), isTrue);
      expect(inClosedMonth(DateTime.utc(2026, 12, 15), '2026-11'), isFalse);
      // Pakistan time: 23:00 UTC on 30 Nov is 1 Dec in Lahore.
      expect(inClosedMonth(DateTime.utc(2026, 11, 30, 23), '2026-11'), isFalse);
    });
  });
}
