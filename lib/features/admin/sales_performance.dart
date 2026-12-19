/// Sales by sale agent: what each sale agent sold, collected and is
/// still owed, and the profit on the sales whose cost Accounts has
/// confirmed.
///
/// Read from the invoices and bookings already in the console. Nothing
/// is estimated: a sale without a confirmed cost is counted under
/// "cost not confirmed" and contributes no profit.
///
/// Owner, 19 Dec 2026: Sales performance belongs to the sale agents, not
/// to whoever typed the invoice. An invoice counts for its sale agent
/// (`saleAgent`, or for an older invoice its maker if that person is a
/// sale agent today: lib/data/sale_agent.dart). Every sale agent opens
/// their own figures ("My sales performance"); the CEO, a system admin
/// and the head of Sales see the whole team, with the invoices nobody is
/// credited with under "Sale agent not set". Accounts no longer opens it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/dept_scope.dart';
import '../../data/models/permissions.dart';
import '../../data/quotation_agents.dart';
import '../../data/sale_agent.dart';
import 'admin_invoices.dart' show canEditInvoices, showInvoiceEditor;
import 'admin_providers.dart';
import 'booking_cost_providers.dart';
import 'booking_providers.dart';
import 'invoice_posting_queue.dart' show canPostLedger;
import 'quotation/quotation_conversion.dart';

enum PerfPeriod {
  today('Today'),
  week('This week'),
  month('This month'),
  lastMonth('Previous month'),
  year('This year'),
  custom('Custom dates');

  const PerfPeriod(this.label);
  final String label;
}

DateTime _pk(DateTime at) => at.toUtc().add(const Duration(hours: 5));

/// The Pakistan calendar days [from, to] of a period, both included.
(DateTime, DateTime) perfRange(PerfPeriod p, DateTime now) {
  final t = _pk(now);
  final today = DateTime.utc(t.year, t.month, t.day);
  return switch (p) {
    PerfPeriod.today || PerfPeriod.custom => (today, today),
    PerfPeriod.week => (
        today.subtract(Duration(days: today.weekday - 1)),
        today
      ),
    PerfPeriod.month => (DateTime.utc(t.year, t.month), today),
    PerfPeriod.lastMonth => (
        DateTime.utc(t.year, t.month - 1),
        DateTime.utc(t.year, t.month, 0)
      ),
    PerfPeriod.year => (DateTime.utc(t.year), today),
  };
}

/// What a booking cost, when Accounts has a cost on every live service;
/// null when any is missing.
num? confirmedBookingCost(ConfirmedBooking b) {
  final live = [
    for (final c in b.components)
      if (c.status != ComponentStatus.cancelled) c,
  ];
  if (live.isEmpty || live.any((c) => c.costPkr <= 0)) return null;
  return live.fold<num>(0, (s, c) => s + c.costPkr) +
      b.otherCosts.fold<num>(0, (s, c) => s + c.amountPkr);
}

/// A travel agent in a salesperson's figures.
class PerfAgent {
  PerfAgent(this.name);
  String name;

  /// The CEO linked this agent's account to the salesperson.
  bool linked = false;
  int invoices = 0;
  num salesPkr = 0;
  num collectedPkr = 0;
  num get outstandingPkr => salesPkr - collectedPkr;
}

/// The row of the invoices no sale agent is credited with: older
/// invoices whose maker is not a sale agent (team view only).
const kPerfNotSetKey = '-not-set-';

/// The row of the invoices saved as the office's own sale
/// ([kOfficeSaleLabel]; team view only).
const kPerfOfficeKey = '-office-';

class PerfRow {
  PerfRow(this.email, this.name, this.dept);

  /// The sale agent's address in lower case, or [kPerfNotSetKey] or
  /// [kPerfOfficeKey] for the two rows that are nobody's.
  final String email;

  /// True for the two rows that are nobody's.
  bool get unassigned => email == kPerfNotSetKey || email == kPerfOfficeKey;

