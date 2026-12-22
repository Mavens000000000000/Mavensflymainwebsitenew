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
            num paid, num receipts, num applied, num live,
            {num? before}) =>
        advanceStep(
            paidPkr: paid,
            receiptsPkr: receipts,
            appliedPkr: applied,
            liveAdvancePkr: live,
            paidBeforePkr: before);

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
    test('an entry that agreed with Paid before the save follows Paid down, '
        'though money is applied', () {
      // Rs 30,000 of advance beside Rs 150,000 applied, never hit: Paid is
      // corrected by 10,000, or the advance taken out.
      expect(step(170000, 0, 150000, 30000, before: 180000),
          (advancePkr: 20000, keep: false));
      expect(step(150000, 0, 150000, 30000, before: 180000),
          (advancePkr: 0, keep: false));
      // The cheque of a receipt came back: it was voided, a save posted its
      // money as an advance, and now Paid is put right.
      expect(step(150000, 0, 150000, 100000, before: 250000),
          (advancePkr: 0, keep: false));
      // One that did not agree is the CEO's, whatever is typed.
      expect(step(250000, 100000, 150000, 150000, before: 250000),
          (advancePkr: 0, keep: true));
      expect(step(270000, 100000, 150000, 150000, before: 250000),
          (advancePkr: 20000, keep: true));
      expect(step(170000, 0, 150000, 180000, before: 180000),
          (advancePkr: 20000, keep: true));
    });
    test('an invoice put right by hand before there was Take off: its Paid '
        'does not count the applied money, and its entry stands', () {
      expect(step(100000, 100000, 150000, 0), (advancePkr: 0, keep: false));
      expect(step(130000, 100000, 150000, 30000),
          (advancePkr: 30000, keep: false));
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
            (
              accountId: 'bank',
              partyId: null,
              debit: true,
              amount: 50000,
              showCurrency: 'PKR',
              showRate: 0
            ),
            (
              accountId: 'ar_agents',
              partyId: 'gill',
              debit: false,
              amount: 50000,
              showCurrency: 'PKR',
              showRate: 0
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

    /// Paid after Rs 150,000 is taken off, [still] of other vouchers staying.
    num off(num paid, {num still = 0, num receipts = 0, num advance = 0}) =>
        paidAfterTakeOff(at(paid), 150000,
            stillAppliedPkr: still,
            own: (receiptsPkr: receipts, advancePkr: advance)).paidPkr;

    test('Take off goes by the same rule and always works', () {
      expect(
          paidAfterTakeOff(at(250000), 150000,
              stillAppliedPkr: 0, own: (receiptsPkr: 100000, advancePkr: 0)),
          (paidPkr: 100000, status: 'partial'));
      expect(off(150000), 0);
      expect(off(200000, still: 20000, advance: 30000), 50000);
      expect(off(290000, still: 40000, receipts: 100000), 140000);
      // Paid had been typed below the applied money: what stays applied is
      // what stays paid.
      expect(off(50000, still: 20000), 20000);
      expect(off(50000), 0);
    });

    test('Take off never goes below the receipts and what stays applied', () {
      // Typed down half-way: Rs 200,000 where the books hold 250,000.
      expect(off(200000, receipts: 100000), 100000);
      expect(off(200000, still: 40000, receipts: 100000), 140000);
      // And never makes Paid more than it was.
      expect(off(60000, receipts: 100000), 60000);
    });

    test('an invoice put right by hand stays as it is: its Paid does not '
        'count that money any more', () {
      expect(off(100000, receipts: 100000), 100000);
      expect(off(130000, receipts: 100000, advance: 30000), 130000,
          reason: 'a real advance is not lost either');
      expect(off(30000, advance: 30000), 30000);
      expect(off(0), 0);
      // One voucher of two was undone by hand, the other still counts.
      expect(off(170000, still: 40000, receipts: 100000, advance: 30000),
          170000);
      // Not one that was hit before: there the entry counts it twice.
      expect(off(250000, receipts: 100000, advance: 150000), 100000);
    });

    test('what Paid may be typed as while money is applied', () {
      final applied = appliedToInvoice(
          _inv, [_txn('r1', applied: [(invoiceNumber: _inv, amountPkr: 150000)])]);
      String? typed(num from, num to, {num receipts = 0, num advance = 0}) =>
          typedPaidError(at(from), to,
              applied: applied,
              own: (receiptsPkr: receipts, advancePkr: advance));
      expect(typed(250000, 150000, receipts: 100000), isNull);
      expect(typed(250000, 149999.99, receipts: 100000),
          startsWith('Paid cannot be less than Rs 150,000: '));
      expect(typed(250000, 280000, receipts: 100000), isNull,
          reason: 'an advance beside it');
      // Put right by hand on live: every other save goes through, and only
      // new money typed here is sent to Receive payment.
      expect(typed(100000, 100000, receipts: 100000), isNull);
      expect(
          typed(100000, 150000, receipts: 100000),
          'Paid on MF-INV-261219-0001 cannot be raised yet: it does not count '
          'the money applied with Excess Amount (Rs 150,000 from '
          'MF-VCH-261220-000077), so what is typed here would not reach the '
          'ledger. Take that money off first: open Invoices, press the row of '
          "MF-INV-261219-0001 (not Open), then the line 'Applied with Excess "
          "Amount', then Take off. Then record what was received with "
          'Receive payment.');
      expect(typed(100000, 90000, receipts: 100000),
          startsWith('Paid cannot be less than Rs 150,000: '));
      // A receipt that Paid does not count yet is put right by typing it.
      expect(typed(150000, 200000, receipts: 50000), isNull);
      expect(
          typedPaidError(at(100000), 50000,
              applied: const [], own: (receiptsPkr: 100000, advancePkr: 0)),
          isNull);
    });
  });

  group('what an invoice\'s own entries hold', () {
    test('its receipts and its live advance, and nothing of another number',
        () {
      const rcp = 'MF-RCP-261219-0001';
      final txns = [
        _txn('plain', ref: rcp, amountPkr: 1000),
        _txn('p1', ref: '$rcp-P50000', amountPkr: 200),
        _txn('p2', ref: '$rcp-P50000-2', amountPkr: 30.5),
        _txn('void', ref: '$rcp-P70000', amountPkr: 9, voided: true),
        _txn('adv', ref: '$_inv-ADV', amountPkr: 4000),
        _txn('old', ref: '$_inv-ADV', amountPkr: 7, voided: true),
        _txn('sale', ref: _inv, voucher: VoucherType.sale),
        _txn('refund', ref: '$_inv-REFUND', voucher: VoucherType.payment),
        _txn('other', ref: 'MF-RCP-261219-00010-P1'),
        _txn('account', applied: [(invoiceNumber: _inv, amountPkr: 150000)]),
      ];
      expect(ownMoneyOf(_inv, txns), (receiptsPkr: 1230.5, advancePkr: 4000));
      expect(ownMoneyOf('MF-INV-261219-0002', txns),
          (receiptsPkr: 0, advancePkr: 0));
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
          'keep showing money that was never received. To take it off: open '
          'Invoices, press the row of MF-INV-261219-0001 (not Open), then '
          "the line 'Applied with Excess Amount', then Take off.");
      expect(
          voidLockText(t, two),
          'MF-VCH-261220-000077 cannot be voided yet: Rs 100,000 is applied '
          'to MF-INV-261219-0001 and Rs 50,000 to MF-INV-261219-0002 with '
          'Excess Amount. Take it off those invoices first, then void it. '
          'Otherwise the invoices would keep showing money that was never '
          "received. To take it off: open Invoices, press the invoice's row "
          "(not Open), then the line 'Applied with Excess Amount', then Take "
          'off.');
      // Beside a button that opens the invoice, the way is left out.
      expect(
          voidLockText(t, one, beside: true),
          'MF-VCH-261220-000077 cannot be voided yet: Rs 150,000 of it is '
          'applied to invoice MF-INV-261219-0001 with Excess Amount. Take it '
          'off that invoice first, then void it. Otherwise the invoice would '
          'keep showing money that was never received.');
      // The refusal of a receipt on account says the way too.
      expect(
          voidLockText(t, one, delete: true),
          'MF-VCH-261220-000077 cannot be deleted yet: Rs 150,000 of it is '
          'applied to invoice MF-INV-261219-0001 with Excess Amount. Take it '
          'off that invoice first, then delete it. Otherwise the invoice '
          'would keep showing money that was never received. To take it off: '
          'open Invoices, press the row of MF-INV-261219-0001 (not Open), '
          "then the line 'Applied with Excess Amount', then Take off.");
      expect(voidLockText(_txn('x', ref: ''), one),
          startsWith('This voucher cannot be voided yet: '));
    });

    test('amount refused', () {
      expect(
          amountLockText(t, one),
          'The amount cannot change yet: Rs 150,000 of MF-VCH-261220-000077 '
          'is applied to invoice MF-INV-261219-0001 with Excess Amount. Take '
          'it off that invoice first: open Invoices, press the row of '
          "MF-INV-261219-0001 (not Open), then the line 'Applied with Excess "
          "Amount', then Take off. The date and narration "
          'can still be changed.');
      expect(
          amountLockText(t, two),
          'The amount cannot change yet: of MF-VCH-261220-000077, Rs 100,000 '
          'is applied to MF-INV-261219-0001 and Rs 50,000 to '
          'MF-INV-261219-0002 with Excess Amount. Take it off those invoices '
          "first: open Invoices, press the invoice's row (not Open), then the "
          "line 'Applied with Excess Amount', then Take off. The date and "
          'narration can still be changed.');
      // The line says what the money is.
      expect(
          amountLockText(
              _txn('cn', voucher: VoucherType.journal, ref: 'CN-1'), one),
          contains("then the line 'Credited with Excess Amount', then Take "
              'off'));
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
          "off, open Invoices, press the invoice's row (not Open), then the "
          "line 'Applied with Excess Amount', then Take off.");
      // The way that keeps what was typed comes first (screens minor 16).
      expect(
          paidChangedText(_inv, 250000, 100000),
          'Paid on MF-INV-261219-0001 changed while this invoice was open '
          '(Rs 250,000 when it was opened, Rs 100,000 now), for example by '
          'Excess Amount, Take off or a payment. Nothing was saved. If you '
          'did not change Paid, set it to Rs 100,000 and save; otherwise '
          'close the invoice and open it again.');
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
          'with Excess Amount. Take it off first: open Invoices, press the row '
          "of MF-INV-261219-0001 (not Open), then the line 'Applied with "
          "Excess Amount', then Take off. Then delete.");
      expect(
          accountLockText(_inv, appliedToInvoice(_inv, [t])),
          'MF-INV-261219-0001 cannot move to another account yet: Rs 150,000 '
          'from MF-VCH-261220-000077 is applied to it with Excess Amount, and '
          'stays on the account it has now. Nothing was saved. Take it off '
          'first: open Invoices, press the row of MF-INV-261219-0001 (not '
          "Open), then the line 'Applied with Excess Amount', then Take off. "
          'Then change the account.');
      expect(
          takeOffCancelledText(_inv),
          'MF-INV-261219-0001 is cancelled and its money was refunded when '
          'it was cancelled, so nothing can be taken off it.');
    });

    test('the books changed while something waited', () {
      expect(cancelledMeanwhileText(_inv),
          'MF-INV-261219-0001 was cancelled while this copy was open. Nothing '
          'was saved. Close this window.');
      expect(
          cancelPaidMovedText(_inv, 1800000, 300000),
          'Paid on MF-INV-261219-0001 is Rs 300,000 now, not Rs 1,800,000. '
          'Nothing was refunded and the invoice was not cancelled. Open the '
          'invoice and cancel it again: the refund is then the right one.');
      expect(
          discountPaidMovedText(_inv, 250000, 270000),
          'The discount was not given: Paid on MF-INV-261219-0001 was '
          'Rs 250,000 when it was asked for and is Rs 270,000 now. Open the '
          'invoice, enter the discount again and send it for approval.');
    });

    test('no arrow the console\'s fonts cannot draw', () {
      final applied = appliedToInvoice(_inv, [t]);
      for (final s in [
        voidLockText(t, one),
        amountLockText(t, two),
        paidFloorText(applied),
        paidUncountedText(_inv, applied),
        deleteLockText(_inv, applied),
        accountLockText(_inv, applied),
      ]) {
        expect(s.contains(String.fromCharCode(0x2192)), isFalse);
      }
    });
  });
}
