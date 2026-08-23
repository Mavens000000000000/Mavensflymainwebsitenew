/// BOOKING CRM — every confirmed booking, and what is about to go wrong.
///
/// ── WHAT THIS SCREEN IS FOR ────────────────────────────────────────────
///
/// One question, asked every morning: *is there anything about a
/// confirmed customer booking that we could miss today?*
///
/// So the tiles are ordered by (irreversibility × imminence), not by
/// recency and not by module. What can still be PREVENTED before lunch
/// comes first; what merely happened comes last.
///
/// Every tile is ZERO-ABLE. A count that can never reach zero — "total
/// bookings" — is a report, not a tile, and putting one here would
/// break the clear-the-board habit the rest of them create. Each opens
/// a filtered work list rather than a chart.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import 'booking_calendar_view.dart';
import 'booking_detail.dart';
import 'booking_providers.dart';
import 'booking_quick_add.dart';
import 'booking_reports_panel.dart';
import 'widgets/admin_ui.dart';

/// The saved views the tiles open. Each is a QUESTION, and each can be
/// answered with an empty list — that is what makes it a tile.
enum BookingLens {
  attention('attention', 'Needs attention'),
  departingToday('today', 'Departing today'),
  departingTomorrow('tomorrow', 'Tomorrow'),
  next7('next7', 'Next 7 days'),
  checkInsToday('checkins', 'Check-ins today'),
  unconfirmed('unconfirmed', 'Awaiting supplier'),
  overdueTasks('overdue', 'Overdue tasks'),
  unpaid('unpaid', 'Payment outstanding'),
  refundOwed('refund', 'Refund owed'),
  ready('ready', 'Ready to travel'),
  all('all', 'All bookings');

  const BookingLens(this.id, this.label);
  final String id;
  final String label;
}

/// Where the customer stands on paying.
///
/// A separate axis from [BookingStage] on purpose: a booking can be
/// CONFIRMED and unpaid, cancelled and refunded, completed and still
/// owing. Folding payment into the stage enum is how a desk ends up
/// chasing a customer who paid last week.
enum PaymentFilter {
  any('any', 'All'),
  noInvoice('none', 'No invoice yet'),
  unpaid('unpaid', 'Nothing paid'),
  part('part', 'Part paid'),
  paid('paid', 'Paid in full');

  const PaymentFilter(this.id, this.label);
  final String id;
  final String label;

  bool matches(BookingMoney m) {
    switch (this) {
      case PaymentFilter.any:
        return true;
      case PaymentFilter.noInvoice:
        return !m.hasInvoice;
      case PaymentFilter.unpaid:
        return m.hasInvoice && m.receivedPkr <= 0;
      case PaymentFilter.part:
        return m.hasInvoice &&
            m.receivedPkr > 0 &&
            m.outstandingPkr > 0;
      case PaymentFilter.paid:
        return m.hasInvoice && m.outstandingPkr <= 0;
    }
  }
}

/// When they travel. Measured against `travelStartAt`, which is rolled
/// up from the components and excludes a visa submission — filing an
/// application is not travelling.
enum TravelWindow {
  any('any', 'Any date'),
  week('week', 'Next 7 days'),
  month('month', 'Next 30 days'),
  quarter('quarter', 'Next 90 days'),
  past('past', 'Already travelled'),
  undated('undated', 'No travel date');

  const TravelWindow(this.id, this.label);
  final String id;
  final String label;

  bool matches(ConfirmedBooking b, DateTime now) {
    final t = b.travelStartAt;
    if (this == TravelWindow.any) return true;
    if (this == TravelWindow.undated) return t == null;
    if (t == null) return false;
    final days = t.difference(now).inHours / 24;
    switch (this) {
      case TravelWindow.week:
        return days >= -1 && days <= 7;
      case TravelWindow.month:
        return days >= -1 && days <= 30;
      case TravelWindow.quarter:
        return days >= -1 && days <= 90;
      case TravelWindow.past:
        return days < -1;
      case TravelWindow.any:
      case TravelWindow.undated:
        return true;
    }
  }
}

