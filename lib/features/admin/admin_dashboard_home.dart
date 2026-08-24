import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/finance_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/models/permissions.dart';
import '../../data/models/procurement.dart';
import '../../data/seed_frontend_data.dart';
import 'admin_hotel_desk.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

final _fmt = DateFormat('d MMM, h:mm a');

/// Department-aware KPI dashboard + follow-ups due + team activity feed.
class AdminDashboardHome extends ConsumerWidget {
  const AdminDashboardHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(staffSelfProvider).value;
    final leadsAsync = ref.watch(leadsProvider);
    final activity = ref.watch(activityProvider);

    // The console's FRONT DOOR. The dashboard is reachable by every
    // login, so this `.when` is the first thing an HR account with only
    // users.view meets — and its error branch used to render the raw
    // FirebaseException string as the entire content of the page. A
    // permission-denied read looked like a crash.
    //
    // AsyncSection already carries the right copy for exactly this case,
    // including the permission-denied wording, and was written before
    // this screen. It simply was not used here.
    return AsyncSection<List<Lead>>(
      value: leadsAsync,
      what: 'your dashboard',
      onRetry: () => ref.invalidate(leadsProvider),
      builder: (all) {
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
        // wonAt when stamped (writes since Aug 2026), createdAt as the
        // legacy fallback — counting by creation date meant a July
        // lead won in August was never in any month's wins.
        final wonThisMonth = scoped
            .where((l) =>
                l.status == LeadStatus.won &&
                (l.wonAt ?? l.createdAt ?? DateTime(2000))
                    .isAfter(monthStart))
            .length;
        final leadsToday = scoped
            .where((l) =>
                (l.createdAt ?? DateTime(2000)).isAfter(todayStart))
            .length;
        final paymentPending =
            scoped.where((l) => l.paymentPending).length;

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

        final hour = now.hour;
        final greeting = hour < 5
            ? 'Good night'
            : hour < 12
                ? 'Good morning'
                : hour < 17
                    ? 'Good afternoon'
                    : hour < 21
                        ? 'Good evening'
                        : 'Good night';
        final firstName = (me?.name.isNotEmpty ?? false)
            ? me!.name.split(' ').first
            : (me?.email.split('@').first ?? '');
        final isSuper = me?.department == Department.superAdmin;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Gradient greeting hero — the console's signature moment.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.xl, vertical: AppSpace.xl),
                decoration: BoxDecoration(
                  // Deliberately `AppColors` and not `cc`: this banner
                  // is a BRAND surface, dark in both console
                  // brightnesses exactly like the navigation rail, and
                  // its label is white on it either way. Resolving it
                  // through the palette would invert it into a
                  // near-white slab with white type on it.
                  gradient: const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      AppColors.ink950,
                      AppColors.ink800,
                      AppColors.gold500,
                    ],
                    stops: [0.0, 0.55, 1.0],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  boxShadow: AppShadows.rest,
                ),
                child: Flex(
                  direction: _paneWidth(context) > 760
                      ? Axis.horizontal
                      : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: _paneWidth(context) > 760
                          ? 1
                          : 0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color:
                                  Colors.white.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(
                                  AppRadius.pill),
                            ),
                            child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                      Icons
                                          .workspace_premium_outlined,
                                      size: 12,
                                      color: cc.gold300),
                                  const SizedBox(width: 5),
                                  Text(
                                      isSuper
                                          ? 'CEO · SUPER ADMIN'
                                          : (me?.department.label ?? '')
                                              .toUpperCase(),
                                      style: AppType.eyebrow(
                                              color:
                                                  cc.gold300)
                                          .copyWith(
                                              fontSize: 9,
                                              letterSpacing: 1.6)),
                                ]),
                          ),
                          const SizedBox(height: AppSpace.md),
                          RichText(
                            text: TextSpan(
                              style: AppType.h1(color: Colors.white)
                                  .copyWith(fontSize: 34),
                              children: [
                                TextSpan(text: '$greeting, '),
                                TextSpan(
                                    text: firstName,
                                    style: TextStyle(
                                        fontStyle: FontStyle.italic,
                                        color: cc.gold200)),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Text(
                              isSuper
                                  ? 'You have full authority across the '
                                      'entire portal — real-time '
                                      'visibility into bookings, leads, '
                                      'payments, agents, vendors, '
                                      'accounting & operations.'
                                  : 'Your ${me?.department.label} '
                                      'workspace — leads, follow-ups '
                                      'and documents in real time.',
                              style: AppType.bodySmall(
                                  color: const Color(0xFFC9D9EC))),
                        ],
                      ),
                    ),
                    const SizedBox(
                        width: AppSpace.lg, height: AppSpace.md),
                    if (isSuper) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(
                              color:
                                  Colors.white.withValues(alpha: .5)),
                        ),
                        onPressed: () async {
                          final n = await seedFrontendData();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text(n == 0
                                        ? 'Website content is already '
                                            'in the backend.'
                                        : '$n records imported from '
                                            'the website content.')));
                          }
                        },
                        icon: const Icon(Icons.cloud_download_outlined,
                            size: 16),
                        label: const Text('Sync website content'),
                      ),
                      const SizedBox(
                          width: AppSpace.sm, height: AppSpace.sm),
                    ],
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                            color: Colors.white.withValues(alpha: .5)),
                      ),
                      onPressed: () {
                        ref.invalidate(leadsProvider);
                        ref.invalidate(activityProvider);
                      },
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.xl),
              const _GroupHeader(
                  icon: Icons.bolt_outlined, title: 'Leads Pulse'),
              const SizedBox(height: AppSpace.md),
              LayoutBuilder(builder: (context, constraints) {
                // Was `>= 1000 ? 5 : 2` — no three, no four. Five columns
      // therefore needed a 1000px PANE, which behind a 248px rail means
      // a 1296px window; on the 1280×800 laptop this console is mostly
      // used on, that fell to TWO, so the dashboard showed five
      // enormous half-width cards while the panels below it — measured
      // against the WINDOW, not the pane, 296px apart — laid themselves
      // out side by side. The two decisions disagreed because they were
      // measuring different boxes.
      final w = constraints.maxWidth;
      final columns = w >= 1180 ? 5 : w >= 900 ? 4 : w >= 640 ? 3 : 2;
                final width = ((constraints.maxWidth -
                            (columns - 1) * AppSpace.md) /
                        columns)
                    .clamp(0.0, double.infinity);
                Widget kpi(String label, String value, Color color,
                        IconData icon) =>
                    SizedBox(
                        width: width,
                        child: _KpiCard(
                            label: label,
                            value: value,
                            color: color,
                            icon: icon));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpace.md,
                      runSpacing: AppSpace.md,
                      children: [
                        kpi('Leads today', '$leadsToday',
                            cc.gold700, Icons.today_outlined),
                        kpi('New leads', '${count(LeadStatus.fresh)}',
                            cc.gold600, Icons.bolt_outlined),
                        kpi('Contacted',
                            '${count(LeadStatus.contacted)}',
                            cc.ink500, Icons.chat_outlined),
                        kpi('Quoted', '${count(LeadStatus.quoted)}',
                            cc.ink800,
                            Icons.request_quote_outlined),
                        kpi('Won this month', '$wonThisMonth',
                            cc.success,
                            Icons.emoji_events_outlined),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xl),
                    const _GroupHeader(
                        icon: Icons.timeline_outlined,
                        title: 'Pipeline & Payments'),
                    const SizedBox(height: AppSpace.md),
                    Wrap(
                      spacing: AppSpace.md,
                      runSpacing: AppSpace.md,
                      children: [
                        kpi('Converted (all)',
                            '${count(LeadStatus.won)}',
                            cc.success, Icons.verified_outlined),
                        kpi('Lost', '${count(LeadStatus.lost)}',
                            cc.error, Icons.trending_down),
                        kpi('Payment pending', '$paymentPending',
                            cc.error, Icons.paid_outlined),
                        kpi('Follow-ups due', '${dueFollowUps.length}',
                            cc.error, Icons.alarm),
                      ],
                    ),
                  ],
                );
              }),
              // Department pulses. Gated on the SAME checks the sidebar
              // uses, and the gate sits OUTSIDE the widget: a panel that
              // is never built never subscribes to streams this login
              // cannot read (procurement/finance rules would reject the
              // reads and the console would log permission errors on
              // every dashboard visit).
              if (me != null && staffCan(me, 'procurement.view')) ...[
                const SizedBox(height: AppSpace.xl),
                const _ProcurementPulse(),
              ],
              if (me != null &&
                  (isSuper ||
                      me.role == StaffRole.systemAdmin.id ||
                      (me.department == Department.accounts &&
                          staffCan(me, 'accounts.view')))) ...[
                const SizedBox(height: AppSpace.xl),
                const _AccountsPulse(),
              ],
              const SizedBox(height: AppSpace.xl),
              // Staff & campaign performance — the Main Admin's view of
              // who is handling what and which marketing pays off.
              Flex(
                direction: _paneWidth(context) > 1000
                    ? Axis.horizontal
                    : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: _paneWidth(context) > 1000 ? 1 : 0,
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
                    flex: _paneWidth(context) > 1000 ? 1 : 0,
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
                direction: _paneWidth(context) > 1000
                    ? Axis.horizontal
                    : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: _paneWidth(context) > 1000 ? 1 : 0,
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
                                  leading: Icon(Icons.alarm,
                                      size: 16, color: cc.error),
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
                    flex: _paneWidth(context) > 1000 ? 1 : 0,
                    child: _Panel(
                      title: 'Daily work report',
                      child: activity.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (e, _) => Text(
                            e.toString().contains('permission-denied')
                                ? 'Your account cannot read the '
                                    'activity feed.'
                                : 'Could not load the activity feed — '
                                    'a connection problem, not lost '
                                    'data.',
                            style: AppType.bodySmall()),
                        data: (allActivity) {
                          // Scoped like the lead KPIs above: the feed
                          // carries customer names and amounts from
                          // EVERY department, and a visa operator has
                          // no business reading accounts' day.
                          final allItems = (me != null &&
                                  me.department !=
                                      Department.superAdmin &&
                                  me.department != Department.accounts)
                              ? allActivity
                                  .where((a) =>
                                      a.dept == me.department.id ||
                                      a.dept.isEmpty)
                                  .toList(growable: false)
                              : allActivity;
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
                                    leading: Icon(
                                        Icons.history,
                                        size: 15,
                                        color: cc.gold600),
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

/// Section group header: icon in a navy roundel + bold title — the
/// "Bookings Pulse"-style grouping that structures the dashboard.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.icon, required this.title});
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        width: 30,
        height: 30,
        decoration: const BoxDecoration(
            gradient: AppColors.inkGradient, shape: BoxShape.circle),
        child: Icon(icon, size: 15, color: cc.gold300),
      ),
      const SizedBox(width: AppSpace.sm2),
      Text(title, style: AppType.h3().copyWith(fontSize: 17)),
    ]);
  }
}

