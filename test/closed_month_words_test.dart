// A closed month is said in words before the database refuses (release 24
// review: screens minor 5, papers minor 13).
//
// Excess Amount, Receive payment, Void entry and the CEO's delete of a receipt
// or of an invoice of a closed month refuse with the sentence Take off and
// Edit receipt say: "<Month> is closed. Ask the CEO to reopen the month."
// Nothing is written. The database refused the first three too, and the clerk
// read "Your account does not have permission for this action", which sent
// them to the wrong person; the CEO's delete went through without a word.
//
// The real AdminRepo on the in-memory Firestore.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'support/gill_ledger.dart';

const _ceo = StaffMember(
  email: 'ceo@example.test',
  name: 'The owner',
  department: Department.superAdmin,
);
final _boss = AdminRepo(_ceo);

const _closed = 'November 2026 is closed. Ask the CEO to reopen the month.';
final _november = DateTime(2026, 11, 20);
final _december = DateTime(2026, 12, 20);

void _closeNovember() => store.docs['settings/books'] = {
  'closedThrough': '2026-11',
  'closedUntilIso': '2026-11-30T19:00:00.000Z',
};

Future<String> _invoice({DateTime? at, num paid = 0}) async =>
    (await repo.saveInvoice(
      InvoiceDoc(
        number: kInv,
        partyType: 'b2b',
        agentId: 'AG1',
        customerName: 'Gill Travel',
        agencyName: 'Gill Travel',
        phone: '0300-7777777',
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah package', unitPkr: 300000)],
        paidPkr: paid,
        paymentMethod: paid > 0 ? 'Bank Transfer' : null,
        createdAt: at ?? DateTime.utc(2026, 12, 19, 5),
      ),
    )).id;

Future<InvoiceDoc> _receive(String id, num amountPkr, {DateTime? on}) =>
    repo.recordInvoicePayment(
      inv(id),
      amountPkr: amountPkr,
      method: 'Bank Transfer',
      paidAt: on ?? _december,
      accountId: 'bank',
    );