/// Applies a lens. Pure, so the tile counts and the list can never
/// disagree — they are the same function.
List<ConfirmedBooking> applyLens(
  List<ConfirmedBooking> all,
  BookingLens lens,
  DateTime now,
) {
  int? days(ConfirmedBooking b) => b.daysToTravel(now);
  return switch (lens) {
    BookingLens.all => all,
    BookingLens.attention => [
        for (final b in all)
          if (b.tierAt(now) == AlertTier.critical ||
              b.tierAt(now) == AlertTier.high)
            b,
      ],
    BookingLens.departingToday => [
        for (final b in all)
          if (b.stage.alertsLive && days(b) == 0) b,
      ],
    BookingLens.departingTomorrow => [
        for (final b in all)
          if (b.stage.alertsLive && days(b) == 1) b,
      ],
    BookingLens.next7 => [
        for (final b in all)
          if (b.stage.alertsLive &&
              (days(b) ?? 999) >= 0 &&
              (days(b) ?? 999) <= 7)
            b,
      ],
    BookingLens.checkInsToday => [
        for (final b in all)
          if (b.stage.alertsLive)
            if (b.components.any((c) =>
                c.kind == 'hotel' &&
                c.startAt != null &&
                _sameDay(c.startAt!, now)))
              b,
      ],
    BookingLens.unconfirmed => [
        for (final b in all)
          if (b.stage.alertsLive && b.unconfirmed.isNotEmpty) b,
      ],
    BookingLens.overdueTasks => [
        for (final b in all)
          if (b.stage.alertsLive && b.overdueTasks(now).isNotEmpty) b,
      ],
    // Deliberately NOT computed from the invoice here: this list is
    // rendered before the invoices stream may have arrived, and a tile
    // that flickers from 9 to 0 and back is a tile nobody trusts. The
    // detail panel does the join.
    BookingLens.unpaid => [
        for (final b in all)
          if (b.stage.alertsLive && b.invoiceNumber.isEmpty) b,
      ],
    BookingLens.refundOwed => [
        for (final b in all) if (b.cancellation.refundOutstanding) b,
      ],
    BookingLens.ready => [
        for (final b in all)
          if (b.stage.alertsLive && b.isTravelReady) b,
      ],
  };
}

