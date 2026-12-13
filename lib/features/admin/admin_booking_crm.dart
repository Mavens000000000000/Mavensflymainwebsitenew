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

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import 'booking_calendar_view.dart';
import 'booking_departures.dart';
import 'booking_detail.dart';
import 'booking_providers.dart';
import 'booking_quick_add.dart';
import 'booking_reports_panel.dart';
import 'traveller_lists.dart';
import 'widgets/admin_ui.dart';
import 'widgets/app_table.dart';
import 'widgets/console_components.dart';
import 'quotation/quotation_detail.dart';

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
        // invoicedPkr > 0: a zero-total invoice has outstanding 0 with
        // nothing ever paid — that is not "paid in full".
        return m.hasInvoice && m.invoicedPkr > 0 && m.outstandingPkr <= 0;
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
    if (this == TravelWindow.any) return true;
    if (this == TravelWindow.undated) return b.travelStartAt == null;
    // Local calendar days via daysToTravel, the same measure the lenses
    // and the "In" column use. The old fractional-hours version disagreed
    // with them at every boundary: a departure 7 days 12 hours away
    // was in "Next 7 days" on the lens but out of it here, and one
    // that left yesterday morning was in neither "Next 7 days" nor
    // "Already travelled".
    final days = b.daysToTravel(now);
    if (days == null) return false;
    switch (this) {
      case TravelWindow.week:
        return days >= 0 && days <= 7;
      case TravelWindow.month:
        return days >= 0 && days <= 30;
      case TravelWindow.quarter:
        return days >= 0 && days <= 90;
      case TravelWindow.past:
        return days < 0;
      case TravelWindow.any:
      case TravelWindow.undated:
        return true;
    }
  }
}

