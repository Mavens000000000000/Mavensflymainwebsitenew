// The Post window on a laptop whose screen is low (screens 8 of the review of
// 22 December): a 1366 x 768 laptop leaves the browser about 650 px. The
// boxes over the list took all of it: the list was one row high, one pixel
// once riyals were chosen, and at 600 px the Post button was out of sight.
// Now the boxes and the rows scroll as one page over a bar that stays, and
// what was applied to the rows folds into one line, as on a phone.
//
// Every traveller, guest, account and price is made up.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';

import 'support/fake_posting_server.dart';
import 'support/post_window.dart';

const _n = 8;

extension on PostWindow {
  Rect at(String k) => t.getRect(key(k).last);

  /// The rows whose rate box stands whole in the page as it is scrolled now.
  int get inSight {
    final page = at('post-page');
    var n = 0;
    for (var i = 1; i <= _n; i++) {
      if (!has('post-rate-$i')) continue;
      final box = at('post-rate-$i');
      if (box.top >= page.top && box.bottom <= page.bottom) n++;
    }
    return n;
  }

  /// The bar with the totals and the buttons is whole on the screen.
  void expectBar() {
    for (final k in ['post-total', 'post-cancel', 'post-confirm']) {
      expect(at(k).bottom, lessThanOrEqualTo(size.height), reason: k);
    }
    expect(at('post-confirm').top, greaterThanOrEqualTo(at('post-page').bottom));
    expect(t.takeException(), isNull, reason: 'nothing runs over');
  }
}

void main() {
  for (final (size, rows) in const [
    (Size(1366, 650), 2),
    (Size(1280, 720), 2),
    (Size(1280, 600), 1),
  ]) {
    for (final service in ['visa', 'hotel']) {
      testWidgets('${size.width.toInt()} x ${size.height.toInt()}, $service: '
          'the bar stays, and the rows with their riyals are in sight as soon '
          'as they are applied', (t) async {
        final w = await PostWindow.open(t, [
          for (var i = 1; i <= _n; i++)
            service == 'hotel'
                ? hotelRow('$i', 'Test Guest $i', agent: 'AG1')
                : visaRow('$i', 'Test Traveller $i', back: true),
        ], service: service, size: size);
        w.expectBar();
        await w.header(rate: 470, cost: 400);
        w.expectBar();
        await w.tap('post-apply-all');
        w.expectBar();
        expect(w.has('post-rate-all'), isFalse, reason: 'one line now');
        expect(find.text('SAR 470 per row · ROE 77 · cost SAR 400'),
            findsOneWidget);
        expect(w.inSight, greaterThanOrEqualTo(rows));

        // Every row can be brought to the screen whole and corrected there.
        await w.text('post-rate-$_n', '480');
        final page = w.at('post-page'), last = w.at('post-rate-$_n');
        expect(last.top >= page.top && last.bottom <= page.bottom, isTrue,
            reason: '$last in $page');
        w.expectBar();

        // And the boxes come back.
        await w.top();
        await w.tap('post-fold');
        expect((w.box('post-rate-all'), w.box('post-cost-all')), ('470', '400'));
      });
    }
  }

  testWidgets('a reason as long as they come does not push the buttons out',
      (t) async {
    const long = 'Working does not add up: SAR 470 at 77 is PKR 36,190, not '
        'PKR 40,000. Open the row again.';
    final w = await PostWindow.open(t, [
      for (var i = 1; i <= _n; i++) visaRow('$i', 'Test Traveller $i'),
    ].map((r) => r.saved(invoice: '')).toList(),
        service: 'visa',
        size: const Size(1280, 600),
        send: (ask, _) async => PostingOutcome(postings: const [], already: 0,
            blocked: [
              for (final id in ask.ids)
                (name: 'Test Traveller $id', reason: '$long ($id)'),
            ]));
    await w.tap('post-confirm');
    expect(w.say('post-refused'), contains('And 5 rows for other reasons.'));
    w.expectBar();
    expect(w.at('post-page').height, greaterThan(300));
  });

  testWidgets('a laptop with room keeps the boxes open', (t) async {
    final w = await PostWindow.open(t,
        [for (var i = 1; i <= _n; i++) hotelRow('$i', 'Test Guest $i')],
        size: const Size(1440, 900));
    await w.header(rate: 470);
    await w.tap('post-apply-all');
    expect((w.has('post-rate-all'), w.has('post-fold')), (true, false));
    w.expectBar();
  });

  testWidgets('the red sign about the dates does not lie on their boxes',
      (t) async {
    final w = await PostWindow.open(t,
        [visaRow('1', 'Test Traveller 1', back: true)],
        service: 'visa', size: const Size(1366, 650));
    final sign = w.at('post-no-dates-alert');
    for (final label in ['Departure date', 'Return date']) {
      expect(t.getRect(find.text(label)).top, greaterThanOrEqualTo(sign.bottom),
          reason: label);
    }
  });
}