/// Money on account received on [on].
void _deposit(String id, num amountPkr, {required DateTime on}) => put(
  id,
  FinTxn.fromMap(id, {
    ...onAccount(amountPkr: amountPkr).toMap(),
    'date': on.toUtc().toIso8601String(),
    'refNo': 'MF-VCH-261120-000011',
  }),
);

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

  test('the one sentence', () {
    expect(
      closedMonthText('Not voided', 'November 2026'),
      'Not voided: November 2026 is closed. Ask the CEO to reopen the month.',
    );
  });

  group('Excess Amount', () {
    test('money received in a closed month is not applied', () async {
      final id = await _invoice();
      _deposit('nov', 40000, on: _november);
      _closeNovember();
      expect(
        await _said(
          () => repo.allocateExcessAmount(
            txn: txn('nov'),
            invoice: inv(id),
            amountPkr: 40000,
          ),
        ),
        'Not applied: $_closed',
      );
      expect(txn('nov').invoiceAllocations, isEmpty);
      expect(inv(id).paidPkr, 0);
    });

    test('money of an open month is applied as before', () async {
      final id = await _invoice();
      _deposit('dec', 40000, on: _december);
      _closeNovember();
      await repo.allocateExcessAmount(
        txn: txn('dec'),
        invoice: inv(id),
        amountPkr: 40000,
      );
      expect(inv(id).paidPkr, 40000);
    });
  });

  group('Receive payment', () {
    test('a payment dated in a closed month is not recorded', () async {
      final id = await _invoice();
      _closeNovember();
      expect(
        await _said(() => _receive(id, 40000, on: _november)),
        'Not recorded: $_closed',
      );
      expect(live('$kRcp-P40000'), isEmpty);
      expect(inv(id).paidPkr, 0);
      expect(bank(), 0);
    });

    test('a combined payment dated in a closed month posts nothing', () async {
      final id = await _invoice();
      _closeNovember();
      expect(
        await _said(
          () => repo.recordCombinedPayment(
            [(invoice: inv(id), amountPkr: 40000)],
            group: 'MF-CRV-261120-0001',
            method: 'Bank Transfer',
            paidAt: _november,
            accountId: 'bank',
          ),
        ),
        'Not recorded: $_closed',
      );
      expect(txns().where((t) => t.voucher == VoucherType.receipt), isEmpty);
      expect(inv(id).paidPkr, 0);
    });

    test('a payment of an open month goes through', () async {
      final id = await _invoice();
      _closeNovember();
      await _receive(id, 40000);
      expect(inv(id).paidPkr, 40000);
    });
  });

  group('Void entry', () {
    test(
      'an entry of a closed month is neither voided nor brought back',
      () async {
        final id = await _invoice(at: DateTime.utc(2026, 11, 10, 5));
        final n = (await _receive(id, 40000, on: _november)).number;
        final entry = live(n).single;
        _closeNovember();
        expect(
          await _said(
            () => repo.saveDoc('finTxns', entry.id, {'voided': true}),
          ),
          'Not voided: $_closed',
        );
        expect(live(n).single.voided, isFalse);
        store.docs['finTxns/${entry.id}']!['voided'] = true;
        expect(
          await _said(
            () => repo.saveDoc('finTxns', entry.id, {'voided': false}),
          ),
          'Not brought back: $_closed',
        );
        expect(txn(entry.id).voided, isTrue);
        // Several lines at once, as a journal is voided.
        expect(
          await _said(() => repo.refuseVoidInClosedMonth([entry])),
          'Not voided: $_closed',
        );
      },
    );

    test('an entry of an open month is voided as before', () async {
      final id = await _invoice();
      final n = (await _receive(id, 40000)).number;
      _closeNovember();
      await repo.saveDoc('finTxns', live(n).single.id, {'voided': true});
      expect(txns().where((t) => t.refNo == n).single.voided, isTrue);
    });

    test('a voucher of several lines of a closed month is not voided, in '
        'words, by the one check the Vouchers screen makes', () async {
      final id = await _invoice(at: DateTime.utc(2026, 11, 10, 5));
      final n = (await _receive(id, 40000, on: _november)).number;
      _deposit('nov2', 1000, on: _november);
      _deposit('dec2', 1000, on: _december);
      _closeNovember();
      // The lines of one journal, written together in one batch after this.
      expect(
        await _said(
          () => repo.refuseVoidWhileApplied([live(n).single, txn('nov2')]),
        ),
        'Not voided: $_closed',
      );
      expect(live(n).single.voided, isFalse);
      expect(txn('nov2').voided, isFalse);
      // Lines of an open month pass as before.
      expect(
        await _said(() => repo.refuseVoidWhileApplied([txn('dec2')])),
        'ok',
      );
    });
  });

  group("The CEO's delete", () {
    test('a receipt of a closed month stays', () async {
      final id = await _invoice(at: DateTime.utc(2026, 11, 10, 5));
      final n = (await _receive(id, 40000, on: _november)).number;
      _closeNovember();
      expect(
        await _said(() => _boss.deleteInvoiceDoc(inv(n))),
        'Not deleted: $_closed',
      );
      expect(live(n), hasLength(1));
      expect(store.docs.containsKey('invoices/$n'), isTrue);
      expect(inv(id).paidPkr, 40000);
      expect(bank(), 40000);
    });

    test('an invoice of a closed month with an advance stays', () async {
      final id = await _invoice(at: DateTime.utc(2026, 11, 10, 5), paid: 50000);
      expect(bank(), 50000);
      _closeNovember();
      expect(
        await _said(() => _boss.deleteInvoiceDoc(inv(id))),
        'Not deleted: $_closed',
      );
      expect(store.docs.containsKey('invoices/$id'), isTrue);
      expect(live(kInv), hasLength(1));
      expect(live(kAdv), hasLength(1));
      expect(bank(), 50000);
    });

    test('a receipt and an invoice of an open month go as before', () async {
      final id = await _invoice(paid: 50000);
      final n = (await _receive(id, 40000)).number;
      _closeNovember();
      expect(await _boss.deleteInvoiceDoc(inv(n)), 1);
      expect(inv(id).paidPkr, 50000);
      expect(await _boss.deleteInvoiceDoc(inv(id)), 2);
      expect(store.docs.containsKey('invoices/$id'), isFalse);
      expect(bank(), 0);
    });
  });
}
