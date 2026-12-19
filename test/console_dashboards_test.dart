// The two dashboards, measured (follow-up to the 8 Dec 2026 release).
//
// The first release fixed these screens from pictures, and no test
// pumped either dashboard under 560 px or looked at where a tile
// landed, so every one of those fixes could be undone without a test
// failing. These pin what a person sees: a phone shows its figures as
// white tiles and not on the navy band; Operations today and the
// Procurement pulse are each one row of five on a laptop; the finance
// band keeps its figures at full size; a figure grows with the
// reader's text size.
//
// The type is the real Inter (test/flutter_test_config.dart loads the
// bundled faces before any test runs), so a width measured here is the
// width staff see. The first test proves that, because every measure
// below depends on it. No overflow is ignored anywhere in this file.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/tokens.dart';
import 'package:mavensfly/core/design/typography.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_dashboard_home.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/dashboard/dashboard_progress_bar.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/console_hero.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

// No address: the dashboards greet by name, and nothing here signs in.
const _agent = StaffMember(
  email: '',
  name: 'Bilal Ahmed',
  department: Department.sales,
);
const _ceo = StaffMember(
  email: '',
  name: 'Owner',
  department: Department.superAdmin,
  role: 'systemAdmin',
);

const _noDesk = DeskMetrics(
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
);

/// Empty books and an empty desk: every strip is on screen with its
/// real zeroes, which is all a layout test needs.
Widget _scope(StaffMember me, Widget home) => ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        confirmedBookingsProvider
            .overrideWith((ref) => Stream.value(<ConfirmedBooking>[])),
        leadsProvider
            .overrideWith((ref) => const AsyncValue.data(<Lead>[])),
        activityProvider
            .overrideWith((ref) => Stream.value(<ActivityEntry>[])),
        notificationsProvider.overrideWith(
            (ref, me) => Stream.value(<AppNotification>[])),
        deskMetricsProvider.overrideWith((ref) => _noDesk),
        finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
        partiesProvider.overrideWith((ref) => Stream.value(<Party>[])),
        finAccountsProvider
            .overrideWith((ref) => Stream.value(<FinAccount>[])),
      ],
      child: MaterialApp(home: home),
    );

/// The dashboard home as a page of its own, so the window is the pane.
Widget _home(StaffMember me) =>
    _scope(me, const Scaffold(body: AdminDashboardHome()));

/// The finance dashboard with one cash account holding [cash] rupees.
Widget _finance(int cash,
        {StaffMember me = const StaffMember(
            email: 'ceo@x.test',
            name: 'CEO',
            department: Department.superAdmin)}) =>
    ProviderScope(
      overrides: [
        // Net profit on a dashboard is the CEO's alone.
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        finAccountsProvider.overrideWith((ref) => Stream.value([
              FinAccount(
                id: 'bank',
                name: 'Bank',
                type: AccountType.asset,
                isCash: true,
                openingPkr: cash,
              ),
            ])),
        finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
        partiesProvider.overrideWith((ref) => Stream.value(<Party>[])),
        bookingFilesProvider
            .overrideWith((ref) => Stream.value(<BookingFile>[])),
      ],
      child: const MaterialApp(
          home: Scaffold(body: FinanceDashboardScreen())),
    );

void _window(WidgetTester t, double width, [double height = 2600]) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  addTearDown(() => portalWorkspace.value = null);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 50));
}

/// The cash balance as drawn inside [holder] (a band pane or a tile),
/// after any shrinking to fit. The same figure is also in the panels
/// further down the page.
Rect _cashFigure(WidgetTester t, Type holder) => t.getRect(find.descendant(
    of: find.widgetWithText(holder, 'CASH & BANK'),
    matching: find.text('Rs 120,813,000')));

/// Whether a one-line label was cut short with an ellipsis.
bool _cut(WidgetTester t, String text) =>
    t.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines;

