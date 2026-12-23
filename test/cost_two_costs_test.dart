// Two costs of one service on one line are two costs. The Posting Center
// once numbered a cost by the line it had at the time, so a line can carry
// two standing costs of the same service: COST-2, 200,000, and COST-Eabc,
// 210,000, owed 410,000 together. The first version of this repair searched
// the line widely and settled the one cost with the other: when the CEO
// changed the second while a clerk's correction of the first waited, the
// vendor was owed 230,000 instead of 430,000; when the CEO removed it, 0
// instead of 200,000; and the question said nothing of it.
//
// A bill belongs to the bill it says it replaces (replacesRef). A bill that
// says nothing takes the place of a cost of its line and service only when
// it is the first one entered after that cost was cancelled. What stood
// beside a cost already is another cost: what is done to the one is never
// done to the other, and the question names it as standing as well.
//
// The REAL costs window, the REAL cost writer and the REAL Vouchers register
// run on every desk over an in-memory Firestore (support/cost_desks.dart);
// every case reads back finTxns. Made-up names only.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';

import 'support/cost_desks.dart';

const _n = 'MF-INV-261222-0001';

void main() {
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  /// Two travellers' visas on one line number, each costed by itself.
  Future<(Desk, Desk)> twoCosts(
    WidgetTester t, {
    String first = '2',
    String second = 'Eabc',
  }) async {
    final inv = invoice('0001', [visa('ZZ Test Two'), visa('ZZ Test Three')]);
    put(inv, first, 200000, line: 1);
    put(inv, second, 210000, line: 1);
    houseRules();
    final clerk = Desk('clerk', approves: false, voids: false);
    final ceo = Desk('ceo', ceo: true);
    await office(t, [clerk, ceo]);
    expect(owed(), 410000);
    return (clerk, ceo);
  }

  InvoiceDoc inv() =>
      invoice('0001', [visa('ZZ Test Two'), visa('ZZ Test Three')]);

  group('one of two costs on a line is corrected by a clerk, and the CEO', () {
    /// The clerk's correction of COST-2 waits: COST-2 is still owed.
    Future<(Desk, Desk)> clerkCorrected(WidgetTester t) async {
      final (clerk, ceo) = await twoCosts(t);
      await costsWindow(t, clerk, inv());
      final words = await correct(t, clerk, 'cost-edit-$_n-COST-2', '220000');
      expect(
        words,
        contains(
          'Both wait for a finance approver, and $_n-COST-2 stays '
          'owed until then.',
        ),
      );
      expect(entries(), [
        'COST-2',
        'COST-2-REV waits',
        'COST-3 waits',
        'COST-Eabc',
      ]);
      expect(owed(), 410000);
      return (clerk, ceo);
    }

    testWidgets('changes the other: the correction keeps waiting', (t) async {
      final (_, ceo) = await clerkCorrected(t);
      await costsWindow(t, ceo, inv());
      final words = await correct(t, ceo, 'cost-edit-$_n-COST-Eabc', '230000');
      expect(
        words,
        contains(
          '$_n-COST-Eabc (PKR 210,000) is cancelled and PKR 230,000 '
          'to ZZ Test Desk is posted in its place as $_n-COST-4.',
        ),
      );
      expect(words, isNot(contains('COST-2-REV')));
      expect(entries(), [
        'COST-2',
        'COST-2-REV waits',
        'COST-3 waits',
        'COST-4',
        'COST-Eabc',
        'COST-Eabc-REV',
      ]);
      expect(owed(), 430000);
    });

    testWidgets('removes the other: the correction keeps waiting', (t) async {
      final (_, ceo) = await clerkCorrected(t);
      await costsWindow(t, ceo, inv());
      final words = await remove(t, ceo, 'cost-reverse-$_n-COST-Eabc');
      expect(
        words,
        contains(
          '$_n-COST-Eabc, PKR 210,000 to ZZ Test Desk, is cancelled '
          'by a reversal entry.',
        ),
      );
      expect(entries(), [
        'COST-2',
        'COST-2-REV waits',
        'COST-3 waits',
        'COST-Eabc',
        'COST-Eabc-REV',
      ]);
      expect(owed(), 200000);
    });
  });

  group('one of two costs on a line is corrected by both desks:', () {
    // The CEO's question is open while the clerk corrects the other cost.
    // What belongs to the cost changed: nothing is written, and the CEO
    // reads why.
    testWidgets('the CEO answers after the clerk: nothing is written', (
      t,
    ) async {
      final (clerk, ceo) = await twoCosts(t, first: '1', second: '2');
      await costsWindow(t, ceo, inv());
      await press(t, ceo, 'cost-edit-$_n-COST-2');
      await type(t, ceo, 'cost-amount', '215000');
      await press(t, ceo, 'cost-post');
      expect(question(t, ceo), contains('Change this cost?'));
      await costsWindow(t, clerk, inv());
      await correct(t, clerk, 'cost-edit-$_n-COST-1', '205000');
      expect(entries(), [
        'COST-1',
        'COST-1-REV waits',
        'COST-2',
        'COST-3 waits',
      ]);
      await yes(t, ceo);
      expect(
        error(t, ceo),
        'What belongs to this cost changed on another desk while the '
        'question was open. Nothing was changed. Look at the costs again.',
      );
      expect(entries(), [
        'COST-1',
        'COST-1-REV waits',
        'COST-2',
        'COST-3 waits',
      ]);
      expect(owed(), 410000);
    });

    // The clerk's removal of the other cost does not touch the CEO's.
    testWidgets('the clerk removes the other meanwhile: the CEO\'s change '
        'goes through', (t) async {
      final (clerk, ceo) = await twoCosts(t, first: '1', second: '2');
      await costsWindow(t, ceo, inv());
      await press(t, ceo, 'cost-edit-$_n-COST-2');
      await type(t, ceo, 'cost-amount', '215000');
      await press(t, ceo, 'cost-post');
      await costsWindow(t, clerk, inv());
      await remove(t, clerk, 'cost-reverse-$_n-COST-1');
      expect(owed(), 410000);
      await yes(t, ceo);
      expect(error(t, ceo), '');
      expect(told(t, ceo), 'Cost changed.');
      expect(entries(), [
        'COST-1',
        'COST-1-REV waits',
        'COST-2',
        'COST-2-REV',
        'COST-3',
      ]);
      expect(owed(), 415000);
    });

    // Both corrected by the clerk, the first with a slip of 900,000. The
    // CEO approves the second correction: the first keeps waiting, and the
    // question names what else stands on the line.
    testWidgets('the CEO approves one correction: the other keeps waiting', (
      t,
    ) async {
      final (clerk, ceo) = await twoCosts(t, first: '1', second: '2');
      await costsWindow(t, clerk, inv());
      await correct(t, clerk, 'cost-edit-$_n-COST-1', '900000');
      await correct(t, clerk, 'cost-edit-$_n-COST-2', '215000');
      expect(entries(), [
        'COST-1',
        'COST-1-REV waits',
        'COST-2',
        'COST-2-REV waits',
        'COST-3 waits',
        'COST-4 waits',
      ]);
      await register(t, ceo);
      await press(t, ceo, 'voucher-approve-$_n-COST-4');
      final words = await answer(t, ceo, 'Approve both');
      expect(
        words,
        allOf(
          contains('$_n-COST-4, Rs 215,000, took the place of $_n-COST-2.'),
          contains('The vendor is owed Rs 5,000 more.'),
          contains(
            '$_n-COST-1, Rs 200,000, and $_n-COST-3, Rs 900,000, '
            'stand for the same service as well.',
          ),
        ),
      );
      expect(told(t, ceo), 'Vouchers $_n-COST-4 and $_n-COST-2-REV approved.');
      expect(entries(), [
        'COST-1',
        'COST-1-REV waits',
        'COST-2',
        'COST-2-REV',
        'COST-3 waits',
        'COST-4',
      ]);
      expect(owed(), 415000);
    });
  });

  // The invoice form posts without a question: the clerk's waiting removal
  // of the first cost is not settled by a change of the second.
  testWidgets('the invoice form changes one while the removal of the other '
      'waits', (t) async {
    final (clerk, ceo) = await twoCosts(t, first: '1', second: '2');
    await costsWindow(t, clerk, inv());
    await remove(t, clerk, 'cost-reverse-$_n-COST-1');
    expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2']);
    const changed = (
      vendorId: 'VE-A',
      vendorName: 'ZZ Test Desk',
      service: 'visas',
      currency: 'PKR',
      fxAmount: 215000,
      fxRate: 1.0,
      amountPkr: 215000,
      persons: 1,
      perPersonFx: 215000,
      perPersonPkr: 215000,
      perVehicle: false,
      working: '',
    );
    final posted = await t.runAsync(
      () => postServiceCostLinks(
        writer: freshWriter(ceo),
        invoice: inv(),
        invoiceId: 'id-0001',
        costs: [(link: changed, lineIndex: 1)],
        existingTxns: txns(),
        by: ceo.email,
        approved: true,
      ),
    );
    expect(posted, ['$_n-COST-3']);
    expect(entries(), [
      'COST-1',
      'COST-1-REV waits',
      'COST-2',
      'COST-2-REV',
      'COST-3',
    ]);
    expect(owed(), 415000);
  });

  // Two new costs of one service on a line, both waiting: approved one by
  // one, and the question says that the other stands as well.
  testWidgets('two new costs on a line are approved one by one', (t) async {
    final inv = invoice('0001', [visa('ZZ Test One')]);
    put(inv, '1', 200000, approved: false);
    put(inv, '2', 210000, approved: false);
    houseRules();
    final ceo = Desk('ceo', ceo: true);
    await office(t, [ceo]);
    await register(t, ceo);
    await press(t, ceo, 'voucher-approve-$_n-COST-1');
    final words = await answer(t, ceo, 'Approve');
    expect(
      words,
      allOf(
        contains('The vendor is owed Rs 200,000 more.'),
        contains(
          '$_n-COST-2, Rs 210,000, stands for the same service as '
          'well.',
        ),
      ),
    );
    expect(entries(), ['COST-1', 'COST-2 waits']);
    expect(owed(), 200000);
  });

  // A cost corrected by a clerk, and the correction taken back by the clerk
  // too: both removals wait, and the line shows no cost. A new cost entered
  // on it takes the place of the last bill, the correction, and says so;
  // the CEO's approval of the first removal settles all of it.
  testWidgets('a new cost on a line whose corrected cost waits to be removed '
      'twice over', (t) async {
    final inv = invoice('0001', [visa('ZZ Test One')]);
    put(inv, '1', 240000);
    houseRules();
    final clerk = Desk('clerk', approves: false, voids: false);
    final ceo = Desk('ceo', ceo: true);
    await office(t, [clerk, ceo]);
    await costsWindow(t, clerk, inv);
    await correct(t, clerk, 'cost-line-edit-0', '250000');
    await remove(t, clerk, 'cost-line-remove-0');
    expect(entries(), [
      'COST-1',
      'COST-1-REV waits',
      'COST-2 waits',
      'COST-2-REV waits',
    ]);
    await fill(t, clerk, 'cost-line-0', '260000');
    await press(t, clerk, 'cost-post');
    await answer(t, clerk, 'Post cost');
    expect(store.docs['finTxns/$_n-COST-3']!['replacesRef'], '$_n-COST-2');
    expect(entries(), [
      'COST-1',
      'COST-1-REV waits',
      'COST-2 waits',
      'COST-2-REV waits',
      'COST-3 waits',
    ]);
    expect(owed(), 240000);
    await register(t, ceo);
    await press(t, ceo, 'voucher-approve-$_n-COST-1-REV');
    final words = await answer(t, ceo, 'Approve all 4');
    expect(
      words,
      allOf(
        contains('$_n-COST-3'),
        contains('The vendor is owed Rs 20,000 more.'),
      ),
    );
    expect(entries(), [
      'COST-1',
      'COST-1-REV',
      'COST-2',
      'COST-2-REV',
      'COST-3',
    ]);
    expect(owed(), 260000);
  });
}
