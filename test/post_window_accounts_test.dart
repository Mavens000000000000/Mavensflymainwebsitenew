// Whom the Post window charges (audit 29, posting-E12): with rows of a direct
// customer it said "Agent" over an empty box and posted to the customer; with
// rows of two agencies it named neither and spoke of one invoice.
//
// Every account and traveller is made up; every sum was added up by hand.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/posting_dialog.dart'
    show PostingRequest;

import 'support/fake_posting_server.dart';
import 'support/post_window.dart';

const _customers = [
  PostingAgent('CU1', 'Test Customer One'),
  PostingAgent('CU2', 'Test Customer Two'),
];

/// An unposted visa for PKR [sale] of the account [of].
PostingRow _visa(String id, String of, {num sale = 45000}) => PostingRow(
      id: id,
      line: int.parse(id),
      fields: {
        'name': 'Test Traveller $id',
        'passportNumber': 'ZZ100000$id',
        'visaType': 'Umrah',
        'salePkr': sale,
      },
      errors: const [],
      state: 'imported',
      agentId: of,
      agentName: kTestAccounts[of] ??
          _customers.firstWhere((c) => c.id == of).name,
      importedAt: '2026-12-20T08:00:00Z',
      source: 'visas.xlsx',
      postingRef: '',
      invoice: '',
      postedBy: '',
      postedAt: '',
      paidPkr: 0,
      importStatus: '',
      allocation: '',
      posting: '',
      payment: '',
      block: '',
    );