  final String name;
  final String dept;
  int invoices = 0;
  num salesPkr = 0;
  num collectedPkr = 0;

  /// Sales whose cost is confirmed, that cost, and the profit on them.
  num costedSalesPkr = 0;
  num confirmedCostPkr = 0;

  /// Sales with no confirmed cost yet.
  num uncostedSalesPkr = 0;
  int uncostedInvoices = 0;
  final byService = <String, num>{};

  /// The travel agents this person dealt with or is linked to, by
  /// account id, and the invoices counted on this row.
  final agents = <String, PerfAgent>{};
  final docs = <InvoiceDoc>[];

  num get outstandingPkr => salesPkr - collectedPkr;
  num get confirmedProfitPkr => costedSalesPkr - confirmedCostPkr;
}

class PerfReport {
  PerfReport(this.rows, this.outsideLoaded, [this.costOf = const {}]);

  /// Confirmed cost by invoice number; absent or null when not confirmed.
  final Map<String, num?> costOf;

  /// Highest sales first.
  final List<PerfRow> rows;

  /// True when the period starts before the oldest invoice loaded, so
  /// earlier sales may be missing.
  final bool outsideLoaded;

  num get salesPkr => rows.fold<num>(0, (s, r) => s + r.salesPkr);
  num get collectedPkr => rows.fold<num>(0, (s, r) => s + r.collectedPkr);
  int get invoices => rows.fold<int>(0, (s, r) => s + r.invoices);
  num get confirmedProfitPkr =>
      rows.fold<num>(0, (s, r) => s + r.confirmedProfitPkr);
  num get confirmedCostPkr => rows.fold<num>(0, (s, r) => s + r.confirmedCostPkr);
  num get uncostedSalesPkr => rows.fold<num>(0, (s, r) => s + r.uncostedSalesPkr);
}

