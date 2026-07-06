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
        int count(LeadStatus s) =>
            scoped.where((l) => l.status == s).length;
        final wonThisMonth = scoped
            .where((l) =>
                l.status == LeadStatus.won &&
                (l.createdAt ?? DateTime(2000)).isAfter(monthStart))
            .length;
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
                    kpi('New leads', '${count(LeadStatus.fresh)}',
                        AppColors.gold600, Icons.bolt_outlined),
                    kpi('Contacted', '${count(LeadStatus.contacted)}',
                        AppColors.ink500, Icons.chat_outlined),
                    kpi('Quoted', '${count(LeadStatus.quoted)}',
                        AppColors.ink800, Icons.request_quote_outlined),
                    kpi('Won this month', '$wonThisMonth',
                        AppColors.success, Icons.emoji_events_outlined),
                    kpi('Follow-ups due', '${dueFollowUps.length}',
                        AppColors.error, Icons.alarm),
                  ],
                );
              }),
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
                      title: 'Team activity',
                      child: activity.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (e, _) => Text('$e'),
                        data: (items) => items.isEmpty
                            ? Text('No activity yet.',
                                style: AppType.bodySmall())
                            : Column(children: [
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
                              ]),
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
