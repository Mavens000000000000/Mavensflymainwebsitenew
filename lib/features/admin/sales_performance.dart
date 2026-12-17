/// Sales by employee: what each person invoiced, collected and is still
/// owed, and the profit on the sales whose cost Accounts has confirmed.
///
/// Read from the invoices and bookings already in the console. Nothing
/// is estimated: a sale without a confirmed cost is counted under
/// "cost not confirmed" and contributes no profit.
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
import '../../data/models/permissions.dart';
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

class PerfRow {
  PerfRow(this.email, this.name, this.dept);
  final String email;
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
  final people = {for (final s in staff) s.email.toLowerCase(): s};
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
    final email = i.createdBy.trim().toLowerCase();
    if (employee.isNotEmpty && email != employee.toLowerCase()) continue;
    final who = people[email];
    final r = rows.putIfAbsent(
        email,
        () => PerfRow(
            email,
            who?.name ?? (email.isEmpty ? 'Not recorded' : email),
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
  // Every agent the CEO linked to a salesperson is on that person's
  // row, with or without a sale in the period.
  for (final p in parties) {
    final email = p.salesAgent.trim().toLowerCase();
    if (p.type != 'agent' || !p.enabled || email.isEmpty) continue;
    if (employee.isNotEmpty && email != employee.toLowerCase()) continue;
    final who = people[email];
    rows
        .putIfAbsent(
            email,
            () => PerfRow(email, who?.name ?? email,
                who == null ? '' : who.department.label))
        .agents
        .putIfAbsent(p.id, () => PerfAgent(p.name))
        .linked = true;
  }
  return PerfReport(
      rows.values.toList()..sort((a, b) => b.salesPkr.compareTo(a.salesPkr)),
      windowFull && oldest != null && from.isBefore(oldest),
      cost);
}

/// The CEO office and anyone given accounts reports.
bool canSeeSalesPerformance(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin ||
        me.role == StaffRole.systemAdmin.id ||
        staffCan(me, 'accounts.reports'));

Future<void> showSalesPerformance(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpace.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180, maxHeight: 860),
          child: const Padding(
            padding: EdgeInsets.all(AppSpace.md),
            child: SalesPerformanceView(),
          ),
        ),
      ),
    );

class SalesPerformanceView extends ConsumerStatefulWidget {
  const SalesPerformanceView({super.key, this.now});
  final DateTime? now;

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
    final me = ref.watch(staffSelfProvider).value;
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
    final report = salesPerformance(invoices, bookings, staff,
        parties: ref.watch(partiesProvider).value ?? const <Party>[],
        ledgerCosts: showCosts && canPostLedger(me)
            ? ledgerCostByInvoice(
                ref.watch(finTxnsProvider).value ?? const <FinTxn>[])
            : const {},
        from: from,
        to: to,
        category: _dept,
        employee: _employee,
        windowFull: invoices.length >= ref.watch(invoicesWindowProvider));
    final sellers = {
      for (final i in invoices)
        if (i.createdBy.trim().isNotEmpty) i.createdBy.trim().toLowerCase(),
    }.toList()
      ..sort();
    final headers = [
      'Rank', 'Employee', 'Department', 'Travel agents', 'Invoices', 'Sales',
      'Collected', 'Outstanding', //
      if (showCosts) ...[
        'Confirmed cost', 'Confirmed profit', 'Sales with cost not confirmed', //
      ],
    ];
    List<String> cells(int i, PerfRow r, {bool money = true}) {
      String m(num v) => money ? moneyPkr(v) : '$v';
      return [
        '${i + 1}', r.name, r.dept, '${r.agents.length}', '${r.invoices}',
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
              child: Text('Sales performance by employee',
                  style: AppType.h2Page())),
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.maybePop(context),
          ),
        ]),
        Text(
            'From the invoices each person dealt with, ${_d(from)} to '
            '${_d(to)} (Pakistan dates). Sales exclude tax and cancelled '
            'invoices. Press a row for that person\'s travel agents and '
            'invoices.',
            key: const ValueKey('perf-range'),
            style: AppType.bodySmall(color: cc.textSecondary)),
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
            SizedBox(
              width: 260,
              child: DropdownButtonFormField<String>(
                key: const ValueKey('perf-employee'),
                initialValue: _employee,
                isDense: true,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Employee', isDense: true),
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('All employees')),
                  for (final e in sellers)
                    DropdownMenuItem(
                        value: e,
                        child: Text(e, overflow: TextOverflow.ellipsis)),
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
              ? Text('No invoices were raised in this period.',
                  style: AppType.bodySmall(color: cc.textSecondary))
              : ListView(children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      showCheckboxColumn: false,
                      headingRowHeight: 36,
                      dataRowMinHeight: 40,
                      dataRowMaxHeight: 56,
                      columns: [
                        for (final h in headers)
                          DataColumn(
                              label: Text(h,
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
                              DataCell(j == 1
                                  ? Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(c,
                                            style: AppType.bodySmall(
                                                color: cc.textPrimary)),
                                        Text(
                                            (r.byService.entries.toList()
                                                  ..sort((a, b) =>
                                                      b.value.compareTo(a.value)))
                                                .take(3)
                                                .map((e) =>
                                                    '${e.key} ${moneyPkr(e.value)}')
                                                .join(' · '),
                                            style: AppType.bodySmall(
                                                    color: cc.textTertiary)
                                                .copyWith(fontSize: 11)),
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
                          costOf: showCosts ? report.costOf : null),
                ]),
        ),
      ],
    );
  }
}


/// One person's travel agents and invoices.
class _PerfDetail extends StatelessWidget {
  const _PerfDetail(this.row, {this.costOf});
  final PerfRow row;

  /// Given for the logins that may read costs: adds the profit column.
  final Map<String, num?>? costOf;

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
                  'No travel agent is linked to this person and none was '
                  'invoiced in this period.',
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
                ],
            ]),
        ],
      ),
    );
  }
}
