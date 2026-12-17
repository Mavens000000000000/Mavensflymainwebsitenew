/// CRM Insights — the CEO's control tower.
///
/// Campaign-wise, department-wise and staff-wise performance over the
/// whole pipeline: who handled which lead, today's throughput, pending,
/// converted and lost counts, with Excel/PDF export for every table.
library;

import 'widgets/admin_responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';
import 'marketing_perf.dart';
import 'widgets/admin_ui.dart';
import 'widgets/app_table.dart';
import 'widgets/console_components.dart';

final _dayFmt = DateFormat('d MMM, h:mm a');

class AdminCrmInsights extends ConsumerStatefulWidget {
  const AdminCrmInsights({super.key});

  @override
  ConsumerState<AdminCrmInsights> createState() =>
      _AdminCrmInsightsState();
}

class _AdminCrmInsightsState extends ConsumerState<AdminCrmInsights> {
  /// Which breakdown table is on screen (layout restructure
  /// §2.17) — display only; the groupLeads data is unchanged.
  int _breakdown = 0;

  @override
  Widget build(BuildContext context) {
    final leadsAsync = ref.watch(leadsProvider);
    final activity = ref.watch(activityProvider).value ?? const [];
    final staff = ref.watch(staffListProvider).value ?? const [];
    return AsyncSection<List<Lead>>(
      value: leadsAsync,
      what: 'the CRM insights',
      onRetry: () => ref.invalidate(leadsProvider),
      builder: (leads) {
        final now = DateTime.now();
        final today0 = DateTime(now.year, now.month, now.day);

        // Campaign and source are TWO questions. Keying on
        // `campaign.isEmpty ? source : campaign` collapsed them into one
        // column, so "how is Meta doing against Google" could not be
        // asked at all: a source running five campaigns simply had no
        // row. They get a table each now.
        final byCampaign = groupLeads(leads, campaignOf, today0: today0);
        final bySource = groupLeads(leads, sourceOf, today0: today0);
        final byDept = groupLeads(leads, (l) => l.dept, today0: today0);
        final byStaff = groupLeads(
            leads.where((l) => l.assignedTo.isNotEmpty),
            (l) => l.assignedTo,
            today0: today0);
        final total = LeadPerf();
        for (final l in leads) {
          total.add(l, today0);
        }

        final handledToday = activity
            .where((a) =>
                a.at != null &&
                !a.at!.isBefore(today0) &&
                const {'status', 'note', 'assign', 'update', 'followup'}
                    .contains(a.action))
            .toList(growable: false);

        String staffName(String email) {
          for (final s in staff) {
            if (s.email == email && s.name.isNotEmpty) return s.name;
          }
          return email;
        }

        // Layout restructure (§2.17): KPI band (Conversion large +
        // counts), one breakdown table at a time behind a segmented
        // switch, activity beside the table on wide windows. Same
        // groupLeads data, same exports — display only.
        final breakdowns = <(String, String, Map<String, LeadPerf>,
            String Function(String))>[
          ('Campaign performance', 'Campaign', byCampaign, (k) => k),
          ('Source performance', 'Source', bySource, (k) => k),
          ('Department performance', 'Department', byDept,
              (k) => Department.byId(k).label),
          ('Staff performance', 'Staff member', byStaff, staffName),
        ];
        final (bTitle, bKey, bData, bDisplay) = breakdowns[_breakdown];
        final table = _perfTable(context, bTitle, bKey, bData, bDisplay);

        Widget activityPanel({required bool scrollable}) {
          final tiles = <Widget>[
            for (final a in handledToday.take(30))
              ListTile(
                dense: true,
                leading: Icon(Icons.bolt_outlined,
                    size: 16, color: cc.gold600),
                title: Text(a.summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall()
                        .copyWith(color: cc.textPrimary)),
                subtitle: Text(
                    '${staffName(a.byEmail)} · '
                    '${Department.byId(a.dept).label} · '
                    '${a.at == null ? '' : _dayFmt.format(a.at!)}',
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 10.5)),
              ),
          ];
          return AdminPanel(
            padding: const EdgeInsets.all(AppSpace.sm),
            child: handledToday.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(AppSpace.md),
                    child: EmptyState.noneExist(
                      icon: Icons.bolt_outlined,
                      title: 'No CRM activity yet today',
                      message:
                          'Status changes, notes and assignments '
                          'will appear here as the team works.',
                    ),
                  )
                : scrollable
                    ? ListView(children: tiles)
                    : Column(children: tiles),
          );
        }

        Widget activityBlock({required bool scrollable}) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('TEAM ACTIVITY — TODAY',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                const SizedBox(height: AppSpace.sm),
                if (scrollable)
                  Expanded(child: activityPanel(scrollable: true))
                else
                  activityPanel(scrollable: false),
              ],
            );

