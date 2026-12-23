// A cost is several entries that only add up together, and two desks work
// on them at once. Three ways a vendor was owed the wrong sum without a
// word on the screen:
//
// - A clerk's correction (COST-1-REV and COST-2 wait) was turned down by
//   voiding the reversal. A manager who later approved COST-2 made both
//   bills count: 490,000 for a cost of 240,000. Now that approval is
//   refused: COST-2 takes the place of COST-1, which still counts.
// - Corrections made before 22 Dec 2026 say nothing of the bill whose
//   place they took (no replacesRef). On a cost without a line the old
//   bill was not found: 490,000 or 500,000. Now a bill written in one go
//   with the cancellation of another, by the same person, is read as its
//   correction, and the nearest in time where two were. Only a bill from
//   before is read so: one written since always says what it replaces,
//   '' when nothing, and is never taken for a correction by the clock.
// - A question left open on one desk was answered after another desk had
//   changed the cost: an un-void beside a new cost (490,000), a new cost
//   beside an un-void (490,000), a removal of a bill whose sum had been
//   edited (minus 40,000); and when the fresh read after the answer did not
//   answer, the lagging list was used in its place and the same doubles
//   came back (490,000, said as "Cost posted" and "un-voided"). Now a read
//   that does not answer is a refusal: nothing is written on a list that
//   may lag. The checks made before the question are made
//   again with the current list, and the writer refuses when the bill it
//   reads differs from the bill it was asked to cancel.
//
// And the register's bad line: a lost answer no longer ends in "Nothing
// was changed" when it was, and a line that is down is said in plain words.
//
// The REAL costs window, the REAL cost writer and the REAL Vouchers register
// run on every desk over an in-memory Firestore (support/cost_desks.dart);
// every case reads back finTxns. Made-up names only.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/cost_steps.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/cost_register.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';

import 'support/cost_desks.dart';

const _n = 'MF-INV-261222-0001';

/// The bill's sum changed by another road while a question stood open (a
/// server job, another console): the stored document itself, as Release
/// 3's register changes no amount in place (a changed amount is a
/// correction, and a bill's Edit opens its invoice).
Future<void> changedMeanwhile(WidgetTester t, String ref, num amountPkr) async {
  final id = txns().firstWhere((x) => x.refNo == ref).id;
  store.docs['finTxns/$id']!['amountPkr'] = amountPkr;
  store.changes.add(null);
  await settle(t);
}

