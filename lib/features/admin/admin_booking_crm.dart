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

import 'widgets/admin_responsive.dart';
import 'ops/ops_desk_status.dart';
import 'traveller_register.dart';
import '../../data/quotation_link.dart' show costLinesWaitingProvider;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'booking_repo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/booking_costs.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import 'booking_calendar_view.dart';
import 'booking_departures.dart';
import 'booking_detail.dart';
import 'booking_cost_providers.dart';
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
  unconfirmed('unconfirmed', 'Awaiting supplier confirmation'),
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
        return m.hasInvoice && m.receivedPkr > 0 && m.outstandingPkr > 0;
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
        // Every live booking with something to say, in red or not: the
        // words above this list promise the missing confirmations too.
        if (b.stage.alertsLive &&
            (b.tierAt(now) == AlertTier.critical ||
                b.tierAt(now) == AlertTier.high ||
                bookingProblems(b, now).isNotEmpty))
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
          if (b.components.any(
            (c) =>
                c.kind == 'hotel' &&
                c.status != ComponentStatus.cancelled &&
                c.startAt != null &&
                _sameDay(c.startAt!, now),
          ))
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
      for (final b in all)
        if (b.cancellation.refundOutstanding) b,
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
  BookingStage.completed || BookingStage.ready => StatusChip.confirmed(s.label),
  BookingStage.onHold => StatusChip.draft(s.label),
  _ => StatusChip.sent(s.label),
};


/// Owner, 25 Dec 2026: Booking CRM opens service-wise — a card for
/// every service, and a card click opens only that service's bookings
/// in the same CRM below. "All bookings" is the way back to everything.
/// A booking with several services appears under each of its cards;
/// the entered line names the real service (componentServiceKind), so
/// a mixed booking is never filed under its department stamp.
class BookingServiceCardDef {
  const BookingServiceCardDef(this.id, this.label, this.icon, this.kinds);
  final String id;
  final String label;
  final IconData icon;

  /// Component kinds this card gathers; empty means every booking.
  final Set<String> kinds;
}

const kBookingServiceCards = <BookingServiceCardDef>[
  BookingServiceCardDef('all', 'All bookings', Icons.dashboard_outlined, {}),
  BookingServiceCardDef('hotel', 'Hotels', Icons.hotel_outlined, {'hotel'}),
  BookingServiceCardDef('visa', 'Visas', Icons.badge_outlined, {'visa'}),
  BookingServiceCardDef(
      'flight', 'Air tickets', Icons.flight_outlined, {'flight', 'groupTicket'}),
  BookingServiceCardDef(
      'transport', 'Transport', Icons.directions_bus_outlined, {'transport'}),
  BookingServiceCardDef(
      'package', 'Packages', Icons.luggage_outlined, {'umrah', 'hajj'}),
  BookingServiceCardDef('tour', 'Tours', Icons.map_outlined, {'tour'}),
  BookingServiceCardDef(
      'other', 'Other services', Icons.category_outlined, {'other'}),
];

bool bookingMatchesServiceCard(ConfirmedBooking b, String? cardId) {
  if (cardId == null || cardId == 'all') return true;
  final card = kBookingServiceCards.firstWhere((c) => c.id == cardId,
      orElse: () => kBookingServiceCards.last);
  return b.components
      .any((c) => card.kinds.contains(componentServiceKind(c)));
}

