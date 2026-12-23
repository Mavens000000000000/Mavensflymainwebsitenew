// Receipt numbers never repeat (rule R11), against the real AdminRepo on
// an in-memory Firestore.
//
// A receipt is numbered from what the invoice's Paid comes to with it:
// MF-RCP-…-P300000. Paid can go down again (money taken off with Excess
// Amount, a receipt voided or corrected, a lower Paid typed in the
// editor), and then a later, different payment comes to a number an
// earlier receipt already has. The ledger keeps one entry for a number, so
// the new payment replaced the old one: money received, and no trace of
// it. It now takes -2, -3 … behind the number.
//
// A payment that stopped half-way is the other case. Pressed again, it
// must finish under the number it took, and never be posted twice. The
// ledger entry, the receipt document and Paid are one step now; earlier
// versions wrote the entry first, and what they left behind is still there.
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

const _rcp = 'MF-RCP-261219-0001';
final _day = DateTime(2026, 12, 21);

/// Somebody else in Accounts, at another desk.
final _nida = AdminRepo(const StaffMember(
    email: 'nida@example.test',
    name: 'Nida Akram',
    department: Department.accounts));

/// An unpaid Rs 300,000 invoice of Gill Travel, and nothing else.
Future<String> _invoice(
    {num total = 300000, String number = kInv, bool fresh = true}) async {
  if (fresh) seed();
  final saved = await repo.saveInvoice(InvoiceDoc(
    number: number,
    partyType: 'b2b',
    agentId: 'AG1',
    customerName: 'Gill Travel',
    agencyName: 'Gill Travel',
    phone: '0300-7777777',
    dept: 'umrah',
    items: [InvoiceItem(title: 'Umrah package x 2', unitPkr: total)],
    createdAt: DateTime.utc(2026, 12, 19, 5),
  ));
  return saved.id;
}

/// Receives [amount] on the invoice as it stands now, or on [copy]: by
/// bank, with no reference, all on one day, so that nothing but the money
/// tells two payments apart.
Future<InvoiceDoc> _receive(String id, num amount,
        {InvoiceDoc? copy, String reference = '', DateTime? on, AdminRepo? by}) =>
    (by ?? repo).recordInvoicePayment(copy ?? inv(id),
        amountPkr: amount,
        method: 'Bank Transfer',
        paidAt: on ?? _day,
        reference: reference);

/// The invoice's receipts in the ledger: `-P300000-2 50000`, voided ones
/// with `void` behind them.
List<String> _receipts() => [
      for (final t in txns())
        if (t.voucher == VoucherType.receipt && t.refNo.startsWith(_rcp))
          '${t.refNo.substring(_rcp.length)} ${t.amountPkr}'
              '${t.voided ? ' void' : ''}',
    ]..sort();

/// Its receipt documents, by the same names.
List<String> _papers() => [
      for (final e in store.col('invoices'))
        if (e.value['kind'] == 'receipt')
          '${e.value['number']}'.replaceFirst(_rcp, ''),
    ]..sort();

/// Every rupee received is in the bank once, and saving the invoice again
/// changes nothing.
Future<void> _agrees(String id,
    {required num bankPkr, required num paidPkr}) async {
  expect(bank(), bankPkr);
  expect(inv(id).paidPkr, paidPkr);
  expect(trial().debit, trial().credit);
  final receipts = _receipts();
  await resave(id);
  expect(bank(), bankPkr, reason: 'after saving the invoice again');
  expect(live(kAdv), isEmpty);
  expect(_receipts(), receipts);
}