/// Builds the report. [bookings] may be empty for a login that cannot
/// read costs; every sale is then "cost not confirmed".
PerfReport salesPerformance(
  List<InvoiceDoc> invoices,
  List<ConfirmedBooking> bookings,
  List<StaffMember> staff, {
  required DateTime from,
  required DateTime to,
  String dept = '',
  String category = '',
  String employee = '',
  bool windowFull = false,
  Map<String, num> ledgerCosts = const {},
  List<Party> parties = const [],
}) {
  final partyOf = {for (final p in parties) p.id: p};
  // A cost Accounts posted against the invoice is the cost. Without
  // one, a booking with a cost on every service stands in.
  final cost = <String, num?>{
    for (final b in bookings)
      if (b.invoiceNumber.isNotEmpty && b.stage != BookingStage.cancelled)
        b.invoiceNumber: confirmedBookingCost(b),
    ...ledgerCosts,
  };
  final people = staffByEmailOf(staff);
  final only = saleAgentKey(employee);
  final rows = <String, PerfRow>{};
  DateTime? oldest;
  for (final i in invoices) {
    final at = i.createdAt;
    if (at == null) continue;
    final p = _pk(at);
    final day = DateTime.utc(p.year, p.month, p.day);
    if (oldest == null || day.isBefore(oldest)) oldest = day;
    if (i.kind != 'invoice' || i.status == 'cancelled') continue;
    if (day.isBefore(from) || day.isAfter(to)) continue;
    if (dept.isNotEmpty && i.dept != dept) continue;
    if (category.isNotEmpty && serviceCategoryOf(i.dept) != category) continue;
    // Whom the sale counts for: its sale agent; an older invoice, its
    // maker if that person is a sale agent today. Never the login that
    // typed it just because it typed it (owner, 19 Dec 2026).
    final agent = effectiveSaleAgent(i, people);
    final email = agent.isNotEmpty
        ? agent
        : isOfficeSale(i)
            ? kPerfOfficeKey
            : kPerfNotSetKey;
    if (only.isNotEmpty && email != only) continue;
    final who = people[email];
    final r = rows.putIfAbsent(
        email,
        () => PerfRow(
            email,
            switch (email) {
              kPerfNotSetKey => kSaleAgentNotSetLabel,
              kPerfOfficeKey => kOfficeSaleLabel,
              _ => who == null || who.name.trim().isEmpty ? email : who.name,
            },
            who == null ? '' : who.department.label));
    r.invoices++;
    r.docs.add(i);
    final paid = i.paidPkr > i.totalPkr ? i.totalPkr : i.paidPkr;
    if (i.agentId.isNotEmpty) {
      final a = r.agents.putIfAbsent(
          i.agentId,
          () => PerfAgent(partyOf[i.agentId]?.name ??
              (i.agencyName.trim().isNotEmpty
                  ? i.agencyName.trim()
                  : i.customerName)));
      a.invoices++;
      a.salesPkr += i.revenuePkr;
      a.collectedPkr += paid;
    }
    r.salesPkr += i.revenuePkr;
    r.collectedPkr += i.paidPkr > i.totalPkr ? i.totalPkr : i.paidPkr;
    final service = i.serviceCategory.trim().isNotEmpty
        ? i.serviceCategory.trim()
        : serviceCategoryLabel(i.dept);
    r.byService[service] = (r.byService[service] ?? 0) + i.revenuePkr;
    final c = cost[i.number];
    if (c == null) {
      r.uncostedSalesPkr += i.revenuePkr;
      r.uncostedInvoices++;
    } else {
      r.costedSalesPkr += i.revenuePkr;
      r.confirmedCostPkr += c;
    }
  }
  // Every agent the CEO linked to a sale agent is on that person's
  // row, with or without a sale in the period. A link to somebody who
  // is not a sale agent (Accounts, or a person who has left) makes no
  // row: Sales performance is the sale agents'.
  for (final p in parties) {
    final email = saleAgentKey(p.salesAgent);
    if (p.type != 'agent' || !p.enabled || email.isEmpty) continue;
    if (only.isNotEmpty && email != only) continue;
    final who = people[email];
    if (!isSaleAgent(who)) continue;
    rows
        .putIfAbsent(
            email,
            () => PerfRow(email, who!.name.trim().isEmpty ? email : who.name,
                who.department.label))
        .agents
        .putIfAbsent(p.id, () => PerfAgent(p.name))
        .linked = true;
  }
  // The sale agents by sales, highest first; the two rows that are
  // nobody's after them, so the ranking is the sale agents' alone and
  // the totals still add up to every sale.
  final ranked = [
    for (final r in rows.values)
      if (!r.unassigned) r,
  ]..sort((a, b) => b.salesPkr.compareTo(a.salesPkr));
  return PerfReport(
      [
        ...ranked,
        for (final k in const [kPerfNotSetKey, kPerfOfficeKey])
          if (rows[k] != null) rows[k]!,
      ],
      windowFull && oldest != null && from.isBefore(oldest),
      cost);
}

/// The travel agent accounts and the sale agent the CEO linked to each,
/// from the API (`/admin/quotation-agents`). The `parties` collection is
/// open to Accounts and the CEO only, so without this a sale agent's own
/// view, the head of Sales' view and a system admin's would show none of
/// the agents linked to them.
final perfAgentLinksProvider =
    FutureProvider.autoDispose<List<Party>>((ref) async {
  final list = await fetchQuotationAgents();
  return [
    for (final a in list)
      if (a.id.isNotEmpty)
        Party(id: a.id, name: a.name, type: 'agent', salesAgent: a.salesAgent),
  ];
});

/// The long column headings, on two lines on screen.
const _twoLines = {
  'Travel agents': 'Travel\nagents',
  'Confirmed cost': 'Confirmed\ncost',
  'Confirmed profit': 'Confirmed\nprofit',
  'Sales with cost not confirmed': 'Sales with cost\nnot confirmed',
};

