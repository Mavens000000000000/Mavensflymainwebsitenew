import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';

final _fmt = DateFormat('d MMM, h:mm a');

/// Department-aware KPI dashboard + follow-ups due + team activity feed.
class AdminDashboardHome extends ConsumerWidget {
  const AdminDashboardHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(staffSelfProvider).value;
    final leadsAsync = ref.watch(leadsProvider);
    final activity = ref.watch(activityProvider);

    return leadsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (all) {
        // Scope to my department unless super/accounts.
        final scoped = (me != null &&
                me.department != Department.superAdmin &&
                me.department != Department.accounts)
            ? all
                .where((l) => l.dept == me.department.id)
                .toList(growable: false)
            : all;
        final now = DateTime.now();
        final monthStart = DateTime(now.year, now.month);
        final todayStart = DateTime(now.year, now.month, now.day);
        int count(LeadStatus s) =>
            scoped.where((l) => l.status == s).length;
        final wonThisMonth = scoped
            .where((l) =>
                l.status == LeadStatus.won &&
                (l.createdAt ?? DateTime(2000)).isAfter(monthStart))
            .length;
        final leadsToday = scoped
            .where((l) =>
                (l.createdAt ?? DateTime(2000)).isAfter(todayStart))
            .length;
        final paymentPending = scoped
            .where((l) =>
                l.status == LeadStatus.won &&
                l.paymentStatus != 'received')
            .length;

        // Staff-wise performance from lead assignments.
        final byStaff = <String, ({int total, int won, int open})>{};
        for (final l in scoped) {
          final key =
              l.assignedTo.isEmpty ? '(unassigned)' : l.assignedTo;
          final prev = byStaff[key] ?? (total: 0, won: 0, open: 0);
          byStaff[key] = (
            total: prev.total + 1,
            won: prev.won + (l.status == LeadStatus.won ? 1 : 0),
            open: prev.open +
                (l.status != LeadStatus.won &&
                        l.status != LeadStatus.lost
                    ? 1
                    : 0),
          );
        }
        final staffKeys = byStaff.keys.toList()
          ..sort((a, b) => byStaff[b]!.total.compareTo(byStaff[a]!.total));

        // Campaign-wise performance (source + campaign).
        final byCampaign = <String, ({int total, int won})>{};
        for (final l in scoped) {
          final key = l.campaign.isNotEmpty
              ? l.campaign
              : l.source.isNotEmpty
                  ? l.source
                  : 'organic';
          final prev = byCampaign[key] ?? (total: 0, won: 0);
          byCampaign[key] = (
            total: prev.total + 1,
            won: prev.won + (l.status == LeadStatus.won ? 1 : 0),
          );
        }
        final campaignKeys = byCampaign.keys.toList()
          ..sort((a, b) =>
              byCampaign[b]!.total.compareTo(byCampaign[a]!.total));
        final dueFollowUps = scoped
            .where((l) =>
                l.followUpAt != null &&
                l.followUpAt!
                    .isBefore(now.add(const Duration(days: 1))) &&
                l.status != LeadStatus.won &&
                l.status != LeadStatus.lost)
            .toList(growable: false);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Welcome, ${me?.name ?? ''} — '
                  '${me?.department.label ?? ''}',
                  style: AppType.h2()),
              const SizedBox(height: AppSpace.lg),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 1000 ? 5 : 2;
                final width = (constraints.maxWidth -
                        (columns - 1) * AppSpace.md) /
                    columns;
                Widget kpi(String label, String value, Color color,
                        IconData icon) =>
                    SizedBox(
                      width: width,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.md),
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Icon(icon, color: color, size: 20),
                              const SizedBox(height: AppSpace.sm),
                              Text(value,
                                  style: AppType.price(color: color)
                                      .copyWith(fontSize: 26)),
                              Text(label.toUpperCase(),
                                  style: AppType.eyebrow(
                                          color:
                                              AppColors.textTertiary)
                                      .copyWith(
                                          fontSize: 9.5,
                                          letterSpacing: 1.4)),
                            ],
                          ),
                        ),
                      ),
                    );
                return Wrap(
                  spacing: AppSpace.md,
                  runSpacing: AppSpace.md,
                  children: [
                    kpi('Leads today', '$leadsToday',
                        AppColors.gold700, Icons.today_outlined),
                    kpi('New leads', '${count(LeadStatus.fresh)}',
                        AppColors.gold600, Icons.bolt_outlined),
                    kpi('Contacted', '${count(LeadStatus.contacted)}',
                        AppColors.ink500, Icons.chat_outlined),
                    kpi('Quoted', '${count(LeadStatus.quoted)}',
                        AppColors.ink800, Icons.request_quote_outlined),
                    kpi('Won this month', '$wonThisMonth',
                        AppColors.success, Icons.emoji_events_outlined),
                    kpi('Converted (all)', '${count(LeadStatus.won)}',
                        AppColors.success, Icons.verified_outlined),
                    kpi('Lost', '${count(LeadStatus.lost)}',
                        AppColors.error, Icons.trending_down),
                    kpi('Payment pending', '$paymentPending',
                        AppColors.error, Icons.paid_outlined),
                    kpi('Follow-ups due', '${dueFollowUps.length}',
                        AppColors.error, Icons.alarm),
                  ],
                );
              }),
              const SizedBox(height: AppSpace.xl),
              // Staff & campaign performance — the Main Admin's view of
              // who is handling what and which marketing pays off.
              Flex(
                direction: MediaQuery.sizeOf(context).width > 1000
                    ? Axis.horizontal
                    : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: MediaQuery.sizeOf(context).width > 1000 ? 1 : 0,
                    child: _Panel(
                      title: 'Staff performance',
                      child: byStaff.isEmpty
                          ? Text('Assign leads to staff to see '
                              'performance here.',
                              style: AppType.bodySmall())
                          : Column(children: [
                              for (final k in staffKeys.take(8))
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 4),
                                  child: Row(children: [
                                    Expanded(
                                      child: Text(k,
                                          maxLines: 1,
                                          overflow:
                                              TextOverflow.ellipsis,
                                          style: AppType.bodySmall(
                                                  color: AppColors
                                                      .textPrimary)
                                              .copyWith(
                                                  fontSize: 12.5)),
                                    ),
                                    Text(
                                        '${byStaff[k]!.total} leads · '
                                        '${byStaff[k]!.won} won · '
                                        '${byStaff[k]!.open} open',
                                        style: AppType.bodySmall()
                                            .copyWith(fontSize: 11.5)),
                                  ]),
                                ),
                            ]),
                    ),
                  ),
                  const SizedBox(
                      width: AppSpace.lg, height: AppSpace.lg),
                  Expanded(
                    flex: MediaQuery.sizeOf(context).width > 1000 ? 1 : 0,
                    child: _Panel(
                      title: 'Campaign & source performance',
                      child: byCampaign.isEmpty
                          ? Text('No leads yet.',
                              style: AppType.bodySmall())
                          : Column(children: [
                              for (final k in campaignKeys.take(8))
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 4),
                                  child: Row(children: [
                                    Expanded(
                                      child: Text(k,
                                          maxLines: 1,
                                          overflow:
                                              TextOverflow.ellipsis,
                                          style: AppType.bodySmall(
                                                  color: AppColors
                                                      .textPrimary)
                                              .copyWith(
                                                  fontSize: 12.5)),
                                    ),
                                    Text(
                                        '${byCampaign[k]!.total} leads · '
                                        '${byCampaign[k]!.won} converted',
                                        style: AppType.bodySmall()
                                            .copyWith(fontSize: 11.5)),
                                  ]),
                                ),
                            ]),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xl),
              Flex(
                direction: MediaQuery.sizeOf(context).width > 1000
                    ? Axis.horizontal
                    : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: MediaQuery.sizeOf(context).width > 1000 ? 1 : 0,
                    child: _Panel(
                      title: 'Follow-ups due',
                      child: dueFollowUps.isEmpty
                          ? Text('Nothing due — clear desk!',
                              style: AppType.bodySmall())
                          : Column(children: [
                              for (final l in dueFollowUps.take(8))
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.alarm,
                                      size: 16, color: AppColors.error),
                                  title: Text(l.name,
                                      style: AppType.h3()
                                          .copyWith(fontSize: 13.5)),
                                  subtitle: Text(
                                      '${l.phone} · due ${_fmt.format(l.followUpAt!)}',
                                      style: AppType.bodySmall()
                                          .copyWith(fontSize: 11)),
                                ),
                            ]),
                    ),
                  ),
                  const SizedBox(
                      width: AppSpace.lg, height: AppSpace.lg),
                  Expanded(
                    flex: MediaQuery.sizeOf(context).width > 1000 ? 1 : 0,
                    child: _Panel(
                      title: 'Daily work report',
                      child: activity.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (e, _) => Text('$e'),
                        data: (allItems) {
                          final today = allItems
                              .where((a) =>
                                  a.at != null &&
                                  a.at!.isAfter(todayStart))
                              .toList(growable: false);
                          final items =
                              today.isNotEmpty ? today : allItems;
                          return items.isEmpty
                            ? Text('No activity yet.',
                                style: AppType.bodySmall())
                            : Column(children: [
                                if (today.isNotEmpty)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                        '${today.length} actions by the '
                                        'team today',
                                        style: AppType.bodySmall()
                                            .copyWith(
                                                fontWeight:
                                                    FontWeight.w700)),
                                  ),
                                for (final a in items.take(10))
                                  ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                        Icons.history,
                                        size: 15,
                                        color: AppColors.gold600),
                                    title: Text(a.summary,
                                        maxLines: 1,
                                        overflow:
                                            TextOverflow.ellipsis,
                                        style: AppType.bodySmall()
                                            .copyWith(
                                                fontSize: 12.5,
                                                color: AppColors
                                                    .textPrimary)),
                                    subtitle: Text(
                                        '${a.byEmail} · '
                                        '${a.at == null ? '' : _fmt.format(a.at!)}',
                                        style: AppType.bodySmall()
                                            .copyWith(fontSize: 10.5)),
                                  ),
                              ]);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(),
                style: AppType.eyebrow(color: AppColors.gold600)),
            const SizedBox(height: AppSpace.md),
            child,
          ],
        ),
      ),
    );
  }
}