void main() {
  Future<PostWindow> open(WidgetTester t, List<PostingRow> rows,
          {Size size = const Size(1280, 1000), List<PostingRequest>? sent}) =>
      PostWindow.open(t, rows,
          service: 'visa',
          size: size,
          customers: _customers,
          send: (ask, _) async {
            sent?.add(ask);
            return PostingOutcome(postings: [
              PostingDone('MF-PST-1', 'MF-INV-1', 'Test Agent One',
                  ask.ids.length, 1),
            ], already: 0);
          });

  /// What the box of the account says.
  Finder inBox(PostWindow w, bool b2c, String words) => find.descendant(
      of: w.key('post-agent-$b2c'), matching: find.text(words));

  testWidgets('rows of two agencies stand under the name of each, with the sum '
      'of its invoice', (t) async {
    final sent = <PostingRequest>[];
    final w = await open(t, [
      _visa('1', 'AG1'), _visa('2', 'AG2', sale: 50000), _visa('3', 'AG1'),
      _visa('4', 'AG1'), _visa('5', 'AG2'), //
    ], sent: sent);
    expect(find.text('Post to 2 accounts'), findsOneWidget);
    expect(inBox(w, false, '2 accounts, as allocated'), findsOneWidget);
    // 3 × 45,000 = 135,000 and 50,000 + 45,000 = 95,000.
    expect(w.say('post-account-AG1'),
        'Test Agent One · 3 rows · PKR 135,000 · own invoice');
    expect(w.say('post-account-AG2'),
        'Test Agent Two · 2 rows · PKR 95,000 · own invoice');
    expect(
        find.textContaining(
            'One invoice is raised for each of the 2 accounts with a line per '
            'entry'),
        findsOneWidget);
    void inOrder(List<String> keys) {
      final down = [for (final k in keys) t.getTopLeft(w.key(k)).dy];
      expect(down, [...down]..sort(), reason: '$keys');
    }

    inOrder(['post-account-AG1', 'post-rate-1', 'post-rate-3']);
    await w.see('post-rate-5');
    inOrder([
      'post-rate-4', 'post-account-AG2', 'post-rate-2', 'post-rate-5', //
    ]);

    expect(w.button, 'Post 5 to 2 accounts');
    await w.tap('post-confirm');
    expect(sent.single.agentId, '', reason: 'each to its own');
    expect(sent.single.ids, ['1', '2', '3', '4', '5']);
  });

  testWidgets('a row that waits is not in the sum of its account', (t) async {
    final w = await open(
        t, [_visa('1', 'AG1'), _visa('2', 'AG1', sale: 0), _visa('3', 'AG2')]);
    expect(w.say('post-account-AG1'),
        'Test Agent One · 2 rows · 1 ready · PKR 45,000 · own invoice');
    expect(w.button, 'Post the 2 ready');
  });

  testWidgets('one agent chosen for all is named, and can be taken back',
      (t) async {
    final sent = <PostingRequest>[];
    final w =
        await open(t, [_visa('1', 'AG1'), _visa('2', 'AG2')], sent: sent);
    await w.tap('post-agent-false');
    await w.press('Test Agent Two');
    expect(find.text('Post to agent account: Test Agent Two'), findsOneWidget);
    expect(w.has('post-account-AG1'), isFalse);
    expect(find.textContaining('One invoice is raised for Test Agent Two with'),
        findsOneWidget);
    expect(w.button, 'Post 2 to agent account');

    await w.tap('post-agent-false');
    await w.press('2 accounts, as allocated');
    expect(w.has('post-account-AG1'), isTrue);

    await w.tap('post-agent-false');
    await w.press('Test Agent Two');
    await w.tap('post-confirm');
    expect(sent.single.agentId, 'AG2');
  });

  testWidgets('rows of one direct customer open on him', (t) async {
    final sent = <PostingRequest>[];
    final w =
        await open(t, [_visa('1', 'CU1'), _visa('2', 'CU1')], sent: sent);
    expect(find.text('Post to customer account: Test Customer One'),
        findsOneWidget);
    expect(inBox(w, true, 'Test Customer One'), findsOneWidget);
    expect(find.text('Agent *'), findsNothing);
    expect(w.button, 'Post 2 to customer account');

    // While an agent is looked for they are still his, and are called so.
    await t.tap(find.text('B2B · Travel agent'));
    await t.pumpAndSettle();
    expect(find.text('Post to customer account: Test Customer One'),
        findsOneWidget);
    expect(w.button, 'Post 2 to customer account');
    await t.tap(find.text('B2C · Cash sale / customer'));
    await t.pumpAndSettle();
    expect(inBox(w, true, 'Test Customer One, as allocated'), findsOneWidget);
    expect(w.button, 'Post 2 to customer account');
    await w.tap('post-confirm');
    expect(sent.single.ids, ['1', '2']);
  });

  testWidgets('rows of two direct customers go to each, as allocated',
      (t) async {
    final sent = <PostingRequest>[];
    final w =
        await open(t, [_visa('1', 'CU1'), _visa('2', 'CU2')], sent: sent);
    expect(inBox(w, true, '2 accounts, as allocated'), findsOneWidget);
    expect(w.say('post-account-CU2'),
        'Test Customer Two · 1 row · PKR 45,000 · own invoice');
    expect(w.button, 'Post 2 to 2 accounts');
    await w.tap('post-confirm');
    expect(sent.single.agentId, '');
    expect(sent.single.ids, ['1', '2']);
  });

  testWidgets('a row without an account stands apart, and says so', (t) async {
    final w = await open(t, [_visa('1', 'AG1'), _visa('2', '')]);
    expect(w.say('post-account-'), 'Agent not selected · 1 row');
    expect(w.say('post-account-AG1'),
        'Test Agent One · 1 row · PKR 45,000 · own invoice');
    expect(find.text('Post to agent account: Test Agent One'), findsOneWidget);
    expect(w.button, 'Post the 1 ready');
  });

  testWidgets('an agency\'s row is no customer\'s: B2C asks for one', (t) async {
    final w = await open(t, [_visa('1', 'AG1')]);
    await t.tap(find.text('B2C · Cash sale / customer'));
    await t.pumpAndSettle();
    expect(w.say('post-why-1'), contains('Customer not selected'));
    expect(w.button, 'Post the 0 ready');
  });

  for (final size in [
    const Size(1366, 650), const Size(1280, 650), const Size(390, 844),
    const Size(360, 640), //
  ]) {
    testWidgets('fits a window of ${size.width.toInt()}', (t) async {
      final w = await open(t, [_visa('1', 'AG1'), _visa('2', 'CU2')],
          size: size);
      expect(t.takeException(), isNull);
      await w.see('post-account-AG1');
      final at = t.getRect(w.key('post-account-AG1'));
      expect((at.left >= 0, at.right <= size.width), (true, true));
    });
  }
}
