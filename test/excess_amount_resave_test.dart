// Money applied with Excess Amount, against the real AdminRepo on an
// in-memory Firestore (test/support/mem_firestore.dart).
//
// The first test is the audit's exact sequence (LINK-01, 21 December
// 2026): a Rs 300,000 invoice, Rs 100,000 received on it, Rs 150,000
// received on account and applied with Excess Amount, then the invoice
// saved again to correct a phone number. Until this release the save
// read the Rs 150,000 as an advance and put it into the bank a second
// time: Rs 400,000 in the bank for Rs 250,000 received, and a statement
// that said the agency owed the agent Rs 100,000.
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/invoice_money_move.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_notes.dart' show noteAccounts;
import 'package:mavensfly/features/admin/safeguards.dart' show applyApproved;

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

FinTxn _advance(num amountPkr) => FinTxn(
      voucher: VoucherType.receipt,
      date: DateTime.utc(2026, 12, 19, 5),
      debitAccountId: 'bank',
      creditAccountId: 'ar',
      amountPkr: amountPkr,
      partyId: 'AG1',
      refNo: kAdv,
      description: 'AUTO · Advance on $kInv — Gill Travel',
    );

/// What a credit note posted from the note dialog looks like.
FinTxn _creditNote(
        {List<({String invoiceNumber, num amountPkr})> applied = const []}) =>
    FinTxn(
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'sales_umrah',
      creditAccountId: 'ar',
      amountPkr: 20000,
      partyId: 'AG1',
      refNo: 'MF-CN-261220-101530',
      description: 'AUTO · Credit note MF-CN-261220-101530 — Gill Travel: '
          'discount',
      invoiceAllocations: applied,
    );

/// The audit's invoice, raised with [paidPkr] taken as an advance.
Future<String> _withAdvance(num paidPkr,
        {String? method = 'Bank Transfer'}) async =>
    (await repo.saveInvoice(InvoiceDoc(
      number: kInv,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      agencyName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
      paidPkr: paidPkr,
      status: paidPkr > 0 ? 'partial' : 'unpaid',
      paymentMethod: method,
      createdAt: DateTime.utc(2026, 12, 19, 5),
    )))
        .id;

/// The books as staff left them before there was Take off: the wrong
/// allocation, or the bounced cheque, undone by typing Paid down to what
/// was received. The voucher still names the invoice.
Future<String> _putRightByHand({bool voided = false}) async {
  final id = await stepsOneToFour();
  store.docs['invoices/$id']!['paidPkr'] = 100000;
  if (voided) voucher('onacc1')['voided'] = true;
  return id;
}