void main() {
  setUpAll(installLedger);
  setUp(() => store.clear());

  group('a different payment never takes the number of an earlier one', () {
    /// Rs 100,000 received, Rs 150,000 applied with Excess Amount, Rs
    /// 50,000 received, then the Rs 150,000 taken off again.
    Future<String> afterTakeOff() async {
      final id = await _invoice();
      await _receive(id, 100000);
      put('onacc1', onAccount());
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      await _receive(id, 50000);
      expect(_receipts(), ['-P100000 100000', '-P300000 50000']);
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 150000);
      return id;
    }

    test('Take off, then two new payments', () async {
      final id = await afterTakeOff();
      await _receive(id, 100000);
      // This one comes to Paid 300,000, the figure of the Rs 50,000 that
      // was received before the Take off.
      final last = await _receive(id, 50000);
      expect(last.number, '$_rcp-P300000-2');
      expect(_receipts(), [
        '-P100000 100000',
        '-P250000 100000',
        '-P300000 50000',
        '-P300000-2 50000',
      ]);
      expect(_papers(), ['-P100000', '-P250000', '-P300000', '-P300000-2']);
      // 100 + 50 + 100 + 50 received on it, 150 on account.
      await _agrees(id, bankPkr: 450000, paidPkr: 300000);
      expect(inv(id).status, 'paid');
      expect(statement(), -150000, reason: 'the money on account');
    });

    test('nothing of the earlier receipt is changed', () async {
      final id = await afterTakeOff();
      final entry = Map.of(
          txns().firstWhere((t) => t.refNo == '$_rcp-P300000').toMap());
      final paper = Map.of(store.docs['invoices/$_rcp-P300000']!);
      await _receive(id, 100000);
      await _receive(id, 50000,
          reference: 'MZN-9', on: DateTime(2026, 12, 22));
      expect(
          txns().firstWhere((t) => t.refNo == '$_rcp-P300000').toMap(), entry);
      expect(store.docs['invoices/$_rcp-P300000'], paper);
    });

    test('another amount under the number of an earlier one', () async {
      final id = await afterTakeOff();
      await _receive(id, 150000); // comes to 300,000 in one go
      expect(_receipts(),
          ['-P100000 100000', '-P300000 50000', '-P300000-2 150000']);
      await _agrees(id, bankPkr: 450000, paidPkr: 300000);
    });

    test('the same amounts twice, on one day, with nothing to tell them '
        'apart', () async {
      final id = await _invoice();
      put('onacc1', onAccount(amountPkr: 50000));
      await _receive(id, 50000);
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 50000);
      await _receive(id, 50000); // -P150000
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id)); // Paid 100,000
      await _receive(id, 50000); // comes to 150,000 again
      await _receive(id, 50000);
      expect(_receipts(), [
        '-P150000 50000',
        '-P150000-2 50000',
        '-P200000 50000',
        '-P50000 50000',
      ]);
      await _agrees(id, bankPkr: 250000, paidPkr: 200000);
    });

    test('a receipt corrected down, then the rest', () async {
      final id = await _invoice(total: 60000);
      final receipt = await _receive(id, 50000);
      await repo.editReceipt(inv(receipt.number),
          amountPkr: 40000, method: 'Bank Transfer', paidAt: _day);
      await _receive(id, 10000); // comes to 50,000 again
      expect(_receipts(), ['-P50000 40000', '-P50000-2 10000']);
      await _agrees(id, bankPkr: 50000, paidPkr: 50000);
    });

    test('Paid typed lower in the editor, another amount received since: '
        'the receipts already there are left alone', () async {
      final id = await _invoice();
      await _receive(id, 100000);
      await _receive(id, 200000);
      // Paid put down to 250,000 by hand, both receipts left as they were.
      store.docs['invoices/$id']!['paidPkr'] = 250000;
      await _receive(id, 50000);
      expect(_receipts(), [
        '-P100000 100000',
        '-P300000 200000',
        '-P300000-2 50000',
      ]);
      expect(bank(), 350000);
    });

    group('Paid does not count a receipt of the same amount, with other '
        'details: this payment or another one, only the clerk knows', () {
      Future<String> notCounted() async {
        final id = await _invoice();
        await _receive(id, 100000);
        // Typed back to 0 by hand; or, by an earlier version of the
        // console, never raised.
        store.docs['invoices/$id']!
          ..['paidPkr'] = 0
          ..['status'] = 'unpaid';
        final before = Map.of(store.docs);
        await expectLater(
            _receive(id, 100000, on: DateTime(2026, 12, 28)),
            refusal('Receipt $_rcp-P100000 of Rs 100,000 is in the ledger, but '
                'Paid on $kInv does not count it, so nothing was posted. Put '
                'that right first: if that money came in, set Paid on the '
                'invoice to Rs 100,000; if it did not, void that receipt. '
                'Then, if this is another payment, record it.'));
        expect(store.docs, before);
        return id;
      }

      test('the money came in: Paid is put right, and another payment takes '
          'the next number', () async {
        final id = await notCounted();
        await resave(id, {'paidPkr': 100000});
        expect(bank(), 100000);
        await _receive(id, 100000, on: DateTime(2026, 12, 28));
        expect(_receipts(), ['-P100000 100000', '-P200000 100000']);
        await _agrees(id, bankPkr: 200000, paidPkr: 200000);
      });

      test('it did not: the receipt is voided, and the payment takes -2',
          () async {
        final id = await notCounted();
        voucher(txns().last.id)['voided'] = true;
        await _receive(id, 100000, on: DateTime(2026, 12, 28));
        expect(_receipts(), ['-P100000 100000 void', '-P100000-2 100000']);
        await _agrees(id, bankPkr: 100000, paidPkr: 100000);
      });
    });
  });

  group('the number of a voided receipt is never used again', () {
    /// A returned cheque: its receipt voided, and Paid lowered by it.
    void returned(String id, String number, num amount) {
      final t = txns().firstWhere((t) => t.refNo == number);
      voucher(t.id)['voided'] = true;
      final d = store.docs['invoices/$id']!;
      d['paidPkr'] = (d['paidPkr'] as num) - amount;
    }

    test('the replacement cheque takes -2, the next one -3', () async {
      final id = await _invoice();
      await _receive(id, 40000);
      returned(id, '$_rcp-P40000', 40000);
      expect(bank(), 0);
      final second = await _receive(id, 40000);
      expect(second.number, '$_rcp-P40000-2');
      expect(_receipts(), ['-P40000 40000 void', '-P40000-2 40000']);
      await _agrees(id, bankPkr: 40000, paidPkr: 40000);

      returned(id, '$_rcp-P40000-2', 40000);
      final third = await _receive(id, 40000);
      expect(third.number, '$_rcp-P40000-3');
      expect(_receipts(),
          ['-P40000 40000 void', '-P40000-2 40000 void', '-P40000-3 40000']);
      await _agrees(id, bankPkr: 40000, paidPkr: 40000);
    });

    test('Mark paid after the plain receipt was voided', () async {
      final id = await _invoice();
      final first = await repo.markInvoicePaid(inv(id), 'Bank Transfer');
      expect(first.number, _rcp);
      returned(id, _rcp, 300000);
      store.docs['invoices/$id']!['status'] = 'unpaid';
      final second = await repo.markInvoicePaid(inv(id), 'Bank Transfer');
      expect(second.number, '$_rcp-P300000');
      expect(_receipts(), [' 300000 void', '-P300000 300000']);
      await _agrees(id, bankPkr: 300000, paidPkr: 300000);
      returned(id, '$_rcp-P300000', 300000);
      store.docs['invoices/$id']!['status'] = 'unpaid';
      final third = await repo.markInvoicePaid(inv(id), 'Bank Transfer');
      expect(third.number, '$_rcp-P300000-2');
      await _agrees(id, bankPkr: 300000, paidPkr: 300000);
    });

    test('an entry voided at that very moment stops the payment: nothing is '
        'written', () async {
      final id = await _invoice();
      const says = ' is a voided receipt, so nothing was posted. Open the '
          'invoice again and record the payment once more.';
      for (final (number, pay) in [
        ('$_rcp-P40000', () => _receive(id, 40000)),
        (_rcp, () => repo.markInvoicePaid(inv(id), 'Cash')),
      ]) {
        final before = store.docs.keys.toSet();
        // Posted and voided by somebody else after the number was chosen:
        // it is there when the entry is looked at where it is written.
        String? theirs;
        store.onRead = (p) {
          if (!p.startsWith('finTxns/')) return;
          store.onRead = null;
          theirs = p;
          store.docs[p] = {
            ...onAccount(amountPkr: 1).toMap(),
            'refNo': number,
            'invoiceId': id,
            'voided': true,
          };
        };
        await expectLater(pay(), refusal('$number$says'));
        expect(inv(id).paidPkr, 0);
        expect(_papers(), isEmpty);
        expect(store.docs.keys.toSet().difference(before), {theirs});
      }
    });
  });

  group('a payment that stopped half-way is finished, not posted twice', () {
    /// Only the ledger entry of the payment is there: what an earlier
    /// version left when the connection went after it.
    Future<void> stopsAfterTheEntry(Future<Object?> Function() pay) async {
      final before = {
        for (final e in store.col('invoices')) e.key: Map.of(e.value),
      };
      await pay();
      store.docs
        ..removeWhere((path, _) => path.startsWith('invoices/'))
        ..addAll(before);
    }

    test('now it stops with nothing written: the entry, the receipt and Paid '
        'are one step', () async {
      final id = await _invoice();
      final before = Map.of(store.docs);
      for (final fails in <bool Function(String)>[
        (p) => p.startsWith('finTxns/'),
        (p) => p == 'invoices/$_rcp-P100000',
        (p) => p == 'invoices/$id',
      ]) {
        store.writeFails = fails;
        await expectLater(
            _receive(id, 100000), throwsA(isA<FirebaseException>()));
        expect(store.docs, before);
      }
      store.writeFails = null;
      await _receive(id, 100000);
      expect(_receipts(), ['-P100000 100000']);
      expect(_papers(), ['-P100000']);
      await _agrees(id, bankPkr: 100000, paidPkr: 100000);
    });

    test('cancelled or paid by somebody else at that very moment: nothing is '
        'posted', () async {
      for (final (change, says) in [
        ({'status': 'cancelled'}, 'This invoice is cancelled'),
        ({'paidPkr': 250000}, 'That is more than the amount outstanding'),
      ]) {
        final id = await _invoice();
        store.onRead = (p) {
          if (!p.startsWith('finTxns/')) return;
          store.onRead = null;
          store.docs['invoices/$id'] = {
            ...store.docs['invoices/$id']!,
            ...change,
          };
        };
        await expectLater(
            _receive(id, 100000), refusal('$kInv: $says'));
        expect(_receipts(), isEmpty);
        expect(_papers(), isEmpty);
      }
    });

    test('pressed again', () async {
      final id = await _invoice();
      await stopsAfterTheEntry(() => _receive(id, 100000));
      expect(_receipts(), ['-P100000 100000']);
      expect(_papers(), isEmpty);
      expect(inv(id).paidPkr, 0);
      final receipt = await _receive(id, 100000);
      expect(receipt.number, '$_rcp-P100000');
      expect(_receipts(), ['-P100000 100000']);
      expect(_papers(), ['-P100000']);
      await _agrees(id, bankPkr: 100000, paidPkr: 100000);
    });

    test('the day after, with its reference written this time', () async {
      final id = await _invoice();
      await stopsAfterTheEntry(() => _receive(id, 100000));
      await _receive(id, 100000,
          on: DateTime(2026, 12, 22), reference: 'HBL-7');
      expect(_receipts(), ['-P100000 100000']);
      expect(txns().last.description, contains('HBL-7'));
      await _agrees(id, bankPkr: 100000, paidPkr: 100000);
    });

    test('stopped by an earlier version of the console, which had written '
        'its receipt document already', () async {
      final id = await _invoice();
      await _receive(id, 100000);
      // All but the last step: the invoice itself was not updated.
      store.docs['invoices/$id']!
        ..['paidPkr'] = 0
        ..['status'] = 'unpaid';
      final receipt = await _receive(id, 100000);
      expect(receipt.number, '$_rcp-P100000');
      expect(_receipts(), ['-P100000 100000']);
      await _agrees(id, bankPkr: 100000, paidPkr: 100000);
    });

    test('one that had taken -2 is finished under -2', () async {
      final id = await _invoice(total: 60000);
      final first = await _receive(id, 50000);
      await repo.editReceipt(inv(first.number),
          amountPkr: 40000, method: 'Bank Transfer', paidAt: _day);
      await stopsAfterTheEntry(() => _receive(id, 10000));
      expect(_receipts(), ['-P50000 40000', '-P50000-2 10000']);
      final again = await _receive(id, 10000);
      expect(again.number, '$_rcp-P50000-2');
      expect(_receipts(), ['-P50000 40000', '-P50000-2 10000']);
      await _agrees(id, bankPkr: 50000, paidPkr: 50000);
    });

    test('another payment came in between', () async {
      final id = await _invoice();
      await stopsAfterTheEntry(() => _receive(id, 50000));
      await _receive(id, 20000);
      expect(_receipts(), ['-P20000 20000', '-P50000 50000']);
      await _receive(id, 50000); // it would come to 70,000 now
      expect(_receipts(), ['-P20000 20000', '-P50000 50000']);
      await _agrees(id, bankPkr: 70000, paidPkr: 70000);
    });

    test('money was applied in between', () async {
      final id = await _invoice();
      put('onacc1', onAccount());
      await stopsAfterTheEntry(() => _receive(id, 50000));
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      await _receive(id, 50000);
      expect(_receipts(), ['-P50000 50000']);
      expect(inv(id).paidPkr, 200000);
      expect(bank(), 200000);
    });

    test('on an invoice that still counts a returned cheque', () async {
      // The cheque's receipt was voided before Paid could be lowered with
      // it. The replacement, of the same amount, stops half-way: by the
      // figures alone it looks counted already.
      final id = await _invoice();
      await _receive(id, 40000);
      voucher(txns().last.id)['voided'] = true;
      expect(inv(id).paidPkr, 40000);
      await stopsAfterTheEntry(() => _receive(id, 40000));
      expect(_receipts(), ['-P40000 40000 void', '-P80000 40000']);
      await _receive(id, 40000);
      expect(_receipts(), ['-P40000 40000 void', '-P80000 40000']);
      expect(bank(), 40000);
      expect(inv(id).paidPkr, 80000);
    });

    test('by somebody else: whoever posted the entry was not allowed to '
        'change the invoice', () async {
      final id = await _invoice();
      await stopsAfterTheEntry(() => _receive(id, 50000));
      expect(_receipts(), ['-P50000 50000']);
      expect(_papers(), isEmpty);
      expect(inv(id).paidPkr, 0);
      await _receive(id, 50000, by: _nida);
      expect(_receipts(), ['-P50000 50000']);
      await _agrees(id, bankPkr: 50000, paidPkr: 50000);
    });

    test('Mark paid', () async {
      final id = await _invoice();
      await stopsAfterTheEntry(
          () => repo.markInvoicePaid(inv(id), 'Bank Transfer'));
      expect(_receipts(), [' 300000']);
      final receipt = await repo.markInvoicePaid(inv(id), 'Bank Transfer');
      expect(receipt.number, _rcp);
      expect(_receipts(), [' 300000']);
      expect(inv(id).status, 'paid');
      await _agrees(id, bankPkr: 300000, paidPkr: 300000);
    });

    test('what is already received could not be read: refused, nothing is '
        'posted', () async {
      final id = await _invoice();
      await _receive(id, 50000);
      final before = Map.of(store.docs);
      store.readFails = (p) => p == 'finTxns';
      await expectLater(_receive(id, 50000), throwsA(anything));
      store.readFails = null;
      expect(store.docs, before);
    });
  });

  group('the same press twice', () {
    test('one after the other, from the same window', () async {
      final id = await _invoice();
      final shown = inv(id);
      final server = FakeServer();
      await server.run(() async {
        final first = await _receive(id, 50000, copy: shown);
        final second = await _receive(id, 50000, copy: shown);
        expect(second.number, first.number);
      });
      await pumpEventQueue();
      expect(_receipts(), ['-P50000 50000']);
      expect(server.history.where((h) => h['action'] == 'payment'),
          hasLength(1));
      await _agrees(id, bankPkr: 50000, paidPkr: 50000);
    });

    test('three at once', () async {
      final id = await _invoice();
      final shown = inv(id);
      await Future.wait([
        _receive(id, 50000, copy: shown),
        _receive(id, 50000, copy: shown),
        _receive(id, 50000, copy: shown),
      ]);
      expect(_receipts(), ['-P50000 50000']);
      expect(_papers(), ['-P50000']);
      await _agrees(id, bankPkr: 50000, paidPkr: 50000);
    });

    test('also when the number needs its -2', () async {
      final id = await _invoice(total: 60000);
      final first = await _receive(id, 50000);
      await repo.editReceipt(inv(first.number),
          amountPkr: 40000, method: 'Bank Transfer', paidAt: _day);
      final shown = inv(id);
      await Future.wait([
        _receive(id, 10000, copy: shown),
        _receive(id, 10000, copy: shown),
      ]);
      await _receive(id, 10000, copy: shown);
      expect(_receipts(), ['-P50000 40000', '-P50000-2 10000']);
      await _agrees(id, bankPkr: 50000, paidPkr: 50000);
    });

    test('two payments of one amount at one moment, from two desks: the '
        'second is told, and nothing is written over', () async {
      final id = await _invoice();
      final shown = inv(id);
      Object? said;
      await Future.wait([
        _receive(id, 50000, copy: shown, reference: 'HBL-1'),
        _receive(id, 50000, copy: shown, reference: 'HBL-2', by: _nida)
            .then<void>((_) {}, onError: (Object e) => said = e),
      ]);
      expect(
          said,
          isA<StateError>().having(
              (e) => e.message,
              'message',
              'Number $_rcp-P50000 was taken by another payment a moment ago, '
                  'so nothing was posted. Open the invoice again and record '
                  'the payment once more.'));
      expect(txns().last.description, contains('HBL-1'));
      expect(_receipts(), ['-P50000 50000']);
      expect(inv(id).paidPkr, 50000);
      // As it says: opened again, it is recorded under a number of its own.
      await _receive(id, 50000, reference: 'HBL-2', by: _nida);
      expect(_receipts(), ['-P100000 50000', '-P50000 50000']);
      await _agrees(id, bankPkr: 100000, paidPkr: 100000);
    });

    group('an entry that appears between choosing the number and posting', () {
      /// Puts [t] in the ledger after the number was chosen, just before
      /// the ledger is asked for it.
      void appears(FinTxn t) {
        var asked = 0;
        store.onRead = (p) {
          if (p == 'finTxns' && ++asked == 2) put('theirs', t);
        };
      }

      FinTxn theirs({bool voided = false}) => FinTxn(
            voucher: VoucherType.receipt,
            date: _day,
            debitAccountId: 'cash',
            creditAccountId: 'ar',
            amountPkr: 50000,
            refNo: '$_rcp-P50000',
            description: 'AUTO · Payment $kInv — Gill Travel via Cash',
            createdBy: 'nida@example.test',
            voided: voided,
          );

      test('somebody else\'s payment is not changed', () async {
        final id = await _invoice();
        appears(theirs());
        await expectLater(_receive(id, 50000),
            refusal('$_rcp-P50000 was taken by another payment a moment ago'));
        store.onRead = null;
        Map<String, dynamic> timeless(Map<String, dynamic> m) =>
            {...m}..remove('createdAt');
        expect(timeless(voucher('theirs')), timeless(theirs().toMap()));
        expect(inv(id).paidPkr, 0);
        expect(_papers(), isEmpty);
      });

      test('a voided one stops the payment', () async {
        final id = await _invoice();
        appears(theirs(voided: true));
        await expectLater(_receive(id, 50000),
            refusal('$_rcp-P50000 is a voided receipt, so nothing was posted.'));
        store.onRead = null;
        expect(_receipts(), ['-P50000 50000 void']);
        expect(inv(id).paidPkr, 0);
        expect(_papers(), isEmpty);
        // Recorded once more, it goes through under -2.
        await _receive(id, 50000);
        expect(_receipts(), ['-P50000 50000 void', '-P50000-2 50000']);
        await _agrees(id, bankPkr: 50000, paidPkr: 50000);
      });
    });

    test('two payments at once from two desks are both kept', () async {
      final id = await _invoice();
      final shown = inv(id);
      await Future.wait([
        _receive(id, 50000, copy: shown),
        _receive(id, 20000, copy: shown),
      ]);
      expect(_receipts(), ['-P20000 20000', '-P50000 50000']);
      await _agrees(id, bankPkr: 70000, paidPkr: 70000);
    });
  });

  group('a window opened before Paid changed', () {
    test('a payment on it is refused after a Take off, and posts nothing',
        () async {
      final id = await stepsOneToFour();
      final shown = inv(id);
      expect(shown.paidPkr, 250000);
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      final before = Map.of(store.docs);
      await expectLater(
          _receive(id, 50000, copy: shown),
          refusal('Paid on $kInv changed after the payment window was opened '
              '(Rs 250,000 then, Rs 100,000 now), for example by Excess '
              'Amount, Take off or another payment. Nothing was posted. Open '
              'the invoice again and record the payment once more.'));
      expect(store.docs, before);
      await expectLater(repo.markInvoicePaid(shown, 'Cash'),
          refusal('Paid on $kInv changed after the payment window was opened'));
      expect(store.docs, before);
      // Opened again, it goes through, and nothing is counted twice.
      await _receive(id, 50000);
      expect(inv(id).paidPkr, 150000);
      await _agrees(id, bankPkr: 300000, paidPkr: 150000);
    });

    test('the same amount came in from another desk: it is not taken for '
        'this one', () async {
      final id = await _invoice();
      final shown = inv(id);
      await _receive(id, 50000, by: _nida);
      // It is named, with what to do when more came in.
      await expectLater(_receive(id, 50000, copy: shown),
          refusal('Rs 50,000 by Bank Transfer is already on $kInv (receipt '
              '$_rcp-P50000). Nothing was posted this time. If more came in, '
              'record it once more.'));
      expect(_receipts(), ['-P50000 50000']);
    });

    test('nor is a payment just like it that I recorded a while ago', () async {
      final id = await _invoice();
      final shown = inv(id);
      final first = await _receive(id, 50000, copy: shown);
      store.docs['invoices/${first.number}']!['createdAt'] = DateTime.now()
          .subtract(const Duration(minutes: 10))
          .toUtc()
          .toIso8601String();
      final before = Map.of(store.docs);
      await expectLater(
          _receive(id, 50000, copy: shown),
          refusal('Rs 50,000 by Bank Transfer is already on $kInv (receipt '
              '$_rcp-P50000). Nothing was posted this time.'));
      expect(store.docs, before);
    });

    test('an invoice cancelled meanwhile takes no payment', () async {
      final id = await _invoice();
      final shown = inv(id);
      store.docs['invoices/$id']!['status'] = 'cancelled';
      await expectLater(_receive(id, 50000, copy: shown),
          refusal('This invoice is cancelled'));
      expect(_receipts(), isEmpty);
    });
  });

  group('one payment shared over several invoices', () {
    const group = 'MF-CRV-261221-101500';
    const second = 'MF-INV-261219-0002';
    const rcp2 = 'MF-RCP-261219-0002';

    Future<List<InvoiceDoc>> share(Map<String, num> shares,
            {Map<String, InvoiceDoc> copies = const {},
            String reference = 'HBL-22',
            num? received,
            AdminRepo? by}) =>
        (by ?? repo).recordCombinedPayment([
          for (final e in shares.entries)
            (invoice: copies[e.key] ?? inv(e.key), amountPkr: e.value),
        ],
            group: group,
            method: 'Bank Transfer',
            paidAt: _day,
            reference: reference,
            receivedPkr: received);

    List<String> of(String rcp) => [
          for (final t in txns())
            if (t.voucher == VoucherType.receipt && t.refNo.startsWith(rcp))
              '${t.refNo.substring(rcp.length)} ${t.amountPkr}',
        ]..sort();

    test('after a Take off a share takes its -2, and the shares stay one '
        'receipt', () async {
      final a = await _invoice();
      final b = await _invoice(number: second, fresh: false);
      put('onacc1', onAccount());
      await _receive(a, 100000);
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(a), amountPkr: 150000);
      await _receive(a, 50000);
      await repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(a));
      await _receive(a, 100000); // Paid 250,000
      final made = await share({a: 50000, b: 70000});
      expect([for (final r in made) r.number],
          ['$_rcp-P300000-2', '$rcp2-P70000']);
      expect([for (final r in made) r.receiptGroup], [group, group]);
      expect(of(rcp2), ['-P70000 70000']);
      expect(bank(), 100000 + 150000 + 50000 + 100000 + 120000);
      expect(inv(a).paidPkr, 300000);
      expect(inv(b).paidPkr, 70000);
    });

    /// The first share is posted, the second stops: with nothing of it in
    /// the ledger, or after its entry, as an earlier version could leave it
    /// ([entryToo]).
    Future<void> stopsAtTheSecond(String a, String b, {bool entryToo = false}) async {
      if (entryToo) {
        final unpaid = Map.of(store.docs['invoices/$b']!);
        await share({a: 40000, b: 70000});
        store.docs['invoices/$b'] = unpaid;
        store.docs.removeWhere((p, _) => p.startsWith('invoices/$rcp2'));
      } else {
        store.writeFails = (p) => p == 'invoices/$b';
        await expectLater(
            share({a: 40000, b: 70000}),
            throwsA(isA<CombinedPaymentStopped>()
                .having(
                    (e) => e.message,
                    'message',
                    'Rs 40,000 is posted on $kInv. Rs 70,000 is not posted '
                        'yet: the connection failed at $second. Press Post '
                        'payment again; what is posted is not posted twice.')
                .having((e) => [for (final r in e.posted) r.number], 'posted',
                    ['$_rcp-P40000'])));
        store.writeFails = null;
      }
      expect(of(_rcp), ['-P40000 40000']);
      expect(inv(a).paidPkr, 40000);
      expect(of(rcp2), entryToo ? ['-P70000 70000'] : isEmpty);
    }

    for (final entryToo in [false, true]) {
      test('it stops at the second invoice${entryToo ? ', half-way' : ''}: '
          'pressed again, no share is posted twice', () async {
        final a = await _invoice();
        final b = await _invoice(number: second, fresh: false);
        final old = {a: inv(a), b: inv(b)};
        if (entryToo) await stopsAtTheSecond(a, b, entryToo: true);
        final server = FakeServer();
        await server.run(() async {
          if (!entryToo) await stopsAtTheSecond(a, b);
          // The list has moved on: the first invoice shows its Rs 40,000.
          final made = await share({a: 40000, b: 70000});
          expect([for (final r in made) r.number],
              ['$_rcp-P40000', '$rcp2-P70000']);
          expect(of(_rcp), ['-P40000 40000']);
          expect(of(rcp2), ['-P70000 70000']);
          expect(bank(), 110000);
          expect((inv(a).paidPkr, inv(b).paidPkr), (40000, 70000));
          // And once more, from a list that had not moved on.
          await share({a: 40000, b: 70000}, copies: old);
          expect(bank(), 110000);
          expect((inv(a).paidPkr, inv(b).paidPkr), (40000, 70000));
        });
        await pumpEventQueue();
        // Each share is in the history of its invoice once.
        expect([for (final h in server.history) h['number']]..sort(),
            [if (!entryToo) kInv, second]);
      });
    }

    test('what is typed was changed after it stopped: what is posted is '
        'said, and nothing more is posted', () async {
      final a = await _invoice();
      final b = await _invoice(number: second, fresh: false);
      await stopsAtTheSecond(a, b);
      final before = Map.of(store.docs);
      const says = 'Rs 40,000 is already posted on $kInv (receipt '
          '$_rcp-P40000) from the last time Post was pressed, and what is '
          'typed now differs from it. Nothing was posted this time. Close '
          'this window, open it again and post only what is still missing.';
      await expectLater(share({a: 60000, b: 50000}), refusal(says));
      expect(store.docs, before);
      await expectLater(
          share({a: 40000, b: 70000}, reference: 'HBL-23'), refusal(says));
      expect(store.docs, before);
      // The rest alone goes through, on the same receipt.
      await share({b: 70000}, reference: 'HBL-23');
      expect(of(_rcp), ['-P40000 40000']);
      expect(of(rcp2), ['-P70000 70000']);
      expect(bank(), 110000);
    });

    test('a share that paid its invoice in full is not in the list any more: '
        'the payment shared out over the rest is refused', () async {
      final a = await _invoice(total: 50000);
      final b = await _invoice(number: second, fresh: false);
      final shown = {a: inv(a), b: inv(b)};
      store.writeFails = (p) => p == 'invoices/$b';
      await expectLater(share({a: 50000, b: 60000}, received: 110000),
          throwsA(isA<CombinedPaymentStopped>()));
      store.writeFails = null;
      expect((inv(a).status, bank()), ('paid', 50000));
      final before = Map.of(store.docs);
      await expectLater(
          share({b: 110000}, received: 110000),
          refusal('Rs 50,000 of receipt $group is already posted on $kInv. '
              'With the Rs 110,000 sent now it would be more than the '
              'Rs 110,000 received, so nothing was posted this time. Close '
              'this window, open it again and post only what is not posted '
              'yet.'));
      expect(store.docs, before);
      // The same shares carry on, from the copies they were typed on.
      await share({a: 50000, b: 60000}, copies: shown, received: 110000);
      expect(bank(), 110000);
      expect((inv(a).paidPkr, inv(b).paidPkr), (50000, 60000));
    });

    test('nor is it refused for what it does not hold: the rest alone, a '
        'voided share, somebody else\'s payment of that second', () async {
      final a = await _invoice(total: 50000);
      final b = await _invoice(number: second, fresh: false);
      await share({a: 50000}, received: 110000);
      await share({b: 60000}, received: 110000);
      expect(bank(), 110000);

      final c = await _invoice(total: 50000);
      final d = await _invoice(number: second, fresh: false);
      await share({c: 50000}, by: _nida);
      await share({d: 110000}, received: 110000);
      expect(bank(), 160000);

      final e = await _invoice(total: 50000);
      final f = await _invoice(number: second, fresh: false);
      await share({e: 50000});
      voucher(txns().last.id)['voided'] = true;
      await share({f: 110000}, received: 110000);
      expect(bank(), 110000);
    });

    test('it stops at the first invoice: nothing is said to be posted',
        () async {
      final a = await _invoice();
      final b = await _invoice(number: second, fresh: false);
      for (final (code, why) in [
        ('unavailable', 'the connection failed'),
        ('permission-denied', 'the database refused it'),
      ]) {
        store.writeFails = (p) => p == 'invoices/$a'
            ? throw FirebaseException(plugin: 'cloud_firestore', code: code)
            : false;
        await expectLater(
            share({a: 40000, b: 70000}),
            throwsA(isA<CombinedPaymentStopped>()
                .having(
                    (e) => e.message,
                    'message',
                    'Rs 110,000 is not posted yet: $why at $kInv. Press Post '
                        'payment again; what is posted is not posted twice.')
                .having((e) => e.posted, 'posted', isEmpty)));
      }
      expect(bank(), 0);
    });

    test('one share on an old Paid stops all of them before the first is '
        'posted', () async {
      final a = await _invoice();
      final b = await _invoice(number: second, fresh: false);
      final shown = inv(b);
      await _receive(b, 10000);
      final before = Map.of(store.docs);
      await expectLater(share({a: 40000, b: 70000}, copies: {b: shown}),
          refusal('Paid on $second changed after the payment window was opened '
              '(Rs 0 then, Rs 10,000 now), for example by Excess Amount, Take '
              'off or another payment. Nothing was posted this time. Close '
              'this window, open it again and post only what is not posted '
              'yet.'));
      expect(store.docs, before);
    });
  });

  test('deleting a receipt takes its own entry, not those that begin with '
      'its number', () async {
    final id = await _invoice();
    await _receive(id, 5000); // -P5000
    await _receive(id, 45000); // -P50000
    await _receive(id, 0.5); // -P50000.5
    store.docs['invoices/$id']!['paidPkr'] = 0;
    await _receive(id, 5000, on: DateTime(2026, 12, 28)); // -P5000-2
    expect(_receipts(),
        ['-P5000 5000', '-P5000-2 5000', '-P50000 45000', '-P50000.5 0.5']);
    await repo.deleteInvoiceDoc(inv('$_rcp-P5000'));
    expect(_receipts(),
        ['-P5000-2 5000', '-P50000 45000', '-P50000.5 0.5']);
    expect(_papers(), ['-P5000-2', '-P50000', '-P50000.5']);
    // An invoice still takes everything under its number with it.
    await repo.deleteInvoiceDoc(inv(id));
    expect(live(kInv), isEmpty);
  });

  test('a receipt numbered -2 is found and corrected like any other',
      () async {
    final id = await _invoice(total: 60000);
    final first = await _receive(id, 50000);
    await repo.editReceipt(inv(first.number),
        amountPkr: 40000, method: 'Bank Transfer', paidAt: _day);
    final second = await _receive(id, 10000);
    // An old entry without the invoice's id, on a document that does not
    // name its invoice: the receipt's number alone leads there.
    voucher(txns().firstWhere((t) => t.refNo == second.number).id)
        .remove('invoiceId');
    final paper = inv(second.number);
    final bare = InvoiceDoc.fromMap(
        paper.id, {...paper.toMap()}..remove('relatedNumber'));
    expect((await repo.receiptInLedger(bare)).invoice?.id, id);
    await repo.editReceipt(bare,
        amountPkr: 15000, method: 'Bank Transfer', paidAt: _day);
    expect(_receipts(), ['-P50000 40000', '-P50000-2 15000']);
    expect(inv(id).paidPkr, 55000);
  });
}
