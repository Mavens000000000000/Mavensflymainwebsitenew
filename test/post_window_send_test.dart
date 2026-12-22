// The Post window sends by itself and stays open until the answer is there
// (screens 9 and posting-E4 of the audit of 22 December): it used to close
// first and send afterwards, so a refusal or a lost line cost the clerk every
// rate, cost and vendor of a whole group.
//
// Every traveller, account and price is made up.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mavensfly/data/service_posting.dart';

import 'support/fake_posting_server.dart';
import 'support/made_up_sign_in.dart';
import 'support/post_window.dart';
import 'support/posting_desk.dart' show sar;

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
  setUpAll(signInMadeUp);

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

  group('no answer', () {
    // By hand: 51,000 + 51,500 + 52,000 = 154,500.
    testWidgets('and it went through: the list says so, the window closes and '
        'hands back what was posted', (t) async {
      final w = await PostWindow.open(t, _visas(), service: 'visa',
          before: (s) => s.loseAnswer = true);
      await w.fill();
      await w.tap('post-confirm');
      expect((w.isOpen, w.refreshed), (false, 1));
      final r = w.result!;
      expect((r.held, r.gone, r.tried), (0, 0, true));
      final p = r.done!.postings.single;
      expect((p.invoice, p.agent, p.rows, p.totalPkr),
          ('MF-INV-7', 'Test Agent Two', 3, 154500));
    });

    // What stands between the console and the server gave up waiting and said
    // so itself, while the server went on: that is no "no".
    testWidgets('but a 502 of the gateway, and it went through: the same',
        (t) async {
      final asked = <String>[];
      await http.runWithClient(() async {
        final w = await PostWindow.open(t, _visas(), service: 'visa',
            send: (ask, server) async {
          await ask.postTo(server);
          return ask.postTo(const HttpServicePostingApi());
        });
        await w.fill();
        await w.tap('post-confirm');
        expect((w.isOpen, w.refreshed), (false, 1));
        final p = w.result!.done!.postings.single;
        expect((p.invoice, p.agent, p.rows, p.totalPkr),
            ('MF-INV-7', 'Test Agent Two', 3, 154500));
      }, () => MockClient((r) async {
            asked.add('${r.method} ${r.url.path}');
            return http.Response('<html>Bad gateway</html>', 502);
          }));
      expect([for (final a in asked) if (a.startsWith('POST')) a].single,
          endsWith('/admin/posting/post'), reason: 'sent once');
    });

    testWidgets('and nothing is posted: it says so, and the next press sends '
        'the same again', (t) async {
      var down = true;
      final w = await PostWindow.open(t, _visas(), service: 'visa',
          send: (ask, server) => down
              ? throw const PostingFailure('Could not reach the server.',
                  unanswered: true)
              : ask.postTo(server));
      await w.fill();
      await w.tap('post-confirm');
      expect((w.isOpen, w.refreshed, w.locked), (true, 1, false));
      expect(w.say('post-refused'), 'No answer came, and nothing is posted so '
          'far. Everything typed is still here. Wait a moment and press Post '
          'again: nothing is charged twice.');
      w.expectStillTyped();
      down = false;
      await w.tap('post-confirm');
      expect(w.server.posts.single.rates,
          {'1': 51000, '2': 51500, '3': 52000});
      expect(w.result!.done!.postings.single.rows, 3);
    });

    testWidgets('and the list cannot be read either: it may have gone '
        'through, and a second press charges nothing twice', (t) async {
      final w = await PostWindow.open(t, _visas(), service: 'visa',
          readable: false, before: (s) => s.loseAnswer = true);
      await w.fill();
      await w.tap('post-confirm');
      expect(w.isOpen, isTrue);
      expect(w.say('post-refused'), 'No answer came, and the list cannot be '
          'read either. It may have been posted all the same. Everything typed '
          'is still here. Press Post again: nothing is charged twice.');
      w.expectStillTyped();
      w.server.loseAnswer = false;
      await w.tap('post-confirm');
      final r = w.result!;
      expect((r.done!.postings.length, r.done!.already), (0, 3));
      expect([for (final x in w.server.rows.values) x.salePkr],
          [51000, 51500, 52000]);
    });

    testWidgets('and a part is posted: those leave the window, the others '
        'stay with what was typed', (t) async {
      var first = true;
      final w = await PostWindow.open(t, _visas(), service: 'visa',
          send: (ask, server) async {
        if (!first) return ask.postTo(server);
        first = false;
        // The first agent's invoice was written, then the line went.
        for (final id in ['1', '2']) {
          server.rows[id] = server.rows[id]!.saved(invoice: 'MF-INV-6',
              agentName: 'Test Agent Two', fields: {'salePkr': ask.rates[id]});
        }
        throw const PostingFailure('Could not reach the server.',
            unanswered: true);
      });
      await w.fill();
      await w.tap('post-confirm');
      expect(w.isOpen, isTrue);
      expect(w.say('post-went'), 'Posted: 2 to Test Agent Two on MF-INV-6.');
      expect(w.say('post-refused'), 'No answer came. 1 row not posted so far. '
          'Press Post again: nothing is charged twice.');
      expect((w.has('post-rate-1'), w.box('post-rate-3')), (false, '52000'));
      expect(w.button, 'Post 1 to agent account');
      await w.tap('post-confirm');
      expect(w.server.posts.single.ids, ['3']);
      final r = w.result!;
      expect((w.isOpen, r.held), (false, 0));
      expect([for (final p in r.done!.postings) (p.invoice, p.rows, p.totalPkr)],
          [('MF-INV-6', 2, 102500), ('MF-INV-7', 1, 52000)]);
    });
  });

  group('the server does not take every row', () {
    List<PostingRow> stays() => [
          for (final (i, name) in ['One', 'Two', 'Three'].indexed)
            hotelRow('${i + 1}', 'Traveller $name', agent: 'AG1',
                price: sar(470)),
        ];

    testWidgets('the posted ones leave, the others stay and say why; closed '
        'then, the page still hears what was posted', (t) async {
      final w = await PostWindow.open(t, stays());
      await w.text('post-description', 'Group of three');
      // Somebody takes the rooms off the third booking meanwhile.
      w.server.rows['3'] = hotelRow('3', 'Traveller Three', agent: 'AG1',
          price: sar(470), rooms: 0);
      await w.tap('post-confirm');
      expect((w.isOpen, w.refreshed), (true, 1));
      expect(w.say('post-went'), 'Posted: 2 to Test Agent One on MF-INV-7.');
      expect(w.say('post-refused'), '1 row not posted. Traveller Three: Rooms '
          'not stated — needed to price per room per night.');
      expect((w.has('post-rate-1'), w.has('post-rate-3')), (false, true));
      expect(w.box('post-description'), 'Group of three');
      expect(w.say('post-total'), 'PKR 289,520');
      await w.tap('post-cancel');
      await w.tap('post-leave-yes');
      final r = w.result!;
      expect((r.held, r.done!.postings.single.rows, r.done!.blocked.length),
          (1, 2, 1));
    });

    testWidgets('none of them: everything stays as it was typed', (t) async {
      final w = await PostWindow.open(t, _visas(), service: 'visa',
          before: (s) => s.blockPost = 'Rate required');
      await w.fill();
      await w.tap('post-confirm');
      expect(w.isOpen, isTrue);
      expect(w.say('post-refused'), 'Nothing was posted. x: Rate required.\n'
          'Everything typed is still here.');
      w.expectStillTyped();
      await w.tap('post-cancel');
      await w.tap('post-leave-yes');
      expect((w.result!.done, w.result!.held, w.result!.tried), (null, 3, true));
    });

    testWidgets('each reason stands once, with whose it is', (t) async {
      final w = await PostWindow.open(t, _visas(), service: 'visa',
          send: (ask, _) async => const PostingOutcome(
                postings: [], already: 0,
                blocked: [
                  (name: 'Test Traveller 1', reason: 'Rate required'),
                  (name: 'Test Traveller 2', reason: 'Rate required'),
                ],
                failed: ['The posting failed. Try again.'],
              ));
      await w.fill();
      await w.tap('post-confirm');
      expect(w.say('post-refused'), 'Nothing was posted. Test Traveller 1, '
          'Test Traveller 2: Rate required.\n1 row: The posting failed. Try '
          'again.\nEverything typed is still here.');
    });

    testWidgets('and one that was deleted meanwhile is told apart', (t) async {
      final w = await PostWindow.open(t, _visas(), service: 'visa');
      await w.fill();
      w.server.rows.remove('2');
      await w.tap('post-confirm');
      final r = w.result!;
      expect((w.isOpen, r.done!.postings.single.rows, r.gone, r.held),
          (false, 2, 1, 0));
    });
  });

  group('closed without posting', () {
    testWidgets('it says that nothing was done, and asks nothing when nothing '
        'was typed', (t) async {
      final w = await PostWindow.open(t, _visas(), service: 'visa');
      await w.tap('post-agent-false');
      await w.press('Test Agent Two');
      await w.tap('post-cancel');
      final r = w.result!;
      expect((w.isOpen, r.done, r.held, r.tried), (false, null, 3, false));
    });

    for (final (by, leave) in <(String, Future<void> Function(PostWindow w))>[
      ('Cancel', (w) => w.tap('post-cancel')),
      ('the back key', (w) async {
        await w.t.binding.handlePopRoute();
        await w.t.pumpAndSettle();
      }),
    ]) {
      testWidgets('by $by it asks first when something was typed', (t) async {
        final w = await PostWindow.open(t, _visas(), service: 'visa');
        await w.fill();
        await leave(w);
        expect(find.text('What you typed in this window is lost.'),
            findsOneWidget);
        await w.tap('post-leave-no');
        w.expectStillTyped();
        await leave(w);
        await w.tap('post-leave-yes');
        expect((w.isOpen, w.server.posts.length), (false, 0));
      });
    }
  });

  testWidgets('nothing can be changed while the answer is awaited: neither a '
      'rate nor the window itself', (t) async {
    final hold = Completer<void>();
    final w = await PostWindow.open(t, _visas(), service: 'visa',
        send: (ask, server) async {
      await hold.future;
      return ask.postTo(server);
    });
    await w.fill();
    await t.tap(w.key('post-confirm'));
    await t.pump();
    await t.tap(w.key('post-rate-1'), warnIfMissed: false);
    await t.pump();
    expect(t.testTextInput.isVisible, isFalse, reason: 'no box takes the keys');
    await t.binding.handlePopRoute();
    await t.pump();
    expect((w.isOpen, w.has('post-leave')), (true, false));
    hold.complete();
    await t.pumpAndSettle();
    expect(w.result!.done!.postings.single.rows, 3);
  });

  // The server takes 200 rows in one posting (posting-E4: 201 ticked, every
  // rate typed, and all of it lost to the refusal).
  testWidgets('201 rows: the window says at its opening that one is too many, '
      'and does not post', (t) async {
    final w = await PostWindow.open(t, _visas(201), service: 'visa');
    expect(w.say('post-most'), 'At most 200 rows go in one posting and 201 '
        'are ticked here. Close this window and untick 1, then post it after '
        'these.');
    await w.tap('post-agent-false');
    await w.press('Test Agent Two');
    expect(w.button, 'Post 201 to agent account');
    expect(w.locked, isTrue);
  });

  testWidgets('200 rows post', (t) async {
    final w = await PostWindow.open(t, _visas(200), service: 'visa');
    expect(w.has('post-most'), isFalse);
    await w.tap('post-agent-false');
    await w.press('Test Agent Two');
    await w.tap('post-confirm');
    // 200 x 45,000.
    expect(w.result!.done!.postings.single.totalPkr, 9000000);
  });
}
