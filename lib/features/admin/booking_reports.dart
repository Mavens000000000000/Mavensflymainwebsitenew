/// Booking reports — defined as data, exported through the existing
/// branded CSV and PDF writers.
///
/// ── WHY THE SERVICE REPORTS ARE NOT HAND-WRITTEN ───────────────────────
///
/// The brief asks for a per-service report carrying that service's own
/// columns: a ticket report with airline, PNR, route and departure; a
/// hotel report with hotel, city, check-in, check-out and nights.
/// Written by hand that is one table per service, and the eleventh
/// service either gets a worse report or none.
///
/// So a service report is GENERATED from the same [BookingSpec] the
/// detail form and the checklist come from. Adding ziyarat gives it a
/// report with its own columns and no new code — which is the whole
/// promise of §22, kept in the place it is easiest to break.
library;

import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/pricing_basis.dart' show nightsOf;

/// A report: what it selects, and what it shows.
class BookingReport {
  const BookingReport({
    required this.id,
    required this.title,
    required this.blurb,
    required this.select,
    this.serviceKind = '',
    this.needsCosts = false,
    this.aggregate = false,
  });

  final String id;
  final String title;

  /// One sentence the operator reads before running it. A report whose
  /// name does not say what it excludes gets used for the wrong thing.
  final String blurb;

  /// Which bookings belong in it.
  final bool Function(ConfirmedBooking b, DateTime now) select;

  /// Non-empty for a per-service report: the rows are that service's
  /// COMPONENTS rather than whole bookings, and the columns come from
  /// its spec.
  final String serviceKind;

  /// True when a row is a GROUP — a service, a day, a month — rather
  /// than a booking. The first column is the group, not a booking
  /// number, and there is a TOTAL row at the bottom.
  final bool aggregate;

  /// True for a report that cannot be drawn without what we PAID.
  ///
  /// Those are Accounts' and Admin's alone, so the picker drops them
  /// entirely for everyone else rather than showing a title that opens
  /// an emptied table. A report you can see but not read is worse than
  /// one that is not offered.
  final bool needsCosts;

  bool get isServiceReport => serviceKind.isNotEmpty;
}

/// The "daily / weekly / monthly" the brief asks for, as a filter on
/// WHEN THE BOOKING WAS TAKEN rather than when it travels.
///
/// Those are two different questions and the same report answers both
/// badly if it conflates them: the travel windows are already encoded in
/// the report selectors, so this one is about sales volume. Days are
/// LOCAL days — an operator asking for "today" means the day they are
/// standing in, not a UTC one that turns over at 5am in Lahore.
enum ReportPeriod {
  any('any', 'Any time'),
  today('today', 'Booked today'),
  week('week', 'Booked this week'),
  month('month', 'Booked this month'),
  lastMonth('lastMonth', 'Booked last month');

  const ReportPeriod(this.id, this.label);
  final String id;
  final String label;
}

