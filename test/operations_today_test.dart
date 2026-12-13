// "Operations today" on the dashboard home (owner brief 2026-12-08).
//
// The panel must show exactly what the Booking CRM's own tiles show:
// both call applyLens over the same department-scoped list. And it must
// not be built for a login that cannot see bookings.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

const _agent = StaffMember(
  email: 'sales@example.test',
  name: 'Bilal',
  department: Department.sales,
);
const _hr = StaffMember(
  email: 'hr@example.test',
  name: 'Hira',
  department: Department.hr,
);

ConfirmedBooking _booking(
  String number, {
  required String kind,
  required DateTime? startAt,
  ComponentStatus status = ComponentStatus.confirmed,
}) {
  final now = DateTime.now();
  return ConfirmedBooking(
    number: number,
    stage: BookingStage.confirmed,
    dept: 'sales',
    createdBy: 'sales@example.test',
    invoiceNumber: 'MF-INV-1',
    components: [
      BookingComponent(
        id: 'c1',
        kind: kind,
        status: status,
        supplierRef: status == ComponentStatus.confirmed ? 'REF1' : '',
        startAt: startAt,
      ),
    ],
    createdAt: now,
  ).rollUp(now: now);
}

Widget _console(StaffMember me, List<ConfirmedBooking> bookings) =>
    ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        confirmedBookingsProvider
            .overrideWith((ref) => Stream.value(bookings)),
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

void _prepare(WidgetTester t) {
  t.view.physicalSize = const Size(1440, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  addTearDown(() => portalWorkspace.value = null);
  final prior = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    prior?.call(details);
  };
  addTearDown(() => FlutterError.onError = prior);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('the panel shows the Booking CRM\'s own counts', (t) async {
    _prepare(t);
    final now = DateTime.now();
    final later = now.add(const Duration(days: 5));
    final bookings = [
      _booking('H1', kind: 'hotel', startAt: now),
      _booking('H2', kind: 'hotel', startAt: now),
      _booking('H3', kind: 'hotel', startAt: now),
      _booking('W1',
          kind: 'transport',
          startAt: later,
          status: ComponentStatus.requested),
      _booking('W2',
          kind: 'flight', startAt: later, status: ComponentStatus.requested),
    ];
    await t.pumpWidget(_console(_agent, bookings));
    await _settle(t);

    expect(find.text('Operations today'), findsOneWidget);
    for (final label in [
      'Departing today',
      'Departing tomorrow',
      'Check-ins today',
      'Awaiting supplier',
      'Overdue tasks',
    ]) {
      // The tiles print their labels in capitals, as every KPI strip
      // on this page does.
      expect(find.text(label.toUpperCase()), findsOneWidget, reason: label);
    }

    // The same function, the same list: what the Booking CRM would open.
    final mine = visibleBookings(bookings, _agent);
    final checkIns =
        applyLens(mine, BookingLens.checkInsToday, DateTime.now()).length;
    final waiting =
        applyLens(mine, BookingLens.unconfirmed, DateTime.now()).length;
    expect(checkIns, 3);
    expect(waiting, 2);
    expect(find.text('3'), findsWidgets);
    expect(find.text('2'), findsWidgets);
  });

  testWidgets('"Open Booking CRM" goes there', (t) async {
    _prepare(t);
    await t.pumpWidget(_console(_agent, const []));
    await _settle(t);

    await t.tap(find.text('Open Booking CRM'));
    await _settle(t);

    // The dashboard's panel is gone: the Booking CRM is on screen.
    expect(find.text('Operations today'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a login without bookings access is not shown the panel',
      (t) async {
    _prepare(t);
    await t.pumpWidget(_console(_hr, const []));
    await _settle(t);

    expect(find.text('Operations today'), findsNothing);
  });
}
