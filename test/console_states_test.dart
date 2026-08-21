// The two kit primitives the Wave 7b sweep now rests on.
//
// Before it, ~57 dialogs hard-coded their width and every console list
// flattened its AsyncValue with `?? const []` — so loading, a denied
// read and a genuinely empty collection rendered the same blank area or,
// worse, the same reassuring "nothing here yet".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';

Widget host(Widget child, {Size size = const Size(1280, 900)}) =>
    ProviderScope(
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(body: child),
        ),
      ),
    );

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('a console section says which of the three things happened', () {
    testWidgets('loading is a spinner, not an empty list', (t) async {
      await t.pumpWidget(host(AsyncSection<List<String>>(
        value: const AsyncValue.loading(),
        what: 'the leads',
        builder: (d) => Text('${d.length} rows'),
      )));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.textContaining('rows'), findsNothing);
    });

    testWidgets('a denied read names the door, and does not look like '
        'an outage', (t) async {
      await t.pumpWidget(host(AsyncSection<List<String>>(
        value: AsyncValue.error(
            Exception('[cloud_firestore/permission-denied] missing'),
            StackTrace.empty),
        what: 'the leads',
        builder: (d) => Text('${d.length} rows'),
      )));
      expect(find.textContaining('Could not load the leads'),
          findsOneWidget);
      expect(find.textContaining('does not have access'), findsOneWidget);
      expect(find.textContaining('Ask an admin'), findsOneWidget);
      // A locked door is not a connection problem and must not be
      // described as one.
      expect(find.textContaining('connection problem'), findsNothing);
    });

    testWidgets('any other failure is a connection problem, and offers '
        'the retry', (t) async {
      var retries = 0;
      await t.pumpWidget(host(AsyncSection<List<String>>(
        value: AsyncValue.error(Exception('unavailable'), StackTrace.empty),
        what: 'the ledger',
        onRetry: () => retries++,
        builder: (d) => Text('${d.length} rows'),
      )));
      expect(find.textContaining('not lost data'), findsOneWidget);
      await t.tap(find.text('Try again'));
      expect(retries, 1);
    });

    testWidgets('no retry callback means no dead button', (t) async {
      await t.pumpWidget(host(AsyncSection<List<String>>(
        value: AsyncValue.error(Exception('x'), StackTrace.empty),
        what: 'the list',
        builder: (d) => Text('${d.length} rows'),
      )));
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('data reaches the builder, empty included', (t) async {
      await t.pumpWidget(host(AsyncSection<List<String>>(
        value: const AsyncValue.data([]),
        what: 'the leads',
        builder: (d) => Text('${d.length} rows'),
      )));
      // Empty is a real answer and the screen gets to say so its own
      // way — the point is that it is reached ONLY once the data is in.
      expect(find.text('0 rows'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('a dialog fits the screen it opens on', () {
    late double measured;
    Widget probe(double ideal) => Builder(
        builder: (c) {
          measured = dialogWidth(c, ideal);
          return const SizedBox.shrink();
        });

    testWidgets('on a desktop it is exactly the width asked for',
        (t) async {
      await t.pumpWidget(host(probe(560)));
      expect(measured, 560);
    });

    testWidgets('on a phone it stops at the viewport, with a margin',
        (t) async {
      // A 560-wide dialog on a 390-wide phone overflowed the screen and
      // took its Save button with it.
      await t.pumpWidget(host(probe(560), size: const Size(390, 844)));
      expect(measured, 390 - 48);
      expect(measured, lessThan(390));
    });

    testWidgets('it never shrinks below something usable', (t) async {
      await t.pumpWidget(host(probe(560), size: const Size(300, 640)));
      expect(measured, greaterThanOrEqualTo(280));
    });

    testWidgets('a narrow dialog on a wide screen is left alone',
        (t) async {
      await t.pumpWidget(host(probe(380)));
      expect(measured, 380);
    });
  });
}
