// Regression test — 2026-11-26 admin hamburger crash (live, main@8b6c984).
//
// Tapping the hamburger in the admin header crashed the console with
// "Scaffold.of() called with a context that does not contain a Scaffold."
//
// Cause: AdminDashboard.build wraps the console in a
// ValueListenableBuilder and passes THAT builder's context into
// _console(). The console's Scaffold is created inside _console, BELOW
// that context — so the onMenuPressed closure's Scaffold.of(context)
// searched upward from above the Scaffold and could never find it.
// The dashboard rendered fine; only the tap crashed. Nothing above
// AdminDashboard provides a Scaffold either (AdminScreen returns it
// directly), so the lookup had nowhere to land.
//
// This test pumps the real AdminDashboard in the narrow layout (where
// the hamburger shows, width < 980), taps it, and asserts the drawer
// opens with no exception.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

const _me = StaffMember(
  email: 'ceo@mavensflytravel.com',
  name: 'CEO',
  department: Department.superAdmin,
  role: 'systemAdmin',
);

Widget _host() => ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_me)),
        leadsProvider
            .overrideWith((ref) => const AsyncValue.data(<Lead>[])),
        activityProvider
            .overrideWith((ref) => Stream.value(<ActivityEntry>[])),
        notificationsProvider.overrideWith(
            (ref, me) => Stream.value(<AppNotification>[])),
        deskMetricsProvider.overrideWith((ref) => const DeskMetrics(
              byStatus: {},
              total: 0,
              quotesReceived: 0,
              awaitingVendors: 0,
              available: 0,
              notAvailable: 0,
              responseRate: null,
              medianResponse: null,
              lowestQuotePkr: 0,
              highestQuotePkr: 0,
            )),
        finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
        partiesProvider.overrideWith((ref) => Stream.value(<Party>[])),
        finAccountsProvider
            .overrideWith((ref) => Stream.value(<FinAccount>[])),
      ],
      child: const MaterialApp(home: AdminDashboard()),
    );

void main() {
  testWidgets('hamburger tap opens the drawer, no Scaffold.of crash',
      (t) async {
    t.view.physicalSize = const Size(960, 700);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    // The owner account may work in both departments, so the console
    // asks which one unless the entrance already recorded it. This
    // test is about the hamburger inside the console, not the choice.
    portalWorkspace.value = Workspace.sales;
    addTearDown(() => portalWorkspace.value = null);

    await t.pumpWidget(_host());
    // Let the stream overrides deliver and the shell build.
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 50));

    // Narrow layout (width < 980): the hamburger is in the top bar.
    expect(find.byIcon(Icons.menu), findsOneWidget,
        reason: 'hamburger should show in the narrow layout');

    final scaffold = t.state<ScaffoldState>(find.byType(Scaffold).first);
    expect(scaffold.isDrawerOpen, isFalse,
        reason: 'drawer starts closed');

    await t.tap(find.byIcon(Icons.menu));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));

    expect(t.takeException(), isNull,
        reason: 'tapping the hamburger must not throw');
    expect(scaffold.isDrawerOpen, isTrue,
        reason: 'the drawer should be open after the tap');
  });

  // 2026-12-08 follow-up: menu groups fold from their headings. The
  // drawer builds a fresh side menu every time it opens, so what was
  // folded has to live outside it, or the menu would spring open again
  // on every visit.
  testWidgets('a group folded in the drawer is still folded when the '
      'drawer is opened again', (t) async {
    t.view.physicalSize = const Size(960, 700);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    portalWorkspace.value = Workspace.sales;
    addTearDown(() => portalWorkspace.value = null);
    navFoldsChosen = true;
    addTearDown(() => navFoldedGroups.value = const {});

    await t.pumpWidget(_host());
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 50));

    Future<void> openDrawer() async {
      await t.tap(find.byIcon(Icons.menu));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
    }

    await openDrawer();
    final menu = find.byType(AdminSidebar);
    Finder inMenu(String text) =>
        find.descendant(of: menu, matching: find.text(text));
    // Everything is open to begin with.
    expect(inMenu('SALES'), findsOneWidget);
    expect(inMenu('CRM Insights'), findsOneWidget);

    await t.tap(inMenu('SALES'));
    await t.pump();
    expect(inMenu('CRM Insights'), findsNothing);
    expect(inMenu('SALES'), findsOneWidget);

    // Close the drawer and open it again.
    final scaffold = t.state<ScaffoldState>(find.byType(Scaffold).first);
    scaffold.closeDrawer();
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(scaffold.isDrawerOpen, isFalse);
    await openDrawer();

    expect(inMenu('SALES'), findsOneWidget);
    expect(inMenu('CRM Insights'), findsNothing,
        reason: 'the fold is remembered, not reset by the new drawer');

    // One tap brings the rows back.
    await t.tap(inMenu('SALES'));
    await t.pump();
    expect(inMenu('CRM Insights'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
