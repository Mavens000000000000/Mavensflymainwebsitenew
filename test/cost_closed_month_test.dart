// The ledger's rules take no change to an entry dated in a month that
// Accounts has closed, nor to an entry whose department is no longer the
// invoice's. The entries of one cost may lie on both sides of such a line:
// a bill of November, its cancellation of December.
//
// Before this repair the register refused such an approval for good, with
// words that named no entry and no way out ("Your account may not have the
// right to it, or the month of one of these entries is closed"), and the
// costs window promised in its question that the old cancellation was
// approved along, did not do it, and said nothing: the vendor was owed
// 500,000 for a cost of 260,000.
//
// Now: a bill and its cancellation that BOTH wait count nowhere, and are
// left as they are; the new bill is approved alone. A bill that COUNTS and
// is cancelled by an entry the rules take no change of is refused before
// the question, in words that name the entry, the reason and the way out,
// and nothing is written. The same holds for a desk that may not approve.
//
// The REAL costs window, the REAL cost writer and the REAL Vouchers register
// run on every desk over an in-memory Firestore (support/cost_desks.dart)
// that refuses what firestore.rules refuses; tool/rules/costclosed.test.mjs
// holds the same rules to the real emulator. Made-up names only.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/cost_register.dart'
    show ledgerRefusedWords;
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';

import 'support/cost_desks.dart';

const _n = 'MF-INV-261222-0001';
final _december = DateTime(2026, 12, 22);

String _closedWords(String money) =>
    '$_n-COST-1-REV waits for approval and cannot be approved now: its month '
    'is closed. It cancels $_n-COST-1, $money 240,000, which the vendor is '
    'owed until then. Reopen the month, then approve $_n-COST-1-REV. Nothing '
    'was changed.';

String _movedWords(String money) =>
    '$_n-COST-1-REV waits for approval and cannot be approved now: the '
    'invoice has moved to another department since it was entered. It cancels '
    '$_n-COST-1, $money 240,000, which the vendor is owed until then. Put the '
    'department back, then approve $_n-COST-1-REV. Nothing was changed.';

