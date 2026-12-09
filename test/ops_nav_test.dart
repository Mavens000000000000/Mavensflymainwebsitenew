// The two operations boards in the console's shell (design 5.11, 6.1):
// where the menu puts them and for whom, the "New" tag, and the
// Operations today buttons on the dashboard.
//
// The whole console is pumped as test/operations_today_test.dart pumps
// it, with the board providers overridden as design 6.3 says, so these
// tests hold whether a board is still its stub or the real thing: they
// look for the section's own widget and the top bar's title, never for
// a board's contents.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';
import 'package:mavensfly/features/admin/ops/transport_dispatch.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

import 'support/fake_ops_writer.dart';
import 'support/ops_sample_days.dart';

/// No `bookings.view` at all: the HR desk.
const _hr = StaffMember(
  email: 'hr.desk@example.test',
  name: 'Hira Aslam',
  department: Department.hr,
);

const _boards = ['Transport dispatch', 'Hotel check-ins'];
const _hotelTip =
    'The board counts each hotel stay. This panel counts bookings.';

/// The whole console for [me]. [window] replaces the bookings stream
/// (a stream that never answers keeps the dashboard loading).
Widget _console(StaffMember me, {Stream<List<ConfirmedBooking>>? window}) {
  final fake = FakeOpsWriter(const [], clock: () => kTransportNow);
  return ProviderScope(
    retry: (_, _) => null,
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
      confirmedBookingsProvider.overrideWith((ref) => window ?? fake.bookings),
      opsRangeBookingsProvider.overrideWith(
          (ref, key) => fake.bookings.map((l) => OpsRangeResult(l))),
      transportDriversProvider.overrideWith((ref) => fake.savedDrivers),
      opsClockProvider.overrideWithValue(() => kTransportNow),
      opsWriterProvider.overrideWithValue(fake),
      leadsProvider.overrideWith((ref) => const AsyncValue.data(<Lead>[])),
      activityProvider
          .overrideWith((ref) => Stream.value(<ActivityEntry>[])),
      notificationsProvider
          .overrideWith((ref, me) => Stream.value(<AppNotification>[])),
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
}

void _window(WidgetTester t) {
  t.view.physicalSize = const Size(1440, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  addTearDown(() => portalWorkspace.value = null);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 50));
}

/// What the menu was handed: the permission-filtered destinations.
List<AdminNavItem> _menu(WidgetTester t) =>
    t.widget<AdminSidebar>(find.byType(AdminSidebar)).items;

List<String> _labels(WidgetTester t) => [for (final i in _menu(t)) i.label];

AdminNavItem _item(WidgetTester t, String label) =>
    _menu(t).singleWhere((i) => i.label == label);

Finder _inMenu(String text) => find.descendant(
    of: find.byType(AdminSidebar), matching: find.text(text));

Finder _inTopBar(String text) => find.descendant(
    of: find.byType(AdminTopBar), matching: find.text(text));