bool _sameDay(DateTime a, DateTime b) {
  final x = a.toUtc(), y = b.toUtc();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

Color tierColour(AlertTier t) => switch (t) {
      AlertTier.critical => AppColors.error,
      AlertTier.high => AppColors.gold700,
      AlertTier.watch => AppColors.ink500,
      AlertTier.none => AppColors.textTertiary,
    };

Color stageColour(BookingStage s) => switch (s) {
      BookingStage.cancelled => AppColors.error,
      BookingStage.onHold => AppColors.textTertiary,
      BookingStage.completed => AppColors.success,
      BookingStage.ready => AppColors.success,
      BookingStage.travelling => AppColors.ink500,
      _ => AppColors.gold700,
    };

class AdminBookingCrmSection extends ConsumerStatefulWidget {
  const AdminBookingCrmSection({super.key});
  @override
  ConsumerState<AdminBookingCrmSection> createState() =>
      _AdminBookingCrmSectionState();
}

class _AdminBookingCrmSectionState
    extends ConsumerState<AdminBookingCrmSection> {
  BookingLens _lens = BookingLens.attention;
  bool _calendar = false;
  String _search = '';
  String? _service;
  String? _stage;
  PaymentFilter _payment = PaymentFilter.any;
  TravelWindow _travel = TravelWindow.any;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(confirmedBookingsProvider);
    if (!async.hasValue) {
      return AsyncSection<List<ConfirmedBooking>>(
        value: async,
        what: 'the booking list',
        onRetry: () => ref.invalidate(confirmedBookingsProvider),
        builder: (_) => const SizedBox.shrink(),
      );
    }
    final me = ref.watch(staffSelfProvider).value;
    final canManage = staffCan(me, 'bookings.update');
    final mine = ref.watch(myBookingsProvider);
    final now = DateTime.now().toUtc();

    var rows = applyLens(mine, _lens, now);
    if (_service != null) {
      rows = [
        for (final b in rows)
          if (b.components.any((c) => c.kind == _service)) b,
      ];
    }
    if (_stage != null) {
      rows = [for (final b in rows) if (b.stage.id == _stage) b];
    }
    if (_travel != TravelWindow.any) {
      rows = [for (final b in rows) if (_travel.matches(b, now)) b];
    }
    if (_payment != PaymentFilter.any) {
      // The invoices are already in memory for the Accounts screens, so
      // this costs nothing beyond the join it was always doing.
      final invoices =
          ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
      rows = [
        for (final b in rows)
          if (_payment.matches(bookingMoney(b, invoices))) b,
      ];
    }
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      rows = [for (final b in rows) if (_matches(b, q)) b];
    }
    // Soonest first — the whole point is what is about to happen.
    rows.sort((a, b) {
      final x = a.travelStartAt, y = b.travelStartAt;
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    });

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionToolbar(
          title: 'Booking CRM',
          subtitle: 'Every confirmed booking, and what needs doing before '
              'the customer travels.',
          count: mine.length,
          actions: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                    value: false,
                    icon: Icon(Icons.view_list_outlined, size: 16),
                    label: Text('List')),
                ButtonSegment(
                    value: true,
                    icon: Icon(Icons.calendar_month_outlined, size: 16),
                    label: Text('Calendar')),
              ],
              selected: {_calendar},
              showSelectedIcon: false,
              onSelectionChanged: (v) =>
                  setState(() => _calendar = v.first),
            ),
            const SizedBox(width: AppSpace.sm),
            OutlinedButton.icon(
              icon: const Icon(Icons.summarize_outlined, size: 17),
              label: const Text('Reports'),
              onPressed: () => showBookingReports(context),
            ),
            const SizedBox(width: AppSpace.sm),
            if (canManage)
              FilledButton.icon(
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add booking'),
                onPressed: () async {
                  final made = await showNewBooking(context, ref);
                  if (made != null && context.mounted) {
                    await showBookingDetail(context, made.number);
                  }
                },
              )
            else
              Text('View only — changes need "bookings.update".',
                  style: AppType.bodySmall(color: AppColors.textSecondary)),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        // The calendar draws the same department-scoped list, NOT the
        // lens: a saved view that silently hid two thirds of the month
        // would be worse than no calendar at all.
        if (_calendar)
          Expanded(child: BookingCalendar(bookings: mine))
        else ...[
          _tiles(mine, now),
          const SizedBox(height: AppSpace.md),
          _filters(mine),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: rows.isEmpty
                ? EmptyState(
                    icon: Icons.event_available_outlined,
                    title: _lens == BookingLens.attention
                        ? 'Nothing needs attention'
                        : 'Nothing here',
                    message: _lens == BookingLens.attention
                        ? 'No confirmed booking has an overdue task, a '
                            'deadline inside a week, or a supplier still '
                            'to confirm. This is the state to aim for.'
                        : 'No booking matches this view.',
                  )
                : ListView.separated(
                    // One extra slot for the widen button, exactly as
                    // the leads and invoices lists do it.
                    itemCount: rows.length + 1,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpace.sm),
                    itemBuilder: (context, i) => i == rows.length
                        ? _loadOlder(mine.length)
                        : _BookingRow(booking: rows[i], now: now),
                  ),
          ),
        ],
      ]),
    );
  }

  bool _matches(ConfirmedBooking b, String q) {
    if (b.number.toLowerCase().contains(q)) return true;
    if (b.customerName.toLowerCase().contains(q)) return true;
    if (b.phone.contains(q)) return true;
    if (b.requestRef.toLowerCase().contains(q)) return true;
    if (b.invoiceNumber.toLowerCase().contains(q)) return true;
    if (b.quotationNumber.toLowerCase().contains(q)) return true;
    for (final c in b.components) {
      // A PNR, a hotel confirmation number, a visa number. The desk
      // searches by whatever the customer read down the phone.
      if (c.supplierRef.toLowerCase().contains(q)) return true;
      if (c.supplierName.toLowerCase().contains(q)) return true;
      for (final v in c.fields.values) {
        if ('$v'.toLowerCase().contains(q)) return true;
      }
    }
    return false;
  }

  /// The morning board.
  Widget _tiles(List<ConfirmedBooking> all, DateTime now) {
    int n(BookingLens l) => applyLens(all, l, now).length;
    Widget tile(BookingLens lens, IconData icon, Color colour,
            {String? caption}) =>
        StatCard(
          label: lens.label,
          value: '${n(lens)}',
          icon: icon,
          color: colour,
          caption: caption,
          onTap: () => setState(() => _lens = lens),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        // Ordered by what can still be prevented, not by recency.
        tile(BookingLens.departingToday, Icons.flight_takeoff,
            AppColors.error),
        const SizedBox(width: AppSpace.sm),
        tile(BookingLens.departingTomorrow, Icons.today_outlined,
            AppColors.error),
        const SizedBox(width: AppSpace.sm),
        tile(BookingLens.overdueTasks, Icons.warning_amber_outlined,
            AppColors.error),
        const SizedBox(width: AppSpace.sm),
        tile(BookingLens.unconfirmed, Icons.pending_outlined,
            AppColors.gold700, caption: 'no supplier reference yet'),
        const SizedBox(width: AppSpace.sm),
        tile(BookingLens.checkInsToday, Icons.hotel_outlined,
            AppColors.gold700),
        const SizedBox(width: AppSpace.sm),
        tile(BookingLens.next7, Icons.date_range_outlined,
            AppColors.ink500),
        const SizedBox(width: AppSpace.sm),
        tile(BookingLens.unpaid, Icons.payments_outlined,
            AppColors.gold700, caption: 'no invoice raised'),
        const SizedBox(width: AppSpace.sm),
        tile(BookingLens.refundOwed, Icons.undo_outlined,
            AppColors.error, caption: 'cancelled, not repaid'),
        const SizedBox(width: AppSpace.sm),
        tile(BookingLens.ready, Icons.check_circle_outline,
            AppColors.success),
      ]),
    );
  }

  /// The window is bounded for the same reason every other list here
  /// is: an unbounded stream on a collection that only grows is a read
  /// bill that only grows, and this project has taken the API down once
  /// by exhausting the daily quota. So the operator widens it by
  /// asking — and the button has to EXIST, or the reports panel's
  /// promise that "Load more widens it" is a lie the screen tells.
  Widget _loadOlder(int loaded) {
    final window = ref.watch(bookingWindowProvider);
    if (loaded < window) return const SizedBox.shrink();
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
        child: OutlinedButton.icon(
          onPressed: () =>
              ref.read(bookingWindowProvider.notifier).widen(),
          icon: const Icon(Icons.history, size: 16),
          label: Text('Load older (showing the newest $window)'),
        ),
      ),
    );
  }

  Widget _filters(List<ConfirmedBooking> all) {
    final services = {
      for (final b in all)
        for (final c in b.components) c.kind,
    }.toList()
      ..sort();
    return Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
      FilterDropdown<BookingLens>(
        label: 'View',
        value: _lens,
        items: BookingLens.values,
        display: (l) => l.label,
        onChanged: (v) => setState(() => _lens = v),
      ),
      const InfoHint(
          'This list shows your department\'s bookings and any assigned '
          'to you. "Needs attention" is everything with an overdue task, '
          'a supplier who has not confirmed, a confirmation with no '
          'reference, a deadline about to pass or a refund still owed — '
          'the rest of the views narrow it further.'),
      if (services.isNotEmpty)
        FilterDropdown<String?>(
          label: 'Service',
          value: _service,
          items: [null, ...services],
          display: (s) => s == null ? 'All' : bookingSpecFor(s).label,
          onChanged: (v) => setState(() => _service = v),
        ),
      FilterDropdown<String?>(
        label: 'Status',
        value: _stage,
        items: [null, ...BookingStage.values.map((s) => s.id)],
        display: (s) =>
            s == null ? 'All' : BookingStage.byId(s).label,
        onChanged: (v) => setState(() => _stage = v),
      ),
      FilterDropdown<PaymentFilter>(
        label: 'Payment',
        value: _payment,
        items: PaymentFilter.values,
        display: (p) => p.label,
        onChanged: (v) => setState(() => _payment = v),
      ),
      FilterDropdown<TravelWindow>(
        label: 'Travel',
        value: _travel,
        items: TravelWindow.values,
        display: (t) => t.label,
        onChanged: (v) => setState(() => _travel = v),
      ),
      SizedBox(
        width: 280,
        child: ToolbarSearch(
          hint: 'Booking, customer, PNR, invoice…',
          onChanged: (v) => setState(() => _search = v.trim()),
        ),
      ),
    ]);
  }


}