/// Whether [me] may open Sales performance at all: the team view
/// ([canSeeTeamSalesPerformance]) or their own ([canSeeOwnSalesPerformance]).
/// Accounts & Finance does not (owner, 19 Dec 2026).
bool canSeeSalesPerformance(StaffMember? me) =>
    canSeeTeamSalesPerformance(me) || canSeeOwnSalesPerformance(me);

/// Opens the report: the team view for the CEO, a system admin and the
/// head of Sales; with [onlyMe], or for any other sale agent, the
/// sale agent's own figures ("My sales performance").
Future<void> showSalesPerformance(BuildContext context,
        {bool onlyMe = false}) =>
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpace.md),
        child: ConstrainedBox(
          // Wide enough for every column, the costs included, on a
          // laptop screen; narrower screens scroll the table sideways.
          constraints: const BoxConstraints(maxWidth: 1400, maxHeight: 860),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: SalesPerformanceView(onlyMe: onlyMe),
          ),
        ),
      ),
    );

class SalesPerformanceView extends ConsumerStatefulWidget {
  const SalesPerformanceView({super.key, this.now, this.onlyMe = false});
  final DateTime? now;

  /// "My sales performance": the signed-in sale agent's own figures, no
  /// other person and no "Sale agent not set" row. A login that may not
  /// see the team gets this view whatever is asked.
  final bool onlyMe;

  @override
  ConsumerState<SalesPerformanceView> createState() => _PerfState();
}

class _PerfState extends ConsumerState<SalesPerformanceView> {
  var _period = PerfPeriod.month;
  DateTimeRange? _custom;
  String _dept = '';
  String _employee = '';

  /// The employee whose invoices and agents are opened below the table.
  String? _open;

