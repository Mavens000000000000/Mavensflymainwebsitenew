// Money applied with Excess Amount while an invoice changes hands, and an
// older copy of the invoice form (release 24 repairs: money findings 2, 4,
// 5, 6, 8, 14, 15, 16, 17 and 22).
//
// An invoice paid with money an earlier invoice left on the account can go
// to another account; one whose advance entry may count applied money twice
// cannot, until that money is taken off. Typed Paid that another desk put on
// the invoice meanwhile is counted once and said. The money question and an
// approval are refused when the applied money was exchanged for a receipt of
// the same amount; Excess Amount is refused on an invoice that went to
// another account; a lost answer never applies one press twice. An older
// copy does not put back the price or the account; a save in the same second
// as a move, or as a payment, leaves the books agreeing with the invoice.
//
// The real AdminRepo on the in-memory Firestore.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/invoice_money_move.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/safeguards.dart' show applyApproved;

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

final _day = DateTime(2026, 12, 20);
const _two = 'MF-INV-261219-0002';
const _rcpTwo = 'MF-RCP-261219-0002';
const move = InvoiceMoneyAnswer.move;
const leave = InvoiceMoneyAnswer.leave;

const _noor = Party(
  id: 'AG2',
  name: 'Noor Tours',
  type: 'agent',
  code: 'AG-0002',
  phone: '0300-8888888',
);
const _sahar = Party(
  id: 'AG3',
  name: 'Sahar Air',
  type: 'agent',
  code: 'AG-0003',
  phone: '0300-9999999',
);

void _seed() {
  seed();
  for (final p in [_noor, _sahar]) {
    store.docs['parties/${p.id}'] = {...p.toMap()};
  }
}

Future<String> _invoice({
  String number = kInv,
  num total = 300000,
  num paid = 0,
}) async {
  final saved = await repo.saveInvoice(
    InvoiceDoc(
      number: number,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      agencyName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package x 2', unitPkr: total)],
      paidPkr: paid,
      status: paid > 0 ? 'partial' : 'unpaid',
      paymentMethod: paid > 0 ? 'Bank Transfer' : null,
      createdAt: DateTime.utc(2026, 12, 19, 5),
    ),
  );
  expect(saved.ledgerPosted, isTrue, reason: saved.reason);
  return saved.id;
}

Future<InvoiceDoc> _receive(String id, num amountPkr) =>
    repo.recordInvoicePayment(
      inv(id),
      amountPkr: amountPkr,
      method: 'Bank Transfer',
      paidAt: _day,
      reference: '',
      accountId: 'bank',
    );

/// The same invoice as the form hands it over for [to].
InvoiceDoc _onParty(InvoiceDoc d, Party to) => edited(d, {
  'agentId': to.id,
  'customerName': to.name,
  'agencyName': to.name,
  'phone': to.phone,
});

/// Gives invoice [id] to [to] through the money question, answered [how].
Future<InvoiceSaveResult> _move(
  String id,
  Party to,
  InvoiceMoneyAnswer how, {
  InvoiceDoc? opened,
}) async {
  final d = _onParty(inv(id), to);
  final money = await repo.moneyOnMovedInvoice(opened ?? inv(id), d);
  expect(money, isNotNull, reason: 'the question is asked');
  return repo.saveInvoiceWithMoney(
    money!.invoiceAfter(d, how),
    money: money,
    answer: how,
  );
}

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

/// A false advance entry, as the live version posted one at the save after
/// Apply: it counts the applied money a second time.
FinTxn _falseAdvance(num amountPkr) => FinTxn(
  voucher: VoucherType.receipt,
  date: DateTime.utc(2026, 12, 19, 5),
  debitAccountId: 'bank',
  creditAccountId: 'ar_agents',
  amountPkr: amountPkr,
  partyId: 'AG1',
  refNo: kAdv,
  description: 'AUTO · Advance on $kInv — Gill Travel',
  createdBy: 'accounts@example.test',
);