void main() {
  setUpAll(installLedger);
  setUp(() => store.clear());

  group('Saving an invoice with money applied (R1)', () {
    test('the audit\'s sequence: the bank stays at Rs 250,000', () async {
      final id = await stepsOneToFour();
      expect(bank(), 250000, reason: 'before the save');

      Future<void> saveAndCheck(String phone) async {
        // 5. Accounts saves the invoice again: the phone is corrected.
        final r = await repo.saveInvoice(edited(inv(id), {'phone': phone}),
            existingId: id);
        expect(bank(), 250000,
            reason: 'Rs 250,000 was received: the money applied with Excess '
                'Amount is not an advance');
        expect(live(kAdv), isEmpty);
        expect(statement(), 50000);
        expect(inv(id).paidPkr, 250000);
        expect(inv(id).balancePkr, 50000);
        expect(inv(id).status, 'partial');
        expect(inv(id).phone, phone);
        expect(excessTotalPkr(gill, txns()), 0);
        expect(trial(), (debit: 450000, credit: 450000));
        expect(r.ledgerPosted, isTrue);
        expect(r.reason, isEmpty);
      }

      await saveAndCheck('0300-7777778');
      // And once more: nothing moves on any later save either.
      await saveAndCheck('0300-7777779');
    });

    test('an allocation counts until it is taken off, even on a voucher that '
        'was voided since (audit run C5)', () async {
      final id = await stepsOneToFour();
      // Voided before this release refused it: written straight in.
      voucher('onacc1')['voided'] = true;
      final r = await resave(id);
      expect(live(kAdv), isEmpty,
          reason: 'the bounced Rs 150,000 is not an advance');
      expect(bank(), 100000);
      expect(inv(id).paidPkr, 250000, reason: 'until somebody takes it off');
      expect(r.reason, isEmpty);
    });

    test('a real advance beside applied money is posted, once', () async {
      final id = await stepsOneToFour();
      // Paid typed up from 250,000 to 280,000 in the editor.
      await repo.saveInvoice(edited(inv(id), {'paidPkr': 280000}),
          existingId: id, paidWhenOpened: 250000);
      expect(live(kAdv).single.amountPkr, 30000);
      expect(bank(), 280000);
      await resave(id);
      expect(live(kAdv).single.amountPkr, 30000);
      expect(bank(), 280000);
    });

    test('the vouchers cannot be read: the save stands, the advance is not '
        'touched, and the operator is told', () async {
      final id = await stepsOneToFour();
      store.readFails = (p) => p == 'parties';
      final r = await resave(id);
      expect(r.ledgerPosted, isTrue);
      expect(
          r.reason,
          'The money applied to $kInv with Excess Amount could not be read, '
          'so its advance entry was not posted or changed. Save it again in '
          'a minute.');
      expect(txns().where((t) => t.refNo == kAdv), isEmpty);
      expect(bank(), 250000);
      // A minute later the same save goes through.
      store.readFails = null;
      expect((await resave(id)).reason, isEmpty);
      expect(bank(), 250000);
    });

    /// Fails one read, the [n]th of [path], and no other.
    void failsOnce(String path, int n) {
      var asked = 0;
      store.readFails = (p) => p == path && ++asked == n;
    }

    test('the receipts cannot be read once: their money is not posted as an '
        'advance', () async {
      // The third read of the ledger: the sale, the tax, the receipts.
      for (final n in [3, 4, 5]) {
        final id = await stepsOneToFour();
        failsOnce('finTxns', n);
        final r = await resave(id);
        expect(r.ledgerPosted, isTrue);
        expect(
            r.reason,
            'What was received on $kInv could not be read, so its advance '
            'entry was not posted or changed. Save it again in a minute.');
        expect(txns().where((t) => t.refNo == kAdv), isEmpty);
        expect(bank(), 250000);
        store.readFails = null;
        expect((await resave(id)).reason, isEmpty);
        expect(bank(), 250000);
      }
    });

    test('an invoice that still waits for the ledger: the money on it is '
        'looked for before the save, and where that is not answered nothing '
        'is saved', () async {
      final id = await stepsOneToFour();
      store.docs['invoices/$id']!['ledgerPending'] = true;
      final before = Map.of(store.docs);
      failsOnce('finTxns', 1);
      await expectLater(
          resave(id),
          refusal('Nothing was saved: the money received on $kInv could not '
              'be read just now. Try again in a minute.'));
      expect(store.docs, before);
      expect((await resave(id)).reason, isEmpty);
      expect((inv(id).phone, bank()), ('0300-7777778', 250000));
    });

    test('the invoice cannot be read once: nothing is saved, and an old copy '
        'does not slip through', () async {
      final id = await stepsOneToFour();
      final old = edited(inv(id), {'phone': '0300-1'});
      await repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id));
      final before = Map.of(store.docs);
      // Read before the save, for its account, and once more in the step
      // that writes it.
      for (final n in [1, 2]) {
        failsOnce('invoices/$id', n);
        await expectLater(
            repo.saveInvoice(n == 1 ? old : edited(inv(id), {'notes': 'x'}),
                existingId: id, paidWhenOpened: 250000),
            refusal('Nothing was saved: $kInv could not be read and written '
                'just now. Try again in a minute.'));
        expect(store.docs, before);
      }
      store.readFails = null;
      await expectLater(
          repo.saveInvoice(old, existingId: id, paidWhenOpened: 250000),
          refusal('Paid on $kInv changed while this invoice was open'));
      expect(store.docs, before);
      // Read again after the money: its Paid is what the advance is worked
      // out from.
      failsOnce('invoices/$id', 3);
      final r = await resave(id);
      expect(r.reason, isEmpty, reason: 'nothing beyond the receipts here');
      store.readFails = null;
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      failsOnce('invoices/$id', 3);
      expect((await resave(id)).reason,
          startsWith('$kInv could not be read again, so its advance entry'));
      expect(bank(), 250000);
    });

    test('a Take off lands while the invoice is being saved: its money does '
        'not come back as an advance', () async {
      // Everywhere in the save, one read after the other. (What two people
      // can do together: excess_amount_together_test.dart.)
      var k = 0;
      while (true) {
        k++;
        final id = await stepsOneToFour();
        final copy = edited(inv(id), {'phone': '0300-1'});
        var reads = 0;
        Future<void>? off;
        store.onRead = (_) {
          if (++reads == k) {
            store.onRead = null;
            off = repo.takeOffExcessAllocation(
                txn: txn('onacc1'), invoice: inv(id));
          }
        };
        await repo.saveInvoice(copy, existingId: id, paidWhenOpened: 250000);
        store.onRead = null;
        if (off == null) break; // the save was over before
        await off;
        expect(inv(id).paidPkr, 100000, reason: 'after $k reads');
        expect(bank(), 250000, reason: 'after $k reads');
        expect(live(kAdv), isEmpty, reason: 'after $k reads');
        expect(statement(), 50000, reason: 'after $k reads');
      }
      expect(k, greaterThan(10));
    });

    test('an advance set to 0 and typed again: the voided entry is not '
        'posted again, and the save says so', () async {
      seed();
      Future<InvoiceSaveResult> typed(String id, num paidPkr) => repo
          .saveInvoice(edited(inv(id), {'paidPkr': paidPkr}),
              existingId: id, paidWhenOpened: inv(id).paidPkr);
      final id = await _withAdvance(30000);
      expect(live(kAdv).single.amountPkr, 30000);
      expect((await typed(id, 0)).reason, isEmpty);
      expect(live(kAdv), isEmpty);
      final r = await typed(id, 30000);
      expect(r.ledgerPosted, isTrue, reason: 'the sale is');
      expect(
          r.reason,
          'Rs 30,000 of Paid on $kInv is not in the ledger: its advance '
          'entry $kAdv was voided, and a voided entry is not posted again. '
          'Set Paid back to Rs 0; if the Rs 30,000 was received, record it '
          'with Receive payment.');
      expect(store.docs['invoices/$id']!['ledgerPending'], isTrue);
      expect(bank(), 0);
      // Done as it says, the books agree.
      expect((await typed(id, 0)).reason, isEmpty);
      await repo.recordInvoicePayment(inv(id),
          amountPkr: 30000,
          method: 'Bank Transfer',
          paidAt: DateTime(2026, 12, 21));
      expect((await resave(id)).reason, isEmpty);
      expect((bank(), inv(id).paidPkr, statement()), (30000, 30000, 270000));
    });

    test('the same for tax, which can be un-voided', () async {
      final id = await stepsOneToFour();
      await resave(id, {'taxPkr': 12000});
      expect(statement(), 62000);
      await resave(id, {'taxPkr': 0});
      expect(statement(), 50000);
      final r = await resave(id, {'taxPkr': 15000});
      expect(r.ledgerPosted, isTrue);
      expect(
          r.reason,
          'Its tax (Rs 15,000) is not in the ledger: the entry $kInv-TAX was '
          'voided, and a voided entry is not posted again. Un-void it in '
          'Vouchers, then save the invoice again.');
      expect((statement(), inv(id).balancePkr), (50000, 65000));
      final tax = txns().firstWhere((t) => t.refNo == '$kInv-TAX').id;
      await repo.saveDoc('finTxns', tax, {'voided': false});
      expect((await resave(id)).reason, isEmpty);
      expect((statement(), inv(id).balancePkr), (65000, 65000));
    });

    test('an advance stays in the till or the bank it was put in, whatever '
        'way the last payment came', () async {
      num cash() => accountDisplayBalance(
          const FinAccount(id: 'cash', name: 'Cash', type: AccountType.asset),
          txns());
      for (final (method, cashPkr, bankPkr) in [
        (null, 30000, 10000), // as the editor raises it: cash
        ('Bank Transfer', 10000, 30000),
      ]) {
        seed();
        final id = await _withAdvance(30000, method: method);
        await repo.recordInvoicePayment(inv(id),
            amountPkr: 10000,
            method: method == null ? 'Bank Transfer' : 'Cash',
            paidAt: DateTime(2026, 12, 20));
        expect((cash(), bank()), (cashPkr, bankPkr));
        final r = await resave(id);
        expect(r.reason, isEmpty);
        expect((cash(), bank()), (cashPkr, bankPkr),
            reason: 'only the phone number was saved');
        // Another amount moves no money from the one to the other either.
        await repo.saveInvoice(edited(inv(id), {'paidPkr': 35000}),
            existingId: id);
        expect((cash(), bank()), (
          method == null ? 25000 : 10000,
          method == null ? 10000 : 25000,
        ));
      }
    });

    test('the month of its advance is closed: the save says the entry was not '
        'changed', () async {
      final id = await stepsOneToFour();
      put('adv', _advance(150000));
      await repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id));
      store.writeFails = (p) => p == 'finTxns/adv'
          ? throw FirebaseException(
              plugin: 'cloud_firestore', code: 'permission-denied')
          : false;
      // The server posts the sale for a login that may not post at all, and
      // its answer was taken for this.
      final r = await FakeServer().run(() => resave(id));
      expect(
          r.reason,
          'Its advance entry $kAdv stands at Rs 150,000 and should be Rs 0, '
          'but the database refused the change: its month may be closed, or '
          'your login may not change it. Tell the CEO.');
      expect(live(kAdv), hasLength(1));
    });

    test('a customer invoice without an account: the sale is posted by its '
        'phone, and only money of that account is applied to it', () async {
      seed();
      store.docs['parties/C1'] =
          const Party(name: 'Bilal Ahmed', phone: '0321-5555555').toMap();
      store.docs['parties/C2'] = const Party(name: 'Sana Tariq').toMap();
      final saved = await repo.saveInvoice(InvoiceDoc(
        number: 'MF-INV-261219-0002',
        customerName: 'Sana Tariq',
        phone: '0321 555 5555', // C1's: the sale is posted to C1
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah visa', unitPkr: 90000)],
        createdAt: DateTime.utc(2026, 12, 19, 5),
      ));
      expect(live('MF-INV-261219-0002').single.partyId, 'C1');
      // Money on the account the name leads to is another account's money:
      // applied, it would settle an invoice that stands on C1 with C2's
      // deposit, and both statements would be wrong.
      put('onacc2', FinTxn.fromMap('', {...onAccount().toMap(), 'partyId': 'C2', 'amountPkr': 40000}));
      await expectLater(
          repo.allocateExcessAmount(
              txn: txn('onacc2'), invoice: inv(saved.id), amountPkr: 40000),
          refusal('Not applied: $kOnAccount is money of the customer Sana '
              'Tariq, and MF-INV-261219-0002 is on the account of the '
              'customer Bilal Ahmed (0321-5555555). Money is applied only to '
              'an invoice of the account it was received on.'));
      expect(inv(saved.id).paidPkr, 0);
      expect(txn('onacc2').invoiceAllocations, isEmpty);
      // The same deposit on the account the sale stands on is applied, and
      // no later save takes it for an advance.
      voucher('onacc2')['partyId'] = 'C1';
      await repo.allocateExcessAmount(
          txn: txn('onacc2'), invoice: inv(saved.id), amountPkr: 40000);
      await resave(saved.id, {'notes': 'x'});
      expect(live('MF-INV-261219-0002-ADV'), isEmpty);
      expect(bank(), 40000);
      expect(inv(saved.id).paidPkr, 40000);
    });

    test('six accounts with one name: only money of the one the sale stands '
        'on is applied', () async {
      seed();
      for (var i = 1; i <= 6; i++) {
        store.docs['parties/N$i'] = Party(
                name: 'Muhammad Ali', phone: '0300-111110$i')
            .toMap();
      }
      final saved = await repo.saveInvoice(InvoiceDoc(
        number: 'MF-INV-261219-0003',
        customerName: 'Muhammad Ali',
        phone: '',
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah visa', unitPkr: 90000)],
        createdAt: DateTime.utc(2026, 12, 19, 5),
      ));
      final on = live('MF-INV-261219-0003').single.partyId!;
      final other = on == 'N6' ? 'N5' : 'N6';
      put('onacc6', FinTxn.fromMap('', {...onAccount().toMap(), 'partyId': other, 'amountPkr': 40000}));
      await expectLater(
          repo.allocateExcessAmount(
              txn: txn('onacc6'), invoice: inv(saved.id), amountPkr: 40000),
          refusal('Money is applied only to an invoice of the account it was '
              'received on.'));
      expect(inv(saved.id).paidPkr, 0);
      voucher('onacc6')['partyId'] = on;
      await repo.allocateExcessAmount(
          txn: txn('onacc6'), invoice: inv(saved.id), amountPkr: 40000);
      await resave(saved.id, {'notes': 'x'});
      expect(live('MF-INV-261219-0003-ADV'), isEmpty);
      expect(bank(), 40000);
      expect(inv(saved.id).paidPkr, 40000);
    });

    test('it goes to another account with an answer about its money, never '
        'without: applied money stays behind and is no advance', () async {
      final id = await stepsOneToFour();
      store.docs['parties/AG2'] = const Party(
              name: 'Al Noor Travels', type: 'agent', phone: '0301-2222222')
          .toMap();
      final moved = {
        'agentId': 'AG2',
        'customerName': 'Al Noor Travels',
        'agencyName': 'Al Noor Travels',
        'phone': '0301-2222222',
      };
      final before = Map.of(store.docs);
      await expectLater(
          repo.saveInvoice(edited(inv(id), moved), existingId: id),
          refusal('Rs 250,000 received on $kInv stands on the account of '
              'Gill Travel, and the invoice goes to Al Noor Travels. Nothing '
              'was saved.'));
      expect(store.docs, before);
      // Answered: the receipt goes with it, the applied money does not.
      final doc = edited(inv(id), moved);
      final money = (await repo.moneyOnMovedInvoice(inv(id), doc))!;
      expect((money.receivedPkr, money.allocatedPkr), (100000, 150000));
      await repo.saveInvoiceWithMoney(
          money.invoiceAfter(doc, InvoiceMoneyAnswer.move),
          money: money,
          answer: InvoiceMoneyAnswer.move);
      void check() {
        expect(live(kInv).single.partyId, 'AG2');
        expect(live(kAdv), isEmpty);
        expect(bank(), 250000);
        expect(inv(id).paidPkr, 100000);
        expect(excessTotalPkr(gill, txns()), 150000);
      }

      check();
      // Nor by any later save.
      expect((await resave(id)).reason, isEmpty);
      check();
    });

    test('money applied from the account the sale stands on: a plain save '
        'does not take the invoice to another account while it is applied',
        () async {
      seed();
      store.docs['parties/C1'] =
          const Party(name: 'Bilal Ahmed', phone: '0321-5555555').toMap();
      store.docs['parties/C2'] = const Party(name: 'Sana Tariq').toMap();
      final id = (await repo.saveInvoice(InvoiceDoc(
        number: 'MF-INV-261219-0005',
        customerName: 'Sana Tariq',
        phone: '0321 555 5555', // C1's: the sale is posted to C1
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah visa', unitPkr: 90000)],
        createdAt: DateTime.utc(2026, 12, 19, 5),
      )))
          .id;
      put('onacc5', FinTxn.fromMap('', {
        ...onAccount(amountPkr: 40000).toMap(),
        'partyId': 'C1',
      }));
      await repo.allocateExcessAmount(
          txn: txn('onacc5'), invoice: inv(id), amountPkr: 40000);
      final before = Map.of(store.docs);
      // To a phone nobody has, under a name that leads to another account:
      // the Rs 40,000 would stay behind on C1, and the save after this one
      // would post it as an advance. Applied money counts like a deposit
      // here: the editor asks what becomes of it, a plain save is refused.
      await expectLater(
          resave(id, {'phone': '0321-6666666'}),
          refusal('Rs 40,000 received on MF-INV-261219-0005 stands on the '
              'account of Bilal Ahmed, and the invoice goes to Sana Tariq. '
              'Nothing was saved.'));
      expect(store.docs, before);
      // The name corrected to the account's own: the invoice stays on C1 by
      // its phone, the money is found there, and nothing is posted twice.
      expect((await resave(id, {'customerName': 'Bilal Ahmed'})).reason,
          isEmpty);
      expect(live('MF-INV-261219-0005').single.partyId, 'C1');
      expect(live('MF-INV-261219-0005-ADV'), isEmpty);
      expect(inv(id).paidPkr, 40000);
      await repo.takeOffExcessAllocation(txn: txn('onacc5'), invoice: inv(id));
      expect((await resave(id, {'phone': '0321-6666666'})).reason, isEmpty);
      expect(live('MF-INV-261219-0005-ADV'), isEmpty);
      expect(inv(id).paidPkr, 0);
    });

    test('one moved before this release: its applied money is still not an '
        'advance where the ledger is loaded', () async {
      final id = await stepsOneToFour();
      store.docs['parties/AG2'] =
          const Party(name: 'Al Noor Travels', type: 'agent').toMap();
      store.docs['invoices/$id']!.addAll({
        'agentId': 'AG2',
        'customerName': 'Al Noor Travels',
        'agencyName': 'Al Noor Travels',
        'phone': '0301-2222222',
      });
      // The sale went with it; the money received and applied did not.
      for (final t in live(kInv)) {
        voucher(t.id)['partyId'] = 'AG2';
      }
      final open = AdminRepo(accountsMember, loadedLedger: txns);
      await open.saveInvoice(edited(inv(id), {'notes': 'x'}), existingId: id);
      expect(live(kInv).single.partyId, 'AG2');
      expect(live(kAdv), isEmpty);
      expect(bank(), 250000);
    });

    test('a customer\'s name or phone may be put right while the money is '
        'still found', () async {
      seed();
      store.docs['parties/C1'] =
          const Party(name: 'Bilal Ahmed', phone: '0321-5555555').toMap();
      final id = (await repo.saveInvoice(InvoiceDoc(
        number: 'MF-INV-261219-0004',
        customerName: 'Bilal Ahmed',
        phone: '0321-5555555',
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah visa', unitPkr: 90000)],
        createdAt: DateTime.utc(2026, 12, 19, 5),
      )))
          .id;
      put('onacc3', FinTxn.fromMap('', {
        ...onAccount(amountPkr: 40000).toMap(),
        'partyId': 'C1',
      }));
      await repo.allocateExcessAmount(
          txn: txn('onacc3'), invoice: inv(id), amountPkr: 40000);
      await resave(id, {'phone': '0321-6666666'}); // the name still leads there
      await resave(id, {'phone': '0321-5555555', 'customerName': 'B. Ahmad'});
      expect(bank(), 40000);
      await expectLater(
          resave(id, {'phone': '0321-7777777'}),
          refusal('Rs 40,000 received on MF-INV-261219-0004 stands on the '
              'account of Bilal Ahmed, and the invoice goes to B. Ahmad.'));
      expect(live('MF-INV-261219-0004-ADV'), isEmpty);
    });
  });

  group('An invoice already hit before this release (R2)', () {
    test('its advance entry is left as it is, and the save says so', () async {
      final id = await stepsOneToFour();
      put('adv', _advance(150000)); // what the old save posted
      expect(bank(), 400000);
      final server = FakeServer();
      final r = await server.run(() => resave(id));
      expect(live(kAdv).single.amountPkr, 150000);
      expect(voucher('adv')['voided'], isFalse);
      expect(bank(), 400000, reason: 'the owner decides, not a save');
      expect(r.ledgerPosted, isTrue);
      expect(
          r.reason,
          'Its advance entry $kAdv (Rs 150,000) was left as it is: it may '
          'count money applied with Excess Amount (Rs 150,000) a second '
          'time. Do not void it; report $kInv to the CEO, who decides the '
          'correction.');
      expect(inv(id).phone, '0300-7777778', reason: 'the save itself stands');
      expect(store.docs['invoices/$id']!['ledgerPending'], isTrue);
      expect(store.docs['invoices/$id']!['ledgerError'], r.reason);
      // Where the CEO looks: the activity log and the invoice's History.
      expect([
        for (final a in store.col('activity')) a.value['summary'],
      ], contains('Advance $kAdv left at Rs 150,000: money applied with '
          'Excess Amount (Rs 150,000)'));
      await pumpEventQueue();
      final note = server.history.firstWhere((h) => h['action'] == 'advance kept');
      expect(note['recordId'], id);
      expect(note['note'], r.reason);
    });

    test('the tax-split migration lists it with the same words', () {
      const e = AdvanceNotChanged('Its advance entry was left as it is.');
      expect('$e', 'Its advance entry was left as it is.');
    });

    test('correcting one that also holds a real advance: take off, save, '
        'apply again', () async {
      seed();
      // Rs 30,000 taken when it was raised, Rs 150,000 applied since, and
      // the old save's Rs 180,000 advance that counts the 150,000 twice.
      final saved = await repo.saveInvoice(InvoiceDoc(
        number: kInv,
        partyType: 'b2b',
        agentId: 'AG1',
        customerName: 'Gill Travel',
        phone: '0300-7777777',
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
        paidPkr: 30000,
        status: 'partial',
        paymentMethod: 'Bank Transfer',
        createdAt: DateTime.utc(2026, 12, 19, 5),
      ));
      final id = saved.id;
      store.docs['finTxns/onacc1'] = onAccount().toMap();
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      final adv = live(kAdv).single.id;
      voucher(adv)['amountPkr'] = 180000;
      expect(inv(id).paidPkr, 180000);
      expect(bank(), 330000);

      await resave(id);
      expect(live(kAdv).single.amountPkr, 180000, reason: 'kept (R2)');

      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 30000);
      final r = await resave(id);
      expect(r.reason, isEmpty);
      expect(live(kAdv).single.amountPkr, 30000,
          reason: 'lowered to the real advance, not voided');
      expect(live(kAdv).single.id, adv);
      expect(bank(), 180000);

      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      expect((await resave(id)).reason, isEmpty);
      expect(live(kAdv).single.amountPkr, 30000);
      expect(bank(), 180000);
      expect(statement(), inv(id).balancePkr);
      expect(statement(), 120000);
    });
  });

  group('Paid on an invoice (R3, R3b)', () {
    test('a copy from before the money was applied is refused, and nothing '
        'is written', () async {
      final id = await stepsOneToFour();
      final stale = edited(inv(id), {'paidPkr': 100000, 'phone': '1'});
      final before = Map.of(store.docs);
      await expectLater(
          repo.saveInvoice(stale, existingId: id),
          refusal('Paid cannot be less than Rs 150,000: that money was '
              'applied to this invoice with Excess Amount ($kOnAccount).'));
      await expectLater(
          repo.saveInvoice(stale, existingId: id, paidWhenOpened: 100000),
          refusal('Paid on $kInv changed while this invoice was open '
              '(Rs 100,000 when it was opened, Rs 250,000 now)'));
      expect(store.docs, before);
      expect(inv(id).paidPkr, 250000);
      expect(live(kAdv), isEmpty);
    });

    test('Paid may be lowered to the applied money, and no further', () async {
      final id = await stepsOneToFour();
      await expectLater(resave(id, {'paidPkr': 149999}),
          refusal('Paid cannot be less than Rs 150,000'));
      await resave(id, {'paidPkr': 150000});
      expect(inv(id).paidPkr, 150000);
    });

    test('a login that cannot read the ledger saves as before', () async {
      final id = await stepsOneToFour();
      store.readFails = (p) => p == 'finTxns'
          ? throw FirebaseException(
              plugin: 'cloud_firestore', code: 'permission-denied')
          : false;
      await FakeServer().run(() => resave(id, {'paidPkr': 100000}));
      expect(inv(id).paidPkr, 100000);
    });

    test('the applied money cannot be read just now: Paid is not lowered',
        () async {
      final id = await stepsOneToFour();
      store.readFails = (p) => p == 'finTxns';
      await expectLater(
          resave(id, {'paidPkr': 100000}),
          refusal('Nothing was saved: the money applied to $kInv with Excess '
              'Amount could not be checked just now. Try again in a '
              'minute.'));
      expect(inv(id).paidPkr, 250000);
    });

    test('an invoice cancelled meanwhile does not come back', () async {
      final id = await stepsOneToFour();
      final copy = edited(inv(id), {'phone': '0300-1'});
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 250000);
      expect((bank(), statement()), (0, 0));
      final before = Map.of(store.docs);
      await expectLater(
          repo.saveInvoice(copy, existingId: id, paidWhenOpened: 250000),
          refusal('$kInv was cancelled while this copy was open. Nothing was '
              'saved.'));
      expect(store.docs, before);
      // A copy that knows it is cancelled saves as before.
      await repo.saveInvoice(edited(inv(id), {'notes': 'x'}),
          existingId: id, paidWhenOpened: 250000);
      expect((inv(id).status, inv(id).notes), ('cancelled', 'x'));
    });

    test('a real advance beside applied money can be put right: the entry '
        'follows, and nobody is sent to the CEO', () async {
      seed();
      final id = await _withAdvance(30000);
      put('onacc1', onAccount());
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      final r = await resave(id, {'paidPkr': 170000});
      expect(r.reason, isEmpty);
      expect(live(kAdv).single.amountPkr, 20000);
      expect((bank(), statement()), (170000, inv(id).balancePkr));
      expect((await resave(id, {'paidPkr': 150000})).reason, isEmpty);
      expect(live(kAdv), isEmpty);
      expect((bank(), statement()), (150000, inv(id).balancePkr));
    });

    for (final voided in [true, false]) {
      test('an invoice put right by hand before there was Take off '
          '(voucher ${voided ? 'void' : 'live'}): it saves, and Take off '
          'leaves its receipt counted', () async {
        final id = await _putRightByHand(voided: voided);
        final books = (bank(), statement());
        final r = await repo.saveInvoice(
            edited(inv(id), {'phone': '0300-7777778'}),
            existingId: id,
            paidWhenOpened: 100000);
        expect(r.reason, isEmpty);
        expect(inv(id).phone, '0300-7777778');
        // New money typed in Paid would reach no ledger, and is not taken.
        await expectLater(resave(id, {'paidPkr': 250000}),
            refusal('Paid on $kInv cannot be raised yet'));
        expect((bank(), statement()), books);

        await repo.takeOffExcessAllocation(
            txn: txn('onacc1'), invoice: inv(id));
        expect((inv(id).paidPkr, inv(id).status), (100000, 'partial'),
            reason: 'Rs 100,000 was received and its receipt stands');
        expect(voucher('onacc1')['invoiceAllocations'], isEmpty);
        expect(excessTotalPkr(gill, txns()), voided ? 0 : 150000);
        expect((bank(), statement()), books);
        // An ordinary invoice again.
        final paid = await resave(id, {'paidPkr': 120000});
        expect(paid.reason, isEmpty);
        expect(live(kAdv).single.amountPkr, 20000);
      });
    }

    test('one put right by hand that also holds a real advance keeps it',
        () async {
      seed();
      final id = await _withAdvance(30000);
      put('onacc1', onAccount());
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      store.docs['invoices/$id']!['paidPkr'] = 30000;
      expect((await resave(id)).reason, isEmpty);
      expect(live(kAdv).single.amountPkr, 30000);
      await repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 30000);
      expect((await resave(id)).reason, isEmpty);
      expect(live(kAdv).single.amountPkr, 30000);
    });

    test('an editor open across a Take off cannot save its old Paid', () async {
      final id = await stepsOneToFour();
      final copy = edited(inv(id), {'phone': '0300-7777778'});
      expect(copy.paidPkr, 250000);
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 100000);
      await expectLater(
          repo.saveInvoice(copy, existingId: id, paidWhenOpened: 250000),
          refusal('Paid on $kInv changed while this invoice was open '
              '(Rs 250,000 when it was opened, Rs 100,000 now), for example '
              'by Excess Amount, Take off or a payment. Nothing was saved. '
              'If you did not change Paid, set it to Rs 100,000 and save; '
              'otherwise close the invoice and open it again.'));
      expect(txns().where((t) => t.refNo == kAdv), isEmpty);
      expect(bank(), 250000);
      expect(inv(id).paidPkr, 100000);
      expect(inv(id).phone, '0300-7777777');
      // Opened again, the same change saves.
      await repo.saveInvoice(edited(inv(id), {'phone': '0300-7777778'}),
          existingId: id, paidWhenOpened: 100000);
      expect(inv(id).phone, '0300-7777778');
      expect(bank(), 250000);
    });

    /// Applies an approval through the console's own path. The server
    /// marks it as used, as functions/safeguards.js does: [used] says so.
    Future<void> withApproval(
        WidgetTester t,
        String type,
        Future<Map<String, dynamic>> Function(String id) ask,
        Future<void> Function(
                String id, Future<void> Function() apply, bool Function() used)
            then,
        {void Function(String id)? asItIsUsed}) async {
      late WidgetRef ref;
      await t.pumpWidget(ProviderScope(
        overrides: [adminRepoProvider.overrideWithValue(repo)],
        child: Consumer(builder: (context, r, _) {
          ref = r;
          return const SizedBox();
        }),
      ));
      await t.runAsync(() async {
        final id = await stepsOneToFour();
        final payload = await ask(id);
        final server =
            FakeServer({'/admin/approvals/applied': {'payload': payload}})
              ..onSent = (path) {
                if (path == '/admin/approvals/applied') asItIsUsed?.call(id);
              };
        await server.run(() => then(
            id,
            () => applyApproved(ref, {
                  'id': 'ap1',
                  'type': type,
                  'status': 'approved',
                  'mine': true,
                  'payload': payload,
                }),
            () => server.sent.any((r) => r.$1 == '/admin/approvals/applied')));
      });
    }

    Future<Map<String, dynamic>> askDiscount(String id) async => {
          'docId': id,
          'existingId': id,
          'doc': edited(inv(id), {'discountPkr': 10000}).toMap(),
          'paidWhenOpened': inv(id).paidPkr,
        };
    Future<Map<String, dynamic>> askRefund(String id) async => {
          'docId': id,
          'doc': inv(id).toMap(),
          'refundPkr': inv(id).paidPkr,
        };

    testWidgets('an approved discount is not given once Paid has changed, and '
        'its approval is not used up', (t) async {
      await withApproval(t, 'discount', askDiscount, (id, apply, used) async {
        await repo.recordInvoicePayment(inv(id),
            amountPkr: 20000,
            method: 'Bank Transfer',
            paidAt: DateTime(2026, 12, 21));
        await expectLater(
            apply(),
            refusal('The discount was not given: Paid on $kInv was '
                'Rs 250,000 when it was asked for and is Rs 270,000 now. Open '
                'the invoice, enter the discount again and send it for '
                'approval.'));
        expect(used(), isFalse);
        expect((inv(id).paidPkr, inv(id).discountPkr), (270000, 0));
        expect(bank(), 270000);
        // Nor on one cancelled or deleted in the meantime.
        store.docs['invoices/$id']!['status'] = 'cancelled';
        await expectLater(
            apply(),
            refusal('The discount was not given: $kInv was cancelled after it '
                'was asked for.'));
        store.docs.remove('invoices/$id');
        await expectLater(apply(),
            refusal('The discount was not given: $kInv no longer exists.'));
        expect(used(), isFalse);
      });
    });

    testWidgets('an approved discount is given while Paid stands, and one '
        'asked for before this release as it always was', (t) async {
      await withApproval(t, 'discount', askDiscount, (id, apply, used) async {
        await apply();
        expect(used(), isTrue);
        expect((inv(id).paidPkr, inv(id).discountPkr), (250000, 10000));
        expect((bank(), statement()), (250000, 40000));
      });
      await withApproval(
          t,
          'discount',
          (id) async => (await askDiscount(id))..remove('paidWhenOpened'),
          (id, apply, used) async {
        await repo.recordInvoicePayment(inv(id),
            amountPkr: 20000,
            method: 'Bank Transfer',
            paidAt: DateTime(2026, 12, 21));
        await apply();
        expect(inv(id).discountPkr, 10000);
      });
    });

    testWidgets('an approved refund is not paid out once money was taken off '
        'or applied', (t) async {
      await withApproval(t, 'refund', askRefund, (id, apply, used) async {
        await repo.takeOffExcessAllocation(
            txn: txn('onacc1'), invoice: inv(id));
        final before = Map.of(store.docs);
        await expectLater(
            apply(),
            refusal('Paid on $kInv is Rs 100,000 now, not Rs 250,000. Nothing '
                'was refunded and the invoice was not cancelled. Open the '
                'invoice and cancel it again: the refund is then the right '
                'one.'));
        expect(used(), isFalse);
        expect(store.docs, before);
        // The other way round: asked at Rs 250,000, more received since.
        await repo.allocateExcessAmount(
            txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
        await repo.recordInvoicePayment(inv(id),
            amountPkr: 10000,
            method: 'Bank Transfer',
            paidAt: DateTime(2026, 12, 21));
        await expectLater(
            apply(), refusal('Paid on $kInv is Rs 260,000 now, not'));
        expect(used(), isFalse);
      });
    });

    testWidgets('an approved refund is paid out while Paid stands', (t) async {
      await withApproval(t, 'refund', askRefund, (id, apply, used) async {
        await apply();
        expect(used(), isTrue);
        expect(inv(id).status, 'cancelled');
        expect((bank(), statement()), (0, 0));
      });
    });

    testWidgets('Paid changes in the very moment an approval is used: nothing '
        'else does, the approval is kept, and a new one has to be asked for',
        (t) async {
      for (final (type, ask, why) in [
        ('discount', askDiscount, 'Paid on $kInv changed while'),
        ('refund', askRefund, 'Paid on $kInv is Rs 270,000 now, not'),
      ]) {
        await withApproval(t, type, ask, (id, apply, used) async {
          // The check before the change reads the invoice once and finds it
          // as it was asked for; the change itself reads it again, and by
          // then Paid has moved.
          var reads = 0;
          store.onRead = (path) {
            if (path == 'invoices/$id' && ++reads == 2) {
              store.docs['invoices/$id'] = {
                ...store.docs['invoices/$id']!,
                'paidPkr': 270000,
              };
            }
          };
          Object? error;
          try {
            await apply();
          } catch (e) {
            error = e;
          }
          store.onRead = null;
          expect(
              (error as StateError).message,
              allOf(
                  startsWith(why),
                  endsWith('Ask for a new approval; this one cannot be used '
                      'any more.')),
              reason: type);
          expect(used(), isFalse,
              reason: 'the change is made first and the approval used after');
          final now = inv(id);
          expect((now.paidPkr, now.discountPkr, now.status),
              (270000, 0, 'partial'));
          expect(bank(), 250000);
        });
      }
    });

    testWidgets('a corrected receipt that was voided meanwhile: refused '
        'before its approval is used', (t) async {
      const number = 'MF-RCP-261219-0001-P100000';
      await withApproval(
          t,
          'receipt',
          (id) async => {
                'docId': number,
                'doc': inv(number).toMap(),
                'amountPkr': 90000,
                'method': 'Bank Transfer',
                'paidAt': '2026-12-21T00:00:00.000Z',
              }, (id, apply, used) async {
        final entry = txns().firstWhere((t) => t.refNo == number).id;
        voucher(entry)['voided'] = true;
        await expectLater(
            apply(), refusal('The ledger entry of $number was voided.'));
        expect(used(), isFalse);
        voucher(entry)['voided'] = false;
        await apply();
        expect(used(), isTrue);
        expect((inv(id).paidPkr, bank()), (240000, 240000));
      });
    });
  });

  group('Cancelling with a refund', () {
    test('the question was open while money was taken off: nothing is '
        'refunded, nothing is cancelled', () async {
      final id = await stepsOneToFour();
      final shown = inv(id);
      await repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id));
      final before = Map.of(store.docs);
      await expectLater(
          repo.cancelInvoiceDoc(shown, refund: true, refundPkr: 250000),
          refusal('Paid on $kInv is Rs 100,000 now, not Rs 250,000.'));
      expect(store.docs, before);
      // As it says: cancelled afresh, the right money goes back.
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 100000);
      expect((bank(), statement()), (150000, -150000));
      expect(excessTotalPkr(gill, txns()), 150000);
    });

    test('nor is an unpaid invoice that was paid meanwhile, nor one that is '
        'cancelled already', () async {
      seed();
      final id = await _withAdvance(0);
      final shown = inv(id);
      put('onacc1', onAccount());
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      await expectLater(repo.cancelInvoiceDoc(shown),
          refusal('Paid on $kInv is Rs 150,000 now, not Rs 0.'));
      expect(inv(id).status, isNot('cancelled'));
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 150000);
      final before = Map.of(store.docs);
      await expectLater(
          repo.cancelInvoiceDoc(shown, refund: true, refundPkr: 150000),
          refusal('$kInv is cancelled already. Nothing was changed.'));
      expect(store.docs, before);
    });

    test('all of it lands or none of it: a failure pays nothing out',
        () async {
      final id = await stepsOneToFour();
      final before = Map.of(store.docs);
      store.writeFails = (p) => p == 'invoices/$id';
      await expectLater(
          repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 250000),
          throwsA(isA<FirebaseException>()));
      store.writeFails = null;
      expect(store.docs, before);
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 250000);
      expect((bank(), statement(), inv(id).status), (0, 0, 'cancelled'));
    });

    test('money that Paid did not count was not refunded, and may still come '
        'off', () async {
      final id = await _putRightByHand();
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 100000);
      expect(bank(), 150000);
      expect(excessTotalPkr(gill, txns()), 0);
      await repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id));
      expect((inv(id).status, inv(id).paidPkr), ('cancelled', 100000));
      expect(excessTotalPkr(gill, txns()), 150000);
    });
  });

  group('A voucher with money applied (R4, D6)', () {
    test('cannot be voided, and its amount cannot change; its date and '
        'narration can', () async {
      await stepsOneToFour();
      await expectLater(
          repo.saveDoc('finTxns', 'onacc1', {'voided': true}),
          refusal('$kOnAccount cannot be voided yet: Rs 150,000 of it is '
              'applied to invoice $kInv with Excess Amount. Take it off that '
              'invoice first, then void it. Otherwise the invoice would keep '
              'showing money that was never received.'));
      expect(voucher('onacc1')['voided'], isFalse);
      final day = DateTime(2026, 12, 21).toIso8601String();
      await expectLater(
          repo.saveDoc('finTxns', 'onacc1',
              {'amountPkr': 140000, 'description': 'x', 'date': day}),
          refusal('The amount cannot change yet: Rs 150,000 of $kOnAccount '
              'is applied to invoice $kInv with Excess Amount.'));
      expect(voucher('onacc1')['amountPkr'], 150000);
      expect(voucher('onacc1')['description'], isNot('x'));
      await repo.saveDoc('finTxns', 'onacc1',
          {'amountPkr': 150000, 'description': 'x', 'date': day});
      expect(voucher('onacc1')['description'], 'x');
      expect(voucher('onacc1')['date'], day);
      // Reconciling, approving and restoring are not this check's business.
      await repo.saveDoc('finTxns', 'onacc1', {'reconciled': true});
      await repo.saveDoc('finTxns', 'onacc1', {'voided': false});
      expect(voucher('onacc1')['reconciled'], isTrue);
    });

    test('the invoices could not be checked: refused, without claiming what '
        'was not read', () async {
      await stepsOneToFour();
      store.readFails = (p) => p == 'invoices';
      await expectLater(
          repo.saveDoc('finTxns', 'onacc1', {'voided': true}),
          refusal('Not changed: $kOnAccount carries money applied with '
              'Excess Amount, and the invoices it names could not be checked '
              'just now. Try again in a minute.'));
      store.readFails = (p) => p == 'finTxns/onacc1';
      await expectLater(
          repo.saveDoc('finTxns', 'onacc1', {'voided': true}),
          refusal('Not changed: this entry could not be read just now'));
      expect(voucher('onacc1')['voided'], isFalse);
    });

    test('the invoices it names are read from the database, whatever a '
        'screen has loaded', () async {
      final id = await stepsOneToFour();
      final lines = [
        txn('onacc1'),
        FinTxn.fromMap('b', {
          ...onAccount().toMap(),
          'invoiceAllocations': [
            {'invoiceNumber': kInv, 'amountPkr': 1},
            {'invoiceNumber': 'MF-INV-261219-0009', 'amountPkr': 1},
          ],
        }),
      ];
      expect([for (final d in (await repo.invoicesNamedBy(lines))!) d.id], [id]);
      store.readFails = (p) => p == 'invoices';
      expect(await repo.invoicesNamedBy(lines), isNull);
      // A line without allocations asks for nothing.
      expect(await repo.invoicesNamedBy([onAccount()]), isEmpty);
    });

    test('an allocation to a cancelled or a deleted invoice does not lock it',
        () async {
      final id = await stepsOneToFour();
      store.docs['invoices/$id']!['status'] = 'cancelled';
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      expect(voucher('onacc1')['voided'], isTrue);
      voucher('onacc1')['voided'] = false;
      store.docs.remove('invoices/$id');
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      expect(voucher('onacc1')['voided'], isTrue);
    });

    test('an ordinary voucher is voided as before, with one read more',
        () async {
      seed();
      put('onacc1', onAccount());
      store.readFails = (p) => p == 'invoices';
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      expect(voucher('onacc1')['voided'], isTrue);
      // A whole voucher (the booking import) is not an edit of this kind.
      store.readFails = (p) => p.startsWith('finTxns');
      await repo.saveDoc('finTxns', 'import1', onAccount().toMap());
      expect(voucher('import1')['amountPkr'], 150000);
    });

    test('money of a voucher voided meanwhile cannot be applied', () async {
      final id = await stepsOneToFour();
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      final shown = txn('onacc1');
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      await expectLater(
          repo.allocateExcessAmount(
              txn: shown, invoice: inv(id), amountPkr: 150000),
          refusal('Not applied: $kOnAccount was voided.'));
      expect(inv(id).paidPkr, 100000);
    });
  });

  group('Take off (R5)', () {
    test('a bounced cheque, done right: taken off, then voided', () async {
      final id = await stepsOneToFour();
      final server = FakeServer();
      await server.run(() => repo.takeOffExcessAllocation(
          txn: txn('onacc1'),
          invoice: inv(id),
          books: const Books(closedThrough: '2026-11')));
      expect(inv(id).paidPkr, 100000);
      expect(inv(id).status, 'partial');
      expect(voucher('onacc1')['invoiceAllocations'], isEmpty);
      expect(excessTotalPkr(gill, txns()), 150000);
      expect(bank(), 250000, reason: 'nothing is posted');
      expect(statement(), 50000);
      expect(trial(), (debit: 450000, credit: 450000));
      await pumpEventQueue();
      expect(server.history.single, {
        'recordId': id,
        'number': kInv,
        'kind': 'invoice',
        'action': 'taken off',
        'note': 'Rs 150,000 from $kOnAccount taken off (Excess Amount)',
        'changes': [
          {'field': 'Paid', 'from': 'Rs 250,000', 'to': 'Rs 100,000'},
        ],
      });
      // A save of a fresh copy posts nothing.
      await resave(id);
      expect(txns().where((t) => t.refNo == kAdv), isEmpty);
      expect(bank(), 250000);
      // The voucher is an ordinary one again.
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      expect(statement(), 200000);
      expect(inv(id).balancePkr, 200000);
      expect(bank(), 100000);
    });

    test('takes the whole of one voucher off one invoice, and nothing else',
        () async {
      final id = await stepsOneToFour();
      // The same voucher applied twice to this invoice and once to another.
      voucher('onacc1')['invoiceAllocations'] = [
        {'invoiceNumber': kInv, 'amountPkr': 100000},
        {'invoiceNumber': 'MF-INV-261219-0009', 'amountPkr': 20000},
        {'invoiceNumber': kInv, 'amountPkr': 30000},
      ];
      store.docs['invoices/$id']!['paidPkr'] = 230000;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 100000);
      expect(voucher('onacc1')['invoiceAllocations'], [
        {'invoiceNumber': 'MF-INV-261219-0009', 'amountPkr': 20000},
      ]);
      expect(excessTotalPkr(gill, txns()), 130000);
      await expectLater(
          repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id)),
          refusal('Nothing from $kOnAccount is applied to $kInv any more.'));
      expect(inv(id).paidPkr, 100000);
    });

    test('Paid typed below the applied money earlier: the money still comes '
        'off, and Paid is what stays applied', () async {
      final id = await stepsOneToFour();
      put('cn', _creditNote(applied: [(invoiceNumber: kInv, amountPkr: 20000)]));
      store.docs['invoices/$id']!['paidPkr'] = 50000;
      voucher(txns().firstWhere((t) => t.refNo.contains('RCP')).id)['voided'] =
          true;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 20000);
      expect(inv(id).status, 'partial');
      expect(voucher('cn')['invoiceAllocations'], hasLength(1));
      // What stays could not be read: nothing is changed.
      store.readFails = (p) => p == 'parties';
      await expectLater(
          repo.takeOffExcessAllocation(txn: txn('cn'), invoice: inv(id)),
          refusal('Not taken off: the money applied to $kInv with Excess '
              'Amount could not be read just now. Try again in a minute.'));
      expect(inv(id).paidPkr, 20000);
    });

    test('works on a voucher voided before this release', () async {
      final id = await stepsOneToFour();
      voucher('onacc1')['voided'] = true;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 100000);
      expect(statement(), inv(id).balancePkr,
          reason: 'the invoice shows what is owed again');
    });

    test('two people take two vouchers off at once: Paid loses both', () async {
      final id = await stepsOneToFour();
      put('onacc2', FinTxn.fromMap('', {
        ...onAccount(amountPkr: 40000).toMap(),
        'refNo': 'MF-VCH-261220-000078',
      }));
      await repo.allocateExcessAmount(
          txn: txn('onacc2'), invoice: inv(id), amountPkr: 40000);
      expect(inv(id).paidPkr, 290000);
      await Future.wait([
        repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id)),
        repo.takeOffExcessAllocation(txn: txn('onacc2'), invoice: inv(id)),
      ]);
      expect(inv(id).paidPkr, 100000);
      expect((await resave(id)).reason, isEmpty);
      expect((bank(), statement()), (290000, 10000));
    });

    test('a receipt is corrected while its window was open across a Take off: '
        'Paid changes by the difference', () async {
      final id = await stepsOneToFour();
      const number = 'MF-RCP-261219-0001-P100000';
      var reads = 0;
      Future<void>? off;
      store.onRead = (_) {
        if (++reads == 3) {
          store.onRead = null;
          off = repo.takeOffExcessAllocation(
              txn: txn('onacc1'), invoice: inv(id));
        }
      };
      await repo.editReceipt(inv(number),
          amountPkr: 90000,
          method: 'Bank Transfer',
          paidAt: DateTime(2026, 12, 21));
      await off;
      expect((inv(id).paidPkr, inv(number).paidPkr), (90000, 90000));
      expect((await resave(id)).reason, isEmpty);
      expect((bank(), statement()), (240000, 60000));
      // Entry, receipt and Paid are one step: a failure changes none.
      final before = Map.of(store.docs);
      store.writeFails = (p) => p == 'invoices/$id';
      await expectLater(
          repo.editReceipt(inv(number),
              amountPkr: 80000,
              method: 'Cash',
              paidAt: DateTime(2026, 12, 21)),
          throwsA(isA<FirebaseException>()));
      expect(store.docs, before);
    });

    test('the only money received comes off: the invoice is unpaid', () async {
      seed();
      final id = await _withAdvance(0);
      put('onacc1', onAccount());
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 0);
      expect(inv(id).status, 'unpaid');
    });

    test('refused on a cancelled invoice and in a closed month', () async {
      final id = await stepsOneToFour();
      final before = Map.of(store.docs);
      final server = FakeServer();
      await server.run(() => expectLater(
          repo.takeOffExcessAllocation(
              txn: txn('onacc1'),
              invoice: inv(id),
              books: const Books(closedThrough: '2026-12')),
          refusal('$kOnAccount is dated 20 Dec 2026 and December 2026 is '
              'closed, so its money cannot be taken off. Ask the CEO to '
              'reopen December.')));
      expect(server.sent, isEmpty, reason: 'the repository asks no server');
      expect(store.docs, before);
      store.docs['invoices/$id']!['status'] = 'cancelled';
      await expectLater(
          repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id)),
          refusal('$kInv is cancelled and its money was refunded when it was '
              'cancelled, so nothing can be taken off it.'));
      expect(inv(id).paidPkr, 250000);
    });

    test('pressed twice at once, the money comes off once', () async {
      final id = await stepsOneToFour();
      final shown = inv(id);
      final results = await Future.wait([
        for (var i = 0; i < 2; i++)
          repo
              .takeOffExcessAllocation(txn: txn('onacc1'), invoice: shown)
              .then((_) => 'done', onError: (Object e) => '$e'),
      ]);
      expect(results.where((r) => r == 'done'), hasLength(1));
      expect(results.last, contains('is applied to $kInv any more'));
      expect(inv(id).paidPkr, 100000);
    });
  });

  group('The number of an applied note typed again (R6)', () {
    Future<void> note({num amount = 20000, bool credit = true, String party = 'AG1',
        String reason = 'discount'}) {
      final a = noteAccounts(credit: credit, vendor: false, dept: 'umrah');
      return repo.autoPost(
          voucher: VoucherType.journal,
          refNo: 'MF-CN-261220-101530',
          amountPkr: amount,
          debitAccountId: a.debit,
          creditAccountId: a.credit,
          description: '${credit ? 'Credit' : 'Debit'} note '
              'MF-CN-261220-101530 — Gill Travel: $reason',
          partyId: party,
          date: DateTime(2026, 12, 20));
    }

    setUp(() {
      seed();
      put('cn', _creditNote(applied: [(invoiceNumber: kInv, amountPkr: 20000)]));
    });

    const says = 'MF-CN-261220-101530 is applied to invoice $kInv with '
        'Excess Amount, so its amount, account and party cannot change. Give '
        'this note a new number, or take MF-CN-261220-101530 off that '
        'invoice first.';

    test('another amount or another party is refused', () async {
      final before = Map.of(voucher('cn'));
      await expectLater(note(amount: 12000), refusal(says));
      await expectLater(note(party: 'AG2'), refusal(says));
      expect(voucher('cn'), before);
    });

    test('a debit note under it is refused: the same amount and party, but '
        'the accounts swapped', () async {
      await expectLater(note(credit: false), refusal(says));
      expect(voucher('cn')['debitAccountId'], 'sales_umrah');
      expect(voucher('cn')['creditAccountId'], 'ar');
    });

    test('its narration may still be put right, and a note not applied is '
        'replaced as before', () async {
      await note(reason: 'late flight');
      expect(voucher('cn')['description'], contains('late flight'));
      put('cn', _creditNote());
      await note(amount: 12000);
      expect(voucher('cn')['amountPkr'], 12000);
    });
  });

  group('Deleting an invoice (R7)', () {
    test('refused while money is applied; allowed after Take off', () async {
      final id = await stepsOneToFour();
      await expectLater(
          repo.deleteInvoiceDoc(inv(id)),
          refusal('$kInv cannot be deleted yet: Rs 150,000 from $kOnAccount '
              'is applied to it with Excess Amount. Take it off first: open '
              'Invoices, press the row of $kInv (not Open), then the line '
              "'Applied with Excess Amount', then Take off. Then delete."));
      expect(store.docs, contains('invoices/$id'));
      expect(live(kInv), hasLength(1));
      store.readFails = (p) => p == 'parties';
      await expectLater(
          repo.deleteInvoiceDoc(inv(id)),
          refusal('Not deleted: the money applied with Excess Amount could '
              'not be checked. Try again.'));
      store.readFails = null;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      await repo.deleteInvoiceDoc(inv(id));
      expect(store.docs, isNot(contains('invoices/$id')));
    });

    test('a receipt is not deleted while what else is on its invoice cannot '
        'be read', () async {
      final id = await stepsOneToFour();
      final receipt = store
          .col('invoices')
          .firstWhere((e) => e.value['kind'] == 'receipt')
          .key
          .split('/')
          .last;
      final before = '${store.docs}';
      store.readFails = (p) => p == 'parties';
      await expectLater(
          repo.deleteInvoiceDoc(inv(receipt)),
          refusal('Not deleted: what else was received on '
              '${inv(id).number} could not be read just now. Try again in a '
              'minute.'));
      expect('${store.docs}', before);
      store.readFails = null;
      final paid = inv(id).paidPkr;
      final amount = inv(receipt).paidPkr;
      await repo.deleteInvoiceDoc(inv(receipt));
      expect(store.docs, isNot(contains('invoices/$receipt')));
      expect(inv(id).paidPkr, paid - amount);
    });

    test('a cancelled invoice is not checked: its money was refunded and '
        'cannot be taken off', () async {
      final id = await stepsOneToFour();
      store.docs['invoices/$id']!['status'] = 'cancelled';
      store.readFails = (p) => p == 'parties';
      await repo.deleteInvoiceDoc(inv(id));
      expect(store.docs, isNot(contains('invoices/$id')));
    });

    test('a cancelled invoice is deleted, and the money it paid back stays '
        'paid back', () async {
      seed();
      final id = await _withAdvance(30000);
      put('onacc1', onAccount());
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 180000);
      expect((bank(), statement()), (0, 0));
      final gone = await repo.deleteInvoiceDoc(inv(id));
      expect(store.docs, isNot(contains('invoices/$id')));
      expect(gone, 1, reason: 'the voided sale');
      expect(live('$kInv-REFUND'), hasLength(1));
      expect(live(kAdv), hasLength(1));
      expect((bank(), statement()), (0, 0));
    });
  });

  group('What the History says (R8)', () {
    test('a receipt is allocated, a credit note is credited', () async {
      final id = await stepsOneToFour();
      put('cn', _creditNote());
      put('onacc2', FinTxn.fromMap('', {...onAccount(amountPkr: 10000).toMap(), 'refNo': 'MF-VCH-261220-000078'}));
      final server = FakeServer();
      await server.run(() async {
        await repo.allocateExcessAmount(
            txn: txn('cn'), invoice: inv(id), amountPkr: 20000);
        await repo.allocateExcessAmount(
            txn: txn('onacc2'), invoice: inv(id), amountPkr: 10000);
      });
      await pumpEventQueue();
      expect([
        for (final h in server.history) (h['action'], h['note']),
      ], [
        (
          'credited',
          'Rs 20,000 credited from Credit note MF-CN-261220-101530 '
              '(Excess Amount)'
        ),
        (
          'payment',
          'Rs 10,000 allocated from excess payment MF-VCH-261220-000078'
        ),
      ]);
      expect(inv(id).paidPkr, 280000);
    });
  });
}