/// Applies a lens. Pure, so the tile counts and the list can never
/// disagree — they are the same function.
///
/// [invoices] is only read by the unpaid lens, and only to ADD
/// bookings whose live invoice still has a balance. With the default
/// empty list (invoices not loaded yet) that lens falls back to the
/// invoice-number test, so the count never flickers to zero while the
/// invoices stream is still on its way.
List<ConfirmedBooking> applyLens(
  List<ConfirmedBooking> all,
  BookingLens lens,
  DateTime now, {
  List<InvoiceDoc> invoices = const [],
}) {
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
    // "Payment outstanding" means money is still owed: no invoice
    // raised yet, a cancelled invoice (no live document stands), or a
    // live invoice with a balance. The old test stopped at the first
    // case, so a part-paid booking — the exact one this lens exists
    // to chase — never appeared on it. The invoice-number test still
    // leads, so before the invoices stream arrives the count is the
    // old stable one and only grows to the true figure.
    BookingLens.unpaid => [
        for (final b in all)
          if (b.stage.alertsLive && _paymentOutstanding(b, invoices)) b,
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

/// Money still owed on [b]: no invoice raised, its invoice cancelled,
/// or its live invoice carries a balance. See the unpaid lens.
bool _paymentOutstanding(ConfirmedBooking b, List<InvoiceDoc> invoices) {
  if (b.invoiceNumber.isEmpty) return true;
  final m = bookingMoney(b, invoices);
  if (m.invoiceStatus == 'cancelled') return true;
  return m.hasInvoice && m.outstandingPkr > 0;
}

/// When a booking travels, in words, for the peek beside the list.
/// The bare count used to print "1 days", "0 days" and "-3 days".
String travelsLabel(int? days) {
  if (days == null) return '—';
  if (days == 0) return 'today';
  if (days == 1) return 'tomorrow';
  if (days == -1) return 'yesterday';
  return days < 0 ? '${-days} days ago' : 'in $days days';
}

/// The same day on THIS computer's calendar, the measure daysToTravel
/// uses. Compared in UTC, a check-in picked as a date (stored as
/// Lahore's midnight, 19:00 the evening before in UTC) counted under
/// "Check-ins today" a day early.
bool _sameDay(DateTime a, DateTime b) {
  final x = a.toLocal(), y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

Color tierColour(AlertTier t) => switch (t) {
      AlertTier.critical => cc.error,
      AlertTier.high => cc.gold700,
      AlertTier.watch => cc.ink500,
      AlertTier.none => cc.textTertiary,
    };

Color stageColour(BookingStage s) => switch (s) {
      BookingStage.cancelled => cc.error,
      BookingStage.onHold => cc.textTertiary,
      BookingStage.completed => cc.success,
      BookingStage.ready => cc.success,
      BookingStage.travelling => cc.ink500,
      _ => cc.gold700,
    };

/// The stage as the redesign spec's chip (dot + label, spec pairs).
/// Colours stay in the families [stageColour] already used — ice for
/// in-flight stages, green for done, grey for parked, red for
/// cancelled — so the board reads exactly as before, in the shared
/// grammar.
Widget stageChip(BookingStage s) => switch (s) {
      BookingStage.cancelled => StatusChip.cancelled(s.label),
      BookingStage.completed ||
      BookingStage.ready =>
        StatusChip.confirmed(s.label),
      BookingStage.onHold => StatusChip.draft(s.label),
      _ => StatusChip.sent(s.label),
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

  /// Until a tile is chosen: the screen opens on "Needs attention",
  /// and on "All bookings" when nothing needs it — an empty first
  /// screen reads as "no bookings".
  bool _lensChosen = false;
  bool _calendar = false;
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
    // Hoisted above the lens: the unpaid lens reads it too, and this
    // is the same single in-memory list the Accounts screens already
    // hold — no per-row read.
    final invoices =
        ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final staff =
        ref.watch(staffListProvider).value ?? const <StaffMember>[];

    if (!_lensChosen &&
        mine.isNotEmpty &&
        applyLens(mine, BookingLens.attention, now, invoices: invoices)
            .isEmpty) {
      _lens = BookingLens.all;
    } else if (!_lensChosen) {
      _lens = BookingLens.attention;
    }
    var rows = applyLens(mine, _lens, now, invoices: invoices);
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
      rows = [
        for (final b in rows)
          if (_payment.matches(bookingMoney(b, invoices))) b,
      ];
    }
    // Search is the table's now. The deep haystack `_matches` used to
    // walk — PNRs, supplier references, every service field value —
    // rides along as a hidden searchable column, so the table's one
    // search box finds everything the old box found and nothing had to
    // learn a second search.
    //
    // Soonest first — the whole point is what is about to happen. This
    // is the table's INITIAL order; the operator can sort by any
    // column from the header and the table remembers which.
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
            // On a phone it is the icon alone, like Travellers by account.
            if (!canOpenQuotationWork(ref.watch(staffSelfProvider).value))
              ...const <Widget>[]
            else if (MediaQuery.sizeOf(context).width >= 640) ...[
              OutlinedButton.icon(
                key: const ValueKey('crm-quotation-work'),
                onPressed: () => showQuotationWork(context),
                icon: const Icon(Icons.account_tree_outlined, size: 16),
                label: Text(canEnterVendorCost(
                        ref.watch(staffSelfProvider).value)
                    ? 'Quotations and vendor costs'
                    : 'Confirmed quotations'),
              ),
              const SizedBox(width: AppSpace.sm),
            ] else ...[
              IconButton.outlined(
                key: const ValueKey('crm-quotation-work'),
                tooltip: canEnterVendorCost(ref.watch(staffSelfProvider).value)
                    ? 'Quotations and vendor costs'
                    : 'Confirmed quotations',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.account_tree_outlined, size: 17),
                onPressed: () => showQuotationWork(context),
              ),
              const SizedBox(width: AppSpace.sm),
            ],
            SegmentedFilter(
              options: const [
                SegmentedOption('List'),
                SegmentedOption('Calendar'),
              ],
              selectedIndex: _calendar ? 1 : 0,
              onChanged: (i) => setState(() => _calendar = i == 1),
            ),
            const SizedBox(width: AppSpace.sm),
            // One list per account (Cash sale, customer, travel agent),
            // uploaded once and ticked into any booking.
            // On a phone it is the icon alone, so the toolbar is no
            // taller than it was.
            if (MediaQuery.sizeOf(context).width < 640)
              IconButton.outlined(
                key: const ValueKey('crm-traveller-lists'),
                tooltip: 'Travellers by account',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.groups_outlined, size: 17),
                onPressed: () =>
                    showTravellerLists(context, canManage: canManage),
              )
            else
              OutlinedButton.icon(
                key: const ValueKey('crm-traveller-lists'),
                icon: const Icon(Icons.groups_outlined, size: 17),
                label: const Text('Travellers by account'),
                onPressed: () =>
                    showTravellerLists(context, canManage: canManage),
              ),
            const SizedBox(width: AppSpace.sm),
            // Every service that travels soon and what it still needs,
            // from the same department-scoped list as the calendar.
            OutlinedButton.icon(
              key: const ValueKey('crm-departures'),
              icon: const Icon(Icons.flight_takeoff_outlined, size: 17),
              label: const Text('Departures'),
              onPressed: () => showBookingDepartures(context),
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
                  style: AppType.bodySmall(color: cc.textSecondary)),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        // The calendar draws the same department-scoped list, NOT the
        // lens: a saved view that silently hid two thirds of the month
        // would be worse than no calendar at all.
        if (_calendar)
          Expanded(
              child: BookingCalendar(
            bookings: mine,
            // Same quick-add flow as the toolbar's Add booking —
            // the calendar's day-empty CTA is a second door into
            // it, never a second create path. View-only users
            // get no callback, so no CTA renders.
            onAddBooking: canManage
                ? () async {
                    final made =
                        await showNewBooking(context, ref);
                    if (made != null && context.mounted) {
                      await showBookingDetail(
                          context, made.number);
                    }
                  }
                : null,
          ))
        else ...[
          // Layout restructure (§2.7): the 9-tile horizontal
          // conveyor becomes one compact lens bar with counts; the
          // Service/Status/Payment/Travel selects move into the
          // table's own toolbar; no outer page scroll, so the
          // sticky header actually sticks.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _lensBar(mine, now, invoices)),
              const SizedBox(width: AppSpace.sm),
              const InfoHint(
                  'This list shows your department\'s bookings and any '
                  'assigned to you. "Needs attention" is everything with '
                  'an overdue task, a supplier who has not confirmed, a '
                  'confirmation with no reference, a deadline about to '
                  'pass or a refund still owed — the rest of the views '
                  'narrow it further.'),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          Expanded(
            child: AppTable<ConfirmedBooking>(
              stateKey: 'booking-crm',
              stickyHeader: true,
              rows: rows,
              rowId: (b) => b.number,
              columns: bookingCrmColumns(now, invoices, staff: staff),
              searchHint: 'Booking, customer, PNR, invoice…',
              exportName: 'mavensfly-bookings',
              toolbarExtras: _toolbarExtras(mine),
              onOpen: (b) => showBookingDetail(context, b.number),
              quickView: (context, b) =>
                  bookingCrmPeek(b, now, invoices, staff: staff),
              emptyTitle: _lens == BookingLens.attention
                  ? 'Nothing needs attention'
                  : 'Nothing here',
              emptyHint: _lens == BookingLens.attention
                  ? 'No confirmed booking has an overdue task, a '
                      'deadline inside a week, or a supplier still '
                      'to confirm. This is the state to aim for.'
                  : 'No booking matches this view.',
            ),
          ),
          _loadOlder(mine.length),
        ],
      ]),
    );
  }


  /// The morning board as one compact lens bar (layout restructure
  /// §2.7): SegmentedFilter-style pills with the same [applyLens]
  /// counts the nine StatCards read, in the same prevent-first
  /// order. Red is reserved for the two lenses that cannot wait —
  /// Departing today and Overdue tasks — so "attention" keeps a
  /// gradient instead of four red tiles shouting at once.
  Widget _lensBar(List<ConfirmedBooking> all, DateTime now,
      List<InvoiceDoc> invoices) {
    int n(BookingLens l) =>
        applyLens(all, l, now, invoices: invoices).length;
    const order = [
      BookingLens.attention,
      BookingLens.departingToday,
      BookingLens.departingTomorrow,
      BookingLens.overdueTasks,
      BookingLens.unconfirmed,
      BookingLens.checkInsToday,
      BookingLens.next7,
      BookingLens.unpaid,
      BookingLens.refundOwed,
      BookingLens.ready,
      BookingLens.all,
    ];
    Widget pill(BookingLens lens) {
      final count = n(lens);
      final selected = lens == _lens;
      final urgent = (lens == BookingLens.departingToday ||
              lens == BookingLens.overdueTasks) &&
          count > 0;
      final labelStyle = AppType.bodySmall(
        color: selected ? cc.textPrimary : cc.textSecondary,
      ).copyWith(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
      );
      return Semantics(
        button: true,
        selected: selected,
        label: lens.label,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: InkWell(
            onTap: selected
                ? null
                : () => setState(() {
                      _lens = lens;
                      _lensChosen = true;
                    }),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: AnimatedContainer(
              duration: AppMotion.uiFast,
              curve: Curves.easeOut,
              constraints: const BoxConstraints(minHeight: 40),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? cc.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                boxShadow: selected ? AppShadows.e1 : const <BoxShadow>[],
              ),
              child: Center(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (urgent) ...[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cc.error,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: lens.label, style: labelStyle),
                      TextSpan(
                        text: '  $count',
                        style: labelStyle.copyWith(
                            color: urgent ? cc.error : cc.textTertiary,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ]),
                      ),
                    ]),
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (final lens in order) pill(lens)],
        ),
      ),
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




  /// The table-toolbar selects (layout restructure §2.7). The old
  /// View dropdown is gone — the lens bar above the table sets the
  /// same [_lens] with counts; the InfoHint sits beside it.
  List<Widget> _toolbarExtras(List<ConfirmedBooking> all) {
    final services = {
      for (final b in all)
        for (final c in b.components) c.kind,
    }.toList()
      ..sort();
    return [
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
    ];
  }


}

