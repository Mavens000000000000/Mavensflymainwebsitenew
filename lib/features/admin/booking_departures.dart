/// Departures: every booking that travels soon, whatever its services
/// (Umrah, Hajj, tickets, hotels, transport, visas, tours), with what is
/// still missing before it can go. A view of the Booking CRM, drawn
/// from the same department-scoped list.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/pilgrims.dart';
import 'admin_providers.dart';
import 'booking_detail.dart' show showBookingDetail;
import 'booking_providers.dart';
import 'ticket_issue.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/permissions.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// The calendar day in Pakistan (UTC+5, no summer time) of an instant.
DateTime pakistanDay(DateTime at) {
  final t = at.toUtc().add(const Duration(hours: 5));
  return DateTime.utc(t.year, t.month, t.day);
}

class Departure {
  Departure(this.booking, DateTime now)
    : day = pakistanDay(booking.travelStartAt!),
      daysToGo = pakistanDay(
        booking.travelStartAt!,
      ).difference(pakistanDay(now)).inDays,
      pilgrims = PilgrimSummary(
        booking.pilgrims,
        travelStart: booking.travelStartAt,
        today: pakistanDay(now),
      ),
      tickets = [
        for (final c in booking.components)
          if (c.kind == 'flight' && c.status != ComponentStatus.cancelled)
            TicketLine(c, now),
      ];

  final ConfirmedBooking booking;
  final DateTime day;
  final int daysToGo;
  final PilgrimSummary pilgrims;

  List<BookingComponent> _live(String kind) => [
    for (final c in booking.components)
      if (c.kind == kind && c.status != ComponentStatus.cancelled) c,
  ];

  /// The services on the booking, once each, in booking order.
  late final List<String> services = [
    for (final k in {
      for (final c in booking.components)
        if (c.status != ComponentStatus.cancelled) c.kind,
    })
      bookingSpecFor(k).label,
  ];

  /// A traveller list is expected on a package (Umrah, Hajj, tour).
  late final bool isPackage = booking.components.any(
    (c) =>
        const {'umrah', 'hajj', 'tour'}.contains(c.kind) &&
        c.status != ComponentStatus.cancelled,
  );

  late final List<BookingComponent> flights = _live('flight');

  /// Each air ticket with its time limit and free-void window.
  final List<TicketLine> tickets;
  late final int flightsTicketed = tickets.where((t) => t.ticketed).length;

  /// The soonest time limit of a ticket not yet issued.
  late final DateTime? nextTicketLimit = ([
    for (final t in tickets)
      if (!t.ticketed && t.limit != null) t.limit!.at,
  ]..sort())
      .firstOrNull;
  late final List<BookingComponent> visas = _live('visa');
  late final int visasIssued = visas
      .where((c) => '${c.fields['visaNumber'] ?? ''}'.trim().isNotEmpty)
      .length;

  /// Visas that run out, or whose entry date passes, before the
  /// travel day.
  late final int visasExpiring = visas.where((c) {
    for (final k in const ['visaExpiry', 'mustEnterBy']) {
      final d = DateTime.tryParse('${c.fields[k] ?? ''}'.trim());
      if (d != null && d.isBefore(DateTime(day.year, day.month, day.day))) {
        return true;
      }
    }
    return false;
  }).length;
  late final List<BookingComponent> hotels = _live('hotel');
  late final List<BookingComponent> transfers = _live('transport');
  late final int hotelsConfirmed = hotels.where((c) => c.isConfirmed).length;
  late final int transfersWithDriver = transfers
      .where((c) => '${c.fields['driverName'] ?? ''}'.trim().isNotEmpty)
      .length;

  /// A traveller's visa or ticket is asked for only where the booking
  /// sells one: a package, or a visa or air ticket line. Names on a
  /// hotel or transport booking owe neither.
  late final bool travellersNeedVisas = isPackage || visas.isNotEmpty;
  late final bool travellersNeedTickets = isPackage || flights.isNotEmpty;

  String get dateText => '${day.day} ${_months[day.month - 1]} ${day.year}';

