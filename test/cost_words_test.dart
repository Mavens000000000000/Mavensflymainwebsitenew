// The words of the Vouchers register and the costs window about a vendor
// cost, held to what the books then show. Before this repair:
//
// - An un-void of a cancellation that had waited said that the bill "is
//   owed until it is approved" while the bill waited itself and counted
//   nowhere.
// - A cancellation approved alone was announced as a "Journal of Rs N".
// - The register's story said "was taken back by", the writer's refusals
//   "taken back", the rest "cancels": one thing, three words.
// - The costs window blamed the connection ("Check your connection and try
//   again") when the ledger's rules had refused the write, and asked its
//   question from the invoice as it was opened although the invoice had
//   moved to another department since.
//
// The REAL costs window, the REAL cost writer and the REAL Vouchers register
// run on every desk over an in-memory Firestore (support/cost_desks.dart).
// Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/cost_register.dart'
    show groupRefusedWords, ledgerRefusedWords;

import 'support/cost_desks.dart';

const _n = 'MF-INV-261222-0001';

/// How wide the question with [title] is.
double _width(WidgetTester t, String title) => t
    .getSize(
      find
          .ancestor(of: find.text(title), matching: find.byType(IntrinsicWidth))
          .first,
    )
    .width;

void main() {
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  // What the window and Enter all costs say when the ledger's rules refuse
  // a write they did not foresee. A new cost's invoice can only have
  // changed while the window was open; a group of which some landed never
  // says "Nothing was changed".
  group('the words of the ledger\'s refusal', () {
    const reasons =
        'Your account may not have the right to it, the month of one of '
        'these entries is closed, or the ';

    test('for a correction, a removal, an approval or a void', () {
      expect(
        ledgerRefusedWords(),
        'The ledger did not take this. ${reasons}category of the invoice '
        'was changed after this cost was entered. Nothing was changed.',
      );
    });

    test('for a new cost', () {
      expect(
        ledgerRefusedWords(correction: false),
        'The ledger did not take this. ${reasons}invoice\'s category was '
        'changed while this window was open. Nothing was changed.',
      );
    });

    test('when the invoice could not be read beforehand', () {
      expect(
        ledgerRefusedWords(unread: true),
        'The ledger did not take this. ${reasons}category of the invoice '
        'was changed after this cost was entered (the invoice itself could '
        'not be read from this account, so that was not checked '
        'beforehand). Nothing was changed.',
      );
    });

    test('for a group of which some landed', () {
      final why =
          'your account may not have the right to it, the month of one of '
          'these entries is closed, or the invoice\'s category was changed '
          'while this window was open';
      expect(
        groupRefusedWords(1, 2),
        '1 of 2 were posted. The ledger did not take the second: $why. The '
        'first stands; post the rest again, nothing is entered twice.',
      );
      expect(
        groupRefusedWords(2, 5),
        '2 of 5 were posted. The ledger did not take the third: $why. The '
        'first two stand; post the rest again, nothing is entered twice.',
      );
      expect(groupRefusedWords(10, 12), startsWith('10 of 12 were posted. '));
      expect(groupRefusedWords(10, 12), contains('did not take the 11th: '));
      expect(groupRefusedWords(10, 12), contains('. The first ten stand; '));
      expect(groupRefusedWords(21, 30), contains('did not take the 22nd: '));
      expect(groupRefusedWords(21, 30), contains('. The first 21 stand; '));
    });
  });

  late Desk clerk, ceo;
  late InvoiceDoc inv;

  Future<void> desks(WidgetTester t) async {
    houseRules();
    clerk = Desk('clerk', approves: false, voids: false);
    ceo = Desk('ceo', ceo: true);
    await office(t, [clerk, ceo]);
  }

  /// COST-1 of 240,000, and its cancellation, written waiting and voided
  /// since. [counted] says whether the bill counts.
  Future<void> voidedCancellation(
    WidgetTester t, {
    required bool counted,
  }) async {
    inv = invoice('0001', [visa('ZZ Test One')]);
    final bill = put(inv, '1', 240000, approved: counted);
    final back = buildCostReversal(
      bill,
      by: 'clerk@example.test',
      approved: false,
      now: DateTime(2026, 12, 21),
    );
    store.docs['finTxns/$_n-COST-1-REV'] = {
      ...back.toMap(),
      'approved': false,
      'voided': true,
    };
    await desks(t);
  }

  group('un-void of a cancellation that had waited', () {
    testWidgets(
      'while the bill counts: the bill is owed until it is approved',
      (t) async {
        await voidedCancellation(t, counted: true);
        await entry(t, ceo, '$_n-COST-1-REV');
        await press(t, ceo, 'voucher-detail-unvoid');
        expect(
          await answer(t, ceo, 'Un-void entry'),
          'Un-void $_n-COST-1-REV? / $_n-COST-1-REV cancels $_n-COST-1, '
          'Rs 240,000, again. It then waits for approval, and $_n-COST-1 is '
          'owed until it is approved. The vendor\'s balance does not change. / '
          'Cancel / Un-void entry',
        );
        expect(told(t, ceo), 'Voucher $_n-COST-1-REV un-voided.');
        expect(entries(), ['COST-1', 'COST-1-REV waits']);
        expect(owed(), 240000);
      },
    );

    testWidgets('while the bill waits itself: the two count nowhere', (
      t,
    ) async {
      await voidedCancellation(t, counted: false);
      await entry(t, ceo, '$_n-COST-1-REV');
      await press(t, ceo, 'voucher-detail-unvoid');
      expect(
        await answer(t, ceo, 'Un-void entry'),
        'Un-void $_n-COST-1-REV? / $_n-COST-1-REV cancels $_n-COST-1, '
        'Rs 240,000, again. It then waits for approval, as $_n-COST-1 does: '
        'the two count nowhere until both are approved. The vendor\'s '
        'balance does not change. / Cancel / Un-void entry',
      );
      expect(told(t, ceo), 'Voucher $_n-COST-1-REV un-voided.');
      expect(entries(), ['COST-1 waits', 'COST-1-REV waits']);
      expect(owed(), 0);
    });
  });

  // On a laptop the question of a bill was one line of 177 letters across
  // the whole screen; the questions of the other entries are 508 px wide.
  for (final (voided, key, title) in const [
    (false, 'voucher-detail-void', 'Void $_n-COST-1?'),
    (true, 'voucher-detail-unvoid', 'Un-void $_n-COST-1?'),
  ]) {
    testWidgets('"$title" is not as wide as the screen', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      final bill = put(inv, '1', 240000, approved: true);
      final back = buildCostReversal(
        bill,
        by: 'clerk@example.test',
        approved: true,
        now: DateTime(2026, 12, 21),
      );
      store.docs['finTxns/$_n-COST-1-REV'] = {
        ...back.toMap(),
        'approved': true,
        'voided': voided,
      };
      if (voided) store.docs['finTxns/$_n-COST-1']!['voided'] = true;
      await desks(t);
      await entry(t, ceo, '$_n-COST-1');
      await press(t, ceo, key);
      expect(_width(t, title), lessThanOrEqualTo(508));
    });
  }

  group('the Vouchers register', () {
    testWidgets('a cancellation approved alone is named for what it cancels', (
      t,
    ) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000);
      await desks(t);
      await costsWindow(t, clerk, inv);
      await remove(t, clerk, 'cost-line-remove-0');
      expect(entries(), ['COST-1', 'COST-1-REV waits']);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-1-REV');
      // As wide as its title on one line, not as its words.
      expect(_width(t, 'Approve voucher $_n-COST-1-REV?'), lessThan(600));
      expect(
        await answer(t, ceo, 'Approve'),
        'Approve voucher $_n-COST-1-REV? / $_n-COST-1-REV, which cancels '
        '$_n-COST-1, Rs 240,000, will count in balances and reports. The '
        'vendor is owed Rs 240,000 less. / Cancel / Approve',
      );
      expect(told(t, ceo), 'Voucher $_n-COST-1-REV approved.');
      expect(entries(), ['COST-1', 'COST-1-REV']);
      expect(owed(), 0);
    });

    // The VOID box named who voided a journal or a receipt, and nobody for
    // a vendor's bill.
    testWidgets('a voided bill says who voided it and when, until it comes '
        'back', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000);
      await desks(t);
      await register(t, ceo);
      await press(t, ceo, 'voucher-void-$_n-COST-1');
      await answer(t, ceo, 'Void entry');
      Object? stored(String field) =>
          store.docs['finTxns/$_n-COST-1']![field];
      expect(stored('voided'), isTrue);
      expect(stored('voidedBy'), ceo.perms.email);
      expect(
        DateTime.now().difference(DateTime.parse('${stored('voidedAt')}')),
        lessThan(const Duration(hours: 1)),
      );
      await entry(t, ceo, '$_n-COST-1');
      expect(
        on(
          ceo,
          find.descendant(
            of: find.byKey(const ValueKey('voucher-detail-dialog')),
            matching: find.textContaining('Voided by ceo on '),
          ),
        ),
        findsOneWidget,
      );
      await press(t, ceo, 'voucher-detail-unvoid');
      await answer(t, ceo, 'Un-void entry');
      expect(stored('voided'), isFalse);
      expect([stored('voidedBy'), stored('voidedAt')], [null, null]);
    });

    testWidgets('the story of a correction says "cancelled"', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000);
      await desks(t);
      await costsWindow(t, clerk, inv);
      await correct(t, clerk, 'cost-line-edit-0', '250000');
      expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-2');
      final asked = await answer(t, ceo, 'Approve both');
      expect(
        asked,
        allOf(
          startsWith('Approve $_n-COST-2 and $_n-COST-1-REV? / '),
          contains('$_n-COST-1, Rs 240,000, was cancelled by $_n-COST-1-REV.'),
          contains('$_n-COST-2, Rs 250,000, took the place of $_n-COST-1.'),
          contains('The vendor is owed Rs 10,000 more.'),
          isNot(contains('taken back')),
        ),
      );
      expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2']);
      expect(owed(), 250000);
    });
  });

  group('the costs window', () {
    String carries(String todo) =>
        '$_n-COST-1 carries the department the invoice had when it was '
        'entered, and the invoice has moved to another department since, so '
        'the ledger takes no change of it now. Put the department back, then '
        '$todo. Nothing was changed.';

    Future<void> counted(WidgetTester t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      put(inv, '1', 240000);
      await desks(t);
    }

    /// The invoice form makes the invoice Umrah while a window is open on
    /// it as Visas.
    void moved() => invoice('0001', [visa('ZZ Test One')], dept: 'umrah');

    testWidgets('the invoice moves while "Change this cost?" is open: '
        'refused before writing', (t) async {
      await counted(t);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-line-edit-0');
      await type(t, ceo, 'cost-amount', '260000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), contains('Change this cost?'));
      moved();
      await yes(t, ceo);
      expect(error(t, ceo), carries('change it'));
      expect(entries(), ['COST-1']);
      expect(owed(), 240000);
    });

    testWidgets('the invoice moves while "Remove this cost?" is open: '
        'refused before writing', (t) async {
      await counted(t);
      await costsWindow(t, ceo, inv);
      await press(t, ceo, 'cost-line-remove-0');
      expect(question(t, ceo), contains('Remove this cost?'));
      moved();
      await yes(t, ceo);
      expect(error(t, ceo), carries('remove it'));
      expect(entries(), ['COST-1']);
      expect(owed(), 240000);
    });

    testWidgets('the invoice moves while "Post this cost?" is open: refused '
        'before writing', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      await desks(t);
      await costsWindow(t, ceo, inv);
      await fill(t, ceo, 'cost-line-0', '250000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), contains('Post this cost?'));
      moved();
      await yes(t, ceo);
      expect(
        error(t, ceo),
        'The invoice has moved to another department while this window was '
        'open, so the ledger takes no cost with the department it opened '
        'with. Close this window and open the invoice again. Nothing was '
        'posted.',
      );
      expect(entries(), isEmpty);
    });

    // A desk whose account may not read the invoice cannot tell that it
    // moved; the rules refuse, and the window names the ledger, not the
    // connection.
    testWidgets('a clerk who may not read the invoice: the ledger refuses, '
        'and the window says so', (t) async {
      await counted(t);
      await costsWindow(t, clerk, inv);
      await press(t, clerk, 'cost-line-edit-0');
      await type(t, clerk, 'cost-amount', '260000');
      await press(t, clerk, 'cost-post');
      expect(question(t, clerk), contains('Change this cost?'));
      moved();
      await yes(t, clerk);
      expect(error(t, clerk), ledgerRefusedWords());
      expect(entries(), ['COST-1']);
      expect(owed(), 240000);
    });

    testWidgets('the ledger refuses for a reason the window did not foresee: '
        'the refusal is named, not the connection', (t) async {
      inv = invoice('0001', [visa('ZZ Test One')]);
      await desks(t);
      await costsWindow(t, ceo, inv);
      await fill(t, ceo, 'cost-line-0', '250000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), contains('Post this cost?'));
      store.blocks = (path, data) => path.startsWith('finTxns/');
      await yes(t, ceo);
      expect(error(t, ceo), ledgerRefusedWords(correction: false));
      expect(entries(), isEmpty);
    });

    // A refusal that no longer applies must not be read beside the next
    // question: a press takes it away before the question opens.
    group('an older refusal is gone when the next press asks', () {
      /// COST-1 opened with Edit, 260,000 typed, Save change refused by
      /// the ledger: the refusal stands under the form.
      Future<void> refusedChange(WidgetTester t) async {
        await counted(t);
        await costsWindow(t, ceo, inv);
        await press(t, ceo, 'cost-line-edit-0');
        await type(t, ceo, 'cost-amount', '260000');
        store.blocks = (path, data) => path.startsWith('finTxns/');
        await press(t, ceo, 'cost-post');
        expect(question(t, ceo), contains('Change this cost?'));
        await yes(t, ceo);
        expect(error(t, ceo), ledgerRefusedWords());
        expect(entries(), ['COST-1']);
        store.blocks = null;
      }

      testWidgets('"Change this cost?"', (t) async {
        await refusedChange(t);
        await press(t, ceo, 'cost-post');
        expect(question(t, ceo), contains('Change this cost?'));
        expect(error(t, ceo), '');
        await yes(t, ceo);
        expect(error(t, ceo), '');
        expect(entries(), ['COST-1', 'COST-1-REV', 'COST-2']);
        expect(owed(), 260000);
      });

      testWidgets('"Remove this cost?"', (t) async {
        await refusedChange(t);
        await press(t, ceo, 'cost-line-remove-0');
        expect(question(t, ceo), contains('Remove this cost?'));
        expect(error(t, ceo), '');
        await yes(t, ceo);
        expect(error(t, ceo), '');
        expect(entries(), ['COST-1', 'COST-1-REV']);
        expect(owed(), 0);
      });

      testWidgets('"Post this cost on 2 services?"', (t) async {
        inv = invoice('0001', [visa('ZZ Test One'), visa('ZZ Test Two')]);
        await desks(t);
        await costsWindow(t, ceo, inv);
        await fill(t, ceo, 'cost-line-0', '100000');
        store.blocks = (path, data) => path.startsWith('finTxns/');
        await press(t, ceo, 'cost-post-all');
        expect(question(t, ceo), contains('Post this cost on 2 services?'));
        await yes(t, ceo);
        expect(error(t, ceo), ledgerRefusedWords(correction: false));
        expect(entries(), isEmpty);
        store.blocks = null;
        await press(t, ceo, 'cost-post-all');
        expect(question(t, ceo), contains('Post this cost on 2 services?'));
        expect(error(t, ceo), '');
        await yes(t, ceo);
        expect(error(t, ceo), '');
        expect(entries(), ['COST-1', 'COST-2']);
        expect(owed(), 200000);
      });
    });

    // A group of which the first bill landed before the ledger refused the
    // second used to end "... Nothing was changed. Post the rest again".
    group('a group post of which some lines landed', () {
      Future<void> twoLines(WidgetTester t) async {
        inv = invoice('0001', [visa('ZZ Test One'), visa('ZZ Test Two')]);
        await desks(t);
        store.blocks = (path, data) => path.endsWith('-COST-2');
      }

      testWidgets('"Post same cost on all": the first stands, said so', (
        t,
      ) async {
        await twoLines(t);
        await costsWindow(t, ceo, inv);
        await fill(t, ceo, 'cost-line-0', '100000');
        await press(t, ceo, 'cost-post-all');
        expect(await yes(t, ceo), contains('Post this cost on 2 services?'));
        expect(error(t, ceo), groupRefusedWords(1, 2));
        expect(error(t, ceo), isNot(contains('Nothing was changed')));
        expect(told(t, ceo), '');
        expect(entries(), ['COST-1']);
        expect(owed(), 100000);
      });

      testWidgets('Enter all costs: the first stands, said so', (t) async {
        await twoLines(t);
        await allCosts(t, ceo, inv);
        await t.tap(on(ceo, find.byKey(const ValueKey('steps-all-vendor-'))));
        await settle(t);
        await t.tap(on(ceo, find.text(vendorA.name)).last);
        await settle(t);
        await type(t, ceo, 'steps-all-amount', '100000');
        await press(t, ceo, 'steps-apply-all');
        await press(t, ceo, 'steps-next');
        await press(t, ceo, 'steps-post');
        final line = byKey(ceo, 'steps-error');
        expect(t.widget<Text>(line).data, groupRefusedWords(1, 2));
        expect(entries(), ['COST-1']);
        expect(owed(), 100000);
      });
    });
  });
}
