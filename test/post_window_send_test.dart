// The Post window sends by itself and stays open until the answer is there
// (screens 9 and posting-E4 of the audit of 22 December): it used to close
// first and send afterwards, so a refusal or a lost line cost the clerk every
// rate, cost and vendor of a whole group.
//
// Every traveller, account and price is made up.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';

import 'support/fake_posting_server.dart';
import 'support/post_window.dart';

/// Three visas from the sheet at 45,000 each, on no account yet.
List<PostingRow> _visas([int n = 3]) => [
      for (var i = 1; i <= n; i++)
        visaRow('$i', 'Test Traveller $i', back: true),
    ];

extension on PostWindow {
  /// What a clerk types: the agent, a rate for each traveller, the words.
  Future<void> fill() async {
    await tap('post-agent-false');
    await press('Test Agent Two');
    await text('post-rate-1', '51000');
    await text('post-rate-2', '51500');
    await text('post-rate-3', '52000');
    await text('post-description', 'Group of three');
  }

  void expectStillTyped() {
    expect([for (final i in [1, 2, 3]) box('post-rate-$i')],
        ['51000', '51500', '52000']);
    expect(box('post-description'), 'Group of three');
    expect(find.text('Test Agent Two'), findsOneWidget);
  }
}

void main() {
  testWidgets('waits for the answer with its buttons off, and closes on a yes',
      (t) async {
    final hold = Completer<void>();
    final w = await PostWindow.open(t, _visas(), service: 'visa',
        send: (ask, server) async {
      await hold.future;
      return ask.postTo(server);
    });
    await w.fill();
    expect(w.button, 'Post 3 to agent account');
    await t.tap(w.key('post-confirm'));
    await t.pump();
    expect((w.button, w.locked), ('Posting 3…', true));
    // Twice pressed is once sent.
    await t.tap(w.key('post-confirm'), warnIfMissed: false);
    await t.tap(w.key('post-cancel'), warnIfMissed: false);
    await t.pump();
    expect((w.isOpen, w.server.posts.length), (true, 0));
    hold.complete();
    await t.pumpAndSettle();
    expect((w.isOpen, w.server.posts.length), (false, 1));
    final r = w.result!;
    expect((r.held, r.gone, r.tried), (0, 0, true));
    final p = r.done!.postings.single;
    expect((p.agent, p.rows, p.totalPkr), ('Test Agent Two', 3, 154500));
  });

  testWidgets('stays when the server refuses, says why, and has everything '
      'typed for the next press', (t) async {
    var refuse = true;
    final w = await PostWindow.open(t, _visas(), service: 'visa',
        send: (ask, server) => refuse
            ? throw const PostingFailure(
                'Choose a travel agent or customer from the list.')
            : ask.postTo(server));
    await w.fill();
    await w.tap('post-confirm');
    expect(w.isOpen, isTrue);
    expect(w.say('post-refused'), 'Choose a travel agent or customer from the '
        'list. Everything typed is still here.');
    expect((w.button, w.locked), ('Post 3 to agent account', false));
    w.expectStillTyped();
    refuse = false;
    await w.tap('post-confirm');
    expect(w.server.posts.single.rates, {'1': 51000, '2': 51500, '3': 52000});
    expect((w.isOpen, w.result!.done!.postings.single.rows), (false, 3));
  });

  testWidgets('gives the window back whatever goes wrong', (t) async {
    final w = await PostWindow.open(t, _visas(), service: 'visa',
        send: (_, _) => throw StateError('made to fail'));
    await w.fill();
    await w.tap('post-confirm');
    expect('${t.takeException()}', contains('made to fail'));
    expect((w.isOpen, w.locked), (true, false));
    expect(w.say('post-refused'), startsWith('That did not work.'));
    w.expectStillTyped();
  });

  testWidgets('closed without posting says that nothing was done', (t) async {
    final w = await PostWindow.open(t, _visas(), service: 'visa');
    await w.tap('post-cancel');
    final r = w.result!;
    expect((w.isOpen, r.done, r.held, r.tried), (false, null, 3, false));
  });
}
