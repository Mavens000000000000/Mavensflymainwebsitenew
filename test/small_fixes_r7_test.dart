// Release 7, small fixes found while the old failing tests were gone
// through.
//
// Two of them can be tested here:
//
//   * "Preparing the PDF…" used to stay on screen for 20 seconds after
//     a Preview or a Print had already finished, which says something
//     untrue. It now comes down when the job ends without a message of
//     its own, and only then: a download's "Saved …", a failure's own
//     words, and anything another part of the console said in the
//     meantime stay exactly as they were.
//
//   * The campaign editor's Save, when it must not write the routing
//     document, used to write the page's service key back as it was
//     when the editor opened. It now leaves the key out of the write.
//
// The other two (the PDF chip's column on the quotation list, the
// voucher pick list's highlight) are covered by 'list shows rows from
// the adapter' in phase1_wizard_test.dart and 'voucher tab: pick fills
// the number; issue lists in session' in quotation_phase2_test.dart.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/pdf_deliver.dart';
import 'package:mavensfly/data/models/marketing_page.dart';

const _preparing = 'Preparing the PDF…';

/// A job that breaks for want of its fonts, in the words staff see.
const _fontFailed = 'Could not build the PDF. A font or picture could not '
    'be loaded: check the connection and try again.';

/// No raw exception text on screen: no type name, no stack line.
void _noRawError() {
  for (final raw in ['Exception', 'Error', 'Bad state', '#0', 'dart:']) {
    expect(find.textContaining(raw), findsNothing, reason: raw);
  }
}

/// The console's messages go through the app's one root messenger, as
/// lib/main.dart wires it.
Future<void> _pumpConsole(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: rootMessengerKey,
        home: const Scaffold(body: SizedBox.expand()),
      ),
    );

/// Lets [time] pass the way a screen does: frame by frame, so every
/// message animation and timer in between runs.
Future<void> _wait(WidgetTester tester, Duration time) async {
  const frame = Duration(milliseconds: 50);
  await tester.pump();
  for (var t = Duration.zero; t < time; t += frame) {
    await tester.pump(frame);
  }
}

const _printing = MethodChannel('net.nfet.printing');

/// The native side of a download off the web: the save sheet. It
/// answers a number, as the plugin's own platform code does, or fails.
void _downloads(WidgetTester tester, {required bool work}) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_printing,
      (call) async {
    if (!work) throw PlatformException(code: 'no-downloads');
    return 1;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(_printing, null));
}

/// With a screen reader on, the messenger swaps messages at once
/// instead of sliding them, so every promise below is checked both
/// ways.
void _bothWays(
    String description, Future<void> Function(WidgetTester tester) body) {
  for (final reader in [false, true]) {
    testWidgets('$description${reader ? ' (screen reader on)' : ''}',
        (tester) async {
      if (reader) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      await _pumpConsole(tester);
      await body(tester);
      // Let the last message run out, so nothing is left ticking.
      await _wait(tester, const Duration(seconds: 25));
    });
  }
}

final _pdf = Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);

