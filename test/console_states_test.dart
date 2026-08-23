// The two kit primitives the Wave 7b sweep now rests on.
//
// Before it, ~57 dialogs hard-coded their width and every console list
// flattened its AsyncValue with `?? const []` — so loading, a denied
// read and a genuinely empty collection rendered the same blank area or,
// worse, the same reassuring "nothing here yet".
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/tokens.dart';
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
  _navigation();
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

  group('a status is coloured by what it means', () {
    test('every tone is a different colour — no two meanings share one',
        () {
      final colours = {for (final t in StatusTone.values) t.color};
      expect(colours, hasLength(StatusTone.values.length));
    });

    test('needs-review is the one that asks for a person, and stops '
        'borrowing a blue', () {
      // It was gold700 on the hotel desk: one step from gold600, which
      // means "raised, nobody has touched it". Two meanings, one glance,
      // no difference. `warning` was added in Wave 7 for exactly this
      // and used by nothing until now.
      expect(StatusTone.needsReview.color, AppColors.warning);
      expect(StatusTone.needsReview.color, isNot(AppColors.gold700));
      expect(StatusTone.needsReview.color, isNot(AppColors.gold600));
    });

    test('finished-well and finished-badly are the two the eye reads '
        'first', () {
      expect(StatusTone.good.color, AppColors.success);
      expect(StatusTone.bad.color, AppColors.error);
    });

    test('over is not a result — it recedes', () {
      expect(StatusTone.idle.color, AppColors.textTertiary);
    });

    test('the pill can take a tone directly', () {
      expect(StatusPill.tone('WON', StatusTone.good).color,
          AppColors.success);
    });
  });
}

/// The rail a department user actually looks at.
///
/// Source-read rather than pumped: the sidebar lives inside
/// `AdminDashboard`, which needs Firebase, a signed-in staff record and
/// every provider in the console. Asserting the behaviour from the
/// source is honest about what is being checked — that the code says
/// what the brief asked for — and does not pretend to be an end-to-end
/// test of a widget it cannot build.
void _navigation() {
  group('the console rail is navigable by a human', () {
    final nav =
        File('lib/features/admin/admin_dashboard.dart').readAsStringSync();

    test('there is a search, and it filters what is DRAWN', () {
      expect(nav.contains('Search the console'), isTrue);
      // Selection is an index into the full section list. Filtering the
      // list itself would move it, and the operator would land on a
      // different screen than the one they clicked.
      expect(nav.contains('bool _matches(int i)'), isTrue);
      expect(nav.contains('_matches(i) &&'), isTrue);
    });

    test('a search result is never hidden by a collapsed group', () {
      // Hiding a result because its group happens to be shut is the
      // search failing at its one job.
      expect(nav.contains("_q.isNotEmpty ||\n"
          "                            !_collapsed.contains"), isTrue);
    });

    test('an empty group heading is never left over nothing', () {
      expect(nav.contains('_groupHasMatch(sections[i].group)'), isTrue);
    });

    test('a search that finds nothing says why', () {
      expect(nav.contains('a department you do not work in'), isTrue);
    });

    test('the rail says which desk this console belongs to', () {
      expect(nav.contains('me.department.label'), isTrue);
    });
  });
}