void main() {
  group('the New tag', () {
    test('is shown through 22 Dec 2026 in Pakistan and gone at 00:00 PKT '
        'on 23 Dec', () {
      expect(kOpsNewTagUntil, DateTime.utc(2026, 12, 22, 19));
      // 19:00 UTC is midnight in Pakistan (UTC+5, no daylight saving).
      expect(kOpsNewTagUntil.add(const Duration(hours: 5)),
          DateTime.utc(2026, 12, 23));
    });

    test('names the two boards before the date and nothing after it', () {
      final before = kOpsNewTagUntil.subtract(const Duration(microseconds: 1));
      final after = kOpsNewTagUntil.add(const Duration(days: 30));
      for (final label in _boards) {
        expect(navTagFor(label, DateTime.utc(2026, 12, 8, 11, 20)), 'New',
            reason: label);
        expect(navTagFor(label, before), 'New', reason: label);
        expect(navTagFor(label, kOpsNewTagUntil), isNull, reason: label);
        expect(navTagFor(label, after), isNull, reason: label);
      }
      for (final label in ['Booking CRM', 'Dashboard', 'Hotel', '']) {
        expect(navTagFor(label, before), isNull, reason: label);
      }
    });

    Widget rail({required bool collapsed}) => ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Row(children: [
                AdminSidebar(
                  items: const [
                    AdminNavItem(
                        icon: Icons.event_available_outlined,
                        label: 'Booking CRM',
                        builderKey: 'Booking CRM',
                        permissionKey: '',
                        group: 'OPERATIONS',
                        badge: 4),
                    AdminNavItem(
                        icon: Icons.directions_bus_outlined,
                        label: 'Transport dispatch',
                        builderKey: 'Transport dispatch',
                        permissionKey: '',
                        group: 'OPERATIONS',
                        tag: 'New'),
                    AdminNavItem(
                        icon: Icons.bed_outlined,
                        label: 'Hotel check-ins',
                        builderKey: 'Hotel check-ins',
                        permissionKey: '',
                        group: 'OPERATIONS',
                        tag: 'New',
                        badge: 7),
                  ],
                  selected: 0,
                  onSelect: (_) {},
                  onNewQuotation: () {},
                  collapsed: collapsed,
                  onToggleCollapse: () {},
                  me: opsEditor,
                ),
              ]),
            ),
          ),
        );

    testWidgets('is a gold pill after the label and before the count, '
        'and the row reads "Transport dispatch, New"', (t) async {
      final semantics = t.ensureSemantics();
      await t.pumpWidget(rail(collapsed: false));
      await t.pump();

      expect(_inMenu('New'), findsNWidgets(2));
      Finder pillOf(Finder text) => find
          .ancestor(of: text, matching: find.byType(Container))
          .first;

      // Transport dispatch: label, then the pill 7 px inside its own
      // padding, nothing else.
      final tdLabel = _inMenu('Transport dispatch');
      final tdTag = find.descendant(
          of: find.ancestor(of: tdLabel, matching: find.byType(Row)).first,
          matching: find.text('New'));
      expect(tdTag, findsOneWidget);
      final pill = pillOf(tdTag);
      expect(t.getTopLeft(pill).dx, t.getTopRight(tdLabel).dx);
      expect(t.getSize(pill).width, t.getSize(tdTag).width + 14);
      expect(t.getSize(pill).height, t.getSize(tdTag).height + 2);
      final box = t.widget<Container>(pill).decoration! as BoxDecoration;
      expect(box.color, cc.gold100);
      final style = t.widget<Text>(tdTag).style!;
      expect(style.color, cc.gold600);
      expect(style.fontSize, 11);
      expect(style.fontWeight, FontWeight.w700);

      // Hotel check-ins: the pill, 6 px, then the count badge.
      final hcLabel = _inMenu('Hotel check-ins');
      final hcRow = find.ancestor(of: hcLabel, matching: find.byType(Row)).first;
      final hcTag =
          find.descendant(of: hcRow, matching: find.text('New'));
      final count = find.descendant(of: hcRow, matching: find.text('7'));
      expect(t.getTopLeft(pillOf(hcTag)).dx, t.getTopRight(hcLabel).dx);
      expect(t.getTopLeft(pillOf(count)).dx,
          t.getTopRight(pillOf(hcTag)).dx + 6);

      // One name for the row; the pill is not read a second time.
      expect(t.getSemantics(tdLabel).label, 'Transport dispatch, New');
      expect(find.bySemanticsLabel('Transport dispatch, New'),
          findsOneWidget);
      expect(find.bySemanticsLabel('New'), findsNothing);
      // A row with no tag reads as it always has.
      expect(t.getSemantics(_inMenu('Booking CRM')).label,
          startsWith('Booking CRM'));
      expect(t.getSemantics(_inMenu('Booking CRM')).label,
          isNot(contains(',')));
      semantics.dispose();
    });

    testWidgets('the collapsed rail shows nothing extra', (t) async {
      await t.pumpWidget(rail(collapsed: true));
      await t.pump();
      expect(find.text('New'), findsNothing);
      expect(find.byIcon(Icons.directions_bus_outlined), findsOneWidget);
      expect(find.byIcon(Icons.bed_outlined), findsOneWidget);
    });
  });

  test('kAdminNavItems mirrors the two entries right after Booking CRM',
      () {
    final keys = [for (final i in kAdminNavItems) i.builderKey];
    final crm = keys.indexOf('bookingCrm');
    expect(keys.sublist(crm, crm + 3),
        ['bookingCrm', 'transportDispatch', 'hotelCheckins']);
    for (final (i, label, icon) in [
      (crm + 1, 'Transport dispatch', Icons.directions_bus_outlined),
      (crm + 2, 'Hotel check-ins', Icons.bed_outlined),
    ]) {
      final item = kAdminNavItems[i];
      expect(item.label, label);
      expect(item.icon, icon);
      expect(item.permissionKey, 'bookings.view');
      expect(item.group, 'OPERATIONS');
      expect(item.tag, isNull);
    }
  });

  testWidgets('a sales login with bookings.view and bookings.update finds '
      'the two boards right after Booking CRM, tagged while new', (t) async {
    _window(t);
    final tagShown =
        DateTime.now().toUtc().isBefore(kOpsNewTagUntil) ? 'New' : null;
    await t.pumpWidget(_console(opsEditor));
    await _settle(t);

    final labels = _labels(t);
    final crm = labels.indexOf('Booking CRM');
    expect(crm, greaterThanOrEqualTo(0));
    expect(labels.sublist(crm, crm + 3),
        ['Booking CRM', 'Transport dispatch', 'Hotel check-ins']);
    expect(_item(t, 'Transport dispatch').group, 'OPERATIONS');
    expect(_item(t, 'Hotel check-ins').group, 'OPERATIONS');
    expect(_item(t, 'Transport dispatch').icon, Icons.directions_bus_outlined);
    expect(_item(t, 'Hotel check-ins').icon, Icons.bed_outlined);
    // Both glyphs are new to the menu (the Procurement Desk keeps its
    // hotel icon).
    for (final icon in [Icons.directions_bus_outlined, Icons.bed_outlined]) {
      expect(_menu(t).where((i) => i.icon == icon), hasLength(1));
    }

    // The tag is the date rule's, and the rail draws it.
    for (final label in _boards) {
      expect(_item(t, label).tag, tagShown, reason: label);
      expect(_inMenu(label), findsOneWidget, reason: label);
    }
    for (final label in labels.where((l) => !_boards.contains(l))) {
      expect(_item(t, label).tag, isNull, reason: label);
    }
    expect(_inMenu('New'), tagShown == null ? findsNothing : findsNWidgets(2));
    expect(t.takeException(), isNull);
  });

  testWidgets('tapping a board in the menu opens it', (t) async {
    _window(t);
    await t.pumpWidget(_console(opsEditor));
    await _settle(t);
    expect(find.byType(TransportDispatchSection), findsNothing);

    await t.tap(_inMenu('Transport dispatch'));
    await _settle(t);
    expect(_inTopBar('Transport dispatch'), findsOneWidget);
    // The breadcrumb names the group by itself: Operations › the board.
    expect(_inTopBar('Operations'), findsOneWidget);
    expect(find.byType(TransportDispatchSection), findsOneWidget);
    expect(find.text('Operations today'), findsNothing);

    await t.tap(_inMenu('Hotel check-ins'));
    await _settle(t);
    expect(_inTopBar('Hotel check-ins'), findsOneWidget);
    expect(find.byType(HotelCheckinsSection), findsOneWidget);
    expect(find.byType(TransportDispatchSection), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a login without bookings.view (HR) does not get them',
      (t) async {
    _window(t);
    await t.pumpWidget(_console(_hr));
    await _settle(t);

    final labels = _labels(t);
    expect(labels, isNot(contains('Booking CRM')));
    for (final label in _boards) {
      expect(labels, isNot(contains(label)), reason: label);
      expect(find.text(label), findsNothing, reason: label);
      expect(find.text('Open $label'), findsNothing, reason: label);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('an Accounts login holding bookings.view gets them under '
      'SALES RECORDS, like Booking CRM', (t) async {
    _window(t);
    await t.pumpWidget(_console(opsAccounts));
    await _settle(t);

    final labels = _labels(t);
    final crm = labels.indexOf('Booking CRM');
    expect(crm, greaterThanOrEqualTo(0));
    expect(labels.sublist(crm, crm + 3),
        ['Booking CRM', 'Transport dispatch', 'Hotel check-ins']);
    for (final label in ['Booking CRM', ..._boards]) {
      expect(_item(t, label).group, 'SALES RECORDS', reason: label);
      expect(_inMenu(label), findsOneWidget, reason: label);
    }
    expect(_inMenu('SALES RECORDS'), findsOneWidget);

    await t.tap(_inMenu('Hotel check-ins'));
    await _settle(t);
    expect(_inTopBar('Hotel check-ins'), findsOneWidget);
    expect(find.byType(HotelCheckinsSection), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  group('Operations today', () {
    Finder button(String label) =>
        find.widgetWithText(TextButton, label);

    testWidgets('offers both boards under the tiles, keeps its one Open '
        'Booking CRM, and says which counts what', (t) async {
      _window(t);
      await t.pumpWidget(_console(opsEditor));
      await _settle(t);

      expect(find.text('Operations today'), findsOneWidget);
      expect(find.text('Open Booking CRM'), findsOneWidget);
      expect(button('Open Transport dispatch'), findsOneWidget);
      expect(button('Open Hotel check-ins'), findsOneWidget);
      expect(
          find.descendant(
              of: button('Open Transport dispatch'),
              matching: find.byIcon(Icons.directions_bus_outlined)),
          findsOneWidget);
      expect(
          find.descendant(
              of: button('Open Hotel check-ins'),
              matching: find.byIcon(Icons.bed_outlined)),
          findsOneWidget);

      // Under the tiles, one beside the other.
      final tile = find.text('OVERDUE TASKS');
      expect(t.getTopLeft(find.text('Open Transport dispatch')).dy,
          greaterThan(t.getBottomLeft(tile).dy));
      expect(find.ancestor(
              of: button('Open Transport dispatch'),
              matching: find.byType(Wrap)),
          findsWidgets);

      // The tooltip on the hotel board's button only (S17).
      final tips = [
        for (final w in t.widgetList<Tooltip>(find.ancestor(
            of: button('Open Hotel check-ins'),
            matching: find.byType(Tooltip))))
          w.message,
      ];
      expect(tips, contains(_hotelTip));
      expect(
          t
              .widgetList<Tooltip>(find.ancestor(
                  of: button('Open Transport dispatch'),
                  matching: find.byType(Tooltip)))
              .map((w) => w.message),
          isNot(contains(_hotelTip)));
      expect(t.takeException(), isNull);
    });

    testWidgets('"Open Transport dispatch" goes there', (t) async {
      _window(t);
      await t.pumpWidget(_console(opsEditor));
      await _settle(t);

      await t.tap(button('Open Transport dispatch'));
      await _settle(t);
      expect(find.text('Operations today'), findsNothing);
      expect(_inTopBar('Transport dispatch'), findsOneWidget);
      expect(find.byType(TransportDispatchSection), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('"Open Hotel check-ins" goes there', (t) async {
      _window(t);
      await t.pumpWidget(_console(opsEditor));
      await _settle(t);

      await t.tap(button('Open Hotel check-ins'));
      await _settle(t);
      expect(find.text('Operations today'), findsNothing);
      expect(_inTopBar('Hotel check-ins'), findsOneWidget);
      expect(find.byType(HotelCheckinsSection), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('the buttons are there while the bookings load, too',
        (t) async {
      _window(t);
      final never = StreamController<List<ConfirmedBooking>>();
      addTearDown(never.close);
      await t.pumpWidget(_console(opsEditor, window: never.stream));
      await _settle(t);

      expect(find.text('Loading the bookings…'), findsOneWidget);
      expect(find.text('Open Booking CRM'), findsOneWidget);
      expect(button('Open Transport dispatch'), findsOneWidget);
      expect(button('Open Hotel check-ins'), findsOneWidget);
      expect(t.getTopLeft(find.text('Open Hotel check-ins')).dy,
          greaterThan(t.getBottomLeft(find.text('Loading the bookings…')).dy));
      expect(t.takeException(), isNull);
    });
  });
}