/// SaaS stat card: tiny uppercase label + big number on the left, soft
/// tinted icon chip on the right.
class _KpiCard extends StatelessWidget {
  const _KpiCard(
      {required this.label,
      required this.value,
      required this.color,
      required this.icon});
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.md + 2),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.rest,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 9, letterSpacing: 1.4)),
                const SizedBox(height: 6),
                Text(value,
                    style: AppType.price().copyWith(fontSize: 30)),
              ],
            ),
          ),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .1),
              shape: BoxShape.circle,
              border:
                  Border.all(color: color.withValues(alpha: .25)),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
        ],
      ),
    );
  }
}

/// Responsive KPI row — the same column math as the Leads Pulse, shared
/// by the department pulses so every card row breaks at the same widths.
/// The width of the CONTENT PANE — which is not the width of the window.
///
/// The console's rail is 248px wide and it appears at a 980px window, so
/// every layout decision on this page that read `MediaQuery.sizeOf` was
/// measuring a box 248px larger than the one it was laying out into. On
/// a 1280px laptop the panels below thought they had 1280 and actually
/// had 1032; the KPI grid, which correctly used `constraints.maxWidth`,
/// thought they had 1032 — and so the two halves of the same screen
/// disagreed about how much room there was, which is why five enormous
/// half-width cards could sit above two cramped side-by-side panels.
///
/// Reads the enclosing LayoutBuilder's constraints where the caller
/// gives it one and falls back to the window otherwise, so it is never
/// worse than what it replaced.
double _paneWidth(BuildContext context) {
  final box = context.findRenderObject();
  if (box is RenderBox && box.hasSize && box.size.width > 0) {
    return box.size.width;
  }
  final window = MediaQuery.sizeOf(context).width;
  // The rail is only mounted above the dashboard's own breakpoint.
  return window >= 980 ? window - 248 : window;
}