/// One row: who, when, what is wrong, and how far along.
class _BookingRow extends ConsumerWidget {
  const _BookingRow({required this.booking, required this.now});
  final ConfirmedBooking booking;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = booking;
    final tier = b.tierAt(now);
    final days = b.daysToTravel(now);
    final money = ref.watch(bookingMoneyProvider(b));
    return AdminPanel(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 6),
        leading: Container(
          width: 44,
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: tierColour(tier).withValues(alpha: .10),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: tierColour(tier).withValues(alpha: .5)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              days == null ? '—' : (days < 0 ? 'gone' : '$days'),
              style: AppType.h3(color: tierColour(tier))
                  .copyWith(fontSize: 16),
            ),
            Text(days == null ? 'no date' : 'days',
                style: AppType.bodySmall(color: AppColors.textTertiary)
                    .copyWith(fontSize: 9)),
          ]),
        ),
        title: Row(children: [
          Flexible(
              child: Text(b.customerName.isEmpty ? b.number : b.customerName,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 15))),
          const SizedBox(width: 8),
          StatusPill(b.stage.label, stageColour(b.stage)),
          if (b.isTravelReady) ...[
            const SizedBox(width: 6),
            const StatusPill('READY', AppColors.success),
          ],
          for (final c in b.components.take(3)) ...[
            const SizedBox(width: 6),
            StatusPill(bookingSpecFor(c.kind).label, AppColors.textTertiary),
          ],
        ]),
        subtitle: Text(
          [
            b.number,
            if (b.phone.isNotEmpty) b.phone,
            if (b.assignedTo.isNotEmpty) '› ${b.assignedTo}',
            if (money.hasInvoice && money.outstandingPkr > 0)
              'outstanding PKR ${money.outstandingPkr}',
            if (!money.hasInvoice) 'no invoice',
            ..._problems(b),
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall().copyWith(fontSize: 11.5),
        ),
        // What it sold for, and how far along it is. The selling
        // figure is never hidden from anybody — it is the one number
        // the desk is accountable for. What it COST is behind
        // `accounts.costing`, on the booking itself.
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                'PKR ${money.hasInvoice ? money.invoicedPkr : money.sellPkr}',
                style: AppType.h3(color: AppColors.ink800)
                    .copyWith(fontSize: 13)),
            Text('${(b.completion * 100).round()}% done',
                style: AppType.bodySmall(color: AppColors.textTertiary)
                    .copyWith(fontSize: 10)),
          ],
        ),
        onTap: () => showBookingDetail(context, b.number),
      ),
    );
  }

  /// What is actually wrong, in words, not a colour.
  ///
  /// A row that is red and says nothing makes the operator open it to
  /// find out. The point of the list is to answer without opening.
  List<String> _problems(ConfirmedBooking b) {
    final out = <String>[];
    final overdue = b.overdueTasks(now);
    if (overdue.isNotEmpty) {
      out.add('${overdue.length} overdue: ${overdue.first.title}');
    }
    if (b.unconfirmed.isNotEmpty) {
      out.add('${b.unconfirmed.length} awaiting supplier');
    }
    if (b.unprovenConfirmations.isNotEmpty) {
      out.add('confirmed with no reference');
    }
    if (b.cancellation.refundOutstanding) {
      out.add('refund PKR ${b.cancellation.refundDuePkr} owed');
    }
    for (final d in b.allDeadlines()) {
      if (d.tierAt(now) == AlertTier.critical) {
        out.add('${d.kind.label} ${d.isPast(now) ? "PASSED" : "due"}');
        break;
      }
    }
    return out;
  }
}
