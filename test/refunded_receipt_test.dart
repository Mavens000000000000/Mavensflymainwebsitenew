// Money that was paid back stays in the books, and a receipt number is never
// given out again (release 24 repairs: screens major 1, papers minors 11 and
// 14, money finding 19).
//
// Deleting the receipt of a cancelled and refunded invoice is refused: the
// refund would stand alone, the bank short by the receipt and the account
// owing money that was received and paid back. Correcting its amount or its
// money account is refused for the same reason, also for money on account
// whose share of a cancelled invoice was paid back. And the number of a
// deleted receipt stays on the invoice, so the next payment takes "-2".
//
// Void takes a whole payment (Release 3), whichever part of it is pressed: it
// is refused for the same money, also once the CEO deleted the cancelled
// invoice, by the plan and by the write behind it.
//
// The real AdminRepo on the in-memory Firestore.
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseFirestore;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mavensfly/data/finance_providers.dart' show partyBalance;
import 'package:mavensfly/data/invoice_money_move.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/ledger_entry_writer.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'support/gill_ledger.dart';
import 'support/one_payment.dart';

final _day = DateTime(2026, 12, 20);

const _ceo = StaffMember(
  email: 'ceo@example.test',
  name: 'The owner',
  department: Department.superAdmin,
);
final _boss = AdminRepo(_ceo);

const _noor = Party(
  id: 'AG2',
  name: 'Noor Tours',
  type: 'agent',
  code: 'AG-0002',
  phone: '0300-8888888',
);

Future<String> _invoice({String number = kInv, num total = 300000}) async {
  store.docs['parties/AG2'] = {..._noor.toMap()};
  return (await repo.saveInvoice(
    InvoiceDoc(
      number: number,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      agencyName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: total)],
      createdAt: DateTime.utc(2026, 12, 19, 5),
    ),
  )).id;
}

Future<InvoiceDoc> _receive(
  String id,
  num amountPkr, {
  String method = 'Bank Transfer',
  String ref = '',
}) => repo.recordInvoicePayment(
  inv(id),
  amountPkr: amountPkr,
  method: method,
  paidAt: _day,
  reference: ref,
  accountId: method == 'Cash' ? 'cash' : 'bank',
);

Future<void> _cancel(String id) async {
  final d = inv(id);
  await repo.cancelInvoiceDoc(d, refund: d.paidPkr > 0, refundPkr: d.paidPkr);
}

Future<void> _correct(
  String number, {
  required num amountPkr,
  String method = 'Bank Transfer',
  String reference = '',
}) => repo.editReceipt(
  inv(number),
  amountPkr: amountPkr,
  method: method,
  paidAt: _day,
  reference: reference,
);

/// What [party] owes, by the receivable side of its live entries.
num _owes(String party) => txns()
    .where((t) => !t.voided && t.partyId == party)
    .fold<num>(
      0,
      (a, t) =>
          a +
          (t.debitAccountId.startsWith('ar') ? t.amountPkr : 0) -
          (t.creditAccountId.startsWith('ar') ? t.amountPkr : 0),
    );

String _today() => DateFormat('d MMM yyyy').format(DateTime.now());

Future<String> _said(Future<Object?> Function() step) async {
  try {
    await step();
    return 'ok';
  } on StateError catch (e) {
    return e.message;
  }
}

