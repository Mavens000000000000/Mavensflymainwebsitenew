// Two people at one invoice at the same moment, against the real AdminRepo
// on the in-memory Firestore.
//
// The second step starts after the first has made k reads, for every k.
// Whatever order the database makes of the two, the books must come out as
// if one had been done after the other: Paid is what its receipts, the
// money applied to it and its advance come to, and the statement owes what
// the invoice still asks for, less what is waiting on the account.
//
// Before this, a Take off that landed during a save put its money into the
// bank a second time, at every one of the moments.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

const _receipt = 'MF-RCP-261219-0001-P130000';

/// An invoice of Rs 350,000: Rs 30,000 of advance, Rs 100,000 received on
/// it, Rs 100,000 and Rs 50,000 applied, and Rs 40,000 more waiting on the
/// account.
Future<String> _books() async {
  seed();
  final id = (await repo.saveInvoice(InvoiceDoc(
    number: kInv,
    partyType: 'b2b',
    agentId: 'AG1',
    customerName: 'Gill Travel',
    agencyName: 'Gill Travel',
    phone: '0300-7777777',
    dept: 'umrah',
    items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 350000)],
    paidPkr: 30000,
    status: 'partial',
    paymentMethod: 'Bank Transfer',
    createdAt: DateTime.utc(2026, 12, 19, 5),
  )))
      .id;
  await repo.recordInvoicePayment(inv(id),
      amountPkr: 100000,
      method: 'Bank Transfer',
      paidAt: DateTime(2026, 12, 19),
      reference: 'HBL-1');
  for (final (i, amount) in [100000, 50000, 40000].indexed) {
    put('onacc${i + 1}', FinTxn.fromMap('', {
      ...onAccount(amountPkr: amount).toMap(),
      'refNo': 'MF-VCH-261220-00007${i + 7}',
    }));
  }
  await repo.allocateExcessAmount(
      txn: txn('onacc1'), invoice: inv(id), amountPkr: 100000);
  await repo.allocateExcessAmount(
      txn: txn('onacc2'), invoice: inv(id), amountPkr: 50000);
  return id;
}

/// What the figures ought to be after the steps that went through.
class _Want {
  num receipts = 100000, applied = 150000, advance = 30000, waiting = 40000;
  bool cancelled = false;
}

/// [once]: done by both, it still happened once, or is another step.
typedef _Step = ({
  String name,
  bool once,
  Future<Object?> Function(String id) run,
  void Function(_Want w) did,
});

final _steps = <_Step>[
  (
    name: 'save another phone number',
    once: false,
    run: (id) => repo.saveInvoice(edited(inv(id), {'phone': '0300-1'}),
        existingId: id, paidWhenOpened: inv(id).paidPkr),
    did: (w) {},
  ),
  (
    name: 'type Rs 10,000 more of advance',
    once: true,
    run: (id) {
      final d = inv(id);
      return repo.saveInvoice(edited(d, {'paidPkr': d.paidPkr + 10000}),
          existingId: id, paidWhenOpened: d.paidPkr);
    },
    did: (w) => w.advance += 10000,
  ),
  (
    name: 'take the advance out',
    once: true,
    run: (id) {
      final d = inv(id);
      return repo.saveInvoice(edited(d, {'paidPkr': d.paidPkr - 30000}),
          existingId: id, paidWhenOpened: d.paidPkr);
    },
    did: (w) => w.advance -= 30000,
  ),
  (
    name: 'take Rs 100,000 off',
    once: false,
    run: (id) =>
        repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id)),
    did: (w) => w
      ..applied -= 100000
      ..waiting += 100000,
  ),
  (
    name: 'take Rs 50,000 off',
    once: false,
    run: (id) =>
        repo.takeOffExcessAllocation(txn: txn('onacc2'), invoice: inv(id)),
    did: (w) => w
      ..applied -= 50000
      ..waiting += 50000,
  ),
  (
    name: 'apply Rs 40,000',
    once: false,
    run: (id) => repo.allocateExcessAmount(
        txn: txn('onacc3'), invoice: inv(id), amountPkr: 40000),
    did: (w) => w
      ..applied += 40000
      ..waiting -= 40000,
  ),
  (
    name: 'receive Rs 15,000',
    once: true,
    run: (id) => repo.recordInvoicePayment(inv(id),
        amountPkr: 15000,
        method: 'Bank Transfer',
        paidAt: DateTime(2026, 12, 21),
        reference: 'HBL-2'),
    did: (w) => w.receipts += 15000,
  ),
  (
    name: 'correct the receipt to Rs 90,000',
    once: true,
    run: (id) => repo.editReceipt(inv(_receipt),
        amountPkr: 90000,
        method: 'Bank Transfer',
        paidAt: DateTime(2026, 12, 21)),
    did: (w) => w.receipts -= 10000,
  ),
  (
    name: 'cancel it with a refund',
    once: false,
    run: (id) => repo.cancelInvoiceDoc(inv(id),
        refund: true, refundPkr: inv(id).paidPkr),
    did: (w) => w.cancelled = true,
  ),
];

