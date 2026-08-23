/// CRM Insights — the CEO's control tower.
///
/// Campaign-wise, department-wise and staff-wise performance over the
/// whole pipeline: who handled which lead, today's throughput, pending,
/// converted and lost counts, with Excel/PDF export for every table.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';
import 'marketing_perf.dart';
import 'widgets/admin_ui.dart';

final _dayFmt = DateFormat('d MMM, h:mm a');

class AdminCrmInsights extends ConsumerWidget {
  const AdminCrmInsights({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionToolbar(
                title: 'CRM Insights',
                subtitle:
                    'Live performance across campaigns, departments '
                    'and staff — every lead accounted for.',
              ),
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.sm + 4,
                runSpacing: AppSpace.sm + 4,
                children: [
                  StatCard(
                      label: 'Total leads',
                      value: '${total.total}',
                      icon: Icons.people_alt_outlined),
                  StatCard(
                      label: 'Today',
                      value: '${total.today}',
                      icon: Icons.today_outlined),
                  StatCard(
                      label: 'Pending',
                      value: '${total.pending}',
                      icon: Icons.pending_actions_outlined,
                      color: AppColors.ink500),
                  StatCard(
                      label: 'Converted',
                      value: '${total.won}',
                      icon: Icons.emoji_events_outlined,
                      color: AppColors.success),
                  StatCard(
                      label: 'Lost',
                      value: '${total.lost}',
                      icon: Icons.trending_down,
                      color: AppColors.textTertiary),
                  StatCard(
                      label: 'Conversion',
                      value:
                          '${total.conversion.toStringAsFixed(1)}%',
                      icon: Icons.percent,
                      color: AppColors.gold600),
                  StatCard(
                      label: 'Actions today',
                      value: '${handledToday.length}',
                      icon: Icons.bolt_outlined,
                      color: AppColors.ink800,
                      caption: 'status changes, notes, assignments'),
                ],
              ),
              const SizedBox(height: AppSpace.lg),
              _perfTable(context, 'Campaign performance', 'Campaign',
                  byCampaign, (k) => k),
              const SizedBox(height: AppSpace.lg),
              _perfTable(context, 'Source performance', 'Source',
                  bySource, (k) => k),
              const SizedBox(height: AppSpace.lg),
              _perfTable(context, 'Department performance', 'Department',
                  byDept, (k) => Department.byId(k).label),
              const SizedBox(height: AppSpace.lg),
              _perfTable(context, 'Staff performance', 'Staff member',
                  byStaff, staffName),
              const SizedBox(height: AppSpace.lg),
              Text('TEAM ACTIVITY — TODAY',
                  style: AppType.eyebrow(color: AppColors.gold600)),
              const SizedBox(height: AppSpace.sm),
              AdminPanel(
                padding: const EdgeInsets.all(AppSpace.sm),
                child: handledToday.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(AppSpace.md),
                        child: Text('No CRM activity yet today.',
                            style: AppType.bodySmall()),
                      )
                    : Column(children: [
                        for (final a in handledToday.take(30))
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.bolt_outlined,
                                size: 16, color: AppColors.gold600),
                            title: Text(a.summary,
                                style: AppType.bodySmall().copyWith(
                                    color: AppColors.textPrimary)),
                            subtitle: Text(
                                '${staffName(a.byEmail)} · '
                                '${Department.byId(a.dept).label} · '
                                '${a.at == null ? '' : _dayFmt.format(a.at!)}',
                                style: AppType.bodySmall(
                                        color: AppColors.textTertiary)
                                    .copyWith(fontSize: 10.5)),
                          ),
                      ]),
              ),
            ],
          ),
        );
      },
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
                  style: AppType.eyebrow(color: AppColors.gold600))),
          IconButton(
            tooltip: 'Export Excel',
            icon: const Icon(Icons.grid_on, size: 16),
            onPressed: () => exportSheet(
                'mavensfly-${title.toLowerCase().replaceAll(' ', '-')}.csv',
                headers,
                rows()),
          ),
          IconButton(
            tooltip: 'Export PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            onPressed: () => exportPdf(title, headers, rows()),
          ),
        ]),
        const SizedBox(height: AppSpace.xs),
        AdminPanel(
          child: entries.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Text('No data yet.',
                      style: AppType.bodySmall()),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 38,
                    dataRowMinHeight: 34,
                    dataRowMaxHeight: 38,
                    headingTextStyle:
                        AppType.eyebrow().copyWith(fontSize: 9.5),
                    columns: [
                      for (final h in headers)
                        DataColumn(
                            label: Text(h),
                            numeric: h != keyHeader),
                    ],
                    // The SAME rows the CSV and PDF exports use. They
                    // used to be two hand-maintained lists, and adding
                    // the money columns to the headers gave this table
                    // thirteen columns and ten cells — which is not a
                    // wrong number on screen but an assertion failure.
                    // One list cannot disagree with itself.
                    rows: [
                      for (final r in rows())
                        DataRow(cells: [
                          DataCell(Text(r.first,
                              style: AppType.bodySmall().copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600))),
                          for (final v in r.skip(1))
                            DataCell(Text(v,
                                style: AppType.bodySmall())),
                        ]),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