void main() {
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  late Desk clerk, ceo;
  Future<void> desks(WidgetTester t) async {
    houseRules();
    clerk = Desk('clerk', approves: false, voids: false);
    ceo = Desk('ceo', ceo: true);
    await office(t, [clerk, ceo]);
  }

  group(
    'a clerk\'s cost of 28 November waits, and November is closed since',
    () {
      late InvoiceDoc inv;
      Future<void> november(WidgetTester t) async {
        inv = invoice('0001', [visa('ZZ Test One')]);
        put(inv, '1', 240000, approved: false, at: DateTime(2026, 11, 28, 11));
        await desks(t);
      }

      // The clerk corrected the cost in December; both halves of the old one
      // wait and count nowhere, so the new bill is approved alone.
      testWidgets('the clerk corrected it: the new bill is approved alone', (
        t,
      ) async {
        await november(t);
        await costsWindow(t, clerk, inv);
        await correct(t, clerk, 'cost-line-edit-0', '250000', on: _december);
        expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2 waits']);
        closeNovember();
        await register(t, ceo);
        await press(t, ceo, 'voucher-approve-$_n-COST-2');
        expect(
          await answer(t, ceo, 'Approve'),
          'Approve voucher $_n-COST-2? / Vendor Bill of Rs 250,000 will count '
          'in balances and reports. The vendor is owed Rs 250,000 more. '
          '$_n-COST-1 and $_n-COST-1-REV, which cancels it, both wait for '
          'approval and are left as they are: $_n-COST-1 cannot be approved '
          'now, for its month is closed. The two count nowhere. / '
          'Cancel / Approve',
        );
        expect(told(t, ceo), 'Voucher $_n-COST-2 approved.');
        expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
        expect(owed(), 250000);
      });

      testWidgets('the clerk removed it and entered another: the same', (
        t,
      ) async {
        await november(t);
        await costsWindow(t, clerk, inv);
        await remove(t, clerk, 'cost-line-remove-0');
        await fill(t, clerk, 'cost-line-0', '250000');
        await press(t, clerk, 'cost-post');
        await yes(t, clerk);
        expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2 waits']);
        closeNovember();
        await register(t, ceo);
        await press(t, ceo, 'voucher-approve-$_n-COST-2');
        await answer(t, ceo, 'Approve');
        expect(told(t, ceo), 'Voucher $_n-COST-2 approved.');
        expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
        expect(owed(), 250000);
      });

      // The CEO corrects the waiting cost of November after the month closed:
      // the old pair stays waiting by design, and the question says so. A
      // clerk corrects once more, and the CEO approves that: the pair of
      // November is left out of the step.
      testWidgets(
        'the CEO corrected it, a clerk again: approved all the same',
        (t) async {
          await november(t);
          closeNovember();
          await costsWindow(t, ceo, inv);
          final first = await correct(
            t,
            ceo,
            'cost-line-edit-0',
            '250000',
            on: _december,
          );
          expect(
            first,
            contains(
              '$_n-COST-1 (PKR 240,000) waited for approval and cannot be '
              'approved now, for its month is closed. It stays waiting with '
              'the entry that cancels it, and the two count nowhere. PKR '
              '250,000 to ZZ Test Desk is posted in its place as $_n-COST-2.',
            ),
          );
          expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
          expect(owed(), 250000);
          await costsWindow(t, clerk, inv);
          await correct(t, clerk, 'cost-line-edit-0', '260000', on: _december);
          expect(owed(), 250000);
          await register(t, ceo);
          await press(t, ceo, 'voucher-approve-$_n-COST-3');
          expect(
            await answer(t, ceo, 'Approve both'),
            startsWith('Approve $_n-COST-3 and $_n-COST-2-REV?'),
          );
          expect(
            told(t, ceo),
            'Vouchers $_n-COST-3 and $_n-COST-2-REV approved.',
          );
          expect(entries(), [
            'COST-1 waits',
            'COST-1-REV waits',
            'COST-2',
            'COST-2-REV',
            'COST-3',
          ]);
          expect(owed(), 260000);
        },
      );

      testWidgets('pressed in the register, the waiting pair is refused with '
          'the reason', (t) async {
        await november(t);
        await costsWindow(t, clerk, inv);
        await correct(t, clerk, 'cost-line-edit-0', '250000', on: _december);
        closeNovember();
        await register(t, ceo);
        await press(t, ceo, 'voucher-approve-$_n-COST-1-REV');
        expect(question(t, ceo), '');
        expect(
          told(t, ceo),
          '$_n-COST-1 and $_n-COST-1-REV, which cancels it, both wait for '
          'approval, and $_n-COST-1 cannot be approved now: its month is '
          'closed. As they stand the two count nowhere. Reopen the month to '
          'approve them together, or leave them as they are. Nothing was '
          'changed.',
        );
        expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2 waits']);
        expect(owed(), 0);
      });
    },
  );

  group('a cost of 20 November counts; a clerk cancelled it on 30 November, '
      'and November is closed since', () {
    late InvoiceDoc inv;

    /// The clerk corrected it to 250,000 on 30 November: COST-1-REV and
    /// COST-2 wait, dated in the closed month.
    Future<void> corrected(WidgetTester t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, at: DateTime(2026, 11, 20, 11));
      await desks(t);
      await costsWindow(t, clerk, inv);
      await correct(t, clerk, 'cost-line-edit-0', '250000');
      datedOn(inv, 'COST-1-REV', DateTime(2026, 11, 30, 12));
      datedOn(inv, 'COST-2', DateTime(2026, 11, 30, 12));
      closeNovember();
      store.changes.add(null);
      await settle(t);
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      expect(owed(), 240000);
    }

    /// The clerk removed it on 30 November: COST-1-REV waits, in the closed
    /// month, while COST-1 counts.
    Future<void> removed(WidgetTester t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, at: DateTime(2026, 11, 20, 11));
      await desks(t);
      await costsWindow(t, clerk, inv);
      await remove(t, clerk, 'cost-line-remove-0');
      datedOn(inv, 'COST-1-REV', DateTime(2026, 11, 30, 12));
      closeNovember();
      store.changes.add(null);
      await settle(t);
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      expect(owed(), 240000);
    }

    testWidgets('the CEO changes it: refused in words, nothing written', (
      t,
    ) async {
      await corrected(t);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-line-edit-0');
      await type(t, ceo, 'cost-amount', '260000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), '');
      expect(error(t, ceo), _closedWords('PKR'));
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      expect(owed(), 240000);
    });

    testWidgets('the CEO removes it: refused in words, nothing written', (
      t,
    ) async {
      await corrected(t);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-line-remove-0');
      expect(question(t, ceo), '');
      expect(error(t, ceo), _closedWords('PKR'));
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      expect(owed(), 240000);
    });

    testWidgets(
      'the invoice form posts a new sum: refused with the same words',
      (t) async {
        await corrected(t);
        const changed = (
          vendorId: 'VE-A',
          vendorName: 'ZZ Test Desk',
          service: 'visas',
          currency: 'PKR',
          fxAmount: 260000,
          fxRate: 1.0,
          amountPkr: 260000,
          persons: 1,
          perPersonFx: 260000,
          perPersonPkr: 260000,
          perVehicle: false,
          working: '',
        );
        await t.runAsync(() async {
          await expectLater(
            postServiceCostLinks(
              writer: freshWriter(ceo),
              invoice: inv,
              invoiceId: inv.id,
              costs: [(link: changed, lineIndex: 0)],
              existingTxns: txns(),
              by: ceo.email,
              approved: true,
            ),
            throwsA(
              isA<CostPostRefused>().having(
                (e) => e.message,
                'message',
                _closedWords('PKR'),
              ),
            ),
          );
        });
        expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
        expect(owed(), 240000);
      },
    );

    testWidgets('the CEO enters the cost anew on the line: refused', (t) async {
      await removed(t);
      await costsWindow(t, ceo, inv);
      await fill(t, ceo, 'cost-line-0', '250000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), '');
      expect(error(t, ceo), _closedWords('PKR'));
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      expect(owed(), 240000);
    });

    // The way out the refusal names: reopen the month, approve the
    // cancellation, and the line takes a new cost.
    testWidgets('the way out: November reopened, the removal approved, the '
        'cost entered anew', (t) async {
      await removed(t);
      store.docs.remove('settings/books');
      store.changes.add(null);
      await settle(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-1-REV');
      await answer(t, ceo, 'Approve');
      expect(told(t, ceo), 'Voucher $_n-COST-1-REV approved.');
      expect(owed(), 0);
      await costsWindow(t, ceo, inv);
      await fill(t, ceo, 'cost-line-0', '250000');
      await press(t, ceo, 'cost-post');
      await answer(t, ceo, 'Post cost');
      expect(told(t, ceo), 'Cost posted to ZZ Test Desk.');
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(owed(), 250000);
    });
  });

  group('the invoice moved from Visas to Umrah after a clerk\'s removal', () {
    late InvoiceDoc inv, moved;
    Future<void> removedThenMoved(WidgetTester t, {bool counted = true}) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, approved: counted);
      await desks(t);
      await costsWindow(t, clerk, inv);
      await remove(t, clerk, 'cost-line-remove-0');
      // The invoice form: category Visas made Umrah. The cost entries keep
      // the department they were entered under.
      moved = invoice('0001', [visa('ZZ Test One')], dept: 'umrah');
      store.changes.add(null);
      await settle(t);
    }

    testWidgets('the CEO enters the cost anew: refused in words', (t) async {
      await removedThenMoved(t);
      await costsWindow(t, ceo, moved);
      await fill(t, ceo, 'cost-line-0', '250000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), '');
      expect(error(t, ceo), _movedWords('PKR'));
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      expect(owed(), 240000);
    });

    testWidgets('the clerk enters it anew; the CEO approves it in the '
        'register: refused in words', (t) async {
      await removedThenMoved(t);
      await costsWindow(t, clerk, moved);
      await fill(t, clerk, 'cost-line-0', '250000');
      await press(t, clerk, 'cost-post');
      await yes(t, clerk);
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-2');
      expect(question(t, ceo), '');
      expect(told(t, ceo), _movedWords('Rs'));
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      expect(owed(), 240000);
    });

    // The cost itself carries the department the invoice had: the ledger
    // takes no entry that cancels it now, and the window says so before it
    // asks.
    testWidgets('the CEO removes or changes the cost itself: refused in '
        'words', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000);
      await desks(t);
      moved = invoice('0001', [visa('ZZ Test One')], dept: 'umrah');
      String carries(String todo) =>
          '$_n-COST-1 carries the department the invoice had when it was '
          'entered, and the invoice has moved to another department since, '
          'so the ledger takes no change of it now. Put the department back, '
          'then $todo. Nothing was changed.';
      await costsWindow(t, ceo, moved);
      await press(t, ceo, 'cost-line-remove-0');
      expect(question(t, ceo), '');
      expect(error(t, ceo), carries('remove it'));
      await press(t, ceo, 'cost-line-edit-0');
      await type(t, ceo, 'cost-amount', '260000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), '');
      expect(error(t, ceo), carries('change it'));
      expect(entries(), ['COST-1']);
      expect(owed(), 240000);
    });

    // The removed cost had only waited: both halves wait, count nowhere,
    // and are left out of the step.
    testWidgets('the removed cost had waited: the new bill is approved alone', (
      t,
    ) async {
      await removedThenMoved(t, counted: false);
      await costsWindow(t, clerk, moved);
      await fill(t, clerk, 'cost-line-0', '250000');
      await press(t, clerk, 'cost-post');
      await yes(t, clerk);
      expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2 waits']);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-2');
      await answer(t, ceo, 'Approve');
      expect(told(t, ceo), 'Voucher $_n-COST-2 approved.');
      expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
      expect(owed(), 250000);
    });

    // The way out the refusal names, as worded: the department back, the
    // cancellation approved alone (the new bill carries the other
    // department, so it is left waiting and counts nowhere, and the
    // question says so), the department forward again, the new bill
    // approved in its own department.
    testWidgets('the way out: department back, COST-1-REV approved alone; '
        'department forward, COST-2 approved', (t) async {
      await removedThenMoved(t);
      await costsWindow(t, clerk, moved);
      await fill(t, clerk, 'cost-line-0', '250000');
      await press(t, clerk, 'cost-post');
      await yes(t, clerk);
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      invoice('0001', [visa('ZZ Test One')]);
      store.changes.add(null);
      await settle(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-1-REV');
      expect(
        await answer(t, ceo, 'Approve'),
        'Approve voucher $_n-COST-1-REV? / $_n-COST-1-REV, which cancels '
        '$_n-COST-1, Rs 240,000, will count in balances and reports. The '
        'vendor is owed Rs 240,000 less. $_n-COST-2, Rs 250,000, is left '
        'waiting: it cannot be approved now, for the invoice has moved to '
        'another department since it was entered. / Cancel / Approve',
      );
      expect(told(t, ceo), 'Voucher $_n-COST-1-REV approved.');
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2 waits']);
      expect(owed(), 0);
      invoice('0001', [visa('ZZ Test One')], dept: 'umrah');
      store.changes.add(null);
      await settle(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-2');
      await answer(t, ceo, 'Approve');
      expect(told(t, ceo), 'Voucher $_n-COST-2 approved.');
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(owed(), 250000);
    });
  });

  // An accounts approver whose permission map was trimmed by hand lacks
  // invoices.view: the rules refuse it the read of the invoice, and judge
  // its cost entries by the invoice's department all the same. The
  // register then takes the department from the console's list of
  // invoices, else from the cost entries of the invoice (the newest bill
  // carries the current one), and says in the bar when it could not be
  // told beforehand. Before this repair the denial was swallowed, nothing
  // was locked, and that login got the generic refusal and could never
  // approve the new bill.
  group('an approver whose account may not read the invoice', () {
    late InvoiceDoc inv, moved;
    late Desk approver;
    Future<void> removedThenMoved(WidgetTester t, {bool counted = true}) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000, approved: counted);
      houseRules();
      clerk = Desk('clerk', approves: false, voids: false);
      approver = Desk('approver', voids: false);
      await office(t, [clerk, approver]);
      await costsWindow(t, clerk, inv);
      await remove(t, clerk, 'cost-line-remove-0');
      moved = invoice('0001', [visa('ZZ Test One')], dept: 'umrah');
      store.changes.add(null);
      await settle(t);
    }

    Future<void> enteredAnew(WidgetTester t) async {
      await costsWindow(t, clerk, moved);
      await fill(t, clerk, 'cost-line-0', '250000');
      await press(t, clerk, 'cost-post');
      await yes(t, clerk);
    }

    testWidgets('the removed cost counts: refused in words, as the CEO is', (
      t,
    ) async {
      await removedThenMoved(t);
      await enteredAnew(t);
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      await register(t, approver);
      await press(t, approver, 'voucher-approve-$_n-COST-2');
      expect(question(t, approver), '');
      expect(told(t, approver), _movedWords('Rs'));
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      expect(owed(), 240000);
    });

    testWidgets('the removed cost had waited: the new bill is approved alone', (
      t,
    ) async {
      await removedThenMoved(t, counted: false);
      await enteredAnew(t);
      expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2 waits']);
      await register(t, approver);
      await press(t, approver, 'voucher-approve-$_n-COST-2');
      expect(
        await answer(t, approver, 'Approve'),
        startsWith('Approve voucher $_n-COST-2?'),
      );
      expect(told(t, approver), 'Voucher $_n-COST-2 approved.');
      expect(entries(), ['COST-1 waits', 'COST-1-REV waits', 'COST-2']);
      expect(owed(), 250000);
    });

    // No bill carries the new department, so nothing tells that the
    // invoice has moved: the rules refuse, and the bar says that the
    // invoice could not be read beforehand.
    testWidgets('nothing tells of the move: the rules refuse, and the bar '
        'says the invoice could not be read', (t) async {
      await removedThenMoved(t);
      await register(t, approver);
      await press(t, approver, 'voucher-approve-$_n-COST-1-REV');
      expect(
        await answer(t, approver, 'Approve'),
        startsWith('Approve voucher $_n-COST-1-REV?'),
      );
      expect(told(t, approver), ledgerRefusedWords(unread: true));
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      expect(owed(), 240000);
    });
  });

  // A department head may void and edit entries, but not approve. Brought
  // back beside a cancellation that counts, a bill that waited would be
  // approved along, which the rules take only from an approver.
  group('a desk that may void but not approve brings back', () {
    late InvoiceDoc inv;
    late Desk head;
    Future<void> voidedPair(WidgetTester t, {required bool billVoided}) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      final bill = put(inv, '1', 240000, approved: false, voided: billVoided);
      final back = buildCostReversal(
        bill,
        by: 'ceo@example.test',
        approved: true,
        now: DateTime(2026, 12, 21),
      );
      // The cancellation counted before it was voided.
      store.docs['finTxns/$_n-COST-1-REV'] = {
        ...back.toMap(),
        'approved': true,
        'voided': true,
      };
      houseRules();
      head = Desk('head', approves: false, voids: true, head: true);
      await office(t, [head]);
    }

    testWidgets('a voided bill that waited, beside its voided cancellation '
        'that counts: refused in words', (t) async {
      await voidedPair(t, billVoided: true);
      await entry(t, head, '$_n-COST-1');
      await press(t, head, 'voucher-detail-unvoid');
      expect(question(t, head), isNot(contains('Un-void $_n-COST-1?')));
      expect(
        told(t, head),
        '$_n-COST-1 comes back approved: $_n-COST-1-REV, which cancels it, '
        'counts, and an entry that counts never cancels a bill that waits. '
        'Your account cannot approve entries, so this needs a finance '
        'approver. Nothing was changed.',
      );
      expect(entries(), ['COST-1 void', 'COST-1-REV void']);
    });

    testWidgets('a voided cancellation that counts, while its bill waits: '
        'refused in words', (t) async {
      await voidedPair(t, billVoided: false);
      await entry(t, head, '$_n-COST-1-REV');
      await press(t, head, 'voucher-detail-unvoid');
      expect(question(t, head), isNot(contains('Un-void $_n-COST-1-REV?')));
      expect(
        told(t, head),
        'Bringing $_n-COST-1-REV back approves $_n-COST-1 as well: '
        '$_n-COST-1-REV, which cancels it, counts, and an entry that counts '
        'never cancels a bill that waits. Your account cannot approve '
        'entries, so this needs a finance approver. Nothing was changed.',
      );
      expect(entries(), ['COST-1 waits', 'COST-1-REV void']);
      expect(owed(), 0);
    });
  });
}
