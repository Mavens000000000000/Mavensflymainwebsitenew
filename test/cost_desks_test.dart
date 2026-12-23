// Three desks work on the costs of one invoice at the same time: two that
// may approve and a clerk who may not. Each sees a list that may be old,
// and answers a question that may have been open for a while. Whatever the
// order, no vendor is ever owed two costs for one service, or less than
// nothing.
//
// The REAL writer and the REAL steps of the Vouchers register over an
// in-memory Firestore; the days are drawn at random, the same ones in
// every run. Made-up names only.
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/cost_steps.dart';
import 'package:mavensfly/data/finance_providers.dart' show isLiveTxn;
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/cost_register.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';

import 'support/mem_firestore_costs.dart';

const _number = 'MF-INV-261222-0002';
const _invoice = InvoiceDoc(
    id: 'id-2',
    number: _number,
    customerName: 'Sample Agency',
    phone: '',
    dept: 'umrah',
    partyType: 'b2b',
    createdBy: 'staff@example.test',
    items: [
      InvoiceItem(title: 'Umrah visa', qty: 1, unitPkr: 90000),
      InvoiceItem(title: 'Transport Jeddah to Makkah', qty: 1, unitPkr: 30000),
    ]);
const _services = ['umrah', 'transport'];

class _Desk {
  _Desk(this.name, {required this.approves});
  final String name;
  final bool approves;
  List<FinTxn> list = const [];

  /// The question on its screen: what it does when it is answered.
  Future<String> Function()? open;
  String told = '';

  /// The answer settles the whole cost: all but voiding and un-voiding do.
  bool settles = false;
}