  String _d(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final self = ref.watch(staffSelfProvider);
    final me = self.value;
    // The whole team: the CEO office, a system admin and the head of
    // Sales. Every other sale agent: their own figures, whatever was
    // asked for. Anybody else (Accounts, HR...): nothing.
    final team = !widget.onlyMe && canSeeTeamSalesPerformance(me);
    final own = !team && canSeeOwnSalesPerformance(me);
    if (!team && !own) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Expanded(
                child: Text('Sales performance', style: AppType.h2Page())),
            IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.maybePop(context),
            ),
          ]),
          if (self.isLoading && me == null)
            const LinearProgressIndicator(minHeight: 2)
          else
            Text(
                'Sales performance is for the sale agents, the CEO and the '
                'head of Sales.',
                key: const ValueKey('perf-not-for-you'),
                style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      );
    }
    final mine = own ? saleAgentKey(me!.email) : '';
    // Costs and profit here are a report: the CEO, and whoever the CEO
    // ticked for profit in reports.
    final showCosts = canSeeProfitReports(me) &&
        (canSeeBookingCosts(me) || me?.department == Department.superAdmin);
    final invoices = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final bookings = showCosts
        ? watchCostedBookings(
            ref,
            ref.watch(confirmedBookingsProvider).value ??
                const <ConfirmedBooking>[])
        : const <ConfirmedBooking>[];
    final staff = ref.watch(staffListProvider).value ?? const <StaffMember>[];
    var (from, to) = perfRange(_period, now);
    if (_period == PerfPeriod.custom && _custom != null) {
      from = DateTime.utc(
          _custom!.start.year, _custom!.start.month, _custom!.start.day);
      to = DateTime.utc(_custom!.end.year, _custom!.end.month, _custom!.end.day);
    }
    // The agents the CEO linked to each sale agent: the accounts
    // themselves for a login that reads them (Accounts, the CEO), the
    // API's list for everyone else.
    final readsParties = me != null &&
        (me.worksAccounts || me.department == Department.superAdmin);
    final parties = readsParties
        ? ref.watch(partiesProvider).value ?? const <Party>[]
        : ref.watch(perfAgentLinksProvider).value ?? const <Party>[];
    // A team view built from a partial feed: the head of Sales reads the
    // Sales department's invoices and their own only (the rules), so the
    // screen says so instead of passing those totals off as the team's.
    final partial = team && !(viewScopeOf(me)?.all ?? false);
    final report = salesPerformance(invoices, bookings, staff,
        parties: parties,
        ledgerCosts: showCosts && canPostLedger(me)
            ? ledgerCostByInvoice(
                ref.watch(finTxnsProvider).value ?? const <FinTxn>[])
            : const {},
        from: from,
        to: to,
        category: _dept,
        employee: own ? mine : _employee,
        windowFull: invoices.length >= ref.watch(invoicesWindowProvider));
    // The filter offers the sale agents by name, then the two rows that
    // are nobody's.
    final sellers = [
      for (final s in saleAgentsOf(staff))
        (saleAgentKey(s.email), s.name.trim().isEmpty ? s.email : s.name),
      (kPerfNotSetKey, kSaleAgentNotSetLabel),
      (kPerfOfficeKey, kOfficeSaleLabel),
    ];
    if (_employee.isNotEmpty && !sellers.any((e) => e.$1 == _employee)) {
      sellers.add((_employee, _employee));
    }
    // Setting the sale agent of an invoice that has none: whoever may
    // edit invoices and choose a sale agent (the CEO, a system admin). The
    // head of Sales is a sale agent, locked to themselves in the editor,
    // so they get no button that leads nowhere.
    final canOpen = team && canEditInvoices(me) && mayChooseSaleAgent(me);
    // No rank in "My sales performance": one row ranks nothing.
    final headers = [
      if (!own) 'Rank',
      'Sale agent', 'Department', 'Travel agents', 'Invoices', 'Sales',
      'Collected', 'Outstanding', //
      if (showCosts) ...[
        'Confirmed cost', 'Confirmed profit', 'Sales with cost not confirmed', //
      ],
    ];
    final nameColumn = own ? 0 : 1;
    List<String> cells(int i, PerfRow r, {bool money = true}) {
      String m(num v) => money ? moneyPkr(v) : '$v';
      return [
        if (!own) r.unassigned ? '' : '${i + 1}',
        r.name, r.dept, '${r.agents.length}',
        '${r.invoices}',
        m(r.salesPkr),
        m(r.collectedPkr), m(r.outstandingPkr), //
        if (showCosts) ...[
          m(r.confirmedCostPkr),
          m(r.confirmedProfitPkr),
          '${m(r.uncostedSalesPkr)}${money ? ' (${r.uncostedInvoices})' : ''}',
        ],
      ];
    }

    Widget fact(String label, String value, {Color? colour}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
            Text(value,
                style: AppType.body(color: colour ?? cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: Text(
                  own ? 'My sales performance' : 'Sales performance by sale agent',
                  key: const ValueKey('perf-title'),
                  style: AppType.h2Page())),
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.maybePop(context),
          ),
        ]),
        Text(
            own
                ? 'The invoices credited to you as sale agent, ${_d(from)} '
                    'to ${_d(to)} (Pakistan dates). Sales exclude tax and '
                    'cancelled invoices. Press your row for your travel '
                    'agents and invoices.'
                : 'The invoices credited to each sale agent, ${_d(from)} to '
                    '${_d(to)} (Pakistan dates). Sales exclude tax and '
                    'cancelled invoices. An invoice with no sale agent is '
                    'under "$kSaleAgentNotSetLabel"'
                    '${canOpen ? ': open it and choose its sale agent' : ''}'
                    '. Press a row for that person\'s travel agents and '
                    'invoices.',
            key: const ValueKey('perf-range'),
            style: AppType.bodySmall(color: cc.textSecondary)),
        if (partial)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(
                'Your login opens the Sales department\'s invoices and your '
                'own, so these figures count those only. Sale agents of '
                'the other desks (Umrah, Visa and the rest), and sales '
                'another desk raised for a Sales agent, are not in them. '
                'The CEO\'s view counts every sale agent.',
                key: const ValueKey('perf-scope-note'),
                style: AppType.bodySmall(color: cc.warning)),
          ),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<PerfPeriod>(
                key: const ValueKey('perf-period'),
                initialValue: _period,
                isDense: true,
                // The longest period name fits whatever the theme's
                // padding (it overflowed under the plain theme).
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Period', isDense: true),
                items: [
                  for (final p in PerfPeriod.values)
                    DropdownMenuItem(value: p, child: Text(p.label)),
                ],
                onChanged: (p) async {
                  if (p == PerfPeriod.custom) {
                    final picked = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(now.year + 1));
                    if (picked == null) return;
                    _custom = picked;
                  }
                  setState(() => _period = p ?? _period);
                },
              ),
            ),
            SizedBox(
              width: 210,
              child: DropdownButtonFormField<String>(
                key: const ValueKey('perf-dept'),
                initialValue: _dept,
                isDense: true,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Service category', isDense: true),
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('All categories')),
                  for (final c in kServiceCategories.entries)
                    DropdownMenuItem(value: c.key, child: Text(c.value)),
                ],
                onChanged: (v) => setState(() => _dept = v ?? ''),
              ),
            ),
            // The sale agent's own view is locked to them: no one
            // else to choose.
            if (team)
              SizedBox(
                width: 260,
                child: DropdownButtonFormField<String>(
                  key: const ValueKey('perf-employee'),
                  initialValue: _employee,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Sale agent', isDense: true),
                  items: [
                    const DropdownMenuItem(
                        value: '', child: Text('All sale agents')),
                    for (final (v, label) in sellers)
                      DropdownMenuItem(
                          value: v,
                          child:
                              Text(label, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _employee = v ?? ''),
                ),
              ),
            OutlinedButton.icon(
              key: const ValueKey('perf-conversion'),
              icon: const Icon(Icons.swap_horiz, size: 16),
              label: const Text('Quotation conversion'),
              onPressed: () =>
                  showQuotationConversion(context, from: _d(from), to: _d(to)),
            ),
            OutlinedButton.icon(
              key: const ValueKey('perf-export'),
              icon: const Icon(Icons.grid_on, size: 16),
              label: const Text('Excel'),
              onPressed: report.rows.isEmpty
                  ? () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Nothing to export: no rows match.')))
                  : () => exportSheet(
                        'sales-performance-${_d(from)}-to-${_d(to)}.xlsx',
                        headers,
                        [
                          for (final (i, r) in report.rows.indexed)
                            cells(i, r, money: false),
                        ],
                        title: 'Sales performance ${_d(from)} to ${_d(to)}'),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        Wrap(spacing: AppSpace.xl, runSpacing: AppSpace.sm, children: [
          fact('Sales', moneyPkr(report.salesPkr)),
          fact('Invoices', '${report.invoices}'),
          fact('Collected', moneyPkr(report.collectedPkr)),
          fact('Outstanding', moneyPkr(report.salesPkr - report.collectedPkr),
              colour: report.salesPkr > report.collectedPkr ? cc.warning : null),
          if (showCosts) ...[
            fact('Confirmed cost', moneyPkr(report.confirmedCostPkr)),
            fact('Confirmed profit', moneyPkr(report.confirmedProfitPkr),
                colour:
                    report.confirmedProfitPkr < 0 ? cc.error : cc.success),
            fact('Sales with cost not confirmed',
                moneyPkr(report.uncostedSalesPkr),
                colour: report.uncostedSalesPkr > 0 ? cc.warning : null),
          ],
        ]),
        if (showCosts)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(
                'Profit is counted only where Accounts posted the cost on '
                'the invoice, or its booking has a cost on every service. '
                'Nothing is estimated.',
                style: AppType.bodySmall(color: cc.textTertiary)),
          ),
        if (report.outsideLoaded)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(
                'This period starts before the oldest of the '
                '${invoices.length} invoices loaded, so earlier sales are '
                'missing. Open Invoices and press "Load more" to include '
                'them.',
                key: const ValueKey('perf-window-warning'),
                style: AppType.bodySmall(color: cc.error)),
          ),
        const SizedBox(height: AppSpace.sm),
        Expanded(
          child: report.rows.isEmpty
              ? Text(
                  own
                      ? 'No invoice is credited to you in this period.'
                      : 'No invoices were raised in this period.',
                  key: const ValueKey('perf-empty'),
                  style: AppType.bodySmall(color: cc.textSecondary))
              : ListView(children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      showCheckboxColumn: false,
                      // Narrower gaps, so Sales, Collected and Outstanding
                      // (and the cost columns) fit the dialog's width.
                      columnSpacing: 20,
                      horizontalMargin: 12,
                      headingRowHeight: 44,
                      dataRowMinHeight: 40,
                      dataRowMaxHeight: 56,
                      columns: [
                        for (final h in headers)
                          DataColumn(
                              // The long headings on two lines on screen;
                              // the Excel keeps them whole.
                              label: Text(_twoLines[h] ?? h,
                                  style: AppType.bodySmall(
                                          color: cc.textSecondary)
                                      .copyWith(fontWeight: FontWeight.w600))),
                      ],
                      rows: [
                        for (final (i, r) in report.rows.indexed)
                          DataRow(
                              key: ValueKey('perf-row-${r.email}'),
                              selected: _open == r.email,
                              onSelectChanged: (_) => setState(() => _open =
                                  _open == r.email ? null : r.email),
                              cells: [
                            for (final (j, c) in cells(i, r).indexed)
                              DataCell(j == nameColumn
                                  ? Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(c,
                                            style: AppType.bodySmall(
                                                color: cc.textPrimary)),
                                        ConstrainedBox(
                                          // The services under the name
                                          // never widen the column.
                                          constraints: const BoxConstraints(
                                              maxWidth: 250),
                                          child: Text(
                                              (r.byService.entries.toList()
                                                    ..sort((a, b) => b.value
                                                        .compareTo(a.value)))
                                                  .take(3)
                                                  .map((e) =>
                                                      '${e.key} ${moneyPkr(e.value)}')
                                                  .join(' · '),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppType.bodySmall(
                                                      color: cc.textTertiary)
                                                  .copyWith(fontSize: 11)),
                                        ),
                                      ],
                                    )
                                  : Text(c,
                                      style: AppType.bodySmall(
                                          color: cc.textPrimary))),
                          ]),
                      ],
                    ),
                  ),
                  for (final r in report.rows)
                    if (r.email == _open)
                      _PerfDetail(r,
                          costOf: showCosts ? report.costOf : null,
                          // The CEO sets the sale agent of an invoice
                          // that has none, in the invoice itself.
                          onOpen: canOpen && r.email == kPerfNotSetKey
                              ? (d) => showInvoiceEditor(
                                  context, ProviderScope.containerOf(context),
                                  existing: d, partyType: d.partyType)
                              : null),
                ]),
        ),
      ],
    );
  }
}


