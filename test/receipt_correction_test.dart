// What a correction of a receipt touches, and what stays (release 24 review:
// papers minors 15, 16, 17, 19, 21, 22, 23; screens minors 13, 14, 17; money
// finding 11).
//
// The receipt's OWN entry is corrected, never one somebody typed in Vouchers
// under its number. Paid follows the paper's figure to the corrected one and
// never goes below what the invoice's own entries and the money applied to
// it come to. A name that holds " via " or " · " keeps its middle in the
// ledger words, and the old reference is cut whole. Two invoices under one
// number: the receipt's account decides, or Paid is left alone and it is
// said. A deleted invoice does not come back from an open form. Money is
// applied only to an invoice of the account it was received on.
//
// The real AdminRepo on the in-memory Firestore.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_money_move.dart';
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

const _noor = Party(
  id: 'AG2',
  name: 'Noor Tours',
  type: 'agent',
  code: 'AG-0002',
  phone: '0300-8888888',
);

final _day = DateTime(2026, 12, 20);

Future<String> _invoice({
  String name = 'Gill Travel',
  num paid = 0,
  num total = 300000,
}) async {
  store.docs['parties/AG2'] = {..._noor.toMap()};
  return (await repo.saveInvoice(
    InvoiceDoc(
      number: kInv,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: name,
      agencyName: name,
      phone: '0300-7777777',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: total)],
      paidPkr: paid,
      paymentMethod: paid > 0 ? 'Bank Transfer' : null,
      createdAt: DateTime.utc(2026, 12, 19, 5),
    ),
  )).id;
}

Future<InvoiceDoc> _receive(
  String id,
  num amountPkr, {
  String method = 'Bank Transfer',
  String ref = '',
  String remarks = '',
}) => repo.recordInvoicePayment(
  inv(id),
  amountPkr: amountPkr,
  method: method,
  paidAt: _day,
  reference: ref,
  remarks: remarks,
  accountId: method == 'Cash' ? 'cash' : 'bank',
);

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

/// A receipt entry somebody typed in Vouchers under [ref], put before the
/// receipt's own entry so that a look-up finds it first.
void _typed(String ref, num amountPkr) {
  final own = live(ref).single;
  final kept = store.docs.remove('finTxns/${own.id}')!;
  put(
    'ZtypedByHand',
    FinTxn(
      voucher: VoucherType.receipt,
      date: _day,
      debitAccountId: 'cash',
      creditAccountId: 'ar_agents',
      amountPkr: amountPkr,
      partyId: 'AG1',
      description: 'Handed over with the passport',
      refNo: ref,
      createdBy: 'accounts@example.test',
    ),
  );
  store.docs['finTxns/${own.id}'] = kept;
}

num _cash() => txns()
    .where((t) => !t.voided)
    .fold<num>(
      0,
      (a, t) =>
          a +
          (t.debitAccountId == 'cash' ? t.amountPkr : 0) -
          (t.creditAccountId == 'cash' ? t.amountPkr : 0),
    );

Future<String> _said(Future<Object?> Function() step) async {
  try {
    await step();
    return 'ok';
  } on StateError catch (e) {
    return e.message;
  }
}

Future<void> _move(String id) async {
  final gone = edited(inv(id), {
    'agentId': 'AG2',
    'customerName': 'Noor Tours',
    'agencyName': 'Noor Tours',
    'phone': '0300-8888888',
  });
  final m = (await repo.moneyOnMovedInvoice(inv(id), gone))!;
  await repo.saveInvoiceWithMoney(
    m.invoiceAfter(gone, InvoiceMoneyAnswer.move),
    money: m,
    answer: InvoiceMoneyAnswer.move,
  );
}