void main() {
  group('"Preparing the PDF…" comes down when the job is over', () {
    _bothWays('it shows while the job runs, for up to 20 seconds',
        (tester) async {
      final job = Completer<void>();
      bool? finished;
      unawaited(runPdfGuarded(() => job.future).then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 10));
      expect(find.text(_preparing), findsOneWidget);
      expect(finished, isNull);
      await _wait(tester, const Duration(seconds: 12));
      expect(find.text(_preparing), findsNothing,
          reason: 'the message has always given up after 20 seconds');
      job.complete();
      await tester.pump();
      expect(finished, isTrue);
    });

    _bothWays('a preview that ends without a message takes it down',
        (tester) async {
      // What previewPdf and printPdf do when they work: the tab opens
      // or the print dialog closes, and nothing more is said.
      final job = Completer<void>();
      bool? finished;
      unawaited(runPdfGuarded(() => job.future).then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 2));
      expect(find.text(_preparing), findsOneWidget);

      job.complete();
      await _wait(tester, const Duration(seconds: 1));
      expect(finished, isTrue);
      expect(find.text(_preparing), findsNothing,
          reason: 'the document is ready; "Preparing" is no longer true');
      expect(find.byType(SnackBar), findsNothing);
    });

    _bothWays('a job that is over before the first frame leaves nothing up',
        (tester) async {
      bool? finished;
      unawaited(runPdfGuarded(() async {}).then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 1));
      expect(finished, isTrue);
      expect(find.text(_preparing), findsNothing);
    });

    _bothWays(
        'a download keeps "Download started …" with Open for its own six '
        'seconds', (tester) async {
      _downloads(tester, work: true);
      final job = Completer<void>();
      bool? finished;
      unawaited(runPdfGuarded(() async {
        await job.future;
        await deliverPdf(_pdf, 'Quotation MFLY-UMR-2026-0007');
      }).then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 2));
      expect(find.text(_preparing), findsOneWidget);

      job.complete();
      await _wait(tester, const Duration(seconds: 1));
      expect(finished, isTrue);
      expect(find.text(_preparing), findsNothing);
      // The page cannot see whether the browser finishes a download, so
      // the words say only that it started (22 Dec).
      const saved = "Download started: Quotation-MFLY-UMR-2026-0007.pdf. Your "
          "browser's downloads list shows when it is complete.";
      expect(find.text(saved), findsOneWidget);
      await _wait(tester, const Duration(milliseconds: 1500));
      expect(find.text(saved), findsOneWidget,
          reason: 'the job\'s own message must not be cut short');
      expect(find.text('Open'), findsOneWidget);
      await _wait(tester, const Duration(seconds: 5));
      expect(find.text(saved), findsNothing);
    });

    _bothWays('a download that fails keeps its own words', (tester) async {
      _downloads(tester, work: false);
      bool? finished;
      unawaited(runPdfGuarded(
              () => deliverPdf(_pdf, 'Quotation MFLY-UMR-2026-0007'))
          .then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 4));
      expect(finished, isFalse);
      expect(find.text(_preparing), findsNothing);
      expect(
          find.text('Could not save Quotation-MFLY-UMR-2026-0007.pdf to '
              'your downloads. Try again.'),
          findsOneWidget);
    });

    _bothWays('a preview the browser blocked keeps its own words',
        (tester) async {
      // previewPdf says this itself and then returns normally, so the
      // job "ends well" with a message of its own on screen.
      const blocked = 'Your browser blocked the preview tab. Allow popups '
          'for this site, or use Download instead.';
      bool? finished;
      unawaited(runPdfGuarded(() async {
        showRootSnack(blocked, error: true);
      }).then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 4));
      expect(finished, isTrue);
      expect(find.text(_preparing), findsNothing);
      expect(find.text(blocked), findsOneWidget);
    });

    _bothWays('a job that breaks says so, as before', (tester) async {
      bool? finished;
      unawaited(runPdfGuarded(() async => throw StateError('no fonts'))
          .then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 4));
      expect(finished, isFalse);
      expect(find.text(_preparing), findsNothing);
      // "Could not build the PDF." and the reason in plain words (plan
      // step 4, 21 Dec); the raw error stays in the console log.
      expect(find.text(_fontFailed), findsOneWidget);
      _noRawError();
      expect(find.textContaining('no fonts'), findsNothing);
    });

    // A message is leaving when the job starts, so "Preparing" waits
    // its turn behind it, and the job fails inside that wait. The
    // failure's own words then queue behind "Preparing", which must
    // not come up afterwards for 20 seconds with them held back.
    _bothWays('a job that breaks while "Preparing" waits its turn',
        (tester) async {
      showRootSnack("Download started: Quotation-1.pdf. Your browser's "
          'downloads list shows when it is complete.');
      await _wait(tester, const Duration(seconds: 1));
      bool? finished;
      unawaited(runPdfGuarded(() async => throw StateError('no fonts'))
          .then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 3));
      expect(finished, isFalse);
      expect(find.text(_preparing), findsNothing,
          reason: 'the job failed 3 seconds ago');
      expect(find.text(_fontFailed), findsOneWidget);
      _noRawError();
    });

    _bothWays('a download that fails while "Preparing" waits its turn',
        (tester) async {
      _downloads(tester, work: false);
      showRootSnack("Download started: Quotation-1.pdf. Your browser's "
          'downloads list shows when it is complete.');
      await _wait(tester, const Duration(seconds: 1));
      bool? finished;
      unawaited(runPdfGuarded(
              () => deliverPdf(_pdf, 'Quotation MFLY-UMR-2026-0007'))
          .then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 3));
      expect(finished, isFalse);
      expect(find.text(_preparing), findsNothing,
          reason: 'the download failed 3 seconds ago');
      expect(
          find.text('Could not save Quotation-MFLY-UMR-2026-0007.pdf to '
              'your downloads. Try again.'),
          findsOneWidget);
    });

    _bothWays('a second press is told to wait, and that stays up',
        (tester) async {
      final job = Completer<void>();
      unawaited(runPdfGuarded(() => job.future));
      await _wait(tester, const Duration(seconds: 1));
      var ran = false;
      final second = await runPdfGuarded(() async => ran = true);
      expect(second, isFalse);
      expect(ran, isFalse);
      const wait =
          'A PDF is already being prepared. Please wait for it to finish.';
      // The first job ends in the same breath; the answer to the
      // second press is the message on screen now and must stay.
      job.complete();
      await _wait(tester, const Duration(seconds: 2));
      expect(find.text(wait), findsOneWidget);
      expect(find.text(_preparing), findsNothing);
    });
  });

  group('it never takes down a message that is not its own', () {
    // The quotation builder does exactly this when a line is deleted
    // (admin_quotation_builder.dart, "… removed." with Undo): hide
    // whatever is showing, then show its own message.
    void removedWithUndo(WidgetTester tester) {
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Hotel line removed.')));
    }

    _bothWays('one that replaced it a while ago', (tester) async {
      final job = Completer<void>();
      unawaited(runPdfGuarded(() => job.future));
      await _wait(tester, const Duration(seconds: 2));
      removedWithUndo(tester);
      await _wait(tester, const Duration(seconds: 1));
      expect(find.text('Hotel line removed.'), findsOneWidget);
      expect(find.text(_preparing), findsNothing);

      job.complete();
      await _wait(tester, const Duration(seconds: 2));
      expect(find.text('Hotel line removed.'), findsOneWidget,
          reason: 'the Undo message still has time left of its four '
              'seconds; the PDF job ending must not cut it off');
    });

    _bothWays('one that replaced it this very moment', (tester) async {
      final job = Completer<void>();
      unawaited(runPdfGuarded(() => job.future));
      await _wait(tester, const Duration(seconds: 2));
      removedWithUndo(tester);
      job.complete();
      await _wait(tester, const Duration(seconds: 3));
      expect(find.text('Hotel line removed.'), findsOneWidget);
      expect(find.text(_preparing), findsNothing);
    });

    _bothWays('one that is waiting its turn behind it', (tester) async {
      final job = Completer<void>();
      unawaited(runPdfGuarded(() => job.future));
      await _wait(tester, const Duration(seconds: 2));
      // Shown without hiding first, so it queues behind "Preparing".
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
          .showSnackBar(const SnackBar(content: Text('Copied.')));
      await _wait(tester, const Duration(seconds: 1));
      expect(find.text(_preparing), findsOneWidget);
      expect(find.text('Copied.'), findsNothing);

      job.complete();
      await _wait(tester, const Duration(seconds: 1));
      expect(find.text(_preparing), findsNothing);
      expect(find.text('Copied.'), findsOneWidget,
          reason: 'it no longer waits out the rest of the 20 seconds');
      await _wait(tester, const Duration(milliseconds: 2500));
      expect(find.text('Copied.'), findsOneWidget,
          reason: 'and it gets its own four seconds');
    });

    _bothWays('ones still ahead of it when the job is already over',
        (tester) async {
      // Two messages queue up, then a PDF job starts and ends at once.
      // "Preparing" is third in line and has not been on screen yet.
      final messenger =
          ScaffoldMessenger.of(tester.element(find.byType(Scaffold)));
      messenger
        ..showSnackBar(const SnackBar(content: Text('Payment removed.')))
        ..showSnackBar(const SnackBar(content: Text('Copied.')));
      await _wait(tester, const Duration(seconds: 1));
      bool? finished;
      unawaited(runPdfGuarded(() async {}).then((v) => finished = v));
      await _wait(tester, const Duration(seconds: 1));
      expect(finished, isTrue);
      // The first was told to go by the job starting, as today. The
      // second now has the screen and keeps it for its four seconds.
      expect(find.text('Copied.'), findsOneWidget);
      await _wait(tester, const Duration(milliseconds: 2500));
      expect(find.text('Copied.'), findsOneWidget,
          reason: 'a job that is over must not cut a waiting message '
              'short');
      // When "Preparing" finally gets its turn there is nothing left
      // to prepare: it must not sit there for 20 seconds.
      await _wait(tester, const Duration(seconds: 3));
      expect(find.text('Copied.'), findsNothing);
      expect(find.text(_preparing), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('campaign Save: the page keeps the service it has stored', () {
    // The Save itself writes to Firestore, and this project has no
    // stand-in for it, so the editor cannot be driven to a Save from a
    // test. What can run is the one function that builds the two
    // documents; the guard around it is checked by reading the source,
    // and each such check says so.
    final src =
        File('lib/features/admin/admin_marketing.dart').readAsStringSync();
    final guardAt = src.indexOf('if (skipRoutingWrite) {');
    final batchAt = src.indexOf('final batch = db.batch()', guardAt);
    final commitAt = src.indexOf('batch.commit()', batchAt);

    test('the pair carries the service chosen in the routing panel', () {
      final docs = campaignDocuments(
        page: const MarketingPage(slug: 's', internalName: 'n'),
        routing: const CampaignRouting(serviceKey: 'hotel'),
      );
      expect(docs.page['serviceKey'], 'hotel');
      expect(docs.routing['serviceKey'], 'hotel');
    });

    test('routing that never loaded would stamp "flight" on a hotel page',
        () {
      // Why the guard exists: the editor's routing is the empty default
      // until the stream answers, and the default's service is flight.
      final docs = campaignDocuments(
        page: const MarketingPage(
            slug: 's', internalName: 'n', serviceKey: 'hotel'),
        routing: const CampaignRouting(),
      );
      expect(docs.page['serviceKey'], 'flight');
      // What the Save does about it cannot be run without Firestore:
      // the source checks below cover it ("the key is left out", and
      // "the page write is a merge", which is what leaves the stored
      // key alone).
    });

    test('source: when the routing write is skipped, the key is left out',
        () {
      expect(guardAt, greaterThan(-1), reason: 'the guard moved');
      expect(batchAt, greaterThan(guardAt));
      final guard = src.substring(guardAt, batchAt);
      expect(guard.contains("pageMap.remove('serviceKey');"), isTrue);
      // Not put back from the page as it was when the editor opened: a
      // colleague may have changed the service since, and their Save
      // wrote page and routing together.
      expect(guard.contains('existing!.serviceKey'), isFalse);
      expect(guard.contains("pageMap['serviceKey']"), isFalse);
      // Nothing between the guard's own lines can add it again.
      expect(RegExp(r'\bpageMap\b').allMatches(guard).length, 1,
          reason: 'the guard touches the page map once: the removal');
    });

    test('source: nowhere else is the key written or removed by hand', () {
      expect("['serviceKey'] =".allMatches(src).length, 0);
      expect("remove('serviceKey')".allMatches(src).length, 1);
      // So when the routing IS written, the page carries what
      // campaignDocuments gave it: the service chosen in the panel.
      final built = src.lastIndexOf(
          'campaignDocuments(page: page, routing: _routing)', guardAt);
      expect(built, greaterThan(-1),
          reason: 'the Save no longer builds its pair from the panel');
      expect(src.substring(built, guardAt).contains("'serviceKey'"), isFalse,
          reason: 'the key is touched between building the pair and the '
              'guard');
    });

    test('source: the page write is a merge, and the routing write obeys '
        'the same guard', () {
      final write = src.substring(batchAt, commitAt);
      // Only a merge leaves a key that is not in the map alone.
      expect(write.contains('..set(ref, pageMap, SetOptions(merge: true))'),
          isTrue);
      expect(
          RegExp(r'if \(!skipRoutingWrite\) \{\s*batch\.set\('
                  r"db\.collection\('campaignRouting'\)")
              .hasMatch(write),
          isTrue);
      expect("collection('campaignRouting')".allMatches(write).length, 1);
    });
  });
}
