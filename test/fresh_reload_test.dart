// The console after a release (8 Dec 2026): Cloudflare kept main.dart.js
// in browsers for 4 hours, so an old main.dart.js met new part files and
// the console showed "The console failed to load" with
// "Success callback invoked but part main.dart.js_12.part.js not loaded".
// The guard now fetches the newest files and reloads once by itself, and
// Try again does the same on purpose.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/pwa/fresh_reload.dart';
import 'package:mavensfly/core/routing/app_router.dart';

const _owner = "Loading https://admin.mavensflytravel.com/main.dart.js_12.part.js"
    "?dart2jsRetry=3 failed: Success callback invoked but part "
    "main.dart.js_12.part.js not loaded.\nContext:\nevent log:\nnull\n";
const _offline = 'Loading https://admin.mavensflytravel.com/main.dart.js_3.part.js'
    ' failed: TypeError: Failed to fetch';
const _title = 'The console failed to load';

void main() {
  group('reading the load error', () {
    test('the error the owner saw is a stale cached build', () {
      final e = DeferredLoadException(_owner);
      expect(isStaleBuildLoadError(e), isTrue);
      expect(isDeferredLoadError(e), isTrue);
    });

    test('a part that could not be fetched is a load error, not a stale build',
        () {
      final e = DeferredLoadException(_offline);
      expect(isStaleBuildLoadError(e), isFalse);
      expect(isDeferredLoadError(e), isTrue);
    });

    test('an ordinary error is neither', () {
      final e = Exception('Firebase: permission-denied');
      expect(isStaleBuildLoadError(e), isFalse);
      expect(isDeferredLoadError(e), isFalse);
    });

    test('the failing part is named with the three retries dart2js uses', () {
      expect(partUrlsIn(DeferredLoadException(_owner)), [
        'https://admin.mavensflytravel.com/main.dart.js_12.part.js',
        'https://admin.mavensflytravel.com/main.dart.js_12.part.js?dart2jsRetry=1',
        'https://admin.mavensflytravel.com/main.dart.js_12.part.js?dart2jsRetry=2',
        'https://admin.mavensflytravel.com/main.dart.js_12.part.js?dart2jsRetry=3',
      ]);
      expect(partUrlsIn(Exception('nothing here')), isEmpty);
    });

    test('off the web nothing is ever reloaded', () async {
      expect(await startFreshReload(const ['x'], force: true), isFalse);
      markFreshReloadGuard(); // no page script: must not throw
    });
  });

  group('the console load guard', () {
    late List<(List<String>, bool)> calls;
    late Completer<bool> answer;
    late int loads;

    setUp(() {
      calls = [];
      loads = 0;
      // A new answer per call, made inside the test's fake clock (a
      // completer made in setUp would answer on the real clock).
      freshReloadHook = (urls, {force = false}) {
        calls.add((urls, force));
        answer = Completer<bool>();
        return answer.future;
      };
    });
    tearDown(() => freshReloadHook = startFreshReload);

    // A real part load fails a little later, after the frame that
    // listens to it, like a network request.
    Future<void> pump(WidgetTester t, Object Function() failure) async {
      await t.pumpWidget(MaterialApp(
        home: DeferredRoute(
          load: () async {
            loads++;
            await Future<void>.delayed(const Duration(milliseconds: 5));
            throw failure();
          },
          loaded: (_) => const Text('loaded'),
          loading: const Text('loading'),
          errorTitle: _title,
          outsideShell: true,
        ),
      ));
      expect(find.text('loading'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 10));
      await t.pump();
    }

    testWidgets('a stale build reloads by itself and never shows the error',
        (t) async {
      await pump(t, () => DeferredLoadException(_owner));
      expect(calls, hasLength(1));
      expect(calls.single.$2, isFalse, reason: 'automatic, not forced');
      expect(calls.single.$1,
          contains('https://admin.mavensflytravel.com/main.dart.js_12.part.js'));
      expect(find.text('loading'), findsOneWidget);
      expect(find.text(_title), findsNothing);
      await t.pump(const Duration(seconds: 5));
      expect(calls, hasLength(1), reason: 'a rebuild does not reload again');
      expect(find.text('loading'), findsOneWidget,
          reason: 'the page is reloading');
    });

    testWidgets('when the reload cannot start, the error and Try again show',
        (t) async {
      await pump(t, () => DeferredLoadException(_owner));
      expect(calls, hasLength(1));
      answer.complete(false); // inside the two-minute limit, or offline
      await t.pump();
      await t.pump();
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await t.tap(find.text('Try again'));
      await t.pump();
      expect(calls, hasLength(2));
      expect(calls.last.$2, isTrue, reason: 'a press is always forced');
      expect(find.text('loading'), findsOneWidget);
      answer.complete(true); // the page reloads
      await t.pump();
      await t.pump();
      expect(find.text('loading'), findsOneWidget);
      expect(loads, 1, reason: 'the page reloads; the library is not asked again');
    });

    testWidgets('a forced reload that cannot start asks for the library again',
        (t) async {
      await pump(t, () => DeferredLoadException(_offline));
      expect(calls, isEmpty, reason: 'no automatic reload for a network failure');
      expect(find.text(_title), findsOneWidget);
      await t.tap(find.text('Try again'));
      await t.pump();
      expect(calls.single.$2, isTrue);
      answer.complete(false); // offline: main.dart.js could not be fetched
      await t.pump();
      expect(loads, 2);
      await t.pump(const Duration(milliseconds: 10));
      await t.pump();
      expect(find.text(_title), findsOneWidget);
      expect(calls, hasLength(1), reason: 'no automatic reload afterwards');
    });

    testWidgets('an ordinary error keeps the old Try again (load again)',
        (t) async {
      await pump(t, () => Exception('boom'));
      expect(calls, isEmpty);
      expect(find.text(_title), findsOneWidget);
      await t.tap(find.text('Try again'));
      await t.pump();
      expect(loads, 2);
      await t.pump(const Duration(milliseconds: 10));
      await t.pump();
      expect(calls, isEmpty);
      expect(find.text(_title), findsOneWidget);
    });

    testWidgets('a load that succeeds shows the screen and reloads nothing',
        (t) async {
      await t.pumpWidget(MaterialApp(
        home: DeferredRoute(
          load: () => Future<void>.delayed(const Duration(milliseconds: 5)),
          loaded: (_) => const Text('loaded'),
          loading: const Text('loading'),
          errorTitle: _title,
        ),
      ));
      await t.pump(const Duration(milliseconds: 10));
      await t.pump();
      expect(find.text('loaded'), findsOneWidget);
      expect(calls, isEmpty);
    });
  });

  group('the page script', () {
    final html = File('web/index.html').readAsStringSync();

    test('downloads the new files fully, then reloads once per two minutes',
        () {
      expect(html, contains('window.mfFreshReload = function (extra, force)'));
      expect(html, contains("cache: 'reload'"));
      expect(html, contains('r.arrayBuffer()'));
      expect(html, contains('now - last < 120000'));
      expect(html, contains("if (!force && (!stored || now - last < 120000))"),
          reason: 'no storage: no automatic reload, so never a loop');
      expect(html, contains('abs.origin === window.location.origin'));
      expect(html, contains('if (ok[0]) return go();'),
          reason: 'no reload when main.dart.js could not be downloaded');
    });

    test('offers a Reload bar to older builds, never an automatic reload', () {
      expect(html, contains(r'/\.part\.js\?dart2jsRetry=3$/'));
      expect(html, contains('if (window.mfStaleGuard || mfBar) return;'));
      expect(html, contains("btn.textContent = 'Reload';"));
      expect(html, contains('window.mfFreshReload([part], true)'));
    });
  });

  test('a PDF button offers the reload instead of reloading by itself', () {
    final src = File('lib/core/utils/export/pdf_lazy.dart').readAsStringSync();
    expect(src, contains('isDeferredLoadError(e)'));
    expect(src, contains("label: 'Reload'"));
    expect(src, contains('startFreshReload(partUrlsIn(e), force: true)'));
  });
}