void main() {
  setUpAll(installLedger);

  /// Why it was refused, or else what the operator is told; both null when
  /// it is simply done.
  Future<({Object? refused, String? told})> outcome(Future<Object?> step) =>
      step.then(
          (r) => (
                refused: null,
                told: r is InvoiceSaveResult && r.reason.isNotEmpty
                    ? r.reason
                    : null,
              ),
          onError: (Object e) => (refused: e, told: null));

  // An advance typed in Paid is posted some steps after the invoice was
  // saved. An invoice cancelled in between, or an entry another save has
  // voided or not posted yet, stops it, and the one who saved is told.
  // Nowhere else may a note stand for books that are wrong.
  bool typed(_Step s) => s.name.contains('advance');
  bool mayBeTold(_Step a, _Step b) =>
      typed(a) && (typed(b) || b.name.startsWith('cancel')) ||
      typed(b) && a.name.startsWith('cancel');

  for (final a in _steps) {
    test('${a.name}, while somebody else does something', () async {
      final wrong = <String>[];
      var runs = 0;
      await FakeServer().run(() async {
        for (final b in _steps) {
          if (identical(a, b) && a.once) continue;
          // A receipt may be corrected after the refund as well as before
          // it, and the statement then owes the difference.
          if ({a.name.split(' ').first, b.name.split(' ').first}
              .containsAll({'correct', 'cancel'})) {
            continue;
          }
          for (var k = 1;; k++) {
            final id = await _books();
            var reads = 0;
            Future<({Object? refused, String? told})>? second;
            store.onRead = (_) {
              if (++reads == k) {
                store.onRead = null;
                second = outcome(b.run(id));
              }
            };
            final first = await outcome(a.run(id));
            store.onRead = null;
            if (second == null) break; // the first was over before
            final other = await second!;
            runs++;
            await pumpEventQueue();

            final want = _Want();
            if (first.refused == null) a.did(want);
            if (other.refused == null) b.did(want);
            if ((first.told ?? other.told) != null && mayBeTold(a, b)) {
              continue;
            }

            final d = inv(id);
            final own = ownMoneyOf(kInv, txns());
            final applied = appliedTotalPkr(appliedToInvoice(kInv, txns()));
            final waiting = excessTotalPkr(gill, txns());
            final paid = want.receipts + want.applied + want.advance;
            final got = (
              receipts: own.receiptsPkr,
              advance: own.advancePkr,
              applied: applied,
              waiting: waiting,
              paid: d.paidPkr,
              statement: statement(),
              status: d.status == 'cancelled',
            );
            final should = (
              receipts: want.receipts,
              advance: want.advance,
              applied: want.applied,
              waiting: want.waiting,
              paid: paid,
              statement:
                  (want.cancelled ? 0 : d.totalPkr - paid) - want.waiting,
              status: want.cancelled,
            );
            if (got != should) {
              wrong.add('${b.name}, after $k reads ($first / $other):\n'
                  '      got  $got\n      want $should');
            }
          }
        }
      });
      expect(runs, greaterThan(15));
      expect(wrong, isEmpty, reason: wrong.join('\n   '));
    });
  }
}