void main() {
  testWidgets('the type under test is the real Inter', (t) async {
    // The test font draws every letter one em wide: ten letters at
    // 10 px would be exactly 100 px. Inter is far narrower.
    await t.pumpWidget(MaterialApp(
      home: Center(
        child: Text('CONTACTED',
            style: AppType.eyebrow().copyWith(
                fontSize: 10, letterSpacing: 0)),
      ),
    ));
    final w = t.getSize(find.text('CONTACTED')).width;
    expect(w, greaterThan(50));
    expect(w, lessThan(70));
  });

  group('on a phone (390 px) the figures are white tiles, not on the band',
      () {
    testWidgets('CEO dashboard', (t) async {
      _window(t, 390);
      await t.pumpWidget(_home(_ceo));
      await _settle(t);

      expect(find.byType(ConsoleHero), findsOneWidget);
      expect(find.byType(HeroStat), findsNothing);
      for (final label in [
        'TOTAL ENQUIRIES',
        'AWAITING DECISION',
        'NEW LEADS',
        'CONFIRMED',
      ]) {
        expect(find.widgetWithText(StatCard, label), findsOneWidget,
            reason: label);
      }
      // The four tiles sit under the band, two to a row.
      final band = t.getRect(find.byType(ConsoleHero));
      final first = t.getRect(find.widgetWithText(StatCard, 'TOTAL ENQUIRIES'));
      final second =
          t.getRect(find.widgetWithText(StatCard, 'AWAITING DECISION'));
      expect(first.top, greaterThan(band.bottom));
      expect(second.top, first.top);
      expect(second.left, greaterThan(first.right));

      // The phone band is the chip, the greeting, the date and the
      // buttons. The role sentence is for wider screens.
      expect(find.textContaining('full authority'), findsNothing);
      expect(find.text('CEO · SUPER ADMIN'), findsOneWidget);
      expect(find.text('Refresh'), findsOneWidget);

      expect(t.takeException(), isNull);
    });

    testWidgets('a department dashboard', (t) async {
      _window(t, 390);
      await t.pumpWidget(_home(_agent));
      await _settle(t);

      expect(find.byType(HeroStat), findsNothing);
      expect(find.widgetWithText(StatCard, 'TOTAL ENQUIRIES'),
          findsOneWidget);
      expect(find.textContaining('workspace'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('finance dashboard: Accounts has no profit tile', (t) async {
      _window(t, 390);
      await t.pumpWidget(_finance(120813000,
          me: const StaffMember(
              email: 'a@x.test',
              name: 'Accounts',
              department: Department.accounts)));
      await _settle(t);
      expect(find.widgetWithText(StatCard, 'CASH & BANK'), findsOneWidget);
      expect(find.text('NET PROFIT'), findsNothing);
      expect(find.text('FILE MARGIN'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('finance dashboard', (t) async {
      _window(t, 390);
      await t.pumpWidget(_finance(120813000));
      await _settle(t);

      expect(find.byType(ConsoleHero), findsOneWidget);
      expect(find.byType(HeroStat), findsNothing);
      expect(find.widgetWithText(StatCard, 'CASH & BANK'), findsOneWidget);
      expect(find.widgetWithText(StatCard, 'NET PROFIT'), findsOneWidget);
      // A nine-digit balance at the tile's full 28 px, not shrunk.
      expect(_cashFigure(t, StatCard).height, 28);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('wider than a phone the band holds the figures and the role '
      'sentence', (t) async {
    _window(t, 1144);
    await t.pumpWidget(_home(_ceo));
    await _settle(t);

    expect(find.byType(HeroStat), findsNWidgets(4));
    expect(find.textContaining('full authority'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Operations today is five tiles in one row on a 1280 px '
      'laptop', (t) async {
    // The whole console, so the side menu takes its real 248 px: the
    // strip is then 1000 px wide.
    _window(t, 1280);
    await t.pumpWidget(_scope(_agent, const AdminDashboard()));
    await _settle(t);

    const labels = [
      'DEPARTING TODAY',
      'DEPARTING TOMORROW',
      'CHECK-INS TODAY',
      'AWAITING SUPPLIER',
      'OVERDUE TASKS',
    ];
    final tiles = [
      for (final l in labels) t.getRect(find.widgetWithText(StatCard, l)),
    ];
    for (final r in tiles) {
      expect(r.top, tiles.first.top, reason: 'one row');
      expect(r.width, closeTo(187.2, 0.01));
    }
    expect(tiles.last.right - tiles.first.left, closeTo(1000, 0.01));
    // And every label is there in full, the longest included.
    for (final l in labels) {
      expect(_cut(t, l), isFalse, reason: l);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('the archived Procurement Desk has no card on the dashboard',
      (t) async {
    _window(t, 1032);
    await t.pumpWidget(_home(_ceo));
    await _settle(t);
    expect(find.text('Procurement Pulse'), findsNothing);
    expect(find.widgetWithText(StatCard, 'AWAITING VENDORS'), findsNothing);
  });

  testWidgets('the Procurement pulse under it is five in one row too',
      skip: true, (t) async {
    // The pane alone, at the 1032 px a 1280 px window leaves beside
    // the side menu (the strip is then 1000 px wide), for a login that
    // holds the procurement permission.
    _window(t, 1032);
    await t.pumpWidget(_home(_ceo));
    await _settle(t);

    const labels = [
      'NEW REQUESTS',
      'AWAITING VENDORS',
      'NEED BOOKING',
      'AWAITING PAYMENT',
      'AVAILABILITY RATE',
    ];
    final tiles = [
      for (final l in labels) t.getRect(find.widgetWithText(StatCard, l)),
    ];
    for (final r in tiles) {
      expect(r.top, tiles.first.top, reason: 'one row');
      expect(r.width, closeTo(187.2, 0.01));
    }
    // The same five columns as Operations today above it.
    final above =
        t.getRect(find.widgetWithText(StatCard, 'DEPARTING TODAY'));
    expect(tiles.first.left, above.left);
    expect(tiles.first.top, greaterThan(above.bottom));
    for (final l in labels) {
      final label = t.renderObject<RenderParagraph>(find.descendant(
          of: find.widgetWithText(StatCard, l), matching: find.text(l)));
      expect(label.didExceedMaxLines, isFalse, reason: l);
    }
    expect(t.takeException(), isNull);
  });

  group('the finance band', () {
    Rect heading(WidgetTester t) => t.getRect(find.text('Finance overview'));
    Rect pane(WidgetTester t, String label) =>
        t.getRect(find.widgetWithText(HeroStat, label));

    testWidgets('is stacked at 772 px, with the figures at full size',
        (t) async {
      // 24 px of page padding each side: an 820 px window.
      _window(t, 772 + 48);
      await t.pumpWidget(_finance(120813000));
      await _settle(t);

      expect(t.getSize(find.byType(ConsoleHero)).width, 772);
      final cash = pane(t, 'CASH & BANK');
      final profit = pane(t, 'NET PROFIT');
      expect(cash.top, greaterThan(heading(t).bottom));
      expect(profit.top, cash.top);
      expect(profit.left, greaterThan(cash.right));
      // Side by side at this width the figure printed at 20 px, under
      // the 28 px tiles below the band. Stacked, it is the full 30.
      expect(_cashFigure(t, HeroStat).height, 30);
      expect(t.takeException(), isNull);
    });

    testWidgets('is still stacked one pixel under 960', (t) async {
      _window(t, 959 + 48);
      await t.pumpWidget(_finance(120813000));
      await _settle(t);

      expect(pane(t, 'CASH & BANK').top, greaterThan(heading(t).bottom));
    });

    testWidgets('puts heading and figures side by side from 960 px',
        (t) async {
      _window(t, 960 + 48);
      await t.pumpWidget(_finance(120813000));
      await _settle(t);

      final cash = pane(t, 'CASH & BANK');
      expect(cash.left, greaterThan(heading(t).right));
      expect(cash.top, lessThan(heading(t).bottom));
      // A nine-digit balance is shrunk a little here, never below the
      // tiles under the band.
      expect(_cashFigure(t, HeroStat).height, greaterThan(24));
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('a headline figure grows with the text size, up to one and a '
      'half times', (t) async {
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (scale, tile, onBand, label) in [
      (1.0, 28.0, 30.0, 14.0),
      (1.3, 36.4, 39.0, 18.2),
      (2.0, 42.0, 45.0, 21.0),
    ]) {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      await t.pumpWidget(const MaterialApp(
        home: Scaffold(
          backgroundColor: AppColors.ink800,
          body: Column(children: [
            SizedBox(
                width: 300, child: StatCard(label: 'Open files', value: '12')),
            SizedBox(
                width: 300, child: HeroStat(label: 'Net profit', value: '34')),
          ]),
        ),
      ));
      // The figure as drawn, after any shrinking to fit. (Half a
      // pixel of leeway: a line of text is a whole number of pixels
      // tall.)
      expect(t.getRect(find.text('12')).height, closeTo(tile, 0.5),
          reason: 'tile at $scale');
      expect(t.getRect(find.text('34')).height, closeTo(onBand, 0.5),
          reason: 'band at $scale');
      final boxes = find.descendant(
          of: find.byType(HeroStat), matching: find.byType(FittedBox));
      expect(t.getSize(boxes.first).height, closeTo(label, 0.01),
          reason: 'band label at $scale');
    }
  });

  group('the progress bar', () {
    Future<void> pump(WidgetTester t, double value) => t.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 200,
                // Start-aligned, like the two panels that hold it.
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [DashboardProgressBar(value: value)],
                ),
              ),
            ),
          ),
        );
    Finder fill() => find.descendant(
        of: find.byType(FractionallySizedBox),
        matching: find.byType(Container));

    testWidgets('draws its whole track behind a part fill', (t) async {
      await pump(t, 0.25);
      expect(t.getSize(find.byType(DashboardProgressBar)),
          const Size(200, 6));
      expect(t.getSize(fill()).width, 50);
    });

    testWidgets('still draws the track at zero', (t) async {
      await pump(t, 0);
      expect(t.getSize(find.byType(DashboardProgressBar)),
          const Size(200, 6));
      expect(t.getSize(fill()).width, 0);
    });
  });

  testWidgets('the Collection card says so in words when there is no rate',
      (t) async {
    _window(t, 1144);
    await t.pumpWidget(_home(_ceo));
    await _settle(t);

    expect(find.text('No receipts yet'), findsOneWidget);
    // The empty track runs the width of the card's content.
    final words = t.getRect(find.text('Received (all time)'));
    final track = t.getRect(find.byType(DashboardProgressBar));
    expect(track.left, words.left);
    expect(track.width, greaterThan(200));
  });

  testWidgets('status pills are 10 px, and a lead\'s two still fit the '
      'Status column', (t) async {
    // Leads & CRM: a 150 px column with 8 px of cell padding each side,
    // holding the status and, when a follow-up is late, DUE beside it.
    await t.pumpWidget(MaterialApp(
      home: Center(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          StatusPill('Contacted', AppColors.ink500),
          const SizedBox(width: 4),
          StatusPill('due', AppColors.error),
        ]),
      ),
    ));
    expect(t.widget<Text>(find.text('CONTACTED')).style?.fontSize, 10);
    expect(t.getSize(find.byType(Row).first).width, lessThanOrEqualTo(134));
  });

  // Owner, 19 Dec 2026: the Sales performance link belongs in the sale
  // agent's own console, and in the CEO's; not with Accounts.
  group('the way into Sales performance', () {
    const seller = StaffMember(
      email: 'bilal.sales@example.test',
      name: 'Bilal Ahmed',
      department: Department.sales,
    );
    const accounts = StaffMember(
      email: 'amna.accounts@example.test',
      name: 'Amna',
      department: Department.accounts,
    );
    const mine = ValueKey('dashboard-my-sales-performance');
    const team = ValueKey('dashboard-sales-performance');

    for (final w in [390.0, 1144.0]) {
      testWidgets('a sale agent\'s dashboard has My sales performance at '
          '${w.toInt()} px', (t) async {
        _window(t, w);
        await t.pumpWidget(_home(seller));
        await _settle(t);
        expect(find.byKey(mine), findsOneWidget);
        expect(find.byKey(team), findsNothing);
        expect(find.text('My sales performance'), findsOneWidget);
        expect(t.takeException(), isNull);
      });

      testWidgets('the CEO\'s dashboard has the team\'s Sales performance at '
          '${w.toInt()} px', (t) async {
        _window(t, w);
        await t.pumpWidget(_home(_ceo));
        await _settle(t);
        expect(find.byKey(team), findsOneWidget);
        expect(find.byKey(mine), findsNothing);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('an Accounts dashboard has neither', (t) async {
      _window(t, 1144);
      await t.pumpWidget(_home(accounts));
      await _settle(t);
      expect(find.byKey(mine), findsNothing);
      expect(find.byKey(team), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('the button opens the sale agent\'s own figures', (t) async {
      _window(t, 1144);
      await t.pumpWidget(_home(seller));
      await _settle(t);
      await t.ensureVisible(find.byKey(mine));
      await t.tap(find.byKey(mine));
      await _settle(t);
      expect(find.byKey(const ValueKey('perf-title')), findsOneWidget);
      expect(
          t.widget<Text>(find.byKey(const ValueKey('perf-title'))).data,
          'My sales performance');
      expect(find.byKey(const ValueKey('perf-employee')), findsNothing);
      expect(t.takeException(), isNull);
    });
  });
}