void main() {
  setUpAll(installLedger);
  setUp(seed);

  group('A receipt whose money was paid back', () {
    test('deleting it is refused, and the books stay as they are', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000)).number;
      await _cancel(id);
      expect((bank(), _owes('AG1')), (0, 0));
      final before = Map.of(store.docs);
      await expectLater(
        _boss.deleteInvoiceDoc(inv(r)),
        refusal(
          'Not deleted: $kInv was cancelled and this Rs 100,000 was paid '
          'back on ${_today()} (entry $kInv-REFUND). Money that was paid back '
          'stays in the books.',
        ),
      );
      expect(store.docs, before);
      expect(
        (bank(), _owes('AG1')),
        (0, 0),
        reason: 'the bank used to go to -100,000 and Gill to owe 100,000',
      );
    });

    test('correcting its amount or moving its money is refused; the day and '
        'the reference can still be corrected', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000, ref: 'HBL-1')).number;
      await _cancel(id);
      await expectLater(
        _correct(r, amountPkr: 90000, reference: 'HBL-1'),
        refusal(
          'Not corrected: $kInv was cancelled and this Rs 100,000 was paid '
          'back on ${_today()} (entry $kInv-REFUND). Money that was paid back '
          'stays in the books.',
        ),
      );
      await expectLater(
        _correct(r, amountPkr: 100000, method: 'Cash', reference: 'HBL-1'),
        refusal('Not corrected: $kInv was cancelled'),
      );
      await expectLater(
        repo.checkApproved('receipt', inv(r), amountPkr: 90000, paidAt: _day),
        refusal('Not corrected: $kInv was cancelled'),
      );
      expect((bank(), statement()), (0, 0));
      // Online / IBFT is a bank method too: the money does not move, so the
      // reference may change.
      await _correct(
        r,
        amountPkr: 100000,
        method: 'Online / IBFT',
        reference: 'HBL-2',
      );
      expect(referenceInNotes(inv(r).notes), 'HBL-2');
      expect((bank(), statement()), (0, 0));
    });

    test('money on account applied to an invoice that was then cancelled: '
        'the share paid back cannot be changed or deleted', () async {
      // Invoice 1 of Gill, Rs 40,000 received, goes to Noor and the money
      // stays with Gill; it is applied to invoice 2, which is cancelled.
      final one = await _invoice(total: 100000);
      final left = (await _receive(one, 40000)).number;
      final was = inv(one);
      final to = edited(was, {
        'agentId': 'AG2',
        'customerName': 'Noor Tours',
        'agencyName': 'Noor Tours',
        'phone': '0300-8888888',
      });
      final money = (await repo.moneyOnMovedInvoice(was, to))!;
      await repo.saveInvoiceWithMoney(
        money.invoiceAfter(to, InvoiceMoneyAnswer.leave),
        money: money,
        answer: InvoiceMoneyAnswer.leave,
      );
      final two = await _invoice(number: 'MF-INV-261219-0002', total: 90000);
      await repo.allocateExcessAmount(
        txn: live(left).single,
        invoice: inv(two),
        amountPkr: 40000,
      );
      await _cancel(two);
      expect((bank(), _owes('AG1'), _owes('AG2')), (0, 0, 100000));
      final why =
          'MF-INV-261219-0002 was cancelled and Rs 40,000 of this receipt '
          'was paid back on ${_today()} (entry MF-INV-261219-0002-REFUND). '
          'Money that was paid back stays in the books.';
      await expectLater(
        _correct(left, amountPkr: 30000),
        refusal('Not corrected: $why'),
      );
      await expectLater(
        _boss.deleteInvoiceDoc(inv(left)),
        refusal('Not deleted: $why'),
      );
      // Nor voided in Vouchers: the bank would be short of money that did
      // come in, and Gill would owe what he paid.
      final entry = live(left).single;
      await expectLater(
        repo.saveDoc('finTxns', entry.id, {'voided': true}),
        refusal('Not voided: $why'),
      );
      expect(live(left), hasLength(1));
      expect((bank(), _owes('AG1')), (0, 0));
    });

    test('the same when the cancelled invoice was deleted afterwards: the '
        'refund stands under its number, so the share paid back still cannot '
        'be changed or deleted', () async {
      final one = await _invoice(total: 100000);
      final left = (await _receive(one, 40000)).number;
      final was = inv(one);
      final to = edited(was, {
        'agentId': 'AG2',
        'customerName': 'Noor Tours',
        'agencyName': 'Noor Tours',
        'phone': '0300-8888888',
      });
      final money = (await repo.moneyOnMovedInvoice(was, to))!;
      await repo.saveInvoiceWithMoney(
        money.invoiceAfter(to, InvoiceMoneyAnswer.leave),
        money: money,
        answer: InvoiceMoneyAnswer.leave,
      );
      final two = await _invoice(number: 'MF-INV-261219-0002', total: 90000);
      await repo.allocateExcessAmount(
        txn: live(left).single,
        invoice: inv(two),
        amountPkr: 40000,
      );
      await _cancel(two);
      await _boss.deleteInvoiceDoc(inv(two));
      expect(store.docs.containsKey('invoices/$two'), isFalse);
      expect(live('MF-INV-261219-0002-REFUND'), hasLength(1));
      expect((bank(), _owes('AG1'), _owes('AG2')), (0, 0, 100000));
      final why =
          'MF-INV-261219-0002 was cancelled and Rs 40,000 of this receipt '
          'was paid back on ${_today()} (entry MF-INV-261219-0002-REFUND). '
          'Money that was paid back stays in the books.';
      await expectLater(
        _correct(left, amountPkr: 30000),
        refusal('Not corrected: $why'),
      );
      await expectLater(
        _correct(left, amountPkr: 50000),
        refusal('Not corrected: $why'),
      );
      await expectLater(
        _boss.deleteInvoiceDoc(inv(left)),
        refusal('Not deleted: $why'),
      );
      // Only the reference changes: that is allowed.
      await _correct(left, amountPkr: 40000, reference: 'HBL-7');
      expect(inv(left).notes, contains('Ref: HBL-7'));
      expect((bank(), _owes('AG1')), (0, 0));
    });

    test('cancelled in the very moment the CEO deletes the receipt: never '
        'the refund alone in the books', () async {
      for (var k = 1; k < 40; k++) {
        // Fresh books for every turn: the refund of one turn would otherwise
        // stand in the next, under the same number.
        seed();
        final id = await _invoice();
        final r = (await _receive(id, 100000)).number;
        final paper = inv(r);
        var reads = 0;
        Future<String>? cancel;
        store.onRead = (_) {
          if (cancel == null && ++reads == k) cancel = _said(() => _cancel(id));
        };
        final deleted = await _said(() => _boss.deleteInvoiceDoc(paper));
        store.onRead = null;
        if (cancel == null) break;
        final cancelled = await cancel!;
        final why = 'at read $k: delete "$deleted", cancel "$cancelled"';
        // Either the deletion was refused and the refund stands with its
        // receipt, or it won and the cancellation found Paid changed: it was
        // refused, or it paid nothing back. The bank never holds money
        // that was paid back, and the account never owes for it.
        final refund = live('$kInv-REFUND');
        if (deleted == 'ok') {
          expect(refund, isEmpty, reason: why);
          expect(bank(), 0, reason: why);
          expect(_owes('AG1'), anyOf(0, 300000), reason: why);
        } else {
          expect(
            deleted,
            startsWith('Not deleted: $kInv was cancelled'),
            reason: why,
          );
          expect(refund, hasLength(1), reason: why);
          expect(store.docs.containsKey('invoices/$r'), isTrue, reason: why);
          expect((bank(), _owes('AG1')), (0, 0), reason: why);
        }
      }
    });

    test('the question says that the refund stays, and what the account '
        'then shows', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000)).number;
      await _cancel(id);
      expect(
        receiptDeleteWords(inv(r), invoice: inv(id)),
        'This is permanent. The receipt and its entry in the ledger are '
        'removed together. $kInv was cancelled and the Rs 100,000 it received '
        'was paid back; that refund stays in the books, so the account of '
        'Gill Travel would then show Rs 100,000 owed for money that was '
        'received and paid back.',
      );
      expect(
        receiptDeleteWords(inv(r)),
        'This is permanent. The receipt and its entry in the ledger are '
        'removed together, and its amount comes off what $kInv shows as paid.',
      );
    });

    test('a cancelled invoice without a refund: its receipt can go, and '
        'its number is kept', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000)).number;
      await _cancel(id);
      voucher(live('$kInv-REFUND').single.id)['voided'] = true;
      await _boss.deleteInvoiceDoc(inv(r));
      expect(store.docs.containsKey('invoices/$r'), isFalse);
      expect(inv(id).deletedReceiptNumbers, [r]);
    });
  });

  group('Void of a payment of which some was paid back', () {
    const onD = 'MF-INV-261221-0002';
    const onE = 'MF-INV-261221-0003';

    /// What Void does to the entry of [ref], as every door plans it: with the
    /// papers read from the database, and [ledger] what the screen holds.
    Future<EntryPlan> plan(String ref, {List<FinTxn>? ledger}) async {
      final all = ledger ?? txns();
      final read = await resolveEntryDocs(
        ledgerEntryOf(live(ref).single, all, const []),
        FirestoreEntryInvoiceReader(FirebaseFirestore.instance),
      );
      return planVoid(
        read.entry,
        invoices: (await repo.invoicesNamedBy(read.entry.live))!,
        all: all,
        shares: read.shares,
      );
    }

    Future<void> paidBack(String number) => repo.cancelInvoiceDoc(
      noorInvoice(number),
      refund: true,
      refundPkr: noorInvoice(number).paidPkr,
    );

    // The payment, the part that Void is pressed on, the invoice that was
    // cancelled, and how much of the payment it paid back.
    final stories =
        <String, ({Future<void> Function() pay, String on, String of, num pkr})>{
          'on account, and put on the invoice with Excess Amount': (
            pay: () => payExample(on: const {}, onAccount: 40000),
            on: kNoorPaid,
            of: onE,
            pkr: 40000,
          ),
          'its part on account put on the invoice, Void on another part': (
            pay: () => payExample(on: const {onD: 60000}, onAccount: 40000),
            on: 'MF-RCP-261221-0002-P60000',
            of: onE,
            pkr: 40000,
          ),
          'shared over three invoices, Void on the part of another': (
            pay: () => payExample(
              on: const {kNoorA: 15250, kNoorB: 110880, kNoorC: 73870},
            ),
            on: 'MF-RCP-261221-0001-P73870',
            of: kNoorA,
            pkr: 15250,
          ),
        };

    for (final MapEntry(key: name, value: s) in stories.entries) {
      for (final deleted in [false, true]) {
        test('$name: refused in words, and the books stay as they are'
            '${deleted ? ', also when the invoice was deleted since' : ''}', () async {
          await seedExample();
          await raiseNoor(onD, 60000);
          await raiseNoor(onE, 90000);
          await s.pay();
          if (s.of == onE) {
            await repo.allocateExcessAmount(
              txn: live(kNoorPaid).single,
              invoice: noorInvoice(onE),
              amountPkr: s.pkr,
            );
          }
          await paidBack(s.of);
          if (deleted) await _boss.deleteInvoiceDoc(noorInvoice(s.of));
          expect(store.docs.containsKey('invoices/${noorIds[s.of]}'), !deleted);
          final before = {...store.docs};
          final held = (bank(), partyBalance(alNoor, txns()));
          final why =
              'Not voided: ${s.of} was cancelled and this '
              'Rs ${NumberFormat('#,##0').format(s.pkr)} was paid back on '
              '${_today()} (entry ${s.of}-REFUND). Money that was paid back '
              'stays in the books.';

          final said = await plan(s.on);
          expect(said, isA<EntryRefused>(), reason: 'the bank would be short');
          said as EntryRefused;
          expect((said.why, said.message), (EntryRefusal.refundStands, why));

          // A screen that never saw the refund asks its question, and the
          // write refuses.
          final go = await plan(
            s.on,
            ledger: [
              for (final t in txns())
                if (!t.refNo.endsWith('-REFUND')) t,
            ],
          );
          expect(go, isA<EntryGo>());
          go as EntryGo;
          await expectLater(
            FirestoreLedgerEntryWriter(
              FirebaseFirestore.instance,
              byEmail: 'accounts@example.test',
            ).setVoided(
              go.lines,
              voided: true,
              receipts: go.receipts,
              logAs: go.activity,
            ),
            refusal(why),
          );
          expect(store.docs, before);
          expect((bank(), partyBalance(alNoor, txns())), held);
        });
      }
    }
  });

  group('Receipt numbers never repeat', () {
    test('the number of a deleted receipt is kept on the invoice, and the '
        'next payment takes -2', () async {
      final id = await _invoice();
      final first = (await _receive(id, 40000, ref: 'HBL-1')).number;
      expect(first, '$kRcp-P40000');
      await _boss.deleteInvoiceDoc(inv(first));
      expect(inv(id).deletedReceiptNumbers, [first]);
      expect((inv(id).paidPkr, bank()), (0, 0));
      final next = (await _receive(id, 40000, method: 'Cash')).number;
      expect(next, '$kRcp-P40000-2', reason: 'it used to be given again');
      expect((inv(id).paidPkr, statement()), (40000, 260000));
      // Deleted too, the third one takes -3.
      await _boss.deleteInvoiceDoc(inv(next));
      expect(inv(id).deletedReceiptNumbers, [first, next]);
      final third = (await _receive(id, 40000)).number;
      expect(third, '$kRcp-P40000-3');
    });

    test('the list survives a save of the invoice', () async {
      final id = await _invoice();
      final first = (await _receive(id, 40000)).number;
      await _boss.deleteInvoiceDoc(inv(first));
      await resave(id);
      expect(inv(id).deletedReceiptNumbers, [first]);
      expect((await _receive(id, 40000)).number, '$kRcp-P40000-2');
    });

    test(
      'the settling receipt deleted: Mark paid takes the next number',
      () async {
        final id = await _invoice();
        final plain = (await repo.markInvoicePaid(inv(id), 'Cash')).number;
        expect(plain, kRcp);
        await _boss.deleteInvoiceDoc(inv(plain));
        expect((inv(id).paidPkr, inv(id).status), (0, 'unpaid'));
        final again = (await repo.markInvoicePaid(inv(id), 'Cash')).number;
        expect(again, '$kRcp-P300000');
        expect((inv(id).paidPkr, statement()), (300000, 0));
      },
    );
  });
}
