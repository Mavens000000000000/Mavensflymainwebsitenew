// The card where there is little room for it: a laptop of 768 lines, whose
// browser leaves some 650, a small phone, and the owner's phone while Safari
// keeps its bars. The invoices inside one payment lay below the edge there and
// nothing showed that there was more (review of the card after a posting,
// POST-5). Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;

import 'support/accounts_desk.dart';

final card = key('posted-card');

/// What of the card is on show without a touch: what scrolls in it, as high as
/// it stands on the screen.
Rect sight(WidgetTester t) => t.getRect(
  find.descendant(of: card, matching: find.byType(SingleChildScrollView)).first,
);

/// [words] on the card: the page behind it names the payment too.
Finder onCard(String words) =>
    find.descendant(of: card, matching: find.textContaining(words)).first;

bool inside(Rect all, Rect one) =>
    one.top >= all.top - .5 &&
    one.bottom <= all.bottom + .5 &&
    one.left >= all.left - .5 &&
    one.right <= all.right + .5;

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  for (final (name, size, letters) in [
    ('a laptop of 768 lines', const Size(1366, 650), 1.0),
    ('a phone under the bars of its browser', const Size(390, 664), 1.0),
    ('a small phone', const Size(360, 640), 1.0),
    ('a phone with large letters', const Size(390, 844), 1.4),
  ]) {
    testWidgets('$name: every invoice of the payment is in sight, and every '
        'button', (t) async {
      await FakeServer().run(() async {
        t.platformDispatcher.textScaleFactorTestValue = letters;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await openDesk(t, const PostingCenterScreen(), size: size);
        // Three invoices, and Rs 5,000 that stay on the account.
        await receiveFromAlNoor(t, pkr: 205000);
        final screen = Offset.zero & size;
        final all = sight(t);
        for (var i = 0; i < 4; i++) {
          final part = t.getRect(key('posted-part-$i'));
          expect(inside(all, part), isTrue, reason: 'part $i at $part in $all');
        }
        // Its number, which is written on the paper, stands over them.
        final number = t.getRect(onCard('MF-CRV-'));
        expect(inside(all, number), isTrue, reason: 'number at $number');
        for (final k in [
          'view', 'edit', 'print', 'download', 'send', 'back', 'forward', //
          'another', 'close',
        ]) {
          final at = t.getRect(key('posted-$k'));
          expect(inside(screen, at), isTrue, reason: '$k at $at');
          expect(at.height, greaterThanOrEqualTo(40), reason: k);
        }
        expect(t.takeException(), isNull);

        // What is left lies under the edge, with a bar that says so.
        final scroll = t
            .state<ScrollableState>(
              find
                  .descendant(of: card, matching: find.byType(Scrollable))
                  .first,
            )
            .position;
        final bar = t.widget<Scrollbar>(
          find.descendant(of: card, matching: find.byType(Scrollbar)),
        );
        expect(bar.thumbVisibility, isTrue);
        scroll.jumpTo(scroll.maxScrollExtent);
        await t.pump();
        expect(
          inside(sight(t), t.getRect(onCard('554821'))),
          isTrue,
          reason: 'the last fact can be reached',
        );
      });
    });
  }

  testWidgets('a payment over many invoices: its number stays over them', (
    t,
  ) async {
    await FakeServer().run(() async {
      for (var i = 1; i <= 12; i++) {
        desk.docs['invoices/more$i'] = {
          ...desk.docs[desk.col('invoices').first.key]!,
          'number': 'MF-INV-20261211-${'$i'.padLeft(4, '0')}',
          'createdAt': DateTime.utc(2026, 12, 11, 5, i).toIso8601String(),
        };
      }
      await openDesk(
        t,
        const PostingCenterScreen(),
        size: const Size(390, 664),
      );
      await receiveFromAlNoor(t, pkr: 200000 + 12 * 15252);
      final all = sight(t);
      final number = t.getRect(onCard('MF-CRV-'));
      expect(inside(all, number), isTrue, reason: '$number in $all');
      await t.ensureVisible(key('posted-part-14'));
      await settle(t, 4);
      expect(inside(sight(t), t.getRect(key('posted-part-14'))), isTrue);
      expect(key('posted-close').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