        return Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: TablePageColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionToolbar(
                title: 'CRM Insights',
                subtitle:
                    'Live performance across campaigns, departments '
                    'and staff — every lead accounted for.',
              ),
              const SizedBox(height: AppSpace.smd),
              _kpiBand(total, handledToday.length),
              const SizedBox(height: AppSpace.smd),
              SegmentedFilter(
                options: const [
                  SegmentedOption('Campaign'),
                  SegmentedOption('Source'),
                  SegmentedOption('Department'),
                  SegmentedOption('Staff'),
                ],
                selectedIndex: _breakdown,
                onChanged: (i) => setState(() => _breakdown = i),
              ),
              const SizedBox(height: AppSpace.smd),
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  if (box.maxWidth >= 1000) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 2, child: table),
                        const SizedBox(width: AppSpace.md),
                        SizedBox(
                          width: 340,
                          child: activityBlock(scrollable: true),
                        ),
                      ],
                    );
                  }
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        table,
                        const SizedBox(height: AppSpace.lg),
                        activityBlock(scrollable: false),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
        );
      },
    );
  }

  /// KPI band (layout restructure §2.17): Conversion — the insight
  /// — large, with Total/Today/Pending as counts; Converted, Lost
  /// and Actions today stay visible as smaller inline stats. Same
  /// seven numbers the StatCards read, one container, e1.
  Widget _kpiBand(LeadPerf total, int actionsToday) {
    Widget stat(String label, String value,
        {Color? color, bool large = false, String? caption}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label.toUpperCase(),
              style: AppType.eyebrow(color: cc.textTertiary)
                  .copyWith(fontSize: 10.5, letterSpacing: 1.1)),
          Text(value,
              style: AppType.price(color: color).copyWith(
                  fontSize: large ? 30 : 20,
                  height: 1.1,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          if (caption != null)
            Text(caption,
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11)),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Wrap(
        spacing: AppSpace.lg,
        runSpacing: AppSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          stat('Conversion', '${total.conversion.toStringAsFixed(1)}%',
              color: cc.gold600, large: true),
          stat('Total leads', '${total.total}'),
          stat('Today', '${total.today}'),
          stat('Pending', '${total.pending}', color: cc.ink500),
          stat('Converted', '${total.won}', color: cc.success),
          stat('Lost', '${total.lost}', color: cc.textTertiary),
          stat('Actions today', '$actionsToday',
              color: cc.ink800,
              caption: 'status changes, notes, assignments'),
        ],
      ),
    );
  }

  Widget _perfTable(
      BuildContext context,
      String title,
      String keyHeader,
      Map<String, LeadPerf> data,
      String Function(String) display) {
    // Ranked by money won, not by volume. Sorting on `total` put the
    // biggest bucket of cheap leads on top and buried the campaign that
    // brought three bookings worth two million — and the ordering of a
    // performance table IS the recommendation it makes.
    final entries = rankedByValue(data);
    final headers = [
      keyHeader, 'Total', 'Today', 'New', 'Working', 'Won', 'Lost',
      'Payment pending', 'Payment received', 'Conversion %',
      // Every column above this line is a COUNT. Without these, the
      // table could say "forty leads from that campaign" and could not
      // say whether it paid for itself.
      'Won (PKR)', 'Avg won (PKR)', 'Pipeline (PKR)',
    ];
    List<List<String>> rows() => [
          for (final e in entries)
            [
              display(e.key),
              '${e.value.total}',
              '${e.value.today}',
              '${e.value.fresh}',
              '${e.value.working}',
              '${e.value.won}',
              '${e.value.lost}',
              '${e.value.paymentPending}',
              '${e.value.paymentReceived}',
              e.value.conversion.toStringAsFixed(1),
              rsBare(e.value.wonPkr),
              rsBare(e.value.avgWonPkr),
              rsBare(e.value.pipelinePkr),
            ]
        ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: Text(title.toUpperCase(),
                  style: AppType.eyebrow(color: cc.textTertiary))),
          OutlinedButton.icon(
            icon: const Icon(Icons.grid_on, size: 16),
            label: const Text('Excel'),
            onPressed: () => exportSheet(
                'mavensfly-${title.toLowerCase().replaceAll(' ', '-')}.csv',
                headers,
                rows()),
          ),
          const SizedBox(width: AppSpace.sm),
          OutlinedButton.icon(
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('PDF'),
            onPressed: () =>
                runPdfGuarded(() => exportPdf(title, headers, rows())),
          ),
        ]),
        const SizedBox(height: AppSpace.xs),
        // The shared table (spec §3): sticky header, "Showing X–Y
        // of Z" pager, search, numeric sort, right-aligned tabular
        // money. No initial sort — rankedByValue's money order IS
        // the recommendation this table makes, and the table keeps
        // it until the operator sorts otherwise. Column text uses
        // the same expressions as rows() above, so the screen and
        // the CSV/PDF exports still cannot disagree about a number.
        AppTable<MapEntry<String, LeadPerf>>(
          stateKey: 'admin.crmInsights.$title',
          rows: entries,
          rowId: (e) => e.key,
          searchHint: 'Search ${keyHeader.toLowerCase()}…',
          stickyHeader: true,
          emptyTitle: 'No data yet',
          emptyHint: 'Leads will appear here as they arrive.',
          columns: [
            AppColumn<MapEntry<String, LeadPerf>>(
              id: 'key',
              label: keyHeader,
              text: (e) => display(e.key),
              flex: 2,
              cell: (ctx, e) => Text(display(e.key),
                  style: AppType.bodySmall().copyWith(
                      color: cc.textPrimary,
                      fontWeight: FontWeight.w600)),
            ),
            _countCol('total', 'Total', (p) => p.total),
            _countCol('today', 'Today', (p) => p.today),
            _countCol('fresh', 'New', (p) => p.fresh),
            _countCol('working', 'Working', (p) => p.working),
            _countCol('won', 'Won', (p) => p.won),
            _countCol('lost', 'Lost', (p) => p.lost),
            _countCol('paymentPending', 'Payment pending',
                (p) => p.paymentPending),
            _countCol('paymentReceived', 'Payment received',
                (p) => p.paymentReceived),
            AppColumn<MapEntry<String, LeadPerf>>(
              id: 'conversion',
              label: 'Conversion %',
              text: (e) => e.value.conversion.toStringAsFixed(1),
              numeric: true,
              sortKey: (e) => e.value.conversion,
            ),
            _moneyCol('wonPkr', 'Won (PKR)', (p) => p.wonPkr),
            _moneyCol('avgWonPkr', 'Avg won (PKR)', (p) => p.avgWonPkr),
            _moneyCol('pipelinePkr', 'Pipeline (PKR)',
                (p) => p.pipelinePkr),
          ],
        ),
      ],
    );
  }

  /// A count column: right-aligned, sorted by the number itself —
  /// never by its text, where "9" would outrank "40".
  AppColumn<MapEntry<String, LeadPerf>> _countCol(
          String id, String label, num Function(LeadPerf) pick) =>
      AppColumn<MapEntry<String, LeadPerf>>(
        id: id,
        label: label,
        text: (e) => '${pick(e.value)}',
        numeric: true,
        sortKey: (e) => pick(e.value),
      );

  /// A money column: comma-formatted via rsBare (the same text the
  /// exports write), sorted by the rupee value.
  AppColumn<MapEntry<String, LeadPerf>> _moneyCol(
          String id, String label, num Function(LeadPerf) pick) =>
      AppColumn<MapEntry<String, LeadPerf>>(
        id: id,
        label: label,
        text: (e) => rsBare(pick(e.value)),
        numeric: true,
        sortKey: (e) => pick(e.value),
      );
}