  String get whenText => switch (daysToGo) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => 'In $daysToGo days',
  };

  /// What still has to be done, in the order the desk does it.
  late final List<String> gaps = () {
    String n(num count, String one, String many) =>
        '$count ${count == 1 ? one : many}';
    final p = pilgrims;
    return [
      if (p.total == 0 && isPackage) 'No traveller list',
      if (p.noPassport > 0)
        n(p.noPassport, 'passport number missing', 'passport numbers missing'),
      if (p.passportProblems > 0)
        n(p.passportProblems, 'passport problem', 'passport problems'),
      if (p.visasRejected > 0)
        n(p.visasRejected, 'visa rejected', 'visas rejected'),
      if (visasExpiring > 0)
        n(visasExpiring, 'visa expires before travel',
            'visas expire before travel'),
      if (travellersNeedVisas && p.total - p.visasIssued > 0)
        n(p.total - p.visasIssued, 'visa to issue', 'visas to issue'),
      if (travellersNeedTickets && p.total - p.ticketsIssued > 0)
        n(p.total - p.ticketsIssued, 'ticket to issue', 'tickets to issue'),
      if (flights.length - flightsTicketed > 0)
        n(
          flights.length - flightsTicketed,
          'air ticket not issued',
          'air tickets not issued',
        ),
      if (visas.length - visasIssued > 0)
        n(
          visas.length - visasIssued,
          'visa service without a visa number',
          'visa services without a visa number',
        ),
      if (hotels.length - hotelsConfirmed > 0)
        n(
          hotels.length - hotelsConfirmed,
          'hotel not confirmed',
          'hotels not confirmed',
        ),
      if (transfers.length - transfersWithDriver > 0)
        n(
          transfers.length - transfersWithDriver,
          'transfer without a driver',
          'transfers without a driver',
        ),
    ];
  }();

  bool get ready => gaps.isEmpty;
}

/// Bookings of every service that start travel from today (Pakistan)
/// to [days] days ahead, soonest first. Cancelled bookings are left out.
List<Departure> bookingDepartures(
  List<ConfirmedBooking> bookings,
  DateTime now, {
  int days = 30,
}) {
  final today = pakistanDay(now);
  final out =
      [
          for (final b in bookings)
            if (b.stage != BookingStage.cancelled &&
                b.travelStartAt != null &&
                b.components.any((c) => c.status != ComponentStatus.cancelled))
              Departure(b, now),
        ].where((d) => !d.day.isBefore(today) && d.daysToGo <= days).toList()
        ..sort((a, b) {
          final byDay = a.day.compareTo(b.day);
          return byDay != 0
              ? byDay
              : a.booking.number.compareTo(b.booking.number);
        });
  return out;
}

/// Every booking still to travel with an air ticket not yet issued,
/// the soonest time limit first; tickets with no limit recorded last.
List<Departure> ticketQueue(List<ConfirmedBooking> bookings, DateTime now) {
  final today = pakistanDay(now);
  return [
    for (final b in bookings)
      if (b.stage != BookingStage.cancelled && b.travelStartAt != null)
        Departure(b, now),
  ]
      .where((d) =>
          !d.day.isBefore(today) && d.flightsTicketed < d.tickets.length)
      .toList()
    ..sort((a, b) {
      final x = a.nextTicketLimit, y = b.nextTicketLimit;
      if (x == null || y == null) {
        if (x != y) return x == null ? 1 : -1;
        return a.day.compareTo(b.day);
      }
      return x.compareTo(y);
    });
}

/// Opens the departures over the Booking CRM, like its Reports.
Future<void> showBookingDepartures(BuildContext context) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Departures', style: AppType.h2Page()),
            const SizedBox(height: AppSpace.xs),
            Text(
                'Every booking that travels soon, whatever its services, '
                'and what each still needs.',
                style: AppType.bodySmall(color: cc.textSecondary)),
          ],
        ),
        content: SizedBox(
          width: dialogWidth(context, 900),
          height: 560,
          // Watched, so a ticket marked issued shows at once.
          child: Consumer(
            builder: (context, ref, _) => BookingDepartures(
              bookings: ref.watch(myBookingsProvider),
              onIssue: staffCan(
                      ref.watch(staffSelfProvider).value, 'bookings.update')
                  ? (b, c) => showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) =>
                            TicketIssueDialog(booking: b, component: c),
                      )
                  : null,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );

class BookingDepartures extends StatefulWidget {
  const BookingDepartures(
      {super.key, required this.bookings, this.now, this.onIssue});

  /// Opens "Mark ticket issued". Null for a view-only login.
  final void Function(ConfirmedBooking booking, BookingComponent ticket)?
      onIssue;

  /// The Booking CRM's own department-scoped list.
  final List<ConfirmedBooking> bookings;
  final DateTime? now;

  @override
  State<BookingDepartures> createState() => _BookingDeparturesState();
}