void main() {
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  late Desk clerk, ceo, manager;
  late InvoiceDoc inv;

  /// A cost of 240,000 that counts, and three desks.
  Future<void> counted(WidgetTester t, {bool line = true}) async {
    inv = invoice('0001', [visa('ZZ Test One')]);
    put(inv, '1', 240000, line: line ? 0 : null);
    houseRules();
    clerk = Desk('clerk', approves: false, voids: false);
    ceo = Desk('ceo', ceo: true);
    manager = Desk('manager');
    await office(t, [clerk, ceo, manager]);
    expect(owed(), 240000);
  }

  /// The clerk makes it 250,000: COST-1-REV and COST-2 wait.
  Future<void> clerkCorrects(WidgetTester t, {bool line = true}) async {
    await costsWindow(t, clerk, inv);
    await correct(
      t,
      clerk,
      line ? 'cost-line-edit-0' : 'cost-edit-$_n-COST-1',
      '250000',
    );
    expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
    expect(owed(), 240000);
  }

  group('a clerk\'s correction is turned down in the register', () {
    testWidgets('by voiding the reversal: the new bill cannot be approved', (
      t,
    ) async {
      await counted(t);
      await clerkCorrects(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-void-$_n-COST-1-REV');
      expect(
        await answer(t, ceo, 'Void entry'),
        contains(
          '$_n-COST-1-REV cancels $_n-COST-1, Rs 240,000. Without it '
          'that cost stands again. The vendor\'s balance does not change. '
          '$_n-COST-2, Rs 250,000, stands for the same service as well.',
        ),
      );
      expect(entries(), ['COST-1', 'COST-1-REV void', 'COST-2 waits']);
      await register(t, manager);
      await press(t, manager, 'voucher-approve-$_n-COST-2');
      expect(question(t, manager), '');
      expect(
        told(t, manager),
        '$_n-COST-2 takes the place of $_n-COST-1, which still counts: '
        '$_n-COST-1-REV, which cancelled it, was voided. Un-void '
        '$_n-COST-1-REV first, or void $_n-COST-1. Nothing was changed.',
      );
      expect(entries(), ['COST-1', 'COST-1-REV void', 'COST-2 waits']);
      expect(owed(), 240000);
    });

    testWidgets('by voiding the new bill: the reversal is approved alone', (
      t,
    ) async {
      await counted(t);
      await clerkCorrects(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-void-$_n-COST-2');
      await answer(t, ceo, 'Void entry');
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 void']);
      await register(t, manager);
      await press(t, manager, 'voucher-approve-$_n-COST-1-REV');
      expect(
        await answer(t, manager, 'Approve'),
        contains('The vendor is owed Rs 240,000 less.'),
      );
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2 void']);
      expect(owed(), 0);
    });

    testWidgets('by voiding the new bill: a cost entered anew settles the '
        'reversal', (t) async {
      await counted(t);
      await clerkCorrects(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-void-$_n-COST-2');
      await answer(t, ceo, 'Void entry');
      await costsWindow(t, ceo, inv);
      expect(
        has(ceo, 'cost-line-edit-0'),
        isFalse,
        reason: 'the line shows no cost: the one it had is cancelled',
      );
      await fill(t, ceo, 'cost-line-0', '245000');
      await press(t, ceo, 'cost-post');
      expect(
        await answer(t, ceo, 'Post cost'),
        contains(
          '$_n-COST-1-REV still waits for approval and is approved '
          'with it.',
        ),
      );
      expect(told(t, ceo), 'Cost posted to ZZ Test Desk.');
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2 void', 'COST-3']);
      expect(owed(), 245000);
    });
  });

  group('a correction from before 22 Dec 2026, which says nothing,', () {
    testWidgets('on no line: approving the new bill approves the reversal', (
      t,
    ) async {
      await counted(t, line: false);
      await clerkCorrects(t, line: false);
      fromBefore();
      await settle(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-2');
      expect(
        await answer(t, ceo, 'Approve both'),
        startsWith('Approve $_n-COST-2 and $_n-COST-1-REV?'),
      );
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(owed(), 250000);
    });

    testWidgets('on a line: approving the reversal approves the new bill', (
      t,
    ) async {
      await counted(t);
      await clerkCorrects(t);
      fromBefore();
      await settle(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-1-REV');
      final words = await answer(t, ceo, 'Approve both');
      expect(words, startsWith('Approve $_n-COST-1-REV and $_n-COST-2?'));
      // The new bill goes with the step: it does not stand "as well".
      expect(words, isNot(contains('stands for the same service')));
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(owed(), 250000);
    });

    // A clerk removes a cost on no line and, within two seconds, enters
    // another one of the same service there. Before this change those two
    // entries would look like a correction; the new bill says what it
    // replaces ('' here), so it is another cost, and approving it leaves
    // the removal waiting.
    testWidgets('a bill written since this change, a moment after the same '
        'clerk\'s removal, is another cost', (t) async {
      await counted(t, line: false);
      await costsWindow(t, clerk, inv);
      await remove(t, clerk, 'cost-reverse-$_n-COST-1');
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      await t.runAsync(
        () => freshWriter(clerk).post(
          buildCostBill(
            invoice: inv,
            n: 2,
            vendorId: vendorA.id,
            vendorName: vendorA.name,
            service: 'visas',
            amountPkr: 275000,
            by: clerk.email,
            approved: false,
            now: DateTime(2026, 12, 22),
            note: 'Extra beds',
          ),
          logAs: 'another cost',
        ),
      );
      expect(store.docs['finTxns/$_n-COST-2']!['replacesRef'], '');
      await settle(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-2');
      expect(
        await answer(t, ceo, 'Approve'),
        'Approve voucher $_n-COST-2? / Vendor Bill of Rs 275,000 will count '
        'in balances and reports. The vendor is owed Rs 275,000 more. / '
        'Cancel / Approve',
      );
      expect(told(t, ceo), 'Voucher $_n-COST-2 approved.');
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2']);
      expect(owed(), 515000);
    });

    testWidgets('on no line: the CEO corrects it once more', (t) async {
      await counted(t, line: false);
      await clerkCorrects(t, line: false);
      fromBefore();
      await settle(t);
      await costsWindow(t, ceo, inv);
      expect(
        await correct(t, ceo, 'cost-edit-$_n-COST-2', '260000'),
        contains(
          '$_n-COST-1-REV still waits for approval and is approved '
          'with it.',
        ),
      );
      expect(told(t, ceo), 'Cost changed.');
      expect(entries(), [
        'COST-1',
        'COST-1-REV',
        'COST-2',
        'COST-2-REV',
        'COST-3',
      ]);
      expect(owed(), 260000);
    });

    // The manager cancelled COST-1 and wrote COST-2 in one go; a moment
    // later the manager posted COST-3, another cost of the same service on
    // no line. Only the nearest in time is the correction.
    testWidgets('a cost posted a moment later is not taken for the '
        'correction', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      final one = put(inv, '1', 240000, line: null);
      final back = buildCostReversal(
        one,
        by: 'manager@example.test',
        approved: false,
        now: DateTime(2026, 12, 21, 11),
      );
      final at = DateTime.utc(2026, 12, 21, 6, 0, 0);
      store.docs['finTxns/$_n-COST-1-REV'] = {
        ...back.toMap(),
        'createdAt': at.toIso8601String(),
      };
      put(
        inv,
        '2',
        250000,
        line: null,
        approved: false,
        by: 'manager@example.test',
      );
      put(
        inv,
        '3',
        100000,
        line: null,
        approved: false,
        by: 'manager@example.test',
      );
      for (final (ref, ms) in [('COST-2', 1), ('COST-3', 900)]) {
        final path = 'finTxns/$_n-$ref';
        store.docs[path] = {
          ...store.docs[path]!,
          'createdAt': at.add(Duration(milliseconds: ms)).toIso8601String(),
        };
      }
      houseRules();
      ceo = Desk('ceo', ceo: true);
      await office(t, [ceo]);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-1-REV');
      expect(
        await answer(t, ceo, 'Approve both'),
        startsWith('Approve $_n-COST-1-REV and $_n-COST-2?'),
      );
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2', 'COST-3 waits']);
      expect(owed(), 250000);
    });
  });

  group('a question is left open while another desk acts:', () {
    testWidgets('"Remove this cost?", and the sum changes meanwhile', (
      t,
    ) async {
      await counted(t);
      await costsWindow(t, manager, inv);
      await press(t, manager, 'cost-line-remove-0');
      expect(question(t, manager), contains('Remove this cost?'));
      await changedMeanwhile(t, '$_n-COST-1', 200000);
      expect(owed(), 200000);
      await yes(t, manager);
      expect(
        error(t, manager),
        '$_n-COST-1 was changed in the ledger meanwhile: it is PKR 200,000 '
        'now. Nothing was changed.',
      );
      expect(entries(), ['COST-1']);
      expect(owed(), 200000);
    });

    testWidgets('"Un-void?", and a new cost is posted on the line', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, voided: true);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      manager = Desk('manager');
      await office(t, [ceo, manager]);
      await entry(t, ceo, '$_n-COST-1');
      await press(t, ceo, 'voucher-detail-unvoid');
      expect(question(t, ceo), contains('Un-void $_n-COST-1?'));
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      await answer(t, manager, 'Post cost');
      expect(owed(), 250000);
      await yes(t, ceo);
      expect(
        told(t, ceo),
        'Another cost of this service changed on another desk while the '
        'question was open. $_n-COST-2, Rs 250,000, stands for the same '
        'service as well. Nothing was changed. Look at the cost again.',
      );
      expect(entries(), ['COST-1 void', 'COST-2']);
      expect(owed(), 250000);
    });

    testWidgets('"Post this cost?", and the old cost is brought back', (
      t,
    ) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, voided: true);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      manager = Desk('manager');
      await office(t, [ceo, manager]);
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      expect(question(t, manager), contains('Post this cost?'));
      await entry(t, ceo, '$_n-COST-1');
      await press(t, ceo, 'voucher-detail-unvoid');
      await answer(t, ceo, 'Un-void entry');
      expect(owed(), 240000);
      await yes(t, manager);
      expect(
        error(t, manager),
        'Costing already added for this service: ZZ Test Desk · PKR 240,000 '
        'per person × 1 person = PKR 240,000. Edit that costing instead of '
        'adding another.',
      );
      expect(entries(), ['COST-1']);
      expect(owed(), 240000);
    });

    // The CEO's question promises that the clerk's reversal is approved
    // along; a manager voids that reversal meanwhile.
    testWidgets('"Change this cost?", and the reversal it would approve is '
        'voided', (t) async {
      await counted(t);
      await clerkCorrects(t);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-line-edit-0');
      await type(t, ceo, 'cost-amount', '260000');
      await press(t, ceo, 'cost-post');
      expect(
        question(t, ceo),
        contains(
          '$_n-COST-1-REV still waits for approval and is approved '
          'with it.',
        ),
      );
      await register(t, manager);
      await press(t, manager, 'voucher-void-$_n-COST-1-REV');
      await answer(t, manager, 'Void entry');
      expect(entries(), ['COST-1', 'COST-1-REV void', 'COST-2 waits']);
      await yes(t, ceo);
      expect(
        error(t, ceo),
        'What belongs to this cost changed on another desk while the '
        'question was open. Nothing was changed. Look at the costs again.',
      );
      expect(entries(), ['COST-1', 'COST-1-REV void', 'COST-2 waits']);
      expect(owed(), 240000);
    });
  });

  // The list behind the desk that asked may lag behind another desk's write
  // while the question is open: the checks after the answer read the
  // entries from the database, not from the list.
  group('a question is left open while another desk acts, and the list of '
      'the desk that asked lags:', () {
    testWidgets('"Un-void?", and a new cost is posted on the line', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, voided: true);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      manager = Desk('manager');
      await office(t, [ceo, manager]);
      await entry(t, ceo, '$_n-COST-1');
      await press(t, ceo, 'voucher-detail-unvoid');
      expect(question(t, ceo), contains('Un-void $_n-COST-1?'));
      ceo.behind = true;
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      await answer(t, manager, 'Post cost');
      expect(owed(), 250000);
      await yes(t, ceo);
      expect(
        told(t, ceo),
        'Another cost of this service changed on another desk while the '
        'question was open. $_n-COST-2, Rs 250,000, stands for the same '
        'service as well. Nothing was changed. Look at the cost again.',
      );
      expect(entries(), ['COST-1 void', 'COST-2']);
      expect(owed(), 250000);
    });

    testWidgets('"Post this cost?", and the old cost is brought back', (
      t,
    ) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, voided: true);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      manager = Desk('manager');
      await office(t, [ceo, manager]);
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      expect(question(t, manager), contains('Post this cost?'));
      manager.behind = true;
      await entry(t, ceo, '$_n-COST-1');
      await press(t, ceo, 'voucher-detail-unvoid');
      await answer(t, ceo, 'Un-void entry');
      expect(owed(), 240000);
      await yes(t, manager);
      expect(
        error(t, manager),
        'Costing already added for this service: ZZ Test Desk · PKR 240,000 '
        'per person × 1 person = PKR 240,000. Edit that costing instead of '
        'adding another.',
      );
      expect(entries(), ['COST-1']);
      expect(owed(), 240000);
    });

    testWidgets('"Void COST-1-REV?", and a new cost is posted on the freed '
        'line', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      manager = Desk('manager');
      await office(t, [ceo, manager]);
      await costsWindow(t, manager, inv);
      await remove(t, manager, 'cost-line-remove-0');
      expect(entries(), ['COST-1', 'COST-1-REV']);
      expect(owed(), 0);
      await register(t, ceo);
      await press(t, ceo, 'voucher-void-$_n-COST-1-REV');
      expect(question(t, ceo), contains('Void $_n-COST-1-REV?'));
      ceo.behind = true;
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      await answer(t, manager, 'Post cost');
      expect(owed(), 250000);
      await answer(t, ceo, 'Void entry');
      expect(
        told(t, ceo),
        'Another cost of this service changed on another desk while the '
        'question was open. $_n-COST-2, Rs 250,000, stands for the same '
        'service as well. Nothing was changed. Look at the cost again.',
      );
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(owed(), 250000);
    });
  });

  // The fresh read after the answer may not answer: the line is down for a
  // moment. The desk's own list is then no leave to write, for it may be
  // the lagging one; writing on it gave the same doubles as before the
  // fresh read (490,000 for a cost of 250,000, said as a success).
  group('a question is left open while another desk acts, the list of the '
      'desk that asked lags, and the fresh read after the answer', () {
    /// Every query of the cost entries fails, as a broken line would; the
    /// writes right after it would go through.
    void queriesFail() => store.onRead = (kind, path) async {
      if (kind == 'query' && path == 'finTxns') {
        throw FirebaseException(plugin: 'fake', code: 'unavailable');
      }
    };

    /// COST-1 of 240,000, voided, and the two desks.
    Future<void> voided(WidgetTester t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, voided: true);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      manager = Desk('manager');
      await office(t, [ceo, manager]);
    }

    testWidgets('fails: "Post this cost?", and the old cost was brought '
        'back meanwhile: refused, nothing written', (t) async {
      await voided(t);
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      expect(question(t, manager), contains('Post this cost?'));
      manager.behind = true;
      await entry(t, ceo, '$_n-COST-1');
      await press(t, ceo, 'voucher-detail-unvoid');
      await answer(t, ceo, 'Un-void entry');
      expect(owed(), 240000);
      queriesFail();
      await yes(t, manager);
      expect(error(t, manager), entriesUnreadWords(_n));
      expect(told(t, manager), '');
      expect(entries(), ['COST-1']);
      expect(owed(), 240000);
    });

    testWidgets('fails: "Un-void?", and a new cost was posted on the line '
        'meanwhile: refused, nothing written', (t) async {
      await voided(t);
      await entry(t, ceo, '$_n-COST-1');
      await press(t, ceo, 'voucher-detail-unvoid');
      expect(question(t, ceo), contains('Un-void $_n-COST-1?'));
      ceo.behind = true;
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      await answer(t, manager, 'Post cost');
      expect(owed(), 250000);
      queriesFail();
      await yes(t, ceo);
      expect(told(t, ceo), entriesUnreadWords('$_n-COST-1'));
      expect(entries(), ['COST-1 void', 'COST-2']);
      expect(owed(), 250000);
    });

    testWidgets('answers: "Un-void?", and the new cost on the line is '
        'named, as before', (t) async {
      await voided(t);
      await entry(t, ceo, '$_n-COST-1');
      await press(t, ceo, 'voucher-detail-unvoid');
      ceo.behind = true;
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      await answer(t, manager, 'Post cost');
      var asked = 0;
      store.onRead = (kind, path) async {
        if (kind == 'query' && path == 'finTxns') asked++;
      };
      await yes(t, ceo);
      expect(asked, 1, reason: 'the entries are read afresh once');
      expect(
        told(t, ceo),
        'Another cost of this service changed on another desk while the '
        'question was open. $_n-COST-2, Rs 250,000, stands for the same '
        'service as well. Nothing was changed. Look at the cost again.',
      );
      expect(entries(), ['COST-1 void', 'COST-2']);
      expect(owed(), 250000);
    });

    // On a slow line the clerk saw nothing happen after the answer: the
    // buttons stayed live until the write began, and a second press asked
    // the same question again.
    testWidgets('is slow: the window is busy from the answer to the end of '
        'the write, and takes no second press', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      await office(t, [ceo]);
      final gate = Completer<void>();
      var asked = 0;
      store.onRead = (kind, path) async {
        if (kind == 'query' && path == 'finTxns') {
          asked++;
          await gate.future;
        }
      };
      await costsWindow(t, ceo, inv);
      await fill(t, ceo, 'cost-line-0', '250000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), contains('Post this cost?'));
      await yes(t, ceo);
      // The read is under way: the window says it is working, and its
      // buttons take no press.
      expect(asked, 1);
      final post = byKey(ceo, 'cost-post');
      expect(t.widget<FilledButton>(post).onPressed, isNull);
      expect(
        t
            .widget<Text>(
              find.descendant(of: post, matching: find.byType(Text)),
            )
            .data,
        'Posting…',
      );
      expect(error(t, ceo), '');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), '');
      expect(asked, 1);
      // The line answers: one bill, said once, and the window is free.
      gate.complete();
      await settle(t);
      await settle(t);
      expect(told(t, ceo), 'Cost posted to ZZ Test Desk.');
      expect(error(t, ceo), '');
      expect(entries(), ['COST-1']);
      expect(owed(), 250000);
      expect(
        t
            .widget<TextButton>(
              on(ceo, find.widgetWithText(TextButton, 'Close')),
            )
            .onPressed,
        isNotNull,
      );
    });
  });

  // A bill's sum changed alone (by another road: Release 3's register no
  // longer edits an amount in place). The entry that cancels it then
  // cancels another sum, and approved together the two would leave the
  // vendor owed the difference (minus 40,000, unsaid).
  group('the bill was changed while its removal waited', () {
    Future<void> removedThenEdited(WidgetTester t) async {
      await counted(t);
      await costsWindow(t, clerk, inv);
      await remove(t, clerk, 'cost-line-remove-0');
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      await changedMeanwhile(t, '$_n-COST-1', 200000);
      expect(owed(), 200000);
    }

    testWidgets('approving the removal in the register: refused in words', (
      t,
    ) async {
      await removedThenEdited(t);
      await register(t, manager);
      await press(t, manager, 'voucher-approve-$_n-COST-1-REV');
      expect(question(t, manager), '');
      expect(
        told(t, manager),
        '$_n-COST-1-REV cancels $_n-COST-1 by Rs 240,000, but $_n-COST-1 is '
        'Rs 200,000 now, so the two would not cancel out. Edit one of them '
        'so that they agree, or void both and enter the cost anew. Nothing '
        'was changed.',
      );
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      expect(owed(), 200000);
    });

    testWidgets('a new cost on the line, which would approve the removal '
        'along: refused in words', (t) async {
      await removedThenEdited(t);
      await costsWindow(t, manager, inv);
      await fill(t, manager, 'cost-line-0', '250000');
      await press(t, manager, 'cost-post');
      expect(question(t, manager), '');
      expect(
        error(t, manager),
        '$_n-COST-1-REV cancels $_n-COST-1 by PKR 240,000, but $_n-COST-1 is '
        'PKR 200,000 now, so the two would not cancel out. Edit one of them '
        'so that they agree, or void both and enter the cost anew. Nothing '
        'was changed.',
      );
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      expect(owed(), 200000);
    });
  });

  group('between the reads and the commit of the writer', () {
    FinTxn two() => txns().firstWhere((x) => x.refNo == '$_n-COST-2');

    testWidgets('the earlier reversal is voided: nothing is written', (
      t,
    ) async {
      await counted(t);
      await clerkCorrects(t);
      final third = CorrectedCost(
        buildCostBill(
          invoice: inv,
          n: 3,
          vendorId: vendorA.id,
          vendorName: vendorA.name,
          service: 'visas',
          amountPkr: 260000,
          by: ceo.email,
          approved: true,
          now: DateTime(2026, 12, 22),
          note: costLineTag(0, inv.items.first.title),
        ),
        replaces: two(),
      );
      final rev = 'finTxns/$_n-COST-1-REV';
      store.meanwhile = () async =>
          store.docs[rev] = {...store.docs[rev]!, 'voided': true};
      await t.runAsync(
        () => expectLater(
          freshWriter(ceo).post(third, logAs: 'changed'),
          throwsA(
            isA<CostPostRefused>().having(
              (e) => e.message,
              'message',
              '$_n-COST-1-REV, which cancelled $_n-COST-1, was voided '
                  'meanwhile, so $_n-COST-1, PKR 240,000, stands again. '
                  'Nothing was changed. Look at the costs again.',
            ),
          ),
        ),
      );
      expect(entries(), ['COST-1', 'COST-1-REV void', 'COST-2 waits']);
      expect(owed(), 240000);
    });

    testWidgets('the register: the bill\'s sum is edited: nothing is written', (
      t,
    ) async {
      await counted(t);
      await clerkCorrects(t);
      final seen = txns();
      final asked = approvalOf(two(), seen);
      final bill = 'finTxns/$_n-COST-2';
      store.meanwhile = () async =>
          store.docs[bill] = {...store.docs[bill]!, 'amountPkr': 999};
      acting = ceo;
      final why = await t.runAsync(
        () => commitCostStep(seen, asked, (now) => approvalOf(two(), now)),
      );
      expect(
        why,
        '$_n-COST-2 and $_n-COST-1-REV changed on another desk while the '
        'question was open. Nothing was changed. Look at the cost again.',
      );
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
    });
  });

  group('the register\'s line to the database', () {
    Future<void> waiting(WidgetTester t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, approved: false);
      houseRules();
      ceo = Desk('ceo', ceo: true);
      await office(t, [ceo]);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-1');
    }

    // The database writes it, but the answer is lost on the way and the
    // Firestore client runs the body again by itself.
    testWidgets('the answer is lost once: approved, and said so', (t) async {
      await waiting(t);
      store.wire.addAll(askedAgain);
      await answer(t, ceo, 'Approve');
      expect(told(t, ceo), 'Voucher $_n-COST-1 approved.');
      expect(entries(), ['COST-1']);
      expect(owed(), 240000);
      expect(notes(), ['Voucher $_n-COST-1 approved']);
    });

    // The write may be in the ledger all the same: the trail says that it
    // was sent, so that nobody wonders later who approved the entry.
    testWidgets('the line is down: said in plain words, and noted', (t) async {
      await waiting(t);
      store.wire.addAll(lineDown);
      await answer(t, ceo, 'Approve');
      expect(
        told(t, ceo),
        'No answer came back, so this may have gone through already. Check '
        'your connection, and look at $_n-COST-1 before you try again.',
      );
      expect(entries(), ['COST-1 waits']);
      expect(owed(), 0);
      expect(notes(), [
        'Voucher $_n-COST-1 approved? Sent, but no answer came back: the '
            'ledger may hold it',
      ]);
    });
  });
}