class _KpiWrap extends StatelessWidget {
  const _KpiWrap({required this.cards});

  final List<({String label, String value, Color color, IconData icon})>
      cards;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      // Was `>= 1000 ? 5 : 2` — no three, no four. Five columns
      // therefore needed a 1000px PANE, which behind a 248px rail means
      // a 1296px window; on the 1280×800 laptop this console is mostly
      // used on, that fell to TWO, so the dashboard showed five
      // enormous half-width cards while the panels below it — measured
      // against the WINDOW, not the pane, 296px apart — laid themselves
      // out side by side. The two decisions disagreed because they were
      // measuring different boxes.
      final w = constraints.maxWidth;
      final columns = w >= 1180 ? 5 : w >= 900 ? 4 : w >= 640 ? 3 : 2;
      final width =
          ((constraints.maxWidth - (columns - 1) * AppSpace.md) / columns)
              .clamp(0.0, double.infinity);
      return Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.md,
        children: [
          for (final c in cards)
            SizedBox(
              width: width,
              child: _KpiCard(
                  label: c.label,
                  value: c.value,
                  color: c.color,
                  icon: c.icon),
            ),
        ],
      );
    });
  }
}

/// Procurement at a glance for procurement.view holders: what arrived,
/// what suppliers owe, what is ready to book and what awaits payment —
/// the four questions the desk opens with, answered before it opens.
class _ProcurementPulse extends ConsumerWidget {
  const _ProcurementPulse();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(deskMetricsProvider);
    final needBooking = (m.byStatus[RequestStatus.rateSelected] ?? 0) +
        (m.byStatus[RequestStatus.awaitingCustomer] ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _GroupHeader(
            icon: Icons.hotel_outlined, title: 'Procurement Pulse'),
        const SizedBox(height: AppSpace.md),
        _KpiWrap(cards: [
          (
            label: 'New requests',
            value: '${m.byStatus[RequestStatus.newRequest] ?? 0}',
            color: cc.gold600,
            icon: Icons.fiber_new_outlined
          ),
          (
            label: 'Awaiting vendors',
            value: '${m.awaitingVendors}',
            color: cc.ink500,
            icon: Icons.hourglass_top_outlined
          ),
          (
            label: 'Need booking',
            value: '$needBooking',
            color: cc.gold700,
            icon: Icons.event_available_outlined
          ),
          (
            // "Payment pending" appeared TWICE on this page with two
            // different numbers: the CRM tile above counts LEADS that are
            // won but unreceived; this one counts procurement REQUESTS
            // sitting at RequestStatus.paymentPending. Same words, same
            // screen, unrelated quantities — so one of them is always
            // wrong to whoever reads it first.
            //
            // The strip is the procurement pipeline, so this one is
            // renamed rather than removed: the desk genuinely needs it,
            // and it can no longer be read as the CRM number.
            label: 'Awaiting payment',
            value: '${m.byStatus[RequestStatus.paymentPending] ?? 0}',
            color: cc.error,
            icon: Icons.paid_outlined
          ),
          (
            label: 'Availability rate',
            value: m.responseRate == null
                ? '—'
                : '${(m.responseRate! * 100).round()}%',
            color: cc.success,
            icon: Icons.percent_outlined
          ),
        ]),
      ],
    );
  }
}