Future<String> _said(Future<Object?> Function() step) async {
  try {
    final out = await step();
    return out is InvoiceSaveResult ? 'ok: ${out.reason}' : 'ok';
  } on StateError catch (e) {
    return e.message;
  }
}

/// Runs [body] with a widget ref, as the Approvals window has one.
Future<void> _withRef(
  WidgetTester t,
  Future<void> Function(WidgetRef ref) body,
) async {
  late WidgetRef ref;
  await t.pumpWidget(
    ProviderScope(
      overrides: [adminRepoProvider.overrideWithValue(repo)],
      child: Consumer(
        builder: (context, r, _) {
          ref = r;
          return const SizedBox();
        },
      ),
    ),
  );
  await t.runAsync(() => body(ref));
}

Map<String, dynamic> _approval(String type, Map<String, dynamic> payload) => {
  'id': 'ap1',
  'type': type,
  'status': 'approved',
  'mine': true,
  'number': kInv,
  'payload': payload,
};

void main() {
  setUpAll(installLedger);
  setUp(_seed);

  group('Money an earlier invoice left on the account', () {
    for (final how in [move, leave]) {
      test('applied to another invoice of the account, that invoice goes to '
          'a third account with the answer "${how.name}"', () async {
        // Invoice 1 of Gill, Rs 100,000 received, goes to Noor Tours and the
        // money stays with Gill as money on account.
        final one = await _invoice();
        await _receive(one, 100000);
        final gone = await _move(one, _noor, leave);
        expect(gone.ledgerPosted, isTrue, reason: gone.reason);
        final left = live('$kRcp-P100000').single;
        expect((left.partyId, left.offInvoice), ('AG1', kInv));
        // Rs 60,000 of it is applied to Gill's invoice 2 of Rs 90,000, which
        // has a receipt of its own of Rs 20,000.
        final two = await _invoice(number: _two, total: 90000);
        await _receive(two, 20000);
        await repo.allocateExcessAmount(
          txn: left,
          invoice: inv(two),
          amountPkr: 60000,
        );
        expect(inv(two).paidPkr, 80000);
        // Invoice 2 goes to Sahar Air: not refused; the Rs 60,000 comes off
        // and stays free with Gill, as with any other voucher.
        final saved = await _move(two, _sahar, how);
        expect(saved.ledgerPosted, isTrue, reason: saved.reason);
        expect(inv(two).agentId, 'AG3');
        final still = live('$kRcp-P100000').single;
        expect(still.invoiceAllocations, isEmpty);
        expect((still.partyId, still.offInvoice), ('AG1', kInv));
        final own = live('$_rcpTwo-P20000').single;
        if (how == move) {
          expect(inv(two).paidPkr, 20000);
          expect(own.partyId, 'AG3');
          expect(_owes('AG3'), 70000);
        } else {
          expect(inv(two).paidPkr, 0);
          expect((own.partyId, own.offInvoice), ('AG1', _two));
          expect(_owes('AG3'), 90000);
        }
        expect(bank(), 120000);
      });
    }
  });

  group('An advance entry the live version posted for applied money', () {
    test('the invoice cannot go to another account until that money is '
        'taken off; then it can', () async {
      final id = await _invoice();
      await _receive(id, 100000);
      store.docs['finTxns/onacc1'] = onAccount(amountPkr: 50000).toMap();
      await repo.allocateExcessAmount(
        txn: txn('onacc1'),
        invoice: inv(id),
        amountPkr: 50000,
      );
      put('adv1', _falseAdvance(50000));
      expect(inv(id).paidPkr, 150000);
      await expectLater(
        _move(id, _noor, move),
        refusal(advanceMayCountTwice(kInv, 50000, 50000)),
      );
      await expectLater(
        _move(id, _noor, leave),
        refusal(
          '$kInv cannot go to another account yet: its advance entry '
          '$kAdv (Rs 50,000) may count the Rs 50,000 applied with Excess '
          'Amount a second time. Nothing was saved. Take that money off '
          'first, then save the invoice again.',
        ),
      );
      expect(inv(id).agentId, 'AG1');
      expect(live(kAdv).single.amountPkr, 50000);
      // Take off, then a save: the false advance goes, and the invoice may
      // change hands.
      await repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 100000);
      final again = await resave(id);
      expect(again.ledgerPosted, isTrue, reason: again.reason);
      expect(live(kAdv), isEmpty);
      final moved = await _move(id, _noor, move);
      expect(moved.ledgerPosted, isTrue, reason: moved.reason);
      expect(inv(id).agentId, 'AG2');
      expect(_owes('AG2'), 200000);
      expect(_owes('AG1'), -50000);
    });
  });

  group('Paid typed while another desk put the same amount on the invoice', () {
    test('is counted once, and said with the result; another amount is '
        'refused as before', () async {
      final id = await _invoice();
      final opened = inv(id);
      store.docs['finTxns/onacc1'] = onAccount().toMap();
      await repo.allocateExcessAmount(
        txn: txn('onacc1'),
        invoice: inv(id),
        amountPkr: 50000,
      );
      // Rs 50,000 cash at desk 1, typed into Paid.
      final saved = await repo.saveInvoice(
        edited(opened, {'paidPkr': 50000, 'status': 'partial'}),
        existingId: id,
        paidWhenOpened: 0,
      );
      expect(saved.ledgerPosted, isTrue);
      expect(
        saved.reason,
        'Paid on $kInv stood at Rs 50,000 already when this was saved '
        '(Rs 0 when it was opened), so it is counted once. If you received '
        'it beside the money another desk put on this invoice, record it '
        'with Receive payment.',
      );
      expect(inv(id).paidPkr, 50000);
      expect(live(kAdv), isEmpty);
      expect(bank(), 150000);
      await expectLater(
        repo.saveInvoice(
          edited(opened, {'paidPkr': 60000, 'status': 'partial'}),
          existingId: id,
          paidWhenOpened: 0,
        ),
        refusal('Paid on $kInv changed while this invoice was open'),
      );
      expect(inv(id).paidPkr, 50000);
    });

    testWidgets('the same through an approved discount: applied, and said', (
      t,
    ) async {
      await _withRef(t, (ref) async {
        final id = await _invoice();
        final opened = inv(id);
        final payload = {
          'docId': id,
          'existingId': id,
          'doc': edited(opened, {
            'discountPkr': 20000,
            'paidPkr': 50000,
            'status': 'partial',
          }).toMap(),
          'opened': opened.toMap(),
          'paidWhenOpened': 0,
        };
        store.docs['finTxns/onacc1'] = onAccount().toMap();
        await repo.allocateExcessAmount(
          txn: txn('onacc1'),
          invoice: inv(id),
          amountPkr: 50000,
        );
        final server = FakeServer({
          '/admin/approvals/applied': {'payload': payload},
        });
        final said = await server.run(
          () => applyApproved(ref, _approval('discount', payload)),
        );
        expect(
          said,
          'Applied, and posted to the ledger. '
          '${paidCountedOnceText(kInv, 50000, 0)}',
        );
        expect(
          server.sent.any((r) => r.$1 == '/admin/approvals/applied'),
          isTrue,
        );
        expect(inv(id).discountPkr, 20000);
        expect(inv(id).paidPkr, 50000);
        expect(live(kAdv), isEmpty);
        expect(bank(), 150000);
      });
    });
  });

  group('The money question stays open while money of the same amount is '
      'exchanged', () {
    Future<(String, InvoiceDoc, InvoiceMoney)> asked() async {
      final id = await _invoice();
      await _receive(id, 30000);
      store.docs['finTxns/onacc1'] = onAccount().toMap();
      await repo.allocateExcessAmount(
        txn: txn('onacc1'),
        invoice: inv(id),
        amountPkr: 50000,
      );
      final d = _onParty(inv(id), _noor);
      final money = (await repo.moneyOnMovedInvoice(inv(id), d))!;
      expect((money.receivedPkr, money.allocatedPkr), (30000, 50000));
      return (id, d, money);
    }

    test('the Rs 50,000 taken off and received instead: "Move" is refused, '
        'nothing moves', () async {
      final (id, d, money) = await asked();
      await repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id));
      await _receive(id, 50000);
      expect(inv(id).paidPkr, 80000);
      await expectLater(
        repo.saveInvoiceWithMoney(
          money.invoiceAfter(d, move),
          money: money,
          answer: move,
        ),
        refusal(moneyChangedMeanwhile(kInv)),
      );
      expect(inv(id).agentId, 'AG1');
      expect(inv(id).paidPkr, 80000);
      expect(live('$kRcp-P80000').single.partyId, 'AG1');
      expect(_owes('AG1'), 300000 - 80000 - 150000);
    });

    test(
      'the Rs 50,000 taken off and another voucher applied: refused too',
      () async {
        final (id, d, money) = await asked();
        await repo.takeOffExcessAllocation(
          txn: txn('onacc1'),
          invoice: inv(id),
        );
        store.docs['finTxns/onacc2'] = {
          ...onAccount(amountPkr: 50000).toMap(),
          'refNo': 'MF-VCH-261220-000078',
        };
        await repo.allocateExcessAmount(
          txn: txn('onacc2'),
          invoice: inv(id),
          amountPkr: 50000,
        );
        expect(inv(id).paidPkr, 80000);
        await expectLater(
          repo.saveInvoiceWithMoney(
            money.invoiceAfter(d, move),
            money: money,
            answer: move,
          ),
          refusal(moneyChangedMeanwhile(kInv)),
        );
        expect(inv(id).agentId, 'AG1');
        expect(txn('onacc1').invoiceAllocations, isEmpty);
        expect(txn('onacc2').invoiceAllocations, hasLength(1));
      },
    );

    testWidgets('sent for approval with the applied part in the payload: '
        'refused, and the approval is kept', (t) async {
      await _withRef(t, (ref) async {
        final (id, d, money) = await asked();
        final payload = {
          'docId': id,
          'existingId': id,
          'doc': money.invoiceAfter(d, move).toMap(),
          'moneyAnswer': 'move',
          'moneyPkr': money.totalPkr,
          'moneyFrom': 'AG1',
          'moneyAppliedPkr': money.allocatedPkr,
        };
        await repo.takeOffExcessAllocation(
          txn: txn('onacc1'),
          invoice: inv(id),
        );
        await _receive(id, 50000);
        final server = FakeServer({
          '/admin/approvals/applied': {'payload': payload},
        });
        await server.run(
          () => expectLater(
            applyApproved(ref, _approval('discount', payload)),
            refusal(
              'The money received on $kInv changed since this was sent for '
              'approval. Nothing was saved. Open the invoice and save it '
              'again. Ask for a new approval; this one cannot be used any '
              'more.',
            ),
          ),
        );
        expect(
          server.sent.any((r) => r.$1 == '/admin/approvals/applied'),
          isFalse,
        );
        expect(inv(id).agentId, 'AG1');
        expect(inv(id).paidPkr, 80000);
      });
    });
  });

  group('Excess Amount', () {
    test('pressed in a window opened before the invoice went to another '
        'account: refused, nothing written', () async {
      final id = await _invoice();
      store.docs['finTxns/onacc1'] = onAccount().toMap();
      final window = inv(id);
      final moved = await repo.saveInvoice(
        _onParty(inv(id), _noor),
        existingId: id,
      );
      expect(moved.ledgerPosted, isTrue, reason: moved.reason);
      await expectLater(
        repo.allocateExcessAmount(
          txn: txn('onacc1'),
          invoice: window,
          amountPkr: 150000,
        ),
        refusal(
          '$kInv is on Noor Tours now: it was changed after you opened it. '
          'Nothing was saved. Close this window and open the invoice again.',
        ),
      );
      expect(txn('onacc1').invoiceAllocations, isEmpty);
      expect(inv(id).paidPkr, 0);
      expect(_owes('AG2'), 300000);
    });

    test('one press whose answer is lost counts once', () async {
      final id = await _invoice();
      store.docs['finTxns/onacc1'] = onAccount(amountPkr: 100000).toMap();
      var lost = false;
      store.answerLost = (paths, transaction) {
        if (transaction && !lost && paths.contains('finTxns/onacc1')) {
          lost = true;
          return true;
        }
        return false;
      };
      await repo.allocateExcessAmount(
        txn: txn('onacc1'),
        invoice: inv(id),
        amountPkr: 40000,
      );
      store.answerLost = null;
      expect(lost, isTrue);
      expect(txn('onacc1').invoiceAllocations, [
        (invoiceNumber: kInv, amountPkr: 40000),
      ]);
      expect(inv(id).paidPkr, 40000);
      expect(txn('onacc1').allocatedToInvoicesPkr, 40000);
    });
  });

  group('An older copy of the invoice form', () {
    test('does not put the price back', () async {
      final id = await _invoice();
      final opened = inv(id);
      // Another desk corrects the price.
      await resave(id, {
        'items': [
          const InvoiceItem(
            title: 'Umrah package x 2',
            unitPkr: 350000,
          ).toMap(),
        ],
      });
      expect(inv(id).totalPkr, 350000);
      await expectLater(
        repo.saveInvoice(
          edited(opened, {'phone': '0300-7777778'}),
          existingId: id,
          paidWhenOpened: 0,
          opened: opened,
        ),
        refusal(
          'The price of $kInv changed after you opened it (Rs 300,000 then, '
          'Rs 350,000 now). Nothing was saved. Close this window and open the '
          'invoice again.',
        ),
      );
      expect(inv(id).totalPkr, 350000);
      expect(inv(id).phone, '0300-7777777');
      expect(live(kInv).single.amountPkr, 350000);
      // Opened again, the same change saves.
      final again = await repo.saveInvoice(
        edited(inv(id), {'phone': '0300-7777778'}),
        existingId: id,
        paidWhenOpened: 0,
        opened: inv(id),
      );
      expect(again.ledgerPosted, isTrue, reason: again.reason);
      expect(inv(id).phone, '0300-7777778');
    });

    test('does not put the account back', () async {
      final id = await _invoice();
      final opened = inv(id);
      await repo.saveInvoice(_onParty(inv(id), _noor), existingId: id);
      expect(inv(id).agentId, 'AG2');
      await expectLater(
        repo.saveInvoice(
          edited(opened, {'phone': '0300-7777778'}),
          existingId: id,
          paidWhenOpened: 0,
          opened: opened,
        ),
        refusal(invoiceMovedMeanwhile(inv(id))),
      );
      expect(inv(id).agentId, 'AG2');
      expect(live(kInv).single.partyId, 'AG2');
    });

    for (final (what, meanwhile, why) in [
      (
        'the unpaid invoice went to Noor Tours',
        (String id) =>
            repo.saveInvoice(_onParty(inv(id), _noor), existingId: id),
        (String id) => invoiceMovedMeanwhile(inv(id)),
      ),
      (
        'the price was corrected',
        (String id) => resave(id, {
          'items': [
            const InvoiceItem(
              title: 'Umrah package x 2',
              unitPkr: 350000,
            ).toMap(),
          ],
        }),
        (String id) => priceChangedMeanwhile(kInv, 300000, 350000),
      ),
    ]) {
      testWidgets('a discount waits for approval; meanwhile $what: refused, '
          'and the approval is kept', (t) async {
        await _withRef(t, (ref) async {
          final id = await _invoice();
          final payload = {
            'docId': id,
            'existingId': id,
            'doc': edited(inv(id), {'discountPkr': 20000}).toMap(),
            'opened': inv(id).toMap(),
            'paidWhenOpened': 0,
          };
          await meanwhile(id);
          final server = FakeServer({
            '/admin/approvals/applied': {'payload': payload},
          });
          await server.run(
            () => expectLater(
              applyApproved(ref, _approval('discount', payload)),
              refusal(
                '${why(id)} Ask for a new approval; this one cannot be used '
                'any more.',
              ),
            ),
          );
          expect(
            server.sent.any((r) => r.$1 == '/admin/approvals/applied'),
            isFalse,
          );
          expect(inv(id).discountPkr, 0);
        });
      });
    }
  });

  group('A payment recorded while only the invoice, not its sale, was on '
      'another agent', () {
    for (final (name, to) in [
      ('back to Gill', gill),
      ('to Sahar Air', _sahar),
    ]) {
      test(
        'the money is asked about from where it stands, and goes $name',
        () async {
          // Accounts raised it for Gill: the sale is on Gill. A selling desk
          // changed the agent to Noor Tours, and the server kept the sale where
          // it was ("Only the person who raised this invoice can confirm it").
          final id = await _invoice();
          expect(live(kInv).single.partyId, 'AG1');
          store.docs['invoices/$id']!.addAll({
            'agentId': 'AG2',
            'customerName': 'Noor Tours',
            'agencyName': 'Noor Tours',
            'phone': _noor.phone,
          });
          // Accounts records Rs 100,000: it goes on Noor, the invoice's account.
          await _receive(id, 100000);
          expect(live('$kRcp-P100000').single.partyId, 'AG2');
          // Accounts gives the invoice $name: the question is asked, and the
          // money goes along.
          final saved = await _move(id, to, move);
          expect(saved.ledgerPosted, isTrue, reason: saved.reason);
          expect(inv(id).agentId, to.id);
          expect(live('$kRcp-P100000').single.partyId, to.id);
          expect(live(kInv).single.partyId, to.id);
          expect(_owes(to.id), 200000);
          expect(_owes('AG2'), 0);
          if (to.id != 'AG1') expect(_owes('AG1'), 0);
          expect(bank(), 100000);
        },
      );
    }
  });

  group('In the same second', () {
    test(
      'a note saved from an older copy while the invoice goes to Noor '
      'Tours with its money: refused, or everything stays with Noor',
      () async {
        for (var k = 1; k < 60; k++) {
          _seed();
          final id = await _invoice(paid: 30000);
          await _receive(id, 100000);
          store.docs['finTxns/onacc1'] = onAccount().toMap();
          await repo.allocateExcessAmount(
            txn: txn('onacc1'),
            invoice: inv(id),
            amountPkr: 50000,
          );
          expect(inv(id).paidPkr, 180000);
          final older = inv(id);
          var reads = 0;
          Future<String>? note;
          store.onRead = (_) {
            if (note == null && ++reads == k) {
              note = _said(
                () => repo.saveInvoice(
                  edited(older, {'notes': 'Call before Friday'}),
                  existingId: id,
                  paidWhenOpened: 180000,
                  opened: older,
                ),
              );
            }
          };
          final moved = await _said(() => _move(id, _noor, move));
          store.onRead = null;
          if (note == null) break;
          final saved = await note!;
          final why = 'at read $k: move "$moved", note "$saved"';
          expect(moved, startsWith('ok'), reason: why);
          expect(inv(id).agentId, 'AG2', reason: why);
          for (final ref in [kInv, kAdv, '$kRcp-P130000']) {
            expect(live(ref).single.partyId, 'AG2', reason: '$why ($ref)');
          }
          expect(live(kAdv).single.amountPkr, 30000, reason: why);
          expect(txn('onacc1').invoiceAllocations, isEmpty, reason: why);
          expect(inv(id).paidPkr, 130000, reason: why);
          expect(_owes('AG2'), 170000, reason: why);
          expect(_owes('AG1'), -150000, reason: why);
          expect(bank(), 280000, reason: why);
          if (saved.startsWith('ok')) {
            expect(
              saved == 'ok: ' ||
                  saved.contains('went to Noor Tours while it was being saved'),
              isTrue,
              reason: why,
            );
          }
        }
      },
    );

    for (final first in ['the payment', 'the save']) {
      test('Paid typed up while a payment comes in ($first first): the ledger '
          'holds what the invoice says', () async {
        for (var k = 1; k < 60; k++) {
          _seed();
          final id = await _invoice(total: 70000);
          final opened = inv(id);
          Future<InvoiceSaveResult> save() => repo.saveInvoice(
            edited(opened, {
              'paidPkr': 10000,
              'status': 'partial',
              'items': [
                const InvoiceItem(
                  title: 'Umrah package x 2',
                  unitPkr: 95000,
                ).toMap(),
              ],
            }),
            existingId: id,
            paidWhenOpened: 0,
          );
          var reads = 0;
          Future<String>? other;
          store.onRead = (_) {
            if (other == null && ++reads == k) {
              other = _said(
                first == 'the payment' ? save : () => _receive(id, 70000),
              );
            }
          };
          final done = await _said(
            first == 'the payment' ? () => _receive(id, 70000) : save,
          );
          store.onRead = null;
          if (other == null) break;
          final second = await other!;
          final why = 'at read $k: $first "$done", then "$second"';
          final d = inv(id);
          final own = ownMoneyOf(kInv, txns());
          expect(
            d.paidPkr,
            own.receiptsPkr + own.advancePkr,
            reason: 'Paid against the ledger, $why',
          );
          expect(
            _owes('AG1'),
            d.totalPkr - d.paidPkr,
            reason: 'the account against the invoice, $why',
          );
        }
      });
    }

    test(
      'the answer to a move is lost: the save goes on to the advance',
      () async {
        final id = await _invoice();
        await _receive(id, 50000);
        final d = edited(_onParty(inv(id), _noor), {
          'paidPkr': 70000,
          'status': 'partial',
        });
        final money = (await repo.moneyOnMovedInvoice(inv(id), d))!;
        var lost = false;
        store.answerLost = (paths, transaction) {
          if (transaction && !lost && paths.contains('invoices/$id')) {
            lost = true;
            return true;
          }
          return false;
        };
        final saved = await repo.saveInvoiceWithMoney(
          money.invoiceAfter(d, move),
          money: money,
          answer: move,
        );
        store.answerLost = null;
        expect(lost, isTrue);
        expect(saved.ledgerPosted, isTrue, reason: saved.reason);
        expect(saved.reason, '');
        expect(inv(id).agentId, 'AG2');
        expect(inv(id).paidPkr, 70000);
        expect(live('$kRcp-P50000').single.partyId, 'AG2');
        final advance = live(kAdv).single;
        expect((advance.partyId, advance.amountPkr), ('AG2', 20000));
        expect(_owes('AG2'), 230000);
        expect(_owes('AG1'), 0);
        expect(bank(), 70000);
      },
    );
  });

  group('An older copy at the money question and in an approval with a '
      'money answer', () {
    /// Another desk corrects the price of invoice [id] to Rs 350,000.
    Future<void> corrected(String id) async {
      await repo.saveInvoice(
        edited(inv(id), {
          'items': [
            const InvoiceItem(
              title: 'Umrah package x 2',
              unitPkr: 350000,
            ).toMap(),
          ],
        }),
        existingId: id,
        paidWhenOpened: inv(id).paidPkr,
        opened: inv(id),
      );
      expect(inv(id).totalPkr, 350000);
    }

    test('the question refuses a copy opened before the price was '
        'corrected', () async {
      final id = await _invoice();
      await _receive(id, 30000);
      final opened = inv(id);
      await corrected(id);
      await expectLater(
        repo.moneyOnMovedInvoice(opened, _onParty(opened, _noor)),
        refusal(priceChangedMeanwhile(kInv, 300000, 350000)),
      );
      expect((inv(id).totalPkr, inv(id).agentId), (350000, 'AG1'));
    });

    test('the money save refuses a copy opened before the price was '
        'corrected, inside its commit', () async {
      final id = await _invoice();
      await _receive(id, 30000);
      final older = inv(id);
      await corrected(id);
      // The question is asked on the invoice as it stands; the copy saved
      // is the older one.
      final d = _onParty(older, _noor);
      final money = (await repo.moneyOnMovedInvoice(inv(id), d))!;
      await expectLater(
        repo.saveInvoiceWithMoney(
          money.invoiceAfter(d, move),
          money: money,
          answer: move,
          paidWhenOpened: 30000,
          opened: older,
        ),
        refusal(priceChangedMeanwhile(kInv, 300000, 350000)),
      );
      expect((inv(id).totalPkr, inv(id).agentId), (350000, 'AG1'));
      expect(live('$kRcp-P30000').single.partyId, 'AG1');
    });

    testWidgets('sent for approval without the applied part, as the window '
        'sent it: the Rs 50,000 exchanged for a receipt is refused, and the '
        'approval is kept', (t) async {
      await _withRef(t, (ref) async {
        final id = await _invoice();
        await _receive(id, 30000);
        store.docs['finTxns/onacc1'] = onAccount().toMap();
        await repo.allocateExcessAmount(
          txn: txn('onacc1'),
          invoice: inv(id),
          amountPkr: 50000,
        );
        final was = inv(id);
        expect(was.paidPkr, 80000);
        final d = edited(_onParty(was, _noor), {'discountPkr': 20000});
        final money = (await repo.moneyOnMovedInvoice(was, d))!;
        final payload = {
          'docId': id,
          'existingId': id,
          'doc': money.invoiceAfter(d, move).toMap(),
          'moneyAnswer': 'move',
          'moneyPkr': money.totalPkr,
          'moneyFrom': 'AG1',
          'paidWhenOpened': was.paidPkr,
        };
        // The copy's Paid is the money that goes with the invoice.
        expect((payload['doc'] as Map)['paidPkr'], 30000);
        await repo.takeOffExcessAllocation(
          txn: txn('onacc1'),
          invoice: inv(id),
        );
        await _receive(id, 50000);
        expect(inv(id).paidPkr, 80000);
        final server = FakeServer({
          '/admin/approvals/applied': {'payload': payload},
        });
        await server.run(
          () => expectLater(
            applyApproved(ref, _approval('discount', payload)),
            refusal(
              'The money received on $kInv changed since this was sent for '
              'approval. Nothing was saved. Open the invoice and save it '
              'again. Ask for a new approval; this one cannot be used any '
              'more.',
            ),
          ),
        );
        expect(
          server.sent.any((r) => r.$1 == '/admin/approvals/applied'),
          isFalse,
        );
        expect((inv(id).agentId, inv(id).paidPkr, inv(id).discountPkr), (
          'AG1',
          80000,
          0,
        ));
        expect(live('$kRcp-P80000').single.partyId, 'AG1');
      });
    });

    for (final (what, meanwhile, why) in [
      (
        'the invoice went to Sahar Air, money and all',
        (String id) => _move(id, _sahar, move),
        (String id) => invoiceMovedMeanwhile(inv(id)),
      ),
      (
        'the price was corrected',
        corrected,
        (String id) => priceChangedMeanwhile(kInv, 300000, 350000),
      ),
    ]) {
      testWidgets('sent for approval with the copy as it was opened; '
          'meanwhile $what: refused, and the approval is kept', (t) async {
        await _withRef(t, (ref) async {
          final id = await _invoice();
          await _receive(id, 30000);
          final opened = inv(id);
          final d = _onParty(opened, _noor);
          final money = (await repo.moneyOnMovedInvoice(opened, d))!;
          final payload = {
            'docId': id,
            'existingId': id,
            'doc': money.invoiceAfter(d, move).toMap(),
            'opened': opened.toMap(),
            'moneyAnswer': 'move',
            'moneyPkr': money.totalPkr,
            'moneyFrom': 'AG1',
            'moneyAppliedPkr': money.allocatedPkr,
            'paidWhenOpened': opened.paidPkr,
          };
          await meanwhile(id);
          final before = inv(id);
          final server = FakeServer({
            '/admin/approvals/applied': {'payload': payload},
          });
          await server.run(
            () => expectLater(
              applyApproved(ref, _approval('discount', payload)),
              refusal(
                '${why(id)} Ask for a new approval; this one cannot be used '
                'any more.',
              ),
            ),
          );
          expect(
            server.sent.any((r) => r.$1 == '/admin/approvals/applied'),
            isFalse,
          );
          expect(inv(id).toMap(), before.toMap());
          expect(live('$kRcp-P30000').single.partyId, before.agentId);
        });
      });
    }
  });
}
