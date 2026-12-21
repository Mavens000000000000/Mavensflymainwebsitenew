// The rules behind Excess Amount, as arithmetic and words: what an
// invoice save may post as its advance, which vouchers are locked, what
// the window calls each kind of money, and the sentences every screen
// and the repository share. No database (that is
// excess_amount_resave_test.dart).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_journal.dart';

const _gill = Party(
    id: 'gill', name: 'Gill Travel', type: 'agent', code: 'AG-0001');
const _inv = 'MF-INV-261219-0001';
const _ref = 'MF-VCH-261220-000077';

typedef _Applied = List<({String invoiceNumber, num amountPkr})>;

FinTxn _txn(String id,
        {VoucherType voucher = VoucherType.receipt,
        num amountPkr = 150000,
        String ref = _ref,
        String debit = 'bank',
        String credit = 'ar_agents',
        String description = 'Gill Travel deposit',
        DateTime? date,
        bool voided = false,
        _Applied applied = const []}) =>
    FinTxn(
      id: id,
      voucher: voucher,
      date: date ?? DateTime(2026, 12, 20),
      debitAccountId: debit,
      creditAccountId: credit,
      amountPkr: amountPkr,
      partyId: 'gill',
      refNo: ref,
      description: description,
      voided: voided,
      invoiceAllocations: applied,
    );

InvoiceDoc _invoice(String number,
        {String status = 'partial',
        String kind = 'invoice',
        num paidPkr = 0}) =>
    InvoiceDoc(
        id: number,
        number: number,
        kind: kind,
        customerName: 'Gill Travel',
        phone: '',
        dept: 'umrah',
        status: status,
        paidPkr: paidPkr,
        items: const [InvoiceItem(title: 'Umrah package', unitPkr: 300000)]);