/// The Booking CRM's columns.
///
/// Top-level, not a method on the State, so the properties that matter
/// can be asserted without pumping a screen — above all that a PNR
/// still finds its booking.
///
/// Order is the reading order of the row this replaced: when it
/// travels, who it is, where it is up to, what it sold for.
List<AppColumn<ConfirmedBooking>> bookingCrmColumns(
    DateTime now, List<InvoiceDoc> invoices,
    {List<StaffMember> staff = const []}) {
  String days(ConfirmedBooking b) {
    final d = b.daysToTravel(now);
    return d == null ? '—' : (d < 0 ? 'gone' : '$d');
  }

  return [
    AppColumn(
      id: 'days',
      label: 'In',
      width: 62,
      text: days,
      // Sorts by the NUMBER of days, not by the string — "gone",
      // "—" and "9" do not order themselves. No date sorts last,
      // because a booking with no travel date is not imminent.
      sortKey: (b) => b.daysToTravel(now) ?? 1 << 30,
      cell: (context, b) {
        final tier = b.tierAt(now);
        return Text(days(b),
            style: AppType.bodyDense(color: tierColour(tier))
                .copyWith(fontWeight: FontWeight.w700));
      },
    ),
    AppColumn(
      id: 'travel',
      label: 'Travel date',
      width: 104,
      // The actual departure day (2026-12-06 sweep: this board had
      // only a days-count, no date — staff could not read WHEN a
      // booking travels without opening it).
      text: (b) => dayOf(b.travelStartAt),
      sortKey: (b) => b.travelStartAt ?? DateTime(9999),
    ),
    AppColumn(
      id: 'booked',
      label: 'Booked',
      width: 104,
      hiddenByDefault: true,
      text: (b) => dayOf(b.createdAt),
      sortKey: (b) => b.createdAt ?? DateTime(9999),
    ),
    AppColumn(
      id: 'customer',
      label: 'Customer',
      flex: 3,
      text: (b) => b.customerName.isEmpty ? b.number : b.customerName,
    ),
    AppColumn(
      id: 'number',
      label: 'Booking',
      flex: 2,
      text: (b) => b.number,
    ),
    AppColumn(
      id: 'stage',
      label: 'Status',
      // 228, not 132: the cell is a row of two pills. The widest pair,
      // TRAVEL COMPLETED beside READY, is 211.9 px at the pills' 10 px
      // type, and the cell keeps 8 px clear on each side, so 228 leaves
      // exactly the 212 it needs. In 132 the pair painted over the
      // Services column. At a larger browser text size the stage pill
      // gives way (its label ends in an ellipsis) and READY stays whole.
      width: 228,
      text: (b) => b.stage.label,
      cell: (context, b) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: stageChip(b.stage)),
        if (b.isTravelReady) ...[
          const SizedBox(width: 4),
          const StatusChip.confirmed('READY'),
        ],
      ]),
    ),
    AppColumn(
      id: 'services',
      label: 'Services',
      flex: 2,
      text: (b) => [
        for (final c in b.components) bookingSpecFor(c.kind).label,
      ].join(', '),
    ),
    AppColumn(
      id: 'problems',
      label: 'Needs doing',
      flex: 3,
      // The point of a list is to answer without opening the record.
      // A row that is merely coloured makes the operator open it to
      // find out what is wrong.
      text: (b) => bookingProblems(b, now).join(' · '),
      cell: (context, b) {
        final p = bookingProblems(b, now);
        if (p.isEmpty) {
          return Text('—',
              style: AppType.bodyDense(color: cc.textTertiary));
        }
        return Text(p.join(' · '),
            overflow: TextOverflow.ellipsis,
            style: AppType.bodyDense(color: cc.error));
      },
    ),
    AppColumn(
      id: 'assigned',
      label: 'Assigned',
      flex: 2,
      // assignedTo stores an email (that is what department scoping
      // matches on). The board shows the person's name; the email
      // stays searchable through the haystack below.
      text: (b) => assigneeLabel(b, staff),
    ),
    AppColumn(
      id: 'phone',
      label: 'Phone',
      flex: 2,
      hiddenByDefault: true,
      text: (b) => b.phone,
    ),
    AppColumn(
      id: 'selling',
      label: 'Selling (PKR)',
      width: 116,
      numeric: true,
      // The selling figure is never hidden from anybody — it is the
      // one number the desk is accountable for. What it COST stays
      // behind `accounts.costing`, on the booking itself.
      // `text` stays raw for search/sort/export; the cell carries
      // the console money shape (rs + tabular, no wrap).
      text: (b) {
        final m = bookingMoney(b, invoices);
        return '${m.hasInvoice ? m.invoicedPkr : m.sellPkr}';
      },
      cell: (ctx, b) {
        final m = bookingMoney(b, invoices);
        return Text(
          rs(m.hasInvoice ? m.invoicedPkr : m.sellPkr),
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: AppType.body(color: cc.textPrimary).copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
      },
      sortKey: (b) {
        final m = bookingMoney(b, invoices);
        return m.hasInvoice ? m.invoicedPkr : m.sellPkr;
      },
    ),
    AppColumn(
      id: 'outstanding',
      label: 'Outstanding',
      width: 116,
      numeric: true,
      // Money still owed is essential on a bookings board — visible
      // by default (2026-12-06 sweep; was hidden).
      text: (b) {
        final m = bookingMoney(b, invoices);
        return m.hasInvoice ? '${m.outstandingPkr}' : 'no invoice';
      },
      cell: (ctx, b) {
        final m = bookingMoney(b, invoices);
        return Text(
          m.hasInvoice ? rs(m.outstandingPkr) : 'no invoice',
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: AppType.body(
                  color: m.hasInvoice && m.outstandingPkr > 0
                      ? cc.error
                      : cc.textPrimary)
              .copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
      },
      // No-invoice rows sort below every real balance: their
      // outstandingPkr falls back to the component sell total, which
      // is an estimate, not money owed on a document.
      sortKey: (b) {
        final m = bookingMoney(b, invoices);
        return m.hasInvoice ? m.outstandingPkr : -1;
      },
    ),
    AppColumn(
      id: 'done',
      label: 'Done',
      width: 70,
      numeric: true,
      text: (b) => '${(b.completion * 100).round()}%',
      sortKey: (b) => b.completion,
    ),
    // ── NOT A COLUMN, A SEARCH INDEX ─────────────────────────────────
    //
    // The old list had its own `_matches`, which walked every
    // component for a PNR, a hotel confirmation number, a visa
    // number, a supplier name — whatever the customer reads down the
    // phone. Column-text search would have quietly lost all of it,
    // and nobody would notice until a desk could not find a booking
    // by its PNR.
    //
    // So the haystack rides along as a hidden column. It is never
    // shown and never exported (it is not in the visible set), and
    // the table's one search box finds everything the old one did.
    AppColumn(
      id: '_deep',
      label: 'Reference (search)',
      hiddenByDefault: true,
      text: (b) => [
        b.requestRef,
        b.invoiceNumber,
        b.quotationNumber,
        // The Assigned column now shows a name; the stored email must
        // still find the booking.
        b.assignedTo,
        for (final c in b.components) ...[
          c.supplierRef,
          c.supplierName,
          for (final v in c.fields.values) '$v',
        ],
      ].where((v) => v.isNotEmpty).join(' '),
    ),
  ];
}