int bookingServiceCardCount(List<ConfirmedBooking> all, String cardId) =>
    all.where((b) => bookingMatchesServiceCard(b, cardId)).length;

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
  String? _serviceCard;
  String? _client;
  String? _assigned;
  String? _stage;
  PaymentFilter _payment = PaymentFilter.any;
  TravelWindow _travel = TravelWindow.any;
  String? _agent;
  String? _vendor;
  String? _invoice;
  String? _createdBy;
  String? _currency;
  DateTimeRange? _booked;
  int _pageSize = 50;

  /// Rebuilds the phone filter sheet while it is open.
  StateSetter? _sheet;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _sheet?.call(() {});
  }

  /// On a phone the filters open in a sheet from the views bar, so the
  /// table keeps its height for the rows.
  Future<void> _openFilters(
    List<ConfirmedBooking> all,
    List<InvoiceDoc> invoices,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) {
          _sheet = setSheet;
          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpace.md,
                0,
                AppSpace.md,
                AppSpace.md + MediaQuery.viewInsetsOf(sheet).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: _toolbarExtras(all, invoices),
                  ),
                  const SizedBox(height: AppSpace.md),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      key: const ValueKey('crm-filter-done'),
                      onPressed: () => Navigator.pop(sheet),
                      child: const Text('Show bookings'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    _sheet = null;
  }

  bool get _filtered =>
      _serviceCard != null ||
      _service != null ||
      _client != null ||
      _assigned != null ||
      _stage != null ||
      _agent != null ||
      _vendor != null ||
      _invoice != null ||
      _createdBy != null ||
      _currency != null ||
      _booked != null ||
      _payment != PaymentFilter.any ||
      _travel != TravelWindow.any;

  void _clearFilters() => setState(() {
    _service = _serviceCard = _client = _assigned = _stage = null;
    _agent = _vendor = _invoice = _createdBy = _currency = null;
    _booked = null;
    _payment = PaymentFilter.any;
    _travel = TravelWindow.any;
  });

  static String _currencyOf(ConfirmedBooking b) {
    for (final c in b.components) {
      final v = '${c.fields['sellCurrency'] ?? ''}';
      if (v.isNotEmpty) return v;
    }
    return 'PKR';
  }

  /// The screen's filters, one definition: the board and the
  /// export/print loader both run this, so the file carries exactly
  /// the service/tab/filter set the operator chose — all of it, not
  /// the page on screen (owner, 26 Dec).
  List<ConfirmedBooking> _applyFilters(
      List<ConfirmedBooking> mine, DateTime now, List<InvoiceDoc> invoices) {
    var rows = applyLens(mine, _lens, now, invoices: invoices);
    if (_serviceCard != null) {
      rows = [
        for (final b in rows)
          if (bookingMatchesServiceCard(b, _serviceCard)) b,
      ];
    } else if (_service != null) {
      rows = [
        for (final b in rows)
          if (b.components.any((c) => c.kind == _service)) b,
      ];
    }
    if (_stage != null) {
      rows = [
        for (final b in rows)
          if (b.stage.id == _stage) b,
      ];
    }
    if (_client != null) {
      rows = [
        for (final b in rows)
          if (b.isB2b == (_client == 'b2b')) b,
      ];
    }
    if (_assigned != null) {
      rows = [
        for (final b in rows)
          if (b.assignedTo == _assigned) b,
      ];
    }
    if (_travel != TravelWindow.any) {
      rows = [
        for (final b in rows)
          if (_travel.matches(b, now)) b,
      ];
    }
    if (_agent != null) {
      rows = [
        for (final b in rows)
          if (b.isB2b && b.customerName == _agent) b,
      ];
    }
    if (_vendor != null) {
      rows = [
        for (final b in rows)
          if (b.components.any((c) => c.supplierName == _vendor)) b,
      ];
    }
    if (_createdBy != null) {
      rows = [
        for (final b in rows)
          if (b.createdBy == _createdBy) b,
      ];
    }
    if (_currency != null) {
      rows = [
        for (final b in rows)
          if (_currencyOf(b) == _currency) b,
      ];
    }
    if (_invoice != null) {
      rows = [
        for (final b in rows)
          if ((bookingMoney(b, invoices).hasInvoice
                  ? bookingMoney(b, invoices).invoiceStatus
                  : 'none') ==
              _invoice)
            b,
      ];
    }
    if (_booked != null) {
      final from = _booked!.start;
      final to = _booked!.end.add(const Duration(days: 1));
      rows = [
        for (final b in rows)
          if (b.entryAt != null &&
              !b.entryAt!.toLocal().isBefore(from) &&
              b.entryAt!.toLocal().isBefore(to))
            b,
      ];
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
    return rows;
  }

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
    // Deleting is the CEO's and the Admin (Manager)'s alone.
    final canDelete =
        me != null &&
        (me.department == Department.superAdmin ||
            me.role == StaffRole.systemAdmin.id);
    final mine = ref.watch(myBookingsProvider);
    final now = DateTime.now().toUtc();
    // Hoisted above the lens: the unpaid lens reads it too, and this
    // is the same single in-memory list the Accounts screens already
    // hold — no per-row read.
    final invoices = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final staff = ref.watch(staffListProvider).value ?? const <StaffMember>[];

    if (!_lensChosen &&
        mine.isNotEmpty &&
        applyLens(
          mine,
          BookingLens.attention,
          now,
          invoices: invoices,
        ).isEmpty) {
      _lens = BookingLens.all;
    } else if (!_lensChosen) {
      _lens = BookingLens.attention;
    }
    final rows = _applyFilters(mine, now, invoices);

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      // One scroller on a phone: the title, the buttons and the filters
      // were half of a 360 x 640 screen, pinned over the bookings.
      child: TablePageColumn(
        children: [
          SectionToolbar(
            title: 'Booking CRM',
            subtitle:
                'Every confirmed booking, and what needs doing before '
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
                  label: Text(
                    canEnterVendorCost(ref.watch(staffSelfProvider).value)
                        ? 'Quotations and vendor costs'
                              '${(ref.watch(costLinesWaitingProvider).value ?? 0) > 0 ? ' · ${ref.watch(costLinesWaitingProvider).value} waiting for cost' : ''}'
                        : 'Confirmed quotations',
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
              ] else ...[
                IconButton.outlined(
                  key: const ValueKey('crm-quotation-work'),
                  tooltip:
                      canEnterVendorCost(ref.watch(staffSelfProvider).value)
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
              // Every traveller held, from lists and imported sheets.
              if (MediaQuery.sizeOf(context).width < 640)
                IconButton.outlined(
                  key: const ValueKey('crm-traveller-register'),
                  tooltip: 'Traveller Register',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.badge_outlined, size: 17),
                  onPressed: () =>
                      showTravellerRegister(context, canManage: canManage),
                )
              else
                OutlinedButton.icon(
                  key: const ValueKey('crm-traveller-register'),
                  icon: const Icon(Icons.badge_outlined, size: 17),
                  label: const Text('Traveller Register'),
                  onPressed: () =>
                      showTravellerRegister(context, canManage: canManage),
                ),
              const SizedBox(width: AppSpace.sm),
              // Every service that travels soon and what it still needs,
              // from the same department-scoped list as the calendar.
              if (MediaQuery.sizeOf(context).width < 640)
                IconButton.outlined(
                  key: const ValueKey('crm-departures'),
                  tooltip: 'Departures',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.flight_takeoff_outlined, size: 17),
                  onPressed: () => showBookingDepartures(context),
                )
              else
                OutlinedButton.icon(
                  key: const ValueKey('crm-departures'),
                  icon: const Icon(Icons.flight_takeoff_outlined, size: 17),
                  label: const Text('Departures'),
                  onPressed: () => showBookingDepartures(context),
                ),
              const SizedBox(width: AppSpace.sm),
              if (MediaQuery.sizeOf(context).width < 640)
                IconButton.outlined(
                  tooltip: 'Reports',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.summarize_outlined, size: 17),
                  onPressed: () => showBookingReports(context),
                )
              else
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
                Text(
                  'View only — changes need "bookings.update".',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          _serviceCards(mine),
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
                        final made = await showNewBooking(context, ref);
                        if (made != null && context.mounted) {
                          await showBookingDetail(context, made.number);
                        }
                      }
                    : null,
              ),
            )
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
                  'narrow it further.',
                ),
              ],
            ),
            const SizedBox(height: AppSpace.smd),
            Expanded(
              child: AppTable<ConfirmedBooking>(
                stateKey: 'booking-crm',
                stickyHeader: true,
                rows: rows,
                rowId: (b) => b.number,
                // On a wide screen Edit and Delete sit first, so the
                // table never scrolls them out of sight; on a phone the
                // customer comes first and they follow the columns.
                columns: () {
                  final actions = AppColumn<ConfirmedBooking>(
                    id: 'actions',
                    label: 'Actions',
                    text: (_) => '',
                    // 56 cut the header to "Acti…".
                    width: canDelete ? 96 : 64,
                    minWidth: 64,
                    searchable: false,
                    cell: (context, b) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: ValueKey('booking-edit-${b.number}'),
                            tooltip: 'Open and edit',
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 17,
                              color: cc.textSecondary,
                            ),
                            onPressed: () =>
                                showBookingDetail(context, b.number),
                          ),
                          if (canDelete)
                            IconButton(
                              key: ValueKey('booking-delete-${b.number}'),
                              tooltip: 'Delete booking',
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.delete_outline,
                                size: 17,
                                color: cc.error,
                              ),
                              onPressed: () => _delete([b], ask: true),
                            ),
                        ],
                      ),
                    ),
                  );
                  final wide = MediaQuery.sizeOf(context).width >= 640;
                  return [
                    if (canManage && wide) actions,
                    ...bookingCrmColumns(
                      now,
                      invoices,
                      staff: staff,
                      costs: ref.watch(bookingCostsVisibleProvider)
                          ? (ref.watch(bookingCostsProvider).value ??
                                const {})
                          : null,
                    ),
                    if (canManage && !wide) actions,
                  ];
                }(),
                searchHint: 'Booking, customer, PNR, invoice…',
                exportName: 'mavensfly-bookings',
                exportTitle: 'Booking CRM',
                exportAllRows: () async => _applyFilters(
                    await fetchAllVisibleBookings(ref),
                    DateTime.now().toUtc(),
                    invoices),
                pageSize: _pageSize,
                toolbarExtras: MediaQuery.sizeOf(context).width < 640
                    ? const []
                    : _toolbarExtras(mine, invoices),
                onOpen: (b) => showBookingDetail(context, b.number),
                bulkActions: [
                  if (canDelete)
                    AppBulkAction<ConfirmedBooking>(
                      label: 'Delete',
                      icon: Icons.delete_outline,
                      onRun: (chosen) => _delete(chosen),
                    ),
                  if (canManage)
                    AppBulkAction<ConfirmedBooking>(
                      label: 'Cancel bookings',
                      icon: Icons.block_outlined,
                      onRun: (chosen) => _cancelMany(chosen),
                    ),
                ],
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
        ],
      ),
    );
  }

  /// The morning board as one compact lens bar (layout restructure
  /// §2.7): SegmentedFilter-style pills with the same [applyLens]
  /// counts the nine StatCards read, in the same prevent-first
  /// order. Red is reserved for the two lenses that cannot wait —
  /// Departing today and Overdue tasks — so "attention" keeps a
  /// gradient instead of four red tiles shouting at once.

  /// The service cards (owner, 25 Dec): one card per service with its
  /// booking count; a click opens only that service's bookings in the
  /// CRM below, "All bookings" brings everything back. The lens bar,
  /// filters and table stay exactly as they were underneath — the
  /// cards choose the service, nothing is covered or replaced.
  Widget _serviceCards(List<ConfirmedBooking> all) {
    Widget card(BookingServiceCardDef def) {
      final count = bookingServiceCardCount(all, def.id);
      final selected = def.id == 'all'
          ? _serviceCard == null && _service == null
          : _serviceCard == def.id;
      final fg = selected ? Colors.white : cc.textPrimary;
      final sub = selected ? Colors.white70 : cc.textSecondary;
      return Semantics(
        button: true,
        selected: selected,
        label: '${def.label}, $count bookings',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            key: ValueKey('crm-service-card-${def.id}'),
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => setState(() {
              _serviceCard = def.id == 'all' ? null : def.id;
              _service = null;
              _lens = BookingLens.all;
              _lensChosen = true;
              _calendar = false;
            }),
            child: AnimatedContainer(
              duration: AppMotion.uiFast,
              curve: Curves.easeOut,
              width: 156,
              padding: const EdgeInsets.all(AppSpace.smd),
              decoration: BoxDecoration(
                color: selected ? cc.ink900 : cc.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                    color: selected ? cc.ink900 : cc.line),
                boxShadow: selected ? AppShadows.e1 : const <BoxShadow>[],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.white.withValues(alpha: 0.14)
                              : cc.mist,
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Icon(def.icon,
                            size: 19,
                            color: selected ? Colors.white : cc.ink800),
                      ),
                      const Spacer(),
                      Text('$count',
                          style: AppType.bodySmall(color: fg).copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ],
                          )),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(def.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: fg).copyWith(
                          fontSize: 13.5, fontWeight: FontWeight.w700)),
                  Text(
                      def.id == 'all'
                          ? 'Every service together'
                          : 'Only ${def.label.toLowerCase()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: sub)
                          .copyWith(fontSize: 11.5)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < kBookingServiceCards.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.smd),
            card(kBookingServiceCards[i]),
          ],
        ],
      ),
    );
  }

  Widget _lensBar(
    List<ConfirmedBooking> all,
    DateTime now,
    List<InvoiceDoc> invoices,
  ) {
    int n(BookingLens l) => applyLens(all, l, now, invoices: invoices).length;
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
      final urgent =
          (lens == BookingLens.departingToday ||
              lens == BookingLens.overdueTasks) &&
          count > 0;
      final labelStyle =
          AppType.bodySmall(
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? cc.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                boxShadow: selected ? AppShadows.e1 : const <BoxShadow>[],
              ),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
                      TextSpan(
                        children: [
                          TextSpan(text: lens.label, style: labelStyle),
                          TextSpan(
                            text: '  $count',
                            style: labelStyle.copyWith(
                              color: urgent ? cc.error : cc.textTertiary,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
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
          children: [
            if (MediaQuery.sizeOf(context).width < 640)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ActionChip(
                  key: const ValueKey('crm-filter-more'),
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    Icons.tune,
                    size: 15,
                    color: _filtered ? cc.gold700 : null,
                  ),
                  label: Text(_filtered ? 'Filters on' : 'Filters'),
                  onPressed: () => _openFilters(all, invoices),
                ),
              ),
            for (final lens in order) pill(lens),
          ],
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
          onPressed: () => ref.read(bookingWindowProvider.notifier).widen(),
          icon: const Icon(Icons.history, size: 16),
          label: Text('Load older (showing the newest $window)'),
        ),
      ),
    );
  }

  /// The table-toolbar selects (layout restructure §2.7). The old
  /// View dropdown is gone — the lens bar above the table sets the
  /// same [_lens] with counts; the InfoHint sits beside it.
  /// Checks first what may go, shows the count that can and each one
  /// that cannot with its reason, and deletes only on a second yes.
  Future<void> _delete(
    List<ConfirmedBooking> chosen, {
    bool ask = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final numbers = [for (final b in chosen) b.number];
    try {
      final check = await ref.read(bookingDeleterProvider)(
        numbers,
        dryRun: true,
      );
      if (!mounted) return;
      final blocked = {for (final r in check.refused) r.split(':').first};
      final protected = [
        for (final b in chosen)
          if (blocked.contains(b.number)) b,
      ];
      // Delete for good is the CEO's alone, and only for a cancelled
      // (duplicate) booking: it purges the invoice, ledger, vendor
      // bills and posting rows with the booking (owner, 25 Dec).
      final me = ref.read(staffSelfProvider).value;
      final isCeo = me != null && me.department == Department.superAdmin;
      final cancelledProtected = [
        for (final b in protected)
          if (b.cancellation.isCancelled ||
              b.stage == BookingStage.cancelled)
            b,
      ];
      final openProtected = [
        for (final b in protected)
          if (!cancelledProtected.contains(b)) b,
      ];
      final yes = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(
            numbers.length == 1
                ? 'Delete this booking?'
                : 'Delete ${numbers.length} bookings?',
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${numbers.length} selected · '
                    '${check.deleted.length} can be deleted · '
                    '${check.refused.length} protected',
                    key: const ValueKey('booking-delete-summary'),
                    style: AppType.body(),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  if (check.deleted.isNotEmpty)
                    Text(
                      'Deleted for good, with history and '
                      'costing: ${check.deleted.join(', ')}',
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  if (check.refused.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      'Cannot be deleted',
                      style: AppType.labelSmall(color: cc.error),
                    ),
                    for (final r in check.refused)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          r,
                          style: AppType.bodySmall(color: cc.textSecondary),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Keep them'),
            ),
            if (openProtected.isNotEmpty)
              OutlinedButton(
                key: const ValueKey('booking-delete-cancel-instead'),
                onPressed: () => Navigator.pop(d, 'cancel'),
                child: const Text('Cancel the protected ones'),
              ),
            if (isCeo && cancelledProtected.isNotEmpty)
              FilledButton(
                key: const ValueKey('booking-delete-for-good'),
                style: FilledButton.styleFrom(backgroundColor: cc.error),
                onPressed: () => Navigator.pop(d, 'force'),
                child: Text(
                  'Delete for good (CEO)'
                  '${cancelledProtected.length == 1 ? '' : ' · ${cancelledProtected.length}'}',
                ),
              ),
            if (check.deleted.isNotEmpty)
              FilledButton(
                key: const ValueKey('booking-delete-confirm'),
                style: FilledButton.styleFrom(backgroundColor: cc.error),
                onPressed: () => Navigator.pop(d, 'delete'),
                child: Text('Delete ${check.deleted.length}'),
              ),
          ],
        ),
      );
      if (yes == 'cancel') {
        await _cancelMany(openProtected);
        return;
      }
      if (yes == 'force') {
        if (!mounted) return;
        final invoiceNames = [
          for (final b in cancelledProtected)
            if (b.invoiceNumber.isNotEmpty) b.invoiceNumber,
        ];
        final sure = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (d) => AlertDialog(
            title: Text(
              cancelledProtected.length == 1
                  ? 'Delete ${cancelledProtected.first.number} for good?'
                  : 'Delete ${cancelledProtected.length} bookings for good?',
            ),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This removes the duplicate everywhere, as if it '
                      'had never been entered. There is no undo.',
                      style: AppType.body(color: cc.error),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    for (final line in [
                      'The booking, its history and its costing',
                      if (invoiceNames.isNotEmpty)
                        'Its invoice ${invoiceNames.join(', ')} and '
                            'every receipt document on it'
                      else
                        'Its linked invoice and every receipt '
                            'document on it',
                      'Every ledger entry it posted: sale, tax, '
                          'advance, receipts and refunds',
                      'Its vendor cost bills and any vendor payment '
                          'that settled them',
                      'Its Posting Center rows and payment submissions',
                      'Posted stamps naming it on travellers, and any '
                          'excess-money allocation to its invoice '
                          '(that money returns to excess)',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.delete_outline,
                                size: 16, color: cc.error),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: Text(
                                line,
                                style: AppType.bodySmall(
                                    color: cc.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      'Balances will stand as if the duplicate had '
                      'never existed. One audit entry stays, recording '
                      'that the CEO deleted it and when.',
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Keep it'),
              ),
              FilledButton(
                key: const ValueKey('booking-delete-for-good-confirm'),
                style: FilledButton.styleFrom(backgroundColor: cc.error),
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Yes, delete for good'),
              ),
            ],
          ),
        );
        if (sure != true) return;
        final r = await ref.read(bookingDeleterProvider)(
          [for (final b in cancelledProtected) b.number],
          force: true,
        );
        final gone = r.purged.fold<int>(
          0,
          (s, p) => s + ((p['ledgerEntries'] as num?)?.toInt() ?? 0),
        );
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${r.deleted.length} booking'
              '${r.deleted.length == 1 ? '' : 's'} deleted for good, '
              'with invoice, $gone ledger '
              'entr${gone == 1 ? 'y' : 'ies'}, vendor bills and '
              'posting rows.'
              '${r.refused.isEmpty ? '' : ' Refused: ${r.refused.join('; ')}'}',
            ),
          ),
        );
        return;
      }
      if (yes != 'delete') return;
      final r = await ref.read(bookingDeleterProvider)(check.deleted);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${r.deleted.length} booking'
            '${r.deleted.length == 1 ? '' : 's'} deleted.'
            '${check.refused.isEmpty ? '' : ' ${check.refused.length} protected and kept.'}',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(backgroundColor: cc.error, content: Text('$e')),
      );
    }
  }

  /// Cancels the ticked bookings with one reason. The record, its
  /// invoice and its ledger entries stay; a refund is a credit note.
  Future<void> _cancelMany(List<ConfirmedBooking> chosen) async {
    final messenger = ScaffoldMessenger.of(context);
    final open = [
      for (final b in chosen)
        if (!b.cancellation.isCancelled) b,
    ];
    if (open.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('These bookings are already cancelled.')),
      );
      return;
    }
    final reason = TextEditingController();
    var empty = false;
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      // The reason is asked for while the window is open: closed without
      // one, everything had to be ticked again.
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(
            open.length == 1
                ? 'Cancel ${open.first.number}?'
                : 'Cancel ${open.length} bookings?',
          ),
          content: SingleChildScrollView(child: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'The booking stays on record as Cancelled. Its '
                  'invoice, receipts and ledger entries are not '
                  'changed: a refund or reduction is posted from '
                  'the invoice as a credit note.',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
                const SizedBox(height: AppSpace.md),
                TextField(
                  key: const ValueKey('booking-cancel-reason'),
                  controller: reason,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Reason *',
                    errorText: empty ? 'Say why first.' : null,
                  ),
                ),
              ],
            ),
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Back'),
            ),
            FilledButton(
              key: const ValueKey('booking-cancel-confirm'),
              onPressed: () => reason.text.trim().isEmpty
                  ? set(() => empty = true)
                  : Navigator.pop(d, true),
              child: const Text('Cancel bookings'),
            ),
          ],
        ),
      ),
    );
    if (yes != true) return;
    var done = 0;
    final me = ref.read(staffSelfProvider).value;
    final repo = BookingRepo(
      FirebaseFirestore.instance,
      me?.email ?? '',
      me?.department.id ?? '',
    );
    try {
      for (final b in open) {
        await repo.cancel(b, reason: reason.text.trim());
        done++;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text('$done booking${done == 1 ? '' : 's'} cancelled.'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: cc.error,
          content: Text('$done cancelled, then it stopped: $e'),
        ),
      );
    }
  }

  Future<void> _pickBooked() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _booked,
      helpText: 'Booked between',
    );
    if (r != null) setState(() => _booked = r);
  }

  List<Widget> _toolbarExtras(
    List<ConfirmedBooking> all,
    List<InvoiceDoc> invoices,
  ) {
    List<String> opts(Iterable<String> v) => ({
      for (final x in v)
        if (x.isNotEmpty) x,
    }.toList()..sort());
    String day(DateTime d) => '${d.day}/${d.month}/${d.year % 100}';
    final services = {
      for (final b in all)
        for (final c in b.components) c.kind,
    }.toList()..sort();
    return [
      if (services.isNotEmpty)
        FilterDropdown<String?>(
          label: 'Service',
          value: _service,
          items: [null, ...services],
          display: (s) => s == null ? 'All' : bookingSpecFor(s).label,
          onChanged: (v) => setState(() {
            _service = v;
            _serviceCard = null;
          }),
        ),
      FilterDropdown<String?>(
        label: 'Status',
        value: _stage,
        items: [null, ...BookingStage.values.map((s) => s.id)],
        display: (s) => s == null ? 'All' : BookingStage.byId(s).label,
        onChanged: (v) => setState(() => _stage = v),
      ),
      FilterDropdown<String?>(
        label: 'Client',
        value: _client,
        items: const [null, 'b2b', 'b2c'],
        display: (c) => c == null
            ? 'All'
            : c == 'b2b'
            ? 'Travel agents'
            : 'Direct customers',
        onChanged: (v) => setState(() => _client = v),
      ),
      if ({for (final b in all) b.assignedTo}.length > 1)
        FilterDropdown<String?>(
          label: 'Assigned',
          value: _assigned,
          items: [
            null,
            ...({
              for (final b in all)
                if (b.assignedTo.isNotEmpty) b.assignedTo,
            }.toList()..sort()),
          ],
          display: (a) => a == null ? 'All' : a.split('@').first,
          onChanged: (v) => setState(() => _assigned = v),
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
      ...[
        OutlinedButton.icon(
          key: const ValueKey('crm-filter-booked'),
          onPressed: _pickBooked,
          icon: const Icon(Icons.date_range_outlined, size: 16),
          label: Text(
            _booked == null
                ? 'Booking date'
                : '${day(_booked!.start)} – ${day(_booked!.end)}',
          ),
        ),
        FilterDropdown<String?>(
          label: 'Agent',
          value: _agent,
          items: [
            null,
            ...opts([
              for (final b in all)
                if (b.isB2b) b.customerName,
            ]),
          ],
          display: (v) => v ?? 'All',
          onChanged: (v) => setState(() => _agent = v),
        ),
        FilterDropdown<String?>(
          label: 'Vendor',
          value: _vendor,
          items: [
            null,
            ...opts([
              for (final b in all)
                for (final c in b.components) c.supplierName,
            ]),
          ],
          display: (v) => v ?? 'All',
          onChanged: (v) => setState(() => _vendor = v),
        ),
        FilterDropdown<String?>(
          label: 'Invoice',
          value: _invoice,
          items: const [null, 'none', 'unpaid', 'partial', 'paid', 'cancelled'],
          display: (v) => switch (v) {
            null => 'All',
            'none' => 'Not invoiced',
            'unpaid' => 'Unpaid',
            'partial' => 'Part paid',
            'paid' => 'Paid',
            _ => 'Cancelled',
          },
          onChanged: (v) => setState(() => _invoice = v),
        ),
        FilterDropdown<String?>(
          label: 'Created by',
          value: _createdBy,
          items: [
            null,
            ...opts([for (final b in all) b.createdBy]),
          ],
          display: (v) => v == null ? 'All' : v.split('@').first,
          onChanged: (v) => setState(() => _createdBy = v),
        ),
        FilterDropdown<String?>(
          label: 'Currency',
          value: _currency,
          items: [
            null,
            ...opts([for (final b in all) _currencyOf(b)]),
          ],
          display: (v) => v ?? 'All',
          onChanged: (v) => setState(() => _currency = v),
        ),

        FilterDropdown<int>(
          label: 'Rows',
          value: _pageSize,
          items: const [25, 50, 100, 200],
          display: (v) => '$v a page',
          onChanged: (v) => setState(() => _pageSize = v),
        ),
      ],
      if (_filtered)
        TextButton.icon(
          key: const ValueKey('crm-filter-clear'),
          onPressed: _clearFilters,
          icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
          label: const Text('Clear all'),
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
  DateTime now,
  List<InvoiceDoc> invoices, {
  List<StaffMember> staff = const [],

  /// Booking number to its costs, for a login that may see costs; null
  /// for everyone else, who get no costing column at all.
  Map<String, BookingCosts>? costs,
}) {
  // Costing is its own state. "Awaiting supplier confirmation" is the
  // supplier's answer and says nothing about whether a cost is in.
  String costing(ConfirmedBooking b) {
    final live = [
      for (final c in b.components)
        if (c.status != ComponentStatus.cancelled) c,
    ];
    final got = costs?[b.number]?.components ?? const <String, num>{};
    final n = live.where((c) => (got[c.id] ?? 0) > 0).length;
    return live.isEmpty
        ? '—'
        : n == 0
        ? 'Cost pending'
        : n == live.length
        ? 'Cost entered'
        : 'Cost on $n of ${live.length}';
  }

  String days(ConfirmedBooking b) {
    final d = b.daysToTravel(now);
    return d == null
        ? '—'
        : d < 0
        ? 'Travelled'
        : d == 0
        ? 'Today'
        : d == 1
        ? 'Tomorrow'
        : '$d days';
  }

  return [
    AppColumn(
      id: 'days',
      label: 'Travels',
      width: 78,
      text: days,
      // Sorts by the NUMBER of days, not by the string — "gone",
      // "—" and "9" do not order themselves. No date sorts last,
      // because a booking with no travel date is not imminent.
      sortKey: (b) => b.daysToTravel(now) ?? 1 << 30,
      cell: (context, b) {
        final tier = b.tierAt(now);
        return Text(
          days(b),
          style: AppType.bodyDense(
            color: tierColour(tier),
          ).copyWith(fontWeight: FontWeight.w700),
        );
      },
    ),
    AppColumn(
      id: 'travel',
      label: 'Travel date',
      width: 96,
      // The actual departure day (2026-12-06 sweep: this board had
      // only a days-count, no date — staff could not read WHEN a
      // booking travels without opening it).
      text: (b) => dayOf(b.travelStartAt),
      sortKey: (b) => b.travelStartAt ?? DateTime(9999),
    ),
    AppColumn(
      id: 'booked',
      // The entry date, named as the owner names it and VISIBLE by
      // default (24 Dec 2026). It was "Booked", hidden by default, so
      // every fresh load of the board hid the date the entry was made
      // and the desk could not see it without opening the columns menu.
      label: 'Entry date',
      width: 104,
      text: (b) => dayOf(b.entryAt),
      sortKey: (b) => b.entryAt ?? DateTime(9999),
    ),
    AppColumn(
      id: 'customer',
      label: 'Customer',
      flex: 3,
      text: (b) => b.customerName.isEmpty ? b.number : b.customerName,
    ),
    // MF-BKG-261213-123001 is 20 characters and always the same
    // length: as a flex column it got its share of what was left and
    // the laptop table showed "MF-BKG-261…". It takes two lines, in the
    // table as on a phone card: the rows are two lines high for "Needs
    // doing" anyway, and on one line it took 168 px, which on a laptop
    // pushed the selling price over the table's edge. Tabular digits,
    // so that every number breaks in the same place.
    AppColumn(
        id: 'number',
        label: 'Booking',
        width: 128,
        text: (b) => b.number,
        cell: (context, b) => Text(b.number,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodyDense(color: cc.textPrimary).copyWith(
                fontFeatures: const [FontFeature.tabularFigures()]))),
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
      // In the table the stage pill is Flexible and gives way at large
      // text sizes while READY stays whole, inside the 228 px column
      // (booking_days_local_test is that contract). In a phone card's
      // half-width cell the same Row cut the stage to "CONFI…"; there
      // a Wrap puts READY on the next line instead.
      cell: (context, b) => MediaQuery.sizeOf(context).width < 600
          ? Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                stageChip(b.stage),
                if (b.isTravelReady) const StatusChip.confirmed('READY'),
              ],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: stageChip(b.stage)),
                if (b.isTravelReady) ...[
                  const SizedBox(width: 4),
                  const StatusChip.confirmed('READY'),
                ],
              ],
            ),
    ),
    AppColumn(
      id: 'services',
      label: 'Services',
      flex: 2,
      // With what the check-in or transport desk marked on it.
      text: (b) => [
        for (final c in b.components)
          opsDeskStatus(b, c).isEmpty
              ? componentServiceLabel(c)
              : '${componentServiceLabel(c)} (${opsDeskStatus(b, c)})',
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
          return Text('—', style: AppType.bodyDense(color: cc.textTertiary));
        }
        // What needs doing has to be readable: three lines in a phone
        // card and two in the table, and the whole of it on hover.
        final text = p.join(' · ');
        final words = Text(
          text,
          maxLines: MediaQuery.sizeOf(context).width < 600 ? 3 : 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodyDense(color: cc.error),
        );
        // One problem fits its lines; the hover is for the rows that
        // list several and may end in dots.
        return p.length > 1 ? Tooltip(message: text, child: words) : words;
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
          style:
              AppType.body(
                color: m.hasInvoice && m.outstandingPkr > 0
                    ? cc.error
                    : cc.textPrimary,
              ).copyWith(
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
    if (costs != null)
      AppColumn(
        id: 'costing',
        label: 'Costing',
        width: 118,
        text: costing,
        cell: (ctx, b) {
          final t = costing(b);
          return Text(
            t,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodyDense(
              color: t == 'Cost entered'
                  ? cc.success
                  : t == '—'
                  ? cc.textTertiary
                  : cc.warning,
            ),
          );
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
///
/// The deadline is said first: it is the one that loses the seats, and
/// a list that is too long for its cell is cut at the end.
List<String> bookingProblems(ConfirmedBooking b, DateTime now) {
  final out = <String>[];
  for (final d in b.allDeadlines()) {
    if (d.tierAt(now) == AlertTier.critical) {
      out.add('${d.kind.label} ${d.isPast(now) ? "PASSED" : "due"}');
      break;
    }
  }
  final overdue = b.overdueTasks(now);
  if (overdue.isNotEmpty) {
    out.add('${overdue.length} overdue: ${overdue.first.title}');
  }
  if (b.unconfirmed.isNotEmpty) {
    out.add('${b.unconfirmed.length} awaiting supplier confirmation');
  }
  if (b.unprovenConfirmations.isNotEmpty) {
    out.add('confirmed with no reference');
  }
  if (b.cancellation.refundOutstanding) {
    out.add('refund ${rs(b.cancellation.refundDuePkr)} owed');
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
Widget bookingCrmPeek(
  ConfirmedBooking b,
  DateTime now,
  List<InvoiceDoc> invoices, {
  List<StaffMember> staff = const [],
}) {
  final m = bookingMoney(b, invoices);
  final problems = bookingProblems(b, now);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        b.customerName.isEmpty ? b.number : b.customerName,
        style: AppType.h3().copyWith(fontSize: 15),
      ),
      const SizedBox(height: 2),
      Text(b.number, style: AppType.labelSmall()),
      const SizedBox(height: AppSpace.sm),
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          stageChip(b.stage),
          if (b.isTravelReady) const StatusChip.confirmed('READY'),
          for (final c in b.components)
            StatusPill(componentServiceLabel(c), cc.textTertiary),
        ],
      ),
      const SizedBox(height: AppSpace.sm),
      DetailRow('Phone', b.phone.isEmpty ? '—' : b.phone),
      DetailRow('Entry date', dayOf(b.entryAt)),
      DetailRow('Assigned', assigneeLabel(b, staff)),
      DetailRow('Travels', travelsLabel(b.daysToTravel(now))),
      DetailRow('Selling', rs(m.hasInvoice ? m.invoicedPkr : m.sellPkr)),
      DetailRow(
        'Outstanding',
        m.hasInvoice ? rs(m.outstandingPkr) : 'no invoice raised',
      ),
      DetailRow('Progress', '${(b.completion * 100).round()}% done'),
      if (problems.isNotEmpty) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
          'Needs doing',
          style: AppType.labelSmall().copyWith(fontWeight: FontWeight.w700),
        ),
        for (final p in problems)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('• $p', style: AppType.bodyDense(color: cc.error)),
          ),
      ],
    ],
  );
}