bool _sameLocalDay(DateTime a, DateTime b) {
  final x = a.toLocal(), y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// Whether a booking was TAKEN inside the period.
///
/// A booking with no `createdAt` is only ever in [ReportPeriod.any].
/// Counting it into "today" would inflate every daily figure with the
/// backlog, and dropping it from "any" would hide it entirely — so it
/// belongs in exactly one of them.
bool inPeriod(ConfirmedBooking b, ReportPeriod p, DateTime now) {
  if (p == ReportPeriod.any) return true;
  final at = b.createdAt;
  if (at == null) return false;
  final t = at.toLocal(), n = now.toLocal();
  return switch (p) {
    ReportPeriod.any => true,
    ReportPeriod.today => _sameLocalDay(at, now),
    // Monday-first: the Pakistani working week runs Mon-Sat, and a
    // Sunday-first week splits it across two reports.
    ReportPeriod.week => () {
        final start = DateTime(n.year, n.month, n.day)
            .subtract(Duration(days: n.weekday - 1));
        final end = start.add(const Duration(days: 7));
        return !t.isBefore(start) && t.isBefore(end);
      }(),
    ReportPeriod.month => t.year == n.year && t.month == n.month,
    ReportPeriod.lastMonth => () {
        final m = DateTime(n.year, n.month).subtract(
            const Duration(days: 1));
        return t.year == m.year && t.month == m.month;
      }(),
  };
}

bool _live(ConfirmedBooking b) => b.stage.alertsLive;

int? _days(ConfirmedBooking b, DateTime now) => b.daysToTravel(now);

bool _within(ConfirmedBooking b, DateTime now, int from, int to) {
  final d = _days(b, now);
  return d != null && d >= from && d <= to;
}

/// Whole LOCAL days from [now] to [at] — the same day arithmetic
/// `daysToTravel` uses. `difference().inDays` truncates toward zero,
/// so a check-in twelve hours ago read as "0 days" and stayed on a
/// "within 14 days" list it had already left.
int _localDaysUntil(DateTime at, DateTime now) {
  final a = at.toLocal(), n = now.toLocal();
  return DateTime.utc(a.year, a.month, a.day)
      .difference(DateTime.utc(n.year, n.month, n.day))
      .inDays;
}

/// A hotel somebody still arrives at: a cancelled one is on no list.
bool _stays(BookingComponent c) =>
    c.kind == 'hotel' && c.status != ComponentStatus.cancelled;

/// Everything the brief lists, plus the two the research said matter
/// most and nobody asks for until they have lost money to them.
final kBookingReports = <BookingReport>[
  BookingReport(
    id: 'all',
    title: 'All bookings',
    blurb: 'Every confirmed booking in the loaded window, whatever its '
        'state.',
    select: (b, now) => true,
  ),
  BookingReport(
    id: 'upcoming',
    title: 'Upcoming travel',
    blurb: 'Anything travelling in the next 30 days that is not '
        'cancelled or completed.',
    select: (b, now) => _live(b) && _within(b, now, 0, 30),
  ),
  BookingReport(
    id: 'departures',
    title: 'Flight departures',
    blurb: 'Air tickets departing in the next 14 days.',
    select: (b, now) =>
        _live(b) &&
        _within(b, now, 0, 14) &&
        b.components.any((c) =>
            c.kind == 'flight' && c.status != ComponentStatus.cancelled),
  ),
  BookingReport(
    id: 'checkins',
    title: 'Hotel check-ins',
    blurb: 'Hotel components checking in within 14 days — the arrival '
        'list a property asks for.',
    select: (b, now) =>
        _live(b) &&
        b.components.any((c) =>
            _stays(c) &&
            c.startAt != null &&
            _localDaysUntil(c.startAt!, now) >= 0 &&
            _localDaysUntil(c.startAt!, now) <= 14),
  ),
  BookingReport(
    id: 'checkouts',
    title: 'Hotel check-outs',
    blurb: 'Hotel components checking out within 14 days.',
    select: (b, now) =>
        _live(b) &&
        b.components.any((c) =>
            _stays(c) &&
            c.endAt != null &&
            _localDaysUntil(c.endAt!, now) >= 0 &&
            _localDaysUntil(c.endAt!, now) <= 14),
  ),
  BookingReport(
    id: 'visa',
    title: 'Visa status',
    blurb: 'Every booking with a visa component, whatever stage it is '
        'at — including the ones with nothing filed yet.',
    select: (b, now) => b.components.any((c) => c.kind == 'visa'),
  ),
  BookingReport(
    id: 'pending',
    title: 'Pending bookings',
    blurb: 'Blocking work still open, or a supplier still to confirm.',
    select: (b, now) =>
        _live(b) && (b.blockers.isNotEmpty || b.unconfirmed.isNotEmpty),
  ),
  BookingReport(
    id: 'overdue',
    title: 'Overdue tasks',
    blurb: 'Work whose due date has passed, on bookings still live.',
    select: (b, now) => _live(b) && b.overdueTasks(now).isNotEmpty,
  ),
  BookingReport(
    id: 'unconfirmed',
    title: 'Awaiting supplier confirmation',
    blurb: 'Components with no supplier reference — including any '
        'marked confirmed with nothing to prove it.',
    select: (b, now) =>
        _live(b) &&
        (b.unconfirmed.isNotEmpty || b.unprovenConfirmations.isNotEmpty),
  ),
  BookingReport(
    id: 'nopaper',
    title: 'No invoice raised',
    blurb: 'Confirmed work with no invoice against it. Revenue the '
        'books have not seen.',
    select: (b, now) => _live(b) && b.invoiceNumber.isEmpty,
  ),
  BookingReport(
    id: 'refunds',
    title: 'Refunds owed',
    blurb: 'Cancelled bookings where money is owed back and has not '
        'been paid. The one list a cancelled booking stays on.',
    select: (b, now) => b.cancellation.refundOutstanding,
  ),
  BookingReport(
    id: 'completed',
    title: 'Completed bookings',
    blurb: 'Travelled and closed.',
    select: (b, now) =>
        b.stage == BookingStage.completed ||
        b.stage == BookingStage.travelled,
  ),
  BookingReport(
    id: 'cancelled',
    title: 'Cancelled bookings',
    blurb: 'Everything cancelled, with the penalty and the refund '
        'position.',
    select: (b, now) => b.stage == BookingStage.cancelled,
  ),
  BookingReport(
    id: 'margin',
    title: 'Profit and margin — per booking',
    blurb: 'Selling, cost and margin per booking, from the components. '
        'Where an invoice exists its total is the selling figure.',
    select: (b, now) => b.stage != BookingStage.cancelled,
    needsCosts: true,
  ),
  BookingReport(
    id: 'profitService',
    aggregate: true,
    title: 'Profit by service',
    blurb: 'One row per service — what each line of business sold, what '
        'it cost, and what it kept. Cancelled bookings excluded.',
    select: (b, now) => b.stage != BookingStage.cancelled,
    needsCosts: true,
  ),
  BookingReport(
    id: 'profitDay',
    aggregate: true,
    title: 'Profit by day',
    blurb: 'One row per day the bookings were TAKEN, not travelled. '
        'Narrow it with the period filter.',
    select: (b, now) => b.stage != BookingStage.cancelled,
    needsCosts: true,
  ),
  BookingReport(
    id: 'profitMonth',
    aggregate: true,
    title: 'Profit by month',
    blurb: 'One row per calendar month the bookings were taken. Set the '
        'period to "Any time" for the full year.',
    select: (b, now) => b.stage != BookingStage.cancelled,
    needsCosts: true,
  ),
  // The two the research put first and no brief asks for, because you
  // only learn to ask after one has cost you.
  BookingReport(
    id: 'ttl',
    title: 'Ticketing time limits',
    blurb: 'Air tickets with a ticketing deadline still ahead. The one '
        'deadline that cancels a confirmed sale in silence.',
    select: (b, now) =>
        _live(b) &&
        b.components.any((c) => c.deadlines.any((d) =>
            d.kind == DeadlineKind.ticketing && d.at.isAfter(now))),
  ),
  BookingReport(
    id: 'freecancel',
    title: 'Free-cancellation deadlines',
    blurb: 'Components whose penalty-free window has not closed. The '
        'only deadline that saves money rather than protecting revenue.',
    select: (b, now) =>
        _live(b) &&
        b.components.any((c) => c.deadlines.any((d) =>
            d.kind == DeadlineKind.freeCancel && d.at.isAfter(now))),
  ),
  // Per-service, generated from the specs. Adding a service adds its
  // report with no code here.
  for (final e in kBookingSpecs.entries)
    if (e.key != 'hajj')
      BookingReport(
        id: 'svc_${e.key}',
        title: '${e.value.label} bookings',
        blurb: 'One row per ${e.value.label.toLowerCase()}, with its own '
            'columns.',
        serviceKind: e.key,
        select: (b, now) => b.components.any((c) => c.kind == e.key),
      ),
];

BookingReport? bookingReportById(String id) {
  for (final r in kBookingReports) {
    if (r.id == id) return r;
  }
  return null;
}

/// A rendered report: headers and rows of strings, ready for CSV or PDF.
class ReportTable {
  const ReportTable(this.headers, this.rows);
  final List<String> headers;
  final List<List<String>> rows;
  bool get isEmpty => rows.isEmpty;
}

String _d(DateTime? t) {
  if (t == null) return '';
  final l = t.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/'
      '${l.month.toString().padLeft(2, '0')}/${l.year}';
}

String _dt(DateTime? t) {
  if (t == null) return '';
  final l = t.toLocal();
  return '${_d(t)} ${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}

/// Builds the table.
///
/// [invoiceTotals] and [invoicePaid] are looked up by invoice number
/// rather than read from the booking, because the booking does not
/// store money — the caller passes what the ledger says.
ReportTable buildBookingReport(
  BookingReport report,
  List<ConfirmedBooking> bookings,
  DateTime now, {
  Map<String, num> invoiceTotals = const {},
  Map<String, num> invoicePaid = const {},
  /// Gross balance per invoice — see invoiceOutstandingTotals for why
  /// this cannot be derived from the two maps above.
  Map<String, num> invoiceOutstanding = const {},
  ReportPeriod period = ReportPeriod.any,
}) {
  final selected = [
    for (final b in bookings)
      if (report.select(b, now) && inPeriod(b, period, now)) b,
  ]..sort((a, b) {
      final x = a.travelStartAt, y = b.travelStartAt;
      if (x == null && y == null) return a.number.compareTo(b.number);
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    });

  if (report.isServiceReport) {
    return _serviceTable(report.serviceKind, selected, now);
  }
  if (report.id == 'margin') {
    return _marginTable(selected, invoiceTotals, invoicePaid,
        invoiceOutstanding);
  }
  if (report.id == 'profitService') {
    return _profitBy(selected, invoiceTotals,
        key: (b) => [
              for (final c in b.components) bookingSpecFor(c.kind).label,
            ].join(', '),
        keyHeader: 'Service(s)');
  }
  if (report.id == 'profitDay' || report.id == 'profitMonth') {
    final byMonth = report.id == 'profitMonth';
    return _profitBy(selected, invoiceTotals,
        key: (b) {
          final d = b.createdAt?.toLocal();
          if (d == null) return 'Undated';
          final m = d.month.toString().padLeft(2, '0');
          return byMonth
              ? '${d.year}-$m'
              : '${d.year}-$m-${d.day.toString().padLeft(2, '0')}';
        },
        keyHeader: byMonth ? 'Month' : 'Day',
        sortKeys: true);
  }
  if (report.id == 'cancelled' || report.id == 'refunds') {
    return _cancellationTable(selected);
  }

  return ReportTable(
    const [
      'Booking', 'Customer', 'Phone', 'Service(s)', 'Status', 'Department',
      'Assigned', 'Travel', 'Return', 'Days', 'Ready', 'Open work',
      'Overdue', 'Awaiting supplier', 'Request', 'Invoice',
    ],
    [
      for (final b in selected)
        [
          b.number,
          b.customerName,
          b.phone,
          [for (final c in b.components) bookingSpecFor(c.kind).label]
              .join(', '),
          b.stage.label,
          Department.byId(b.dept).label,
          b.assignedTo,
          _d(b.travelStartAt),
          _d(b.travelEndAt),
          '${_days(b, now) ?? ''}',
          b.isTravelReady ? 'yes' : 'no',
          '${b.openTasks.length}',
          '${b.overdueTasks(now).length}',
          '${b.unconfirmed.length}',
          b.requestRef,
          b.invoiceNumber,
        ],
    ],
  );
}

/// One row per COMPONENT of this service, with that service's own
/// columns straight off its spec.
ReportTable _serviceTable(
    String kind, List<ConfirmedBooking> bookings, DateTime now) {
  final spec = bookingSpecFor(kind);
  final headers = <String>[
    'Booking',
    'Customer',
    'Phone',
    'Status',
    spec.refLabel,
    'Supplier',
    spec.startLabel,
    if (spec.wantsEnd) spec.endLabel,
    if (spec.wantsEnd) 'Nights/days',
    'Travellers',
    for (final f in spec.fields) f.label,
    'Next deadline',
    'Booking status',
  ];
  final rows = <List<String>>[];
  for (final b in bookings) {
    for (final c in b.components) {
      if (c.kind != kind) continue;
      // Nights from the calendar days, not from whole 24 hours. Legacy
      // rows saved before the end-before-start guard can carry a
      // negative span; print nothing rather than "-3".
      final from = c.startAt?.toLocal(), to = c.endAt?.toLocal();
      final span = from == null || to == null || to.isBefore(from)
          ? ''
          : '${nightsOf(from, to)}';
      final next = c.nextDeadline(now);
      rows.add([
        b.number,
        b.customerName,
        b.phone,
        c.status.label,
        c.supplierRef,
        c.supplierName,
        _dt(c.startAt),
        if (spec.wantsEnd) _dt(c.endAt),
        if (spec.wantsEnd) span,
        '${c.headCount}',
        for (final f in spec.fields) '${c.fields[f.key] ?? ''}',
        next == null
            ? ''
            : '${next.kind.label} ${_dt(next.shown)} ${next.tzLabel}',
        b.stage.label,
      ]);
    }
  }
  return ReportTable(headers, rows);
}

ReportTable _marginTable(List<ConfirmedBooking> bookings,
    Map<String, num> totals, Map<String, num> paid,
    Map<String, num> outstanding) {
  return ReportTable(
    const [
      'Booking', 'Customer', 'Service(s)', 'Department', 'Travel',
      'Selling', 'Cost', 'Margin', 'Margin %', 'Invoice', 'Invoiced',
      'Received', 'Outstanding',
    ],
    [
      for (final b in bookings)
        () {
          final invoiced = totals[b.invoiceNumber] ?? 0;
          final received = paid[b.invoiceNumber] ?? 0;
          final selling = invoiced > 0 ? invoiced : b.sellPkr;
          final margin = selling - b.costPkr;
          return [
            b.number,
            b.customerName,
            [for (final c in b.components) bookingSpecFor(c.kind).label]
                .join(', '),
            Department.byId(b.dept).label,
            _d(b.travelStartAt),
            '$selling',
            '${b.costPkr}',
            '$margin',
            selling == 0 ? '' : '${(margin / selling * 100).round()}%',
            b.invoiceNumber,
            '$invoiced',
            '$received',
            // NOT `selling - received`: selling is net of tax and
            // received is gross, so that subtraction reported an
            // overpayment on every settled taxed invoice.
            '${outstanding[b.invoiceNumber] ?? (selling - received)}',
          ];
        }(),
    ],
  );
}

/// Sales, cost and profit grouped by whatever [key] returns.
///
/// One aggregator for all three profit breakdowns, because the arithmetic
/// is identical and three copies of "selling minus cost" is three places
/// for it to disagree. The selling figure follows the same rule as
/// everywhere else in this module: the INVOICE total when there is one,
/// the components' total when there is not.
///
/// A TOTAL row is appended, so "profit this year" is the bottom line of
/// the monthly table rather than a fourth report.
ReportTable _profitBy(
  List<ConfirmedBooking> bookings,
  Map<String, num> invoiceTotals, {
  required String Function(ConfirmedBooking b) key,
  required String keyHeader,
  bool sortKeys = false,
}) {
  final count = <String, num>{};
  final sell = <String, num>{};
  final cost = <String, num>{};
  for (final b in bookings) {
    final k = key(b);
    final invoiced = invoiceTotals[b.invoiceNumber] ?? 0;
    count[k] = (count[k] ?? 0) + 1;
    sell[k] = (sell[k] ?? 0) + (invoiced > 0 ? invoiced : b.sellPkr);
    cost[k] = (cost[k] ?? 0) + b.costPkr;
  }
  final keys = count.keys.toList();
  if (sortKeys) {
    // Newest first. The keys are zero-padded ISO-ish strings precisely so
    // that a string sort IS a date sort.
    keys.sort((a, b) => b.compareTo(a));
  } else {
    keys.sort((a, b) => (sell[b] ?? 0).compareTo(sell[a] ?? 0));
  }

  String pct(num s, num p) => s == 0 ? '' : '${(p / s * 100).round()}%';
  final rows = <List<String>>[
    for (final k in keys)
      () {
        final s = sell[k] ?? 0;
        final c = cost[k] ?? 0;
        return [k, '${count[k]}', '$s', '$c', '${s - c}', pct(s, s - c)];
      }(),
  ];
  final totalSell = sell.values.fold<num>(0, (a, b) => a + b);
  final totalCost = cost.values.fold<num>(0, (a, b) => a + b);
  final totalCount = count.values.fold<num>(0, (a, b) => a + b);
  if (rows.isNotEmpty) {
    rows.add([
      'TOTAL',
      '$totalCount',
      '$totalSell',
      '$totalCost',
      '${totalSell - totalCost}',
      pct(totalSell, totalSell - totalCost),
    ]);
  }
  return ReportTable(
    [keyHeader, 'Bookings', 'Selling', 'Cost', 'Profit', 'Margin %'],
    rows,
  );
}

ReportTable _cancellationTable(List<ConfirmedBooking> bookings) {
  return ReportTable(
    const [
      'Booking', 'Customer', 'Phone', 'Service(s)', 'Cancelled on',
      'By', 'Reason', 'Supplier penalty', 'Refund owed', 'Refund paid',
      'Still owed',
    ],
    [
      for (final b in bookings)
        [
          b.number,
          b.customerName,
          b.phone,
          [for (final c in b.components) bookingSpecFor(c.kind).label]
              .join(', '),
          _d(b.cancellation.at),
          b.cancellation.by,
          b.cancellation.reason,
          '${b.cancellation.penaltyPkr}',
          '${b.cancellation.refundDuePkr}',
          _d(b.cancellation.refundPaidAt),
          b.cancellation.refundOutstanding
              ? '${b.cancellation.refundDuePkr}'
              : '0',
        ],
    ],
  );
}

/// The filename a download lands under.
///
/// Dated, because an operator ends up with six of these in a Downloads
/// folder and `bookings.csv (3)` tells them nothing about which is
/// which.
String reportFileName(BookingReport report, ReportPeriod period,
    DateTime now) {
  final l = now.toLocal();
  final stamp = '${l.year}${l.month.toString().padLeft(2, '0')}'
      '${l.day.toString().padLeft(2, '0')}';
  final scope = period == ReportPeriod.any ? '' : '-${period.id}';
  return 'mavensfly-bookings-${report.id}$scope-$stamp.csv';
}

/// The line printed above a PDF table.
///
/// It states the filter and the count, because a report handed to
/// somebody else is read without the screen that produced it, and an
/// empty page is otherwise indistinguishable from a broken one.
String reportNote(
    BookingReport report, ReportPeriod period, int rows, DateTime now) {
  final scope =
      period == ReportPeriod.any ? '' : ' · ${period.label.toLowerCase()}';
  final l = now.toLocal();
  return '${report.blurb}$scope · $rows '
      '${rows == 1 ? 'row' : 'rows'} · generated '
      '${l.day.toString().padLeft(2, '0')}/'
      '${l.month.toString().padLeft(2, '0')}/${l.year}';
}

/// The Selling figure each invoiced booking contributes to a report.
///
/// REVENUE, not the grand total: the ledger posts a sale net of tax
/// (`InvoiceDoc.revenuePkr`, wave 12), because tax collected for the
/// government is not the agency's income at any point. The panel used
/// to feed `totalPkr` here, so Profit by Service, Day and Month
/// overstated sales and gross profit by every rupee of tax, and
/// disagreed with the P&L for the same month.
///
/// Cancelled invoices are excluded, exactly as the invoices screen
/// excludes them from its own totals: a void document must not become a
/// booking's Selling figure.
Map<String, num> invoiceSellingTotals(Iterable<InvoiceDoc> invoices) => {
      for (final i in invoices)
        if (i.status != 'cancelled') i.number: i.revenuePkr,
    };

/// What each invoiced booking has actually been paid, same exclusion.
Map<String, num> invoicePaidTotals(Iterable<InvoiceDoc> invoices) => {
      for (final i in invoices)
        if (i.status != 'cancelled') i.number: i.paidPkr,
    };

/// What each invoiced booking still OWES, same exclusion.
///
/// Taken from the model rather than subtracted in the report, because
/// the two figures the report had were measured differently: Selling is
/// `revenuePkr` (total MINUS tax) and Received is `paidPkr` (the
/// tax-INCLUSIVE cash that actually arrived). Subtracting one from the
/// other made a settled invoice look overpaid — a 100,000 + 5,000 tax
/// invoice, paid in full, printed Outstanding -5,000, and
/// lib/core/utils/format.dart calls a negative balance "an overpayment,
/// and a bookkeeping problem worth seeing". The report invented one on
/// every taxed invoice that was simply settled, and understated the
/// chase by the tax on every partly-paid one.
///
/// `balancePkr` is `totalPkr - paidPkr`: gross against gross, which is
/// also what the booking's own detail panel and the invoices screen
/// show, so the three now agree.
Map<String, num> invoiceOutstandingTotals(Iterable<InvoiceDoc> invoices) => {
      for (final i in invoices)
        if (i.status != 'cancelled') i.number: i.balancePkr,
    };