class _BookingDeparturesState extends State<BookingDepartures> {
  int _days = 30;
  bool _gapsOnly = false;
  bool _ticketsOnly = false;

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final bookings = widget.bookings;
    {
      {
        final all = bookingDepartures(bookings, now, days: _days);
        final queue = ticketQueue(bookings, now);
        final urgent = queue.where((d) => d.tickets.any((t) => t.urgent));
        final shown = _ticketsOnly
            ? queue
            : _gapsOnly
                ? all.where((d) => !d.ready).toList()
                : all;
        final ready = all.where((d) => d.ready).length;
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterDropdown<int>(
                  key: const ValueKey('departures-range'),
                  label: 'Travel within',
                  value: _days,
                  items: const [7, 30, 90],
                  display: (v) => '$v days',
                  onChanged: (v) => setState(() => _days = v),
                ),
                FilterChip(
                  key: const ValueKey('departures-gaps-only'),
                  label: const Text('Only with something missing'),
                  selected: _gapsOnly,
                  onSelected: (v) => setState(() => _gapsOnly = v),
                ),
                FilterChip(
                  key: const ValueKey('departures-tickets-only'),
                  label: Text('Tickets to issue (${queue.length})'),
                  selected: _ticketsOnly,
                  onSelected: (v) => setState(() => _ticketsOnly = v),
                ),
                if (urgent.isNotEmpty)
                  Text(
                    '${urgent.length} with a ticket time limit passed or '
                    'inside 24 hours',
                    key: const ValueKey('departures-ticket-urgent'),
                    style: AppType.bodySmall(color: cc.error),
                  ),
                Text(
                  '$ready of ${all.length} ready to travel',
                  key: const ValueKey('departures-ready-count'),
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            if (_ticketsOnly)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Text(
                  queue.isEmpty
                      ? 'Every air ticket on a booking still to travel is '
                          'issued.'
                      : 'Every booking with an air ticket not yet issued, '
                          'whenever it travels. Soonest time limit first.',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
              )
            else if (shown.isEmpty)
              Text(
                all.isEmpty
                    ? 'No booking travels in the next $_days days.'
                    : 'Every booking in the next $_days days is ready.',
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
            for (final d in shown) ...[
              _card(context, d),
              const SizedBox(height: AppSpace.sm),
            ],
          ],
        );
      }
    }
  }

  Widget _card(BuildContext context, Departure d) {
    final b = d.booking;
    final p = d.pilgrims;
    Widget fact(String label, int done, num total) => Text(
      total == 0 ? '$label: none' : '$label $done of $total',
      style: AppType.bodySmall(
        color: total > 0 && done == total ? cc.success : cc.textSecondary,
      ),
    );
    return AdminPanel(
      child: InkWell(
        key: ValueKey('departure-${b.number}'),
        onTap: () => showBookingDetail(context, b.number),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${d.dateText} · ${d.whenText}',
                    style: AppType.bodySmall(
                      color: cc.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${b.number} · ${b.customerName}',
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                  d.ready
                      ? const StatusChip.confirmed('Ready to travel')
                      : StatusChip.followUp('${d.gaps.length} to finish'),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                d.services.join(' · '),
                style: AppType.bodySmall(color: cc.textTertiary),
              ),
              const SizedBox(height: 2),
              Wrap(
                spacing: AppSpace.md,
                runSpacing: 2,
                children: [
                  if (p.total > 0) ...[
                    Text(
                      'Travellers ${p.total}',
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                    if (d.travellersNeedVisas)
                      fact('Visas', p.visasIssued, p.total),
                    if (d.travellersNeedTickets)
                      fact('Tickets', p.ticketsIssued, p.total),
                  ],
                  if (d.flights.isNotEmpty)
                    fact(
                      'Air tickets issued',
                      d.flightsTicketed,
                      d.flights.length,
                    ),
                  if (d.visas.isNotEmpty)
                    fact('Visa services done', d.visasIssued, d.visas.length),
                  if (d.hotels.isNotEmpty)
                    fact(
                      'Hotels confirmed',
                      d.hotelsConfirmed,
                      d.hotels.length,
                    ),
                  if (d.transfers.isNotEmpty)
                    fact(
                      'Transfers with driver',
                      d.transfersWithDriver,
                      d.transfers.length,
                    ),
                ],
              ),
              for (final t in d.tickets)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${t.title} · ${t.status}',
                        key: ValueKey(
                            'ticket-line-${b.number}-${t.component.id}'),
                        style: AppType.bodySmall(color: t.colour),
                      ),
                      if (!t.ticketed && widget.onIssue != null)
                        OutlinedButton(
                          key: ValueKey(
                              'ticket-issue-${b.number}-${t.component.id}'),
                          style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact),
                          onPressed: () => widget.onIssue!(b, t.component),
                          child: const Text('Mark issued'),
                        ),
                    ],
                  ),
                ),
              if (!d.ready) ...[
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Still to do: ${d.gaps.join(' · ')}',
                  style: AppType.bodySmall(color: cc.warning),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