/// Today's money for accounts/super logins: sales and receipts booked
/// today, what customers still owe, and what is in the till — from the
/// same ledger stream the finance screens use, so the numbers agree.
class _AccountsPulse extends ConsumerWidget {
  const _AccountsPulse();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const header = _GroupHeader(
        icon: Icons.account_balance_outlined, title: 'Accounts Pulse');
    final txnsAsync = ref.watch(finTxnsProvider);
    if (!txnsAsync.hasValue) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: AppSpace.md),
          Text(
              txnsAsync.hasError
                  ? 'Could not load the books — open the Finance '
                      'Dashboard for details.'
                  : 'Loading the books…',
              style: AppType.bodySmall()),
        ],
      );
    }
    final txns = txnsAsync.value!;
    final parties = ref.watch(partiesProvider).value ?? const [];
    final accounts = ref.watch(finAccountsProvider).value ?? const [];
    final now = DateTime.now();
    final today0 = DateTime(now.year, now.month, now.day);
    final today1 = today0.add(const Duration(days: 1));
    // isLiveTxn, and an UPPER bound.
    //
    // This filtered on voucher type and date only, so it counted what
    // every other number on this screen excludes. Cancel a PKR 250,000
    // Umrah invoice and its sale voucher is VOIDED — the P&L, Sales by
    // Department and salesByPeriod all drop it, while this tile went on
    // reading "Sales today: Rs 250,000", sitting beside Outstanding and
    // Bank & cash which both filter properly, under a comment promising
    // the numbers agree. A finance sub-user without approve rights
    // writes approved:false vouchers that are excluded everywhere else
    // and appeared here at once.
    //
    // The missing upper bound counted a future-dated voucher in "today"
    // every day until its date finally arrived.
    int sumToday(VoucherType t) => txns
        .where((x) =>
            x.voucher == t &&
            isLiveTxn(x) &&
            !x.date.isBefore(today0) &&
            x.date.isBefore(today1))
        .fold(0, (s, x) => s + x.amountPkr);
    final receivable = parties
        .where((p) => p.isReceivable && p.enabled)
        .fold(0, (s, p) => s + partyBalance(p, txns));
    final cash = accounts
        .where((a) => a.isCash && a.enabled)
        .fold(0, (s, a) => s + accountDisplayBalance(a, txns));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: AppSpace.md),
        _KpiWrap(cards: [
          // The unit belongs ON the number, not pushed into a 9px
          // uppercase label beside it. This screen printed a bare
          // "45,000" while Finance, one click away, printed
          // "Rs 45,000" for the same receivable — and only Finance
          // parenthesised a negative, so an outstanding balance that
          // had gone the other way read as a positive here.
          (
            label: 'Sales today',
            value: rs(sumToday(VoucherType.sale)),
            color: cc.gold700,
            icon: Icons.point_of_sale_outlined
          ),
          (
            label: 'Received today',
            value: rs(sumToday(VoucherType.receipt)),
            color: cc.success,
            icon: Icons.call_received
          ),
          (
            label: 'Outstanding',
            value: rs(receivable),
            color: cc.error,
            icon: Icons.pending_actions_outlined
          ),
          (
            label: 'Bank & cash',
            value: rs(cash),
            color: cc.ink500,
            icon: Icons.account_balance_wallet_outlined
          ),
        ]),
      ],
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
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(),
                style: AppType.eyebrow(color: cc.gold600)),
            const SizedBox(height: AppSpace.md),
            child,
          ],
        ),
      ),
    );
  }
}