/// One person's travel agents and invoices.
class _PerfDetail extends StatelessWidget {
  const _PerfDetail(this.row, {this.costOf, this.onOpen});
  final PerfRow row;

  /// Given for the logins that may read costs: adds the profit column.
  final Map<String, num?>? costOf;

  /// Given on the "Sale agent not set" row for a login that may edit
  /// invoices: a button that opens the invoice to choose its sale agent.
  final void Function(InvoiceDoc invoice)? onOpen;

  @override
  Widget build(BuildContext context) {
    Text head(String v) => Text(v,
        style: AppType.bodySmall(color: cc.textSecondary)
            .copyWith(fontWeight: FontWeight.w600));
    Text cell(String v, {Color? c, bool bold = false}) => Text(v,
        style: AppType.bodySmall(color: c ?? cc.textPrimary)
            .copyWith(fontWeight: bold ? FontWeight.w700 : null));
    final agents = row.agents.values.toList()
      ..sort((a, b) => b.salesPkr.compareTo(a.salesPkr));
    final docs = [...row.docs]
      ..sort((a, b) => (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000)));
    Widget table(List<String> heads, List<List<Widget>> rows) =>
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 28,
            horizontalMargin: 12,
            headingRowHeight: 32,
            dataRowMinHeight: 34,
            dataRowMaxHeight: 40,
            columns: [for (final h in heads) DataColumn(label: head(h))],
            rows: [
              for (final r in rows)
                DataRow(cells: [for (final c in r) DataCell(c)]),
            ],
          ),
        );
    return Container(
      key: ValueKey('perf-detail-${row.email}'),
      margin: const EdgeInsets.only(top: AppSpace.md),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.mist.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(row.name, style: AppType.h3().copyWith(fontSize: 15)),
          Text(
              '${row.invoices} invoice${row.invoices == 1 ? '' : 's'} · '
              'sales ${moneyPkr(row.salesPkr)} · collected '
              '${moneyPkr(row.collectedPkr)} · outstanding '
              '${moneyPkr(row.outstandingPkr)}',
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: AppSpace.sm),
          Text('TRAVEL AGENTS', style: AppType.eyebrow(color: cc.textTertiary)),
          if (agents.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: cell(
                  row.unassigned
                      ? 'None of these invoices names a sale agent.'
                      : 'No travel agent is linked to this person and none '
                          'was invoiced in this period.',
                  c: cc.textSecondary),
            )
          else
            table([
              'Travel agent', 'Linked by CEO', 'Invoices', 'Sales', //
              'Collected', 'Outstanding',
            ], [
              for (final a in agents)
                [
                  cell(a.name, bold: true),
                  cell(a.linked ? 'Yes' : 'No',
                      c: a.linked ? cc.success : cc.textTertiary),
                  cell('${a.invoices}'),
                  cell(moneyPkr(a.salesPkr)),
                  cell(moneyPkr(a.collectedPkr)),
                  cell(moneyPkr(a.outstandingPkr),
                      c: a.outstandingPkr > 0 ? cc.warning : null),
                ],
            ]),
          const SizedBox(height: AppSpace.sm),
          Text('INVOICES', style: AppType.eyebrow(color: cc.textTertiary)),
          if (docs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: cell('No invoice in this period.', c: cc.textSecondary),
            )
          else
            table([
              'Invoice', 'Customer or agent', 'Total', 'Paid', 'Balance', //
              if (costOf != null) 'Profit',
              // Last, so the figures before it are never pushed off.
              if (onOpen != null) 'Sale agent',
            ], [
              for (final d in docs)
                [
                  cell(d.number, bold: true),
                  cell(d.agencyName.trim().isNotEmpty
                      ? d.agencyName
                      : d.customerName),
                  cell(moneyPkr(d.totalPkr)),
                  cell(moneyPkr(d.paidPkr)),
                  cell(moneyPkr(d.balancePkr),
                      c: d.balancePkr > 0 ? cc.warning : null),
                  if (costOf != null)
                    costOf![d.number] == null
                        ? cell('Cost not confirmed', c: cc.textTertiary)
                        : cell(moneyPkr(d.revenuePkr - costOf![d.number]!),
                            bold: true,
                            c: d.revenuePkr - costOf![d.number]! < 0
                                ? cc.error
                                : cc.success),
                  if (onOpen != null)
                    TextButton(
                      key: ValueKey('perf-set-agent-${d.number}'),
                      onPressed: () => onOpen!(d),
                      child: const Text('Set sale agent'),
                    ),
                ],
            ]),
        ],
      ),
    );
  }
}