void main() {
  late MemStore store;
  setUpAll(() async => store = await installMemFirestore());

  List<FinTxn> ledger() => [
        for (final e in store.col('finTxns'))
          FinTxn.fromMap(e.key.split('/').last, e.value),
      ];

  var day = 0;
  FinTxn cost(_Desk desk, int line, num amount, {bool onLine = true}) =>
      buildCostBill(
          invoice: _invoice,
          n: nextCostNumber(_number, desk.list),
          // As the costs window does: a cost entered on a line whose
          // removal still waits takes that cost's place, and says so.
          replacesRef: onLine
              ? costAwaitingRemovalOn(_number, line, _services[line], desk.list)
                      ?.refNo ??
                  ''
              : '',
          vendorId: 'VE-1',
          vendorName: 'ZZ Test Desk',
          service: _services[line],
          amountPkr: amount,
          by: '${desk.name}@example.test',
          approved: desk.approves,
          now: DateTime.utc(2026, 12, 1).add(Duration(minutes: ++day)),
          note: onLine
              ? costLineTag(line, _invoice.items[line].title)
              : 'Extra ${_services[line]}');

  Future<String> post(_Desk desk, FinTxn txn) async {
    try {
      await FirestoreInvoiceCostWriter(FirebaseFirestore.instance, null,
              ledger: () => desk.list)
          .post(txn, logAs: 'posted');
      return '';
    } on CostPostRefused catch (e) {
      return e.message;
    }
  }

  /// Puts one question on the screen of [desk], of the kind [pick] draws.
  void ask(_Desk desk, Random random, {required bool undoes}) {
    T? draw<T>(List<T> from) =>
        from.isEmpty ? null : from[random.nextInt(from.length)];
    final standing = standingCostBills(desk.list)[_number] ?? const [];
    final entries = [
      for (final t in desk.list)
        if (costBillRef(t) != null) t,
    ];
    final amount = 100000 + 1000 * random.nextInt(200);
    void step(FinTxn? t, CostStep Function(FinTxn, List<FinTxn>) of) {
      if (t == null) return;
      final seen = [
        for (final c in costsWith(costBillRef(t)!, desk.list))
          ...[c.bill, ?c.back],
      ];
      final asked = of(t, seen);
      if (asked.refused.isNotEmpty) return;
      desk
        ..settles = identical(of, approvalOf)
        ..told = '${asked.changes.map((c) => c.entry.refNo)}'
        ..open = () => commitCostStep(seen, asked, (now) => of(t, now));
    }

    void posts(FinTxn txn) => desk
      ..settles = true
      ..told = txn.refNo
      ..open = () => post(desk, txn);

    switch (random.nextInt(undoes ? 7 : 5)) {
      case 0:
        // A new cost: only on a line that shows none.
        final line = random.nextInt(2);
        if (standing.any((b) => costLineIndexOf(b.description) == line)) {
          return;
        }
        posts(cost(desk, line, amount));
      case 1:
        final old = draw(standing);
        if (old == null) return;
        final line = _services.indexOf(costServiceOf(old));
        posts(CorrectedCost(
            cost(desk, line, amount,
                onLine: costLineIndexOf(old.description) != null),
            replaces: old,
            now: DateTime.utc(2026, 12, 20)));
      case 2:
        final old = draw(standing);
        if (old == null) return;
        posts(buildCostReversal(old,
            by: '${desk.name}@example.test',
            approved: desk.approves,
            now: DateTime.utc(2026, 12, 21).add(Duration(minutes: ++day))));
      case 3 when desk.approves:
        step(
            draw([
              for (final t in entries)
                if (!t.approved && !t.voided) t,
            ]),
            approvalOf);
      case 4 when desk.approves:
        step(
            draw([
              for (final t in entries)
                if (!t.voided && (undoes || t.voucher == VoucherType.bill)) t,
            ]),
            voidingOf);
      case 5 || 6 when desk.approves:
        final alone = random.nextBool();
        step(
            draw([
              for (final t in entries)
                if (t.voided) t,
            ]),
            (t, now) => unvoidingOf(t, now, alone: alone));
    }
  }

  /// One day. What happened is in the message of a failure.
  Future<void> oneDay(int seed, {required bool undoes}) async {
    final random = Random(seed);
    store.clear();
    final desks = [
      _Desk('ceo', approves: true),
      _Desk('manager', approves: true),
      _Desk('clerk', approves: false),
    ];
    // A cost on no line, too: Extra beds.
    expect(
        await post(desks[2], cost(desks[2], 0, 150000, onLine: false)), '');
    final story = <String>[];
    for (var i = 0; i < 40; i++) {
      final desk = desks[random.nextInt(desks.length)];
      if (random.nextInt(3) > 0) desk.list = ledger();
      if (desk.open == null) {
        ask(desk, random, undoes: undoes);
        continue;
      }
      final answer = desk.open!;
      desk.open = null;
      final upToDate = '${desk.list.map((t) => (t.id, t.approved, t.voided))}' ==
          '${ledger().map((t) => (t.id, t.approved, t.voided))}';
      final why = await answer();
      story.add('${desk.name} ${desk.told} ${why.isEmpty ? 'ok' : why}');
      final now = ledger();
      final said = 'day $seed: ${story.join('; ')}; '
          '${now.map((t) => '${t.refNo.split('COST-').last} '
              '${t.voided ? 'void' : t.approved ? 'counts' : 'waits'}')}';
      // Told apart by their words, not by the code under test: the cost of
      // line 1, that of line 2, and the one on no line.
      final costs = <String, List<FinTxn>>{};
      final backs = {
        for (final t in now)
          if (t.voucher == VoucherType.journal && !t.voided) t.refNo: t,
      };
      for (final t in now) {
        if (t.voucher != VoucherType.bill || t.voided) continue;
        (costs[RegExp(r'Line \d').stringMatch(t.description) ?? ''] ??= [])
            .add(t);
      }
      for (final back in backs.values.where(isLiveTxn)) {
        // An entry that takes a bill back never counts without that bill.
        expect(
            now.any((t) => isLiveTxn(t) && '${t.refNo}-REV' == back.refNo),
            isTrue,
            reason: said);
      }
      if (undoes) continue;
      for (final bills in costs.values) {
        // One cost at a time is owed for one service of one line.
        final owed = [
          for (final t in bills)
            if (t.approved && !(backs['${t.refNo}-REV']?.approved ?? false))
              t.refNo,
        ];
        expect(owed.length, lessThan(2), reason: '$owed $said');
        // What an approver has settled leaves nothing waiting behind.
        if (why.isEmpty &&
            desk.approves &&
            desk.settles &&
            upToDate &&
            bills.any((t) => desk.told.contains(t.refNo))) {
          expect([
            for (final t in bills)
              if (backs['${t.refNo}-REV'] case final back?)
                for (final x in [t, back])
                  if (!x.approved) x.refNo,
          ], isEmpty, reason: said);
        }
      }
    }
  }

  test('300 days of posting, correcting, removing, approving and voiding',
      () async {
    for (var seed = 0; seed < 300; seed++) {
      await oneDay(seed, undoes: false);
    }
  });

  test('300 days on which voided entries are brought back as well', () async {
    for (var seed = 0; seed < 300; seed++) {
      await oneDay(seed, undoes: true);
    }
  });
}