/// What is actually wrong with a booking, in words, not a colour.
List<String> bookingProblems(ConfirmedBooking b, DateTime now) {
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
    out.add('refund ${rs(b.cancellation.refundDuePkr)} owed');
  }
  for (final d in b.allDeadlines()) {
    if (d.tierAt(now) == AlertTier.critical) {
      out.add('${d.kind.label} ${d.isPast(now) ? "PASSED" : "due"}');
      break;
    }
  }
  return out;
}

/// The assignee as a person reads it: staff name when the email
/// resolves, the raw value when it does not (a departed staffer's
/// bookings must not go blank), '—' when nobody is assigned.
String assigneeLabel(ConfirmedBooking b, List<StaffMember> staff) {
  if (b.assignedTo.isEmpty) return '—';
  for (final s in staff) {
    if (s.email == b.assignedTo && s.name.isNotEmpty) return s.name;
  }
  return b.assignedTo;
}

/// The peek: enough to decide whether to open it.
Widget bookingCrmPeek(ConfirmedBooking b, DateTime now,
    List<InvoiceDoc> invoices,
    {List<StaffMember> staff = const []}) {
  final m = bookingMoney(b, invoices);
  final problems = bookingProblems(b, now);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(b.customerName.isEmpty ? b.number : b.customerName,
          style: AppType.h3().copyWith(fontSize: 15)),
      const SizedBox(height: 2),
      Text(b.number, style: AppType.labelSmall()),
      const SizedBox(height: AppSpace.sm),
      Wrap(spacing: 4, runSpacing: 4, children: [
        stageChip(b.stage),
        if (b.isTravelReady)
          const StatusChip.confirmed('READY'),
        for (final c in b.components)
          StatusPill(bookingSpecFor(c.kind).label,
              cc.textTertiary),
      ]),
      const SizedBox(height: AppSpace.sm),
      DetailRow('Phone', b.phone.isEmpty ? '—' : b.phone),
      DetailRow('Assigned', assigneeLabel(b, staff)),
      DetailRow('Travels', travelsLabel(b.daysToTravel(now))),
      DetailRow('Selling',
          rs(m.hasInvoice ? m.invoicedPkr : m.sellPkr)),
      DetailRow('Outstanding',
          m.hasInvoice ? rs(m.outstandingPkr) : 'no invoice raised'),
      DetailRow('Progress', '${(b.completion * 100).round()}% done'),
      if (problems.isNotEmpty) ...[
        const SizedBox(height: AppSpace.sm),
        Text('Needs doing',
            style: AppType.labelSmall()
                .copyWith(fontWeight: FontWeight.w700)),
        for (final p in problems)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('• $p',
                style: AppType.bodyDense(color: cc.error)),
          ),
      ],
    ],
  );
}