void main() {
  setUpAll(installLedger);
  setUp(seed);

  group('Which entry a correction changes', () {
    test('the receipt\'s own entry, not one typed under its number', () async {
      final id = await _invoice();
      final n = (await _receive(id, 40000)).number;
      _typed(n, 5000);
      expect(bank(), 40000);
      expect(_cash(), 5000);
      await _correct(n, amountPkr: 45000);
      final own = live(n).where((t) => t.description.startsWith('AUTO'));
      expect(own.single.amountPkr, 45000);
      expect(txn('ZtypedByHand').amountPkr, 5000);
      expect(inv(id).paidPkr, 45000);
      expect(bank(), 45000);
      expect(_cash(), 5000);
    });

    test('a number with typed entries only has nothing to correct', () async {
      final id = await _invoice();
      final n = (await _receive(id, 40000)).number;
      _typed(n, 5000);
      store.docs.remove(
        'finTxns/${live(n).where((t) => t.description.startsWith('AUTO')).single.id}',
      );
      expect(
        await _said(() => _correct(n, amountPkr: 45000)),
        '$n has no entry of its own in the ledger: the entry under its '
        'number was typed in Vouchers, and it is not changed here. Delete the '
        'receipt and record the payment again.',
      );
      expect(txn('ZtypedByHand').amountPkr, 5000);
    });
  });

  group('Paid after a correction', () {
    test(
      'Paid typed down by hand to 0: it follows the ledger, never below',
      () async {
        final id = await _invoice();
        final n = (await _receive(id, 40000)).number;
        store.docs['invoices/$id'] = {
          ...store.docs['invoices/$id']!,
          'paidPkr': 0,
          'status': 'unpaid',
        };
        await _correct(n, amountPkr: 30000);
        expect(live(n).single.amountPkr, 30000);
        expect(inv(id).paidPkr, 30000);
        expect(inv(id).status, 'partial');
        expect(inv(id).balancePkr, 270000);
        expect(bank(), 30000);
      },
    );

    test(
      'a correction that once reached only the ledger is finished',
      () async {
        final id = await _invoice();
        final n = (await _receive(id, 40000)).number;
        final e = live(n).single.id;
        store.docs['finTxns/$e'] = {
          ...store.docs['finTxns/$e']!,
          'amountPkr': 45000,
        };
        expect(
          (inv(n).paidPkr, inv(id).paidPkr, bank()),
          (40000, 40000, 45000),
        );
        await _correct(n, amountPkr: 45000);
        expect(
          (inv(n).paidPkr, inv(id).paidPkr, bank()),
          (45000, 45000, 45000),
        );
        expect(inv(n).items.single.unitPkr, 45000);
        await _correct(n, amountPkr: 50000);
        expect(
          (inv(n).paidPkr, inv(id).paidPkr, bank()),
          (50000, 50000, 50000),
        );
      },
    );

    test('Paid that counts none of the applied money goes on so', () async {
      final id = await _invoice();
      final n = (await _receive(id, 40000)).number;
      put('onacc1', onAccount(amountPkr: 50000));
      await repo.allocateExcessAmount(
        txn: txn('onacc1'),
        invoice: inv(id),
        amountPkr: 50000,
      );
      expect(inv(id).paidPkr, 90000);
      // Put right by hand before there was Take off: Paid counts the receipt
      // alone.
      store.docs['invoices/$id'] = {
        ...store.docs['invoices/$id']!,
        'paidPkr': 40000,
        'status': 'partial',
      };
      await _correct(n, amountPkr: 30000);
      expect(inv(id).paidPkr, 30000);
    });
  });

  group('The words of a corrected receipt', () {
    test(
      'a name that holds "via" and "·", and a reference that holds "·"',
      () async {
        final id = await _invoice(name: 'Ali via Dubai · Sons');
        final n = (await _receive(id, 40000, ref: 'TT 5 · 6')).number;
        expect(
          live(n).single.description,
          'AUTO · Payment $kInv — Ali via Dubai · Sons via Bank Transfer · Ref: TT 5 · 6',
        );
        expect(inv(n).notes, 'Ref: TT 5 · 6');
        await _correct(n, amountPkr: 40000, method: 'Cash', reference: 'HBL-9');
        expect(
          live(n).single.description,
          'AUTO · Payment $kInv — Ali via Dubai · Sons via Cash · Ref: HBL-9',
        );
        expect(inv(n).notes, 'Ref: HBL-9');
        expect(inv(n).paymentMethod, 'Cash');
      },
    );

    test('the pure words', () {
      const said =
          'AUTO · Payment $kInv — Ali via Dubai · Sons via Bank '
          'Transfer · Ref: TT 5 · 6 · Paid by Nadia via Ali';
      expect(
        correctedPaymentWords(
          said,
          method: 'Cash',
          reference: 'B-2',
          name: 'Ali via Dubai · Sons',
          oldReference: 'TT 5 · 6',
        ),
        'Payment $kInv — Ali via Dubai · Sons via Cash · Ref: B-2 · Paid by '
        'Nadia via Ali',
      );
      expect(referenceInWords(said), 'TT 5 · 6');
      expect(referenceInWords('Payment $kInv — Ref: Ltd via Cash'), '');
      // A remark that begins with "Ref:" is not the reference.
      expect(
        notesWithReference('Ref: 9 of the slip', 'HBL-1', oldReference: ''),
        'Ref: HBL-1 · Ref: 9 of the slip',
      );
      expect(referenceInNotes('Paid by: Nadia · Ref: 9 of the slip'), '');
      expect(
        referenceInNotes('Ref: HBL-1 · Paid by: Nadia · Ref: 9 of the slip'),
        'HBL-1',
      );
      expect(
        notesWithReference(
          'Ref: TT 5 · 6 · Paid by: N',
          'B-2',
          oldReference: 'TT 5 · 6',
        ),
        'Ref: B-2 · Paid by: N',
      );
      // Without the old value, as the callers of this release's first days.
      expect(
        notesWithReference('Ref: TT-9 · Paid by: N', 'B-2'),
        'Ref: B-2 · Paid by: N',
      );
    });

    test('the amount refusal speaks in rupees with separators', () {
      expect(
        receiptEditError(
          amountPkr: 350000.5,
          oldAmountPkr: 300000,
          totalPkr: 300000,
          paidPkr: 300000,
        ),
        'That would make Rs 350,000.50 received on an invoice of Rs 300,000.',
      );
    });

    test('"Nothing was posted." is said once', () {
      final over = paymentAmountError(
        amountPkr: 60000,
        totalPkr: 300000,
        paidPkr: 250000,
        status: 'partial',
      )!;
      expect(andNothingPosted(over), over);
      expect(
        andNothingPosted(over).toLowerCase().split('nothing was posted'),
        hasLength(2),
      );
      final cancelled = paymentAmountError(
        amountPkr: 60000,
        totalPkr: 300000,
        paidPkr: 0,
        status: 'cancelled',
      )!;
      expect(andNothingPosted(cancelled), '$cancelled Nothing was posted.');
    });

    test('a payment already posted as money on account names the account', () {
      final receipt = InvoiceDoc.fromMap('r', {
        'number': '$kRcp-P40000',
        'kind': 'receipt',
        'customerName': 'Gill Travel',
        'paidPkr': 40000,
        'offInvoice': kInv,
        'notes': 'Ref: HBL-22',
      });
      expect(
        alreadyPostedText(
          [receipt],
          reference: 'HBL-22',
          method: 'Bank Transfer',
        ),
        'Rs 40,000 with reference HBL-22 is already on the account of Gill '
        'Travel (receipt $kRcp-P40000). If it is part of this payment, go back '
        'and post only what is not posted yet. Use Excess Amount to put the '
        'money on account on an invoice.',
      );
      final onInvoice = InvoiceDoc.fromMap('r2', {
        'number': '$kRcp-P40000',
        'kind': 'receipt',
        'customerName': 'Gill Travel',
        'paidPkr': 40000,
        'relatedNumber': kInv,
      });
      expect(
        alreadyPostedText(
          [onInvoice],
          reference: 'HBL-22',
          method: 'Bank Transfer',
        ),
        'Rs 40,000 with reference HBL-22 is already posted on $kInv (receipt '
        '$kRcp-P40000). If it is part of this payment, go back and post only '
        'what is not posted yet.',
      );
    });
  });

  group('Two desks', () {
    test(
      'the invoice moves with its money between the look-ups of a '
      'correction: the entry stays on the new account, or nothing changes',
      () async {
        for (var k = 1; k < 40; k++) {
          seed();
          final id = await _invoice();
          final n = (await _receive(id, 40000, ref: 'A')).number;
          var reads = 0;
          Future<String>? moved;
          store.onRead = (_) {
            if (moved == null && ++reads == k) moved = _said(() => _move(id));
          };
          final corrected = await _said(() => _correct(n, amountPkr: 30000));
          store.onRead = null;
          if (moved == null) break;
          final how = await moved!;
          final why = 'at read $k: move "$how", correction "$corrected"';
          // The correction may land first; the move's copy is then stale and
          // it is refused in words. Either way the entry, its paper and the
          // invoice are on one account, and Paid is what the entry holds.
          if (how != 'ok') {
            expect(how, contains('Nothing was saved'), reason: why);
          }
          final on = how == 'ok' ? 'AG2' : 'AG1';
          expect(inv(id).agentId, on, reason: why);
          expect(inv(n).agentId, on, reason: why);
          expect(live(n).single.partyId, on, reason: why);
          if (corrected == 'ok') {
            expect(live(n).single.amountPkr, 30000, reason: why);
          } else {
            expect(corrected, contains('Nothing was changed'), reason: why);
            expect(live(n).single.amountPkr, 40000, reason: why);
          }
          expect(live(n).single.amountPkr, inv(id).paidPkr, reason: why);
          expect(live(n).single.amountPkr, inv(n).paidPkr, reason: why);
        }
      },
    );
  });

  group('Two invoices under one number', () {
    Future<String> twin(String a, {String agent = 'AG2'}) async {
      store.docs['invoices/0twin'] = {
        ...inv(a).toMap(),
        'agentId': agent,
        if (agent == 'AG2') ...{
          'customerName': 'Noor Tours',
          'agencyName': 'Noor Tours',
          'phone': '0300-8888888',
        },
        'paidPkr': 90000,
        'status': 'partial',
      };
      return '0twin';
    }

    test('deleting a receipt without an entry lowers Paid on the receipt\'s '
        'own invoice only', () async {
      final a = await _invoice();
      final n = (await _receive(a, 40000)).number;
      final t = await twin(a);
      store.docs.remove('finTxns/${live(n).single.id}');
      String? note;
      await _boss.deleteInvoiceDoc(inv(n), said: (s) => note = s);
      expect(inv(a).paidPkr, 0);
      expect(inv(t).paidPkr, 90000);
      expect(note, isNull);
    });

    test('both on the account of the receipt: Paid is left alone, and it is '
        'said', () async {
      final a = await _invoice();
      final n = (await _receive(a, 40000)).number;
      final t = await twin(a, agent: 'AG1');
      store.docs.remove('finTxns/${live(n).single.id}');
      String? note;
      await _boss.deleteInvoiceDoc(inv(n), said: (s) => note = s);
      expect(inv(a).paidPkr, 40000);
      expect(inv(t).paidPkr, 90000);
      expect(
        note,
        '2 invoices carry the number $kInv and 2 of them are on the account '
        'of Gill Travel, so Paid was left as it is on all of them.',
      );
      expect(store.docs.containsKey('invoices/$n'), isFalse);
    });

    test('a correction with twins on the same account is refused', () async {
      final a = await _invoice();
      final n = (await _receive(a, 40000)).number;
      await twin(a, agent: 'AG1');
      // The entry names its invoice; an older one would not.
      final e = live(n).single.id;
      store.docs['finTxns/$e'] = {
        ...store.docs['finTxns/$e']!,
        'invoiceId': null,
      };
      expect(
        await _said(() => _correct(n, amountPkr: 30000)),
        startsWith('Not corrected: 2 invoices carry the number $kInv'),
      );
      expect(live(n).single.amountPkr, 40000);
    });
  });

  group('A deleted invoice does not come back', () {
    test('saved from a form that was open when the CEO deleted it', () async {
      final id = await _invoice(paid: 20000);
      final open = inv(id);
      expect(bank(), 20000);
      await _boss.deleteInvoiceDoc(inv(id));
      expect(bank(), 0);
      expect(
        await _said(
          () => repo.saveInvoice(
            edited(open, {'notes': 'x'}),
            existingId: id,
            paidWhenOpened: open.paidPkr,
          ),
        ),
        'The invoice was deleted in the meantime. Nothing was saved.',
      );
      expect(store.docs.containsKey('invoices/$id'), isFalse);
      expect(bank(), 0);
      expect(live(kInv), isEmpty);
    });

    test(
      'deleted in the second the save takes: no nameless leftover',
      () async {
        for (var k = 1; k < 30; k++) {
          seed();
          final id = await _invoice();
          final open = inv(id);
          var reads = 0;
          Future<String>? deleted;
          store.onRead = (_) {
            if (deleted == null && ++reads == k) {
              deleted = _said(() => _boss.deleteInvoiceDoc(open));
            }
          };
          final saved = await _said(
            () => repo.saveInvoice(
              edited(open, {'notes': 'x'}),
              existingId: id,
              paidWhenOpened: open.paidPkr,
            ),
          );
          store.onRead = null;
          if (deleted == null) break;
          final gone = await deleted!;
          final why = 'at read $k: save "$saved", delete "$gone"';
          final doc = store.docs['invoices/$id'];
          expect(doc == null || doc.containsKey('number'), isTrue, reason: why);
          if (doc == null) expect(live(kInv), isEmpty, reason: why);
        }
      },
    );

    test(
      'Excess Amount applied in the moment the CEO deletes the invoice',
      () async {
        for (var k = 1; k < 12; k++) {
          seed();
          final id = await _invoice();
          put('onacc1', onAccount(amountPkr: 50000));
          var reads = 0;
          Future<String>? deleted;
          store.onRead = (_) {
            if (deleted == null && ++reads == k) {
              deleted = _said(() => _boss.deleteInvoiceDoc(inv(id)));
            }
          };
          final applied = await _said(
            () => repo.allocateExcessAmount(
              txn: txn('onacc1'),
              invoice: inv(id),
              amountPkr: 30000,
            ),
          );
          store.onRead = null;
          if (deleted == null) break;
          final gone = await deleted!;
          final why = 'at read $k: apply "$applied", delete "$gone"';
          if (!store.docs.containsKey('invoices/$id')) {
            expect(txn('onacc1').invoiceAllocations, isEmpty, reason: why);
          } else {
            expect(
              txn('onacc1').invoiceAllocations.single.amountPkr,
              30000,
              reason: why,
            );
            expect(inv(id).paidPkr, 30000, reason: why);
          }
        }
      },
    );
  });

  group('Whose money goes on an invoice', () {
    test('money of another account is not applied to it', () async {
      final id = await _invoice();
      put(
        'noor',
        FinTxn.fromMap('noor', {
          ...onAccount(amountPkr: 90000).toMap(),
          'partyId': 'AG2',
          'refNo': 'MF-VCH-261220-000078',
          'description': 'Noor Tours deposit · via Bank Transfer',
        }),
      );
      expect(
        await _said(
          () => repo.allocateExcessAmount(
            txn: txn('noor'),
            invoice: inv(id),
            amountPkr: 20000,
          ),
        ),
        'Not applied: MF-VCH-261220-000078 is money of the agent Noor Tours '
        '(0300-8888888), and $kInv is on the account of the agent Gill '
        'Travel (0300-7777777). Money is applied only to an invoice of the '
        'account it was received on.',
      );
      expect(txn('noor').invoiceAllocations, isEmpty);
      expect(inv(id).paidPkr, 0);
    });

    test('money of the account the sale stands on is applied', () async {
      final id = await _invoice();
      put('onacc1', onAccount(amountPkr: 50000));
      await repo.allocateExcessAmount(
        txn: txn('onacc1'),
        invoice: inv(id),
        amountPkr: 20000,
      );
      expect(inv(id).paidPkr, 20000);
    });
  });
}
