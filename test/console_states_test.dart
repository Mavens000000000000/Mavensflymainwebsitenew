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
    // 30 Oct 2026 redesign: loading renders a skeleton shimmer that
    // holds the page's shape (see _ConsoleSkeleton in admin_ui.dart),
    // not the bare CircularProgressIndicator this test used to expect.
    // The skeleton is keyed so the loading state stays findable
    // without reaching into the private class.
    testWidgets('loading holds the page shape with a skeleton, not an empty list',
        (t) async {
      await t.pumpWidget(host(AsyncSection<List<String>>(
        value: const AsyncValue.loading(),
        what: 'the leads',
        builder: (d) => Text('${d.length} rows'),
      )));
      expect(find.byKey(const ValueKey('console-skeleton')),
          findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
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
/// Source-read rather than pumped: the sidebar needs a signed-in staff
/// record and every provider in the console. Asserting the behaviour
/// from the source is honest about what is being checked — that the
/// code says what the brief asked for — and does not pretend to be an
/// end-to-end test of a widget it cannot build.
///
/// NOTE (9 Nov 2026): these tests used to assert the rail search that
/// landed 23 Aug 2026 (d01f965: 'Search the console', `_matches`,
/// collapsed-group override, 'a department you do not work in'). The
/// 30 Oct 2026 Mavens Live redesign (1a013531) rewrote the dashboard
/// and moved the rail into `AdminSidebar`, dropping the search
/// entirely — the tests were never updated, so all five failed on
/// main. The tests below assert the rail as it is now. If the search
/// comes back, that is a feature decision, not a test fix — restore
/// the search tests with it.
void _navigation() {
  group('the console rail is navigable by a human', () {
    final nav = File('lib/features/admin/widgets/admin_sidebar.dart')
        .readAsStringSync();

    test('group headings are drawn only when the group has destinations',
        () {
      // An empty group heading over nothing is a heading lying about
      // what is under it. The rail skips empty groups outright.
      expect(nav.contains('if (inGroup.isEmpty) continue;'), isTrue);
    });

    test('a collapsed rail never hides a destination name', () {
      // The collapsed rail is 72px of icons. A label you cannot read
      // is a guess — every row carries its name as a styled tooltip.
      expect(nav.contains('message: widget.item.label'), isTrue);
    });

    test('the rail says which desk this console belongs to', () {
      // The identity card at the foot of the rail names the signed-in
      // user's department, so "there is nothing here" can never be
      // mistaken for "this is not mine".
      expect(nav.contains('me.department.label'), isTrue);
    });

    test('the rail renders only what the dashboard lets through, and '
        'selection is an index into those items', () {
      // The dashboard pre-filters by permission; the rail can never
      // leak a destination. Selection is an index into the given
      // items, so the operator always lands where they clicked.
      expect(
          nav.contains(
              'Pre-filtered, permission-visible destinations in nav order.'),
          isTrue);
      expect(nav.contains('active: i == selected,'), isTrue);
    });

    test('the rail can collapse to an icon rail and back', () {
      expect(nav.contains('_CollapseToggle'), isTrue);
      expect(nav.contains('onToggleCollapse'), isTrue);
    });
  });
}
