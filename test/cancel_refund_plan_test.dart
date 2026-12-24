// Cancelling pays back what the ledger holds, where it holds it (release 24
// repairs: papers majors 1 and 3, minors 6 and 9; money finding 1).
//
// The refund used to be Paid, out of the account the invoice's last payment
// method named, to the account the invoice was opened on. Now every account
// and every money account gets back exactly what the invoice's receipt
// entries hold there; a copy whose invoice went to another account meanwhile
// is refused; and an approval refused in words is not called applied, one
// refused by the database is kept.
//
// The real AdminRepo on the in-memory Firestore.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_cancel.dart';
import 'package:mavensfly/data/invoice_money_move.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/safeguards.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

const _noor = Party(
  id: 'AG2',
  name: 'Noor Tours',
  type: 'agent',
  code: 'AG-0002',
  phone: '0300-8888888',
);

final _day = DateTime(2026, 12, 20);

Future<String> _invoice({num total = 300000}) async {
  seed();
  store.docs['parties/AG2'] = {..._noor.toMap()};
  store.docs['finAccounts/meezan'] = {
    'id': 'meezan',
    'name': 'Meezan Bank',
    'type': 'asset',
    'isCash': true,
    'group': '',
    'openingPkr': 0,
    'order': 1,
    'enabled': true,
  };
  return (await repo.saveInvoice(
    InvoiceDoc(
      number: kInv,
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
  String? into,
  String ref = '',
}) => repo.recordInvoicePayment(
  inv(id),
  amountPkr: amountPkr,
  method: method,
  paidAt: _day,
  reference: ref,
  accountId: into ?? (method == 'Cash' ? 'cash' : 'bank'),
);

/// Debits less credits of one money account, counted by hand.
num _inAccount(String id) => txns()
    .where((t) => !t.voided)
    .fold<num>(
      0,
      (a, t) =>
          a +
          (t.debitAccountId == id ? t.amountPkr : 0) -
          (t.creditAccountId == id ? t.amountPkr : 0),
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

/// The invoice goes to Noor Tours, as the editor saves it after the money
/// question was answered [how].
Future<void> _moveToNoor(String id, InvoiceMoneyAnswer how) async {
  final was = inv(id);
  final to = edited(was, {
    'agentId': 'AG2',
    'customerName': 'Noor Tours',
    'agencyName': 'Noor Tours',
    'phone': '0300-8888888',
  });
  final money = (await repo.moneyOnMovedInvoice(was, to))!;
  await repo.saveInvoiceWithMoney(
    money.invoiceAfter(to, how),
    money: money,
    answer: how,
  );
}

/// A refund the window asks for: all of Paid.
Future<CancelResult> _cancel(InvoiceDoc d) =>
    repo.cancelInvoiceDoc(d, refund: d.paidPkr > 0, refundPkr: d.paidPkr);

FinTxn _entry(String number) => live(number).single;

void main() {
  setUpAll(installLedger);
  setUp(() => store.clear());

  group('The refund plan', () {
    const inv1 = InvoiceDoc(
      id: 'inv1',
      number: kInv,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: [],
      paidPkr: 100000,
    );
    FinTxn receipt(
      String ref,
      num amount, {
      String into = 'bank',
      String party = 'AG1',
      String invoiceId = 'inv1',
      String words = 'AUTO · Payment',
      bool voided = false,
      String offInvoice = '',
    }) => FinTxn(
      id: ref,
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: into,
      creditAccountId: 'ar_agents',
      amountPkr: amount,
      partyId: party,
      invoiceId: invoiceId,
      refNo: ref,
      description: words,
      createdBy: 'accounts@example.test',
      voided: voided,
      offInvoice: offInvoice,
    );

    test('one share per account and money account, the invoice\'s own '
        'account first', () {
      final plan = refundPlan(
        [
          receipt('$kRcp-P40000', 40000, into: 'cash'),
          receipt('$kRcp-P100000', 60000),
          receipt('$kRcp-P100000-2', 7000, party: 'AG2'),
        ],
        inv1,
        partyName: (id) => id == 'AG2' ? 'Noor Tours' : 'Gill Travel',
        accountName: (id) => id == 'cash' ? 'Cash in Hand' : 'Bank Account',
      );
      expect(
        [for (final s in plan) (s.partyName, s.accountName, s.amountPkr)],
        [
          ('Gill Travel', 'Bank Account', 60000),
          ('Gill Travel', 'Cash in Hand', 40000),
          ('Noor Tours', 'Bank Account', 7000),
        ],
      );
      expect(refundTotalPkr(plan), 107000);
      expect(refundNumber(kInv, 0), '$kInv-REFUND');
      expect(refundNumber(kInv, 1), '$kInv-REFUND-2');
    });

    test('voided entries, typed entries, money on account and another '
        'invoice\'s receipts hold nothing', () {
      expect(
        refundPlan([
          receipt('$kRcp-P40000', 40000, voided: true),
          receipt(
            '$kRcp-P40000',
            5000,
            words: 'Typed in by hand',
            invoiceId: '',
          ),
          receipt('$kRcp-P60000', 60000, offInvoice: kInv),
          receipt('$kRcp-P70000', 70000, invoiceId: 'inv2'),
          receipt('MF-RCP-261219-00010-P1000', 1000, invoiceId: ''),
          receipt('MF-RCP-261219-0001-A-P1000', 1000, invoiceId: ''),
        ], inv1),
        isEmpty,
      );
      // The server's receipt carries the invoice and no mark.
      expect(
        refundPlan([
          receipt('$kRcp-F1', 30000, words: 'Payment via Bank Transfer'),
        ], inv1).single.amountPkr,
        30000,
      );
    });

    test(
      'applied money goes back from its voucher as far as Paid counts it',
      () {
        final deposit = FinTxn(
          id: 'onacc1',
          voucher: VoucherType.receipt,
          date: DateTime(2026, 12, 18),
          debitAccountId: 'cash',
          creditAccountId: 'ar_agents',
          amountPkr: 150000,
          partyId: 'AG1',
          refNo: kOnAccount,
          description: 'Gill Travel deposit',
          createdBy: 'accounts@example.test',
          invoiceAllocations: const [(invoiceNumber: kInv, amountPkr: 60000)],
        );
        final own = receipt('$kRcp-P40000', 40000);
        // Paid 100,000 = the receipt and the applied Rs 60,000.
        expect(
          [
            for (final s in refundPlan([own, deposit], inv1))
              (s.accountId, s.amountPkr),
          ],
          [('bank', 40000), ('cash', 60000)],
        );
        // Paid typed down to the receipt alone: the applied money is not
        // counted, and not paid back.
        final typedDown = InvoiceDoc.fromMap('inv1', {
          ...inv1.toMap(),
          'paidPkr': 40000,
        });
        expect(
          [
            for (final s in refundPlan([own, deposit], typedDown))
              (s.accountId, s.amountPkr),
          ],
          [('bank', 40000)],
        );
        // Paid typed by Sales and never posted: nothing.
        expect(refundPlan(const [], inv1), isEmpty);
      },
    );

    test('the words', () {
      final plan = refundPlan([receipt('$kRcp-P60000', 60000)], inv1);
      expect(
        refundNote(kInv, 100000, plan),
        'Rs 60,000 was paid back, not Rs 100,000: the other Rs 40,000 that '
        '$kInv showed as paid is not in the ledger (never posted, or '
        'voided). Paid back: Rs 60,000 to Gill Travel (bank).',
      );
      expect(
        refundNote(kInv, 50000, const []),
        'No refund was posted: the ledger holds no money received on $kInv, '
        'so there is nothing to pay back. The Rs 50,000 it showed as paid '
        'was never posted, or its receipt was voided.',
      );
      expect(refundNote(kInv, 60000, plan), '');
      expect(
        cancelMovedText(
          InvoiceDoc.fromMap('inv1', {
            ...inv1.toMap(),
            'agentId': 'AG2',
            'customerName': 'Noor Tours',
          }),
        ),
        '$kInv is on Noor Tours now: it was changed after you opened it. '
        'Nothing was changed. Open the invoice again and cancel it from '
        'there.',
      );
    });
  });

  group('Cancelling with a refund', () {
    test('cash first, bank second: each account gets its own back', () async {
      final id = await _invoice();
      await _receive(id, 40000, method: 'Cash');
      await _receive(id, 60000);
      expect(
        (_inAccount('cash'), _inAccount('bank'), statement()),
        (40000, 60000, 200000),
      );
      final done = await _cancel(inv(id));
      expect(
        (_inAccount('cash'), _inAccount('bank'), statement()),
        (0, 0, 0),
        reason: 'the bank used to be -40,000 and the till +40,000',
      );
      expect(
        [for (final s in done.refunded) (s.accountName, s.amountPkr)],
        [('Bank Account', 60000), ('Cash in Hand', 40000)],
      );
      expect(done.refundedPkr, 100000);
      expect(
        done.note,
        'Paid back: Rs 60,000 to Gill Travel (Bank Account) '
        'and Rs 40,000 to Gill Travel (Cash in Hand).',
      );
      expect(_entry('$kInv-REFUND').creditAccountId, 'bank');
      expect(_entry('$kInv-REFUND-2').creditAccountId, 'cash');
      expect(
        _entry('$kInv-REFUND').description,
        'AUTO · Refund — $kInv Gill Travel',
      );
      expect(_entry('$kInv-REFUND').partyId, 'AG1');
      expect(inv(id).status, 'cancelled');
      expect(trial().debit, trial().credit);
    });

    test('Online / IBFT into the bank and a cheque into Meezan go back to '
        'where they came in', () async {
      final id = await _invoice();
      await _receive(id, 100000, method: 'Online / IBFT', ref: 'IB-1');
      await _cancel(inv(id));
      expect(
        (_inAccount('bank'), _inAccount('cash')),
        (0, 0),
        reason: 'the till used to pay it: cash -100,000, bank +100,000',
      );
      final two = await _invoice();
      await _receive(
        two,
        100000,
        method: 'Cheque',
        into: 'meezan',
        ref: 'CH-1',
      );
      expect(_inAccount('meezan'), 100000);
      final done = await _cancel(inv(two));
      expect(
        (_inAccount('meezan'), _inAccount('cash'), statement()),
        (0, 0, 0),
      );
      expect(done.refunded.single.accountName, 'Meezan Bank');
    });

    test('a copy whose invoice went to another account with its money is '
        'refused, and nothing changes', () async {
      final id = await _invoice();
      await _receive(id, 100000);
      final window = inv(id);
      await _moveToNoor(id, InvoiceMoneyAnswer.move);
      expect(
        (_owes('AG1'), _owes('AG2'), _inAccount('bank')),
        (0, 200000, 100000),
      );
      final before = Map.of(store.docs);
      await expectLater(
        _cancel(window),
        refusal(
          '$kInv is on Noor Tours now: it was changed after you '
          'opened it. Nothing was changed.',
        ),
      );
      await expectLater(
        repo.checkApproved('refund', window),
        refusal('$kInv is on Noor Tours now'),
      );
      expect(store.docs, before);
      // Cancelled afresh, the refund goes to the account the money is on.
      final done = await _cancel(inv(id));
      expect(
        (_owes('AG1'), _owes('AG2'), _inAccount('bank')),
        (0, 0, 0),
        reason:
            'the refund used to land on Gill: Gill owed 100,000 and '
            'Noor was 100,000 in credit',
      );
      expect(
        (done.refunded.single.partyName, done.refunded.single.amountPkr),
        ('Noor Tours', 100000),
      );
    });

    test('a receipt still standing on the first account (changed before '
        'release 23) goes back to that account', () async {
      final id = await _invoice();
      await _receive(id, 100000);
      // As the live version left it: the invoice and its sale moved, the
      // receipt stayed with Gill.
      store.docs['invoices/$id']!.addAll({
        'agentId': 'AG2',
        'customerName': 'Noor Tours',
        'agencyName': 'Noor Tours',
        'phone': '0300-8888888',
      });
      voucher(live(kInv).single.id)['partyId'] = 'AG2';
      expect((_owes('AG1'), _owes('AG2')), (-100000, 300000));
      final done = await _cancel(inv(id));
      expect(
        (_owes('AG1'), _owes('AG2'), _inAccount('bank')),
        (0, 0, 0),
        reason: 'Gill used to end at -100,000 and Noor at +100,000',
      );
      expect(done.refunded.single.partyName, 'Gill Travel');
      expect(_entry('$kInv-REFUND').partyId, 'AG1');
    });

    test('Paid typed by Sales and never posted: nothing is paid back, and '
        'the result says so', () async {
      final id = raisedBySales(taxPkr: 0, paidPkr: 50000);
      expect((bank(), statement()), (0, 300000));
      final done = await _cancel(inv(id));
      expect(done.refunded, isEmpty);
      expect(
        done.note,
        'No refund was posted: the ledger holds no money received on $kInv, '
        'so there is nothing to pay back. The Rs 50,000 it showed as paid '
        'was never posted, or its receipt was voided.',
      );
      expect(
        (bank(), statement(), inv(id).status),
        (0, 0, 'cancelled'),
        reason: 'the bank used to go to -50,000 and Gill to owe 50,000',
      );
      expect(live('$kInv-REFUND'), isEmpty);
    });

    test(
      'a voided receipt is not paid back: only what the ledger holds',
      () async {
        final id = await _invoice();
        await _receive(id, 40000);
        await _receive(id, 60000);
        voucher(live('$kRcp-P40000').single.id)['voided'] = true;
        expect((inv(id).paidPkr, bank(), statement()), (100000, 60000, 240000));
        final done = await _cancel(inv(id));
        expect(done.refundedPkr, 60000);
        expect(
          done.note,
          startsWith('Rs 60,000 was paid back, not Rs 100,000'),
        );
        expect(
          (bank(), statement()),
          (0, 0),
          reason: 'the bank used to go to -40,000 and Gill to owe 40,000',
        );
      },
    );

    test('a receipt and a deposit applied with Excess Amount, both in the '
        'bank, go back in one entry', () async {
      final id = await stepsOneToFour();
      expect((bank(), statement()), (250000, 50000));
      final done = await _cancel(inv(id));
      expect((bank(), statement()), (0, 0));
      expect(done.refunded.single.amountPkr, 250000);
      expect(live('$kInv-REFUND').single.amountPkr, 250000);
      expect(live('$kInv-REFUND-2'), isEmpty);
    });

    test('a cancellation that posted its refund and did not finish is '
        'finished without a second refund', () async {
      final id = await _invoice();
      await _receive(id, 100000);
      await _cancel(inv(id));
      store.docs['invoices/$id']!['status'] = 'partial';
      final sale = txns().firstWhere(
        (t) => t.refNo == kInv && t.voucher == VoucherType.sale,
      );
      voucher(sale.id)['voided'] = false;
      final done = await _cancel(inv(id));
      expect(done.refunded, isEmpty);
      expect(
        done.note,
        'The refund of $kInv was posted earlier ($kInv-REFUND) and stands, '
        'so it was not posted again.',
      );
      expect(live('$kInv-REFUND'), hasLength(1));
      expect((bank(), statement(), inv(id).status), (0, 0, 'cancelled'));
    });

    test(
      'the department of the invoice as it stands now goes on the refund',
      () async {
        final id = await _invoice();
        await _receive(id, 100000);
        final copy = inv(id);
        await repo.saveInvoice(edited(copy, {'dept': 'visas'}), existingId: id);
        await _cancel(edited(copy, {'dept': 'umrah'}));
        expect(
          _entry('$kInv-REFUND').dept,
          'visas',
          reason:
              'the database refuses an entry whose department is not its '
              'invoice\'s',
        );
        expect((bank(), statement()), (0, 0));
      },
    );
  });

  group('A refund that waited for approval', () {
    Map<String, dynamic> asked(InvoiceDoc d) => {
      'id': 'ap1',
      'type': 'refund',
      'number': d.number,
      'status': 'approved',
      'mine': true,
      'payload': {'docId': d.id, 'doc': d.toMap(), 'refundPkr': d.paidPkr},
    };

    /// Pressed "Apply the change" in Approvals. What was said, and whether
    /// the approval was used up on the server.
    Future<(String, bool)> apply(WidgetTester t, Map<String, dynamic> a) async {
      late WidgetRef ref;
      await t.pumpWidget(
        ProviderScope(
          overrides: [adminRepoProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Consumer(
              builder: (_, r, _) {
                ref = r;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      final server = FakeServer({
        '/admin/approvals/applied': {'payload': a['payload']},
      });
      final said = await t.runAsync(
        () => server.run(() async {
          try {
            return await applyApproved(ref, a);
          } on StateError catch (e) {
            return 'REFUSED ${e.message}';
          }
        }),
      );
      final used = server.sent.any(
        (s) => s.$1.endsWith('/admin/approvals/applied'),
      );
      return (said!, used);
    }

    testWidgets('the invoice went to another account meanwhile: refused in '
        'words, and not called applied', (t) async {
      late String id;
      late Map<String, dynamic> a;
      await t.runAsync(() async {
        id = await _invoice();
        await _receive(id, 100000);
        a = asked(inv(id));
        await _moveToNoor(id, InvoiceMoneyAnswer.move);
      });
      final before = Map.of(store.docs);
      final (said, used) = await apply(t, a);
      expect(
        said,
        'REFUSED $kInv is on Noor Tours now: it was changed after '
        'you opened it. Nothing was changed. Open the invoice again and '
        'cancel it from there. Ask for a new approval; this one cannot be '
        'used any more.',
      );
      expect(used, isFalse, reason: 'it used to be used up, with no word');
      expect(store.docs, before);
    });

    testWidgets('the department changed meanwhile: applied, with the new '
        'department', (t) async {
      late String id;
      late Map<String, dynamic> a;
      await t.runAsync(() async {
        id = await _invoice();
        await _receive(id, 100000);
        a = asked(inv(id));
        await repo.saveInvoice(
          edited(inv(id), {'dept': 'visas'}),
          existingId: id,
        );
      });
      final (said, used) = await apply(t, a);
      expect(said, 'Applied.');
      expect(used, isTrue);
      expect(_entry('$kInv-REFUND').dept, 'visas');
      expect((bank(), statement(), inv(id).status), (0, 0, 'cancelled'));
    });

    testWidgets('the database refuses the write: plain words, nothing '
        'changed, the approval kept', (t) async {
      late String id;
      late Map<String, dynamic> a;
      await t.runAsync(() async {
        id = await _invoice();
        await _receive(id, 100000);
        a = asked(inv(id));
      });
      final before = Map.of(store.docs);
      store.denied = (p) =>
          p.startsWith('finTxns/') &&
          store.docs.containsKey(p) &&
          store.docs[p]!['voucher'] == 'sale';
      final (said, used) = await apply(t, a);
      store.denied = null;
      expect(
        said,
        'REFUSED Your account does not have permission for this action. Ask '
        'an admin to grant it under User Management. Nothing was changed. '
        'The approval is kept.',
      );
      expect(used, isFalse);
      expect(store.docs, before);
    });

    testWidgets('nothing in the ledger: applied, and the window is told that '
        'nothing was paid back', (t) async {
      late String id;
      late Map<String, dynamic> a;
      await t.runAsync(() async {
        id = raisedBySales(taxPkr: 0, paidPkr: 50000);
        a = asked(inv(id));
      });
      final (said, used) = await apply(t, a);
      expect(
        said,
        startsWith(
          'Applied. No refund was posted: the ledger holds '
          'no money received on $kInv',
        ),
      );
      expect(used, isTrue);
      expect((bank(), statement(), inv(id).status), (0, 0, 'cancelled'));
    });
  });
}
