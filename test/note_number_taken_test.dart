// An accountant who numbers notes by hand uses a number twice. The second note
// then took the place of the first one in the ledger: another customer's credit
// was gone without a word, and the card said "Nothing was posted again" (review
// of the card after a posting, POST-4). A note is written under a number that
// is free, or not at all. Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;

import 'support/accounts_desk.dart';

final card = key('posted-card');
String window(WidgetTester t) => wordsIn(t, find.byType(Dialog).last);

List<FinTxn> notes() => [
  for (final r in deskRows())
    if (r.refNo.startsWith(RegExp('MF-[CD]N-'))) r,
];

void desk_(String what, Future<void> Function(WidgetTester t) body) =>
    testWidgets(what, (t) async {
      await FakeServer().run(() async {
        await openDesk(t, const PostingCenterScreen());
        await body(t);
      });
    });

/// A note of Rs 9,000 for Zara, under [number].
Future<void> noteForZara(WidgetTester t, String door, String number) async {
  await openDoor(t, door);
  await choosePerson(t, 'note-party', zara);
  await t.enterText(key('note-amount'), '9000');
  await t.enterText(key('note-reason'), 'Visa refused, agreed');
  await t.enterText(key('note-ref'), number);
  await press(t, key('note-post'));
}

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  for (final door in ['Credit note', 'Debit note']) {
    desk_('$door under a number that another note has: refused in words, and '
        'both accounts stay as they were', (t) async {
      await postNote(t, credit: true, pkr: 3000);
      final first = notes().single;
      expect(statementOf(alNoor), 197000);
      await press(t, key('posted-close'));

      await noteForZara(t, door, first.refNo);
      expect(card, findsNothing);
      final words = window(t);
      expect(words, contains('${first.refNo} belongs to another entry'));
      expect(words, contains('Rs 3,000'), reason: 'which one');
      expect(words, contains('Al Noor Travels'), reason: 'whose');
      expect(words, contains('Nothing was posted.'));
      expect(statementOf(alNoor), 197000);
      expect(statementOf(zara), 0);
      expect(notes().single.partyId, alNoor.id);

      // What is typed stays; with a number of its own it is posted.
      await t.enterText(key('note-ref'), 'MF-CN-9001');
      await press(t, key('note-post'));
      expect(card, findsOneWidget);
      expect(wordsIn(t, card), contains('MF-CN-9001'));
      expect(wordsIn(t, card), isNot(contains('Nothing was posted again')));
      expect(statementOf(alNoor), 197000);
      expect(statementOf(zara), door == 'Credit note' ? -9000 : 9000);
      expect(notes(), hasLength(2));
      // And the first one is still in the sitting.
      expect(wordsIn(t, card), contains('2 of 2 this sitting'));
      final trial = trialSides();
      expect(trial.debit, trial.credit);
    });
  }

  desk_('the answer was lost and the amount is changed then: the note that is '
      'there is named, not written over and not posted beside', (t) async {
    // For good: the library asks again by itself, and would find it.
    var lost = false;
    desk.answerLost = (paths, _) =>
        lost = lost || paths.any((p) => p.startsWith('finTxns/'));
    await postNote(t, credit: true, pkr: 3000);
    desk.answerLost = null;
    expect(notes().single.amountPkr, 3000);
    await t.enterText(key('note-amount'), '4000');
    await press(t, key('note-post'));
    expect(card, findsNothing);
    final words = window(t);
    expect(words, contains('${notes().single.refNo} is in the ledger already'));
    expect(words, contains('Rs 3,000'));
    expect(words, contains('correct it in Vouchers'));
    expect(words, isNot(contains('belongs to another')));
    expect(notes().single.amountPkr, 3000);
    expect(statementOf(alNoor), 197000);
  });
}