void main() {
  group('the advance an invoice save may post', () {
    ({num advancePkr, bool keep}) step(
            num paid, num receipts, num applied, num live) =>
        advanceStep(
            paidPkr: paid,
            receiptsPkr: receipts,
            appliedPkr: applied,
            liveAdvancePkr: live);

    test('applied money is not an advance: the audit\'s figures', () {
      expect(step(250000, 100000, 150000, 0), (advancePkr: 0, keep: false));
    });
    test('an invoice already hit keeps its entry', () {
      expect(step(250000, 100000, 150000, 150000), (advancePkr: 0, keep: true));
      // Hit, and holding a real advance of 30,000 as well.
      expect(step(180000, 0, 150000, 180000), (advancePkr: 30000, keep: true));
    });
    test('a real advance beside applied money stands, and can grow', () {
      expect(step(280000, 100000, 150000, 30000),
          (advancePkr: 30000, keep: false));
      expect(step(290000, 100000, 150000, 30000),
          (advancePkr: 40000, keep: false));
    });
    test('with nothing applied it is as it always was', () {
      expect(step(30000, 0, 0, 180000), (advancePkr: 30000, keep: false));
      expect(step(100000, 100000, 0, 40000), (advancePkr: 0, keep: false));
      expect(step(50000, 80000, 0, 0), (advancePkr: 0, keep: false),
          reason: 'never below zero');
    });
    test('the cases the server is held to as well '
        '(tool/rules/excessmoney.fixtures.json)', () {
      final shared = jsonDecode(File('tool/rules/excessmoney.fixtures.json')
          .readAsStringSync()) as Map<String, dynamic>;
      final number = shared['invoice'] as String;
      final cases = shared['cases'] as List;
      expect(cases, hasLength(greaterThan(8)));
      for (final c in cases.cast<Map<String, dynamic>>()) {
        final expected = c['expect'] as Map<String, dynamic>;
        final applied = appliedTotalPkr(appliedToInvoice(number, [
          for (final (i, v) in (c['vouchers'] as List).indexed)
            FinTxn.fromMap('v$i', v as Map<String, dynamic>),
        ]));
        final live = c['liveAdvancePkr'] as num;
        final got = advanceStep(
            paidPkr: c['paidPkr'] as num,
            receiptsPkr: (c['receipts'] as List)
                .fold<num>(0, (s, r) => s + (r['amountPkr'] as num)),
            appliedPkr: applied,
            liveAdvancePkr: live);
        expect(
            (applied: applied, advance: got.advancePkr, keep: got.keep),
            (
              applied: expected['appliedPkr'],
              advance: expected['advancePkr'],
              keep: (expected['doublePkr'] as num) > 0,
            ),
            reason: c['name'] as String);
        if (got.keep) {
          expect(live - got.advancePkr, expected['doublePkr'],
              reason: c['name'] as String);
        }
      }
    });
    test('it is worked out to the paisa', () {
      expect(step(100.30, 100.10, 0, 0).advancePkr, 0.2);
      expect(step(150000.5, 0, 150000.5, 0), (advancePkr: 0, keep: false));
    });
  });

  group('what Excess Amount offers, and what it calls it', () {
    test('a credit note is offered, as credited', () {
      final note = _txn('cn',
          voucher: VoucherType.journal,
          amountPkr: 20000,
          ref: 'MF-CN-261220-101530',
          debit: 'sales_umrah',
          credit: 'ar',
          description: 'AUTO · Credit note MF-CN-261220-101530 — Gill Travel: '
              'discount');
      final source = excessSources(_gill, [note]).single;
      expect(source.remainingPkr, 20000);
      expect(source.credited, isTrue);
      expect(source.verb, 'credited');
      expect(isOldCreditNote(note), isTrue);
      expect(excessLabel(note), 'Credit note');
      // A number typed by hand: the narration still says what it is.
      expect(
          isOldCreditNote(_txn('cn2',
              voucher: VoucherType.journal,
              ref: 'CN-14',
              description: 'AUTO · Credit note CN-14 — Gill Travel: refund')),
          isTrue);
    });

    test('a receipt is received', () {
      final source = excessSources(_gill, [_txn('r1')]).single;
      expect(source.credited, isFalse);
      expect(source.verb, 'received');
      expect(isOldCreditNote(source.txn), isFalse);
      expect(excessLabel(source.txn), 'Customer Receipt');
      // A receipt does not become a credit note by its number.
      expect(isOldCreditNote(_txn('x', ref: 'MF-CN-261220-101530')), isFalse);
    });

    test('the party line of a journal voucher is still offered, as credited',
        () {
      final lines = buildJournalTxns(
          lines: [
            (accountId: 'bank', partyId: null, debit: true, amount: 50000),
            (
              accountId: 'ar_agents',
              partyId: 'gill',
              debit: false,
              amount: 50000
            ),
          ],
          clearingId: 'jclear',
          date: DateTime(2026, 12, 20),
          narration: 'Deposit',
          refNo: 'JV-1',
          approved: true,
          createdBy: 'accounts@example.test');
      expect(lines, hasLength(2));
      final source = excessSources(_gill, lines).single;
      expect(source.remainingPkr, 50000);
      expect(source.verb, 'credited');
      expect(excessLabel(source.txn), 'Journal');
    });

    test('a write-off and a transfer are still offered, and nothing that was '
        'offered before is gone', () {
      final writeOff = _txn('bad',
          voucher: VoucherType.journal,
          amountPkr: 5000,
          ref: 'JV-2',
          debit: 'bad_debts',
          credit: 'ar',
          description: 'Written off');
      final transfer = _txn('tr',
          voucher: VoucherType.transfer,
          amountPkr: 7000,
          ref: 'TR-1',
          credit: 'ar');
      final sources = excessSources(_gill, [writeOff, transfer, _txn('r1')]);
      expect({for (final s in sources) s.txn.id: s.verb},
          {'bad': 'credited', 'tr': 'credited', 'r1': 'received'});
      expect(excessLabel(transfer), 'Transfer');
      expect(excessTotalPkr(_gill, [writeOff, transfer, _txn('r1')]), 162000);
    });
  });

  group('money applied to an invoice', () {
    test('counts a voided voucher, leaves other invoices out, adds two up',
        () {
      final txns = [
        _txn('old',
            date: DateTime(2026, 12, 18),
            voided: true,
            applied: [(invoiceNumber: _inv, amountPkr: 40000)]),
        _txn('new', date: DateTime(2026, 12, 21), applied: [
          (invoiceNumber: _inv, amountPkr: 100000),
          (invoiceNumber: 'MF-INV-261219-0002', amountPkr: 20000),
          (invoiceNumber: _inv, amountPkr: 10000.5),
        ]),
        _txn('none'),
        _txn('cn',
            voucher: VoucherType.journal,
            ref: 'MF-CN-261220-101530',
            applied: [(invoiceNumber: _inv, amountPkr: 20000)]),
      ];
      final applied = appliedToInvoice(_inv, txns);
      expect([
        for (final a in applied) (a.txn.id, a.amountPkr, a.credited),
      ], [
        ('new', 110000.5, false), // newest first, one line per voucher
        ('cn', 20000, true),
        ('old', 40000, false),
      ]);
      expect(appliedTotalPkr(applied), 170000.5);
      expect(appliedToInvoice('', txns), isEmpty);
    });

    test('locks a voucher only while an invoice still shows it as paid', () {
      final t = _txn('r1', applied: [(invoiceNumber: _inv, amountPkr: 150000)]);
      expect(openAllocations(t, [_invoice(_inv)]),
          [(invoiceNumber: _inv, amountPkr: 150000)]);
      expect(openAllocations(t, [_invoice(_inv, status: 'cancelled')]), isEmpty);
      expect(openAllocations(t, const []), isEmpty, reason: 'deleted');
      expect(openAllocations(t, [_invoice(_inv, kind: 'receipt')]), isEmpty);
      // Two invoices share an old number: one of them still stands.
      expect(
          openAllocations(
              t, [_invoice(_inv, status: 'cancelled'), _invoice(_inv)]),
          hasLength(1));
      expect(
          openAllocations(
              _txn('v',
                  voided: true,
                  applied: [(invoiceNumber: _inv, amountPkr: 150000)]),
              [_invoice(_inv)]),
          isEmpty);
      expect(openAllocations(_txn('r2'), [_invoice(_inv)]), isEmpty);
    });

    test('locks a whole entry by any of its lines', () {
      final lines = [
        _txn('a'),
        _txn('b', applied: [(invoiceNumber: _inv, amountPkr: 60000)]),
        _txn('c', applied: [
          (invoiceNumber: _inv, amountPkr: 40000),
          (invoiceNumber: 'MF-INV-261219-0002', amountPkr: 5000),
        ]),
        _txn('d',
            voided: true,
            applied: [(invoiceNumber: _inv, amountPkr: 1000)]),
      ];
      expect(
          openAllocationsOf(
              lines, [_invoice(_inv), _invoice('MF-INV-261219-0002')]),
          [
            (invoiceNumber: _inv, amountPkr: 100000),
            (invoiceNumber: 'MF-INV-261219-0002', amountPkr: 5000),
          ]);
      expect(openAllocationsOf([lines.first], [_invoice(_inv)]), isEmpty);
    });
  });

  group('Paid going down', () {
    InvoiceDoc at(num paid, {String status = 'partial'}) =>
        _invoice(_inv, paidPkr: paid, status: status); // total 300,000

    test('by the amount, with the status that goes with it', () {
      expect(paidAfterLowering(at(250000), 100000, appliedPkr: 150000),
          (paidPkr: 150000, status: 'partial'));
      expect(paidAfterLowering(at(300000, status: 'paid'), 50000, appliedPkr: 0),
          (paidPkr: 250000, status: 'partial'));
      expect(paidAfterLowering(at(100000), 100000, appliedPkr: 0),
          (paidPkr: 0, status: 'unpaid'));
      expect(paidAfterLowering(at(100000), 120000, appliedPkr: 0),
          (paidPkr: 0, status: 'unpaid'),
          reason: 'never below zero');
      expect(paidAfterLowering(at(100000.3), 0.1, appliedPkr: 0)?.paidPkr,
          100000.2,
          reason: 'to the paisa');
    });

    test('never below the money applied with Excess Amount', () {
      // Paid was typed down to 200,000 once: taking a receipt of 100,000
      // out as well would leave less than the 150,000 applied.
      expect(paidAfterLowering(at(200000), 100000, appliedPkr: 150000), isNull);
      expect(paidAfterLowering(at(250000), 100000, appliedPkr: 150000.01),
          isNull);
    });

    test('a cancelled invoice stays cancelled', () {
      expect(
          paidAfterLowering(at(100000, status: 'cancelled'), 40000,
              appliedPkr: 0),
          (paidPkr: 60000, status: 'cancelled'));
    });

    test('Take off goes by the same rule and always works', () {
      expect(paidAfterTakeOff(at(250000), 150000, stillAppliedPkr: 0),
          (paidPkr: 100000, status: 'partial'));
      // Paid had been typed below the applied money: what stays applied is
      // what stays paid.
      expect(paidAfterTakeOff(at(50000), 150000, stillAppliedPkr: 20000),
          (paidPkr: 20000, status: 'partial'));
      expect(paidAfterTakeOff(at(50000), 150000, stillAppliedPkr: 0),
          (paidPkr: 0, status: 'unpaid'));
    });
  });

  group('the words', () {
    final t = _txn('r1', applied: [(invoiceNumber: _inv, amountPkr: 150000)]);
    final one = [(invoiceNumber: _inv, amountPkr: 150000)];
    const two = [
      (invoiceNumber: 'MF-INV-261219-0001', amountPkr: 100000),
      (invoiceNumber: 'MF-INV-261219-0002', amountPkr: 50000),
    ];

    test('void refused', () {
      expect(
          voidLockText(t, one),
          'MF-VCH-261220-000077 cannot be voided yet: Rs 150,000 of it is '
          'applied to invoice MF-INV-261219-0001 with Excess Amount. Take it '
          'off that invoice first, then void it. Otherwise the invoice would '
          'keep showing money that was never received.');
      expect(
          voidLockText(t, two),
          'MF-VCH-261220-000077 cannot be voided yet: Rs 100,000 is applied '
          'to MF-INV-261219-0001 and Rs 50,000 to MF-INV-261219-0002 with '
          'Excess Amount. Take it off those invoices first, then void it. '
          'Otherwise the invoices would keep showing money that was never '
          'received.');
      expect(voidLockText(_txn('x', ref: ''), one),
          startsWith('This voucher cannot be voided yet: '));
    });

    test('amount refused', () {
      expect(
          amountLockText(t, one),
          'The amount cannot change yet: Rs 150,000 of MF-VCH-261220-000077 '
          'is applied to invoice MF-INV-261219-0001 with Excess Amount. Take '
          'it off that invoice first (Invoices › MF-INV-261219-0001 › Excess '
          'Amount › Take off). The date and narration can still be changed.');
      expect(
          amountLockText(t, two),
          'The amount cannot change yet: of MF-VCH-261220-000077, Rs 100,000 '
          'is applied to MF-INV-261219-0001 and Rs 50,000 to '
          'MF-INV-261219-0002 with Excess Amount. Take it off those invoices '
          'first (Invoices › each invoice › Excess Amount › Take off). The '
          'date and narration can still be changed.');
    });

    test('the invoices could not be read', () {
      expect(
          allocationsUnreadText(t),
          'Not changed: MF-VCH-261220-000077 carries money applied with '
          'Excess Amount, and the invoices it names could not be checked '
          'just now. Try again in a minute.');
    });

    test('Paid below the applied money, and Paid changed meanwhile', () {
      expect(
          paidFloorText(appliedToInvoice(_inv, [t])),
          'Paid cannot be less than Rs 150,000: that money was applied to '
          'this invoice with Excess Amount (MF-VCH-261220-000077). To take it '
          'off, use Excess Amount › Take off.');
      expect(
          paidChangedText(_inv, 250000, 100000),
          'Paid on MF-INV-261219-0001 changed while this invoice was open '
          '(Rs 250,000 when it was opened, Rs 100,000 now), for example by '
          'Excess Amount, Take off or a payment. Nothing was saved. Close the '
          'invoice and open it again.');
    });

    test('delete and take off refused', () {
      expect(
          deleteLockText(_inv, appliedToInvoice(_inv, [
            t,
            _txn('cn', ref: 'CN-1', applied: [
              (invoiceNumber: _inv, amountPkr: 20000),
            ]),
          ])),
          'MF-INV-261219-0001 cannot be deleted yet: Rs 150,000 from '
          'MF-VCH-261220-000077 and Rs 20,000 from CN-1 are applied to it '
          'with Excess Amount. Take it off first (Excess Amount › Take off), '
          'then delete.');
      expect(
          takeOffCancelledText(_inv),
          'MF-INV-261219-0001 is cancelled and its money was refunded when '
          'it was cancelled, so nothing can be taken off it.');
    });

    test('no arrow the console\'s fonts cannot draw', () {
      for (final s in [
        voidLockText(t, one),
        amountLockText(t, two),
        paidFloorText(appliedToInvoice(_inv, [t])),
      ]) {
        expect(s.contains(String.fromCharCode(0x2192)), isFalse);
      }
    });
  });
}
