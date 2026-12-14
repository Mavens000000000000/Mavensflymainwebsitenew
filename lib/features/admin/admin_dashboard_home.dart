import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/finance_providers.dart';
import 'dashboard/ceo_overview.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/models/permissions.dart';
import '../../data/models/procurement.dart';
import 'widgets/admin_nav_config.dart' show kProcurementDeskArchived;
import '../../data/seed_frontend_data.dart';
import 'admin_booking_crm.dart' show BookingLens, applyLens;
import 'admin_hotel_desk.dart';
import 'admin_providers.dart';
import 'booking_providers.dart';
import 'booking_quick_add.dart';
import 'dashboard/accounts_queue.dart';
import 'invoice_posting_queue.dart' show canPostLedger;
import 'dashboard/dashboard_panel.dart';
import 'dashboard/dashboard_progress_bar.dart';
import 'dashboard/dashboard_section_header.dart';
import 'dashboard/sales_month.dart';
import 'quotation/admin_quotation_builder.dart';
import 'quotation/quotation_new_flow.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_hero.dart';

final _fmt = DateFormat('d MMM, h:mm a');

/// Department-aware KPI dashboard + follow-ups due + team activity feed.
class AdminDashboardHome extends ConsumerWidget {
  const AdminDashboardHome(
      {super.key, this.onOpenSection, this.canOpenSection});

  /// Jump to another console section by its exact sidebar label
  /// (redesign B1.1). Supplied by admin_dashboard.dart, which owns
  /// section switching; null anywhere else, and every jump
  /// affordance here then renders exactly as it did before B1.1.
  final void Function(String label)? onOpenSection;

  /// Whether [onOpenSection] can actually reach a label for this
  /// login — the same permission-filtered list the sidebar renders,
  /// so a Review button never promises a section this user cannot
  /// open. Null = no gating information; buttons then follow
  /// [onOpenSection] alone.
  final bool Function(String label)? canOpenSection;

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
        // Redesign B3 (spec §4.1) derived counts — all from the same
        // scoped lead list above; no new providers, no new reads.
        final quotedCount = count(LeadStatus.quoted);
        final freshCount = count(LeadStatus.fresh);
        final unassignedFresh = scoped
            .where((l) =>
                l.assignedTo.isEmpty && l.status == LeadStatus.fresh)
            .length;
        // The pipeline's first stage is every lead in scope — the
        // same number the band calls "Total enquiries". It once
        // counted only kind==inquiry (250) while the band counted
        // all leads (252, incl. 2 kind==booking), so the funnel's
        // mouth disagreed with the headline above it. The stages
        // after this one count by status across all leads, so the
        // first stage must too.
        final bookingCount =
            scoped.where((l) => l.kind == LeadKind.booking).length;
        // The accounts gate, named once: the Accounts Pulse strip and
        // the B3 Collection card share it, so the two can never drift
        // into showing money to different logins.
        final canSeeAccounts = me != null &&
            (me.department == Department.superAdmin ||
                me.role == StaffRole.systemAdmin.id ||
                (me.department == Department.accounts &&
                    staffCan(me, 'accounts.view')));
        final canSeeProcurement = !kProcurementDeskArchived &&
            me != null &&
            staffCan(me, 'procurement.view');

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
        // A desk that does not sell (Operations, Accounts) is not shown
        // lead counts, the sales pipeline or a New quotation button it
        // could only be refused on: its own day comes first instead.
        final sells = me == null || staffCan(me, 'quotations.manage');
        final opsFirst = !sells && staffCan(me, 'bookings.view');

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Command band (layout restructure, slice-09 §2.1):
              // greeting + the four Leads Pulse numbers + the one
              // primary action, on the raised navy gradient. The
              // numbers are the same scoped counts the retired
              // StatCards read — including New leads in the slot
              // spec's "Quotations" tile could not fill (this screen
              // watches no quotations provider) — so the band adds
              // no new reads. See _CommandBand.
              _CommandBand(
                wide: _paneWidth(context) > 760,
                greeting: greeting,
                firstName: firstName,
                isSuper: isSuper,
                departmentLabel: me == null ? '' : staffBadgeLabel(me),
                roleLine: isSuper
                    ? 'You have full authority across the '
                        'entire portal — real-time '
                        'visibility into bookings, leads, '
                        'payments, agents, vendors, '
                        'accounting & operations.'
                    // me can still be null while staffSelf resolves;
                    // the interpolation used to print "Your null
                    // workspace" on the console's front door.
                    : (me == null
                        ? 'Your workspace — leads, follow-ups '
                            'and documents in real time.'
                        : sells
                            ? 'Your ${staffBadgeLabel(me)} '
                                'workspace — leads, follow-ups '
                                'and documents in real time.'
                            : 'Your ${staffBadgeLabel(me)} '
                                'workspace — today\'s work and what '
                                'is waiting for you.'),
                dateLabel:
                    DateFormat('EEEE, d MMMM yyyy').format(now),
                metrics: !sells ? const [] : [
                  (
                    label: 'Total enquiries',
                    value: '${scoped.length}',
                    caption: '$leadsToday today',
                  ),
                  (
                    label: 'Awaiting decision',
                    value: '$quotedCount',
                    caption: 'quoted, no reply yet',
                  ),
                  (
                    label: 'New leads',
                    value: '$freshCount',
                    caption: 'not yet contacted',
                  ),
                  (
                    label: 'Confirmed',
                    value: '${count(LeadStatus.won)}',
                    caption: '$wonThisMonth won this month',
                  ),
                ],
                onRefresh: () {
                  ref.invalidate(leadsProvider);
                  ref.invalidate(activityProvider);
                  // The pulses below watch these streams; a Refresh
                  // that left them stale promised more than it did.
                  // Invalidating a provider nobody watches is a
                  // no-op, so non-accounts logins pay nothing.
                  ref.invalidate(finTxnsProvider);
                  ref.invalidate(partiesProvider);
                  ref.invalidate(finAccountsProvider);
                  ref.invalidate(hotelRequestsProvider);
                  ref.invalidate(hotelQuotesProvider);
                },
                onSync: isSuper
                    ? () async {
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
                      }
                    : null,
                onNewQuotation: me != null && sells
                    ? () => _openNewQuotation(context, me,
                        onOpenSection: onOpenSection)
                    : null,
              ),
              if (isSuper) CeoOverview(onOpenSection: onOpenSection),
              const SizedBox(height: AppSpace.md),
              // The CEO reads the company overview above, not a desk's
              // working panels (owner brief 2026-12-14).
              if (sells && !isSuper) ...[
                _MonthTrend(leads: scoped, now: now),
                const SizedBox(height: AppSpace.md),
                SalesMonth(now: now),
                const SizedBox(height: AppSpace.md),
              ],
              if (opsFirst) ...[
                _OperationsToday(
                    onOpenSection: onOpenSection,
                    canOpenSection: canOpenSection),
                const SizedBox(height: AppSpace.lg),
              ],
              // Redesign B3 (spec §4.1): today's work. Left (wide):
              // the attention queue + sales pipeline. Right: quick
              // actions + collection (accounts-gated, same gate as the
              // Accounts Pulse below). Collapses at the same pane
              // threshold as the panel pairs below.
              Flex(
                direction: _paneWidth(context) > 1000
                    ? Axis.horizontal
                    : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: _paneWidth(context) > 1000 ? 3 : 0,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DashboardPanel(
                          title: 'What needs attention',
                          child: _AttentionQueue(
                            quotedCount: quotedCount,
                            freshCount: freshCount,
                            unassignedFresh: unassignedFresh,
                            followUpsDue: dueFollowUps.length,
                            paymentPending: paymentPending,
                            canSeeProcurement: canSeeProcurement,
                            onOpenSection: onOpenSection,
                            canOpenSection: canOpenSection,
                          ),
                        ),
                        if (sells) ...[
                        const SizedBox(height: AppSpace.lg),
                        DashboardPanel(
                          title: 'Sales pipeline',
                          child: _PipelineStrip(stages: [
                            (
                              label: 'Enquiries',
                              value: scoped.length,
                              color: cc.gold700
                            ),
                            (
                              label: 'Contacted',
                              value: count(LeadStatus.contacted),
                              color: cc.ink500
                            ),
                            (
                              label: 'Quoted',
                              value: quotedCount,
                              color: cc.ink800
                            ),
                            (
                              label: 'Confirmed',
                              value: count(LeadStatus.won),
                              color: cc.success
                            ),
                            (
                              label: 'Bookings',
                              value: bookingCount,
                              color: cc.gold600
                            ),
                            (
                              label: 'Lost',
                              value: count(LeadStatus.lost),
                              color: cc.error
                            ),
                          ]),
                        ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.lg, height: AppSpace.lg),
                  Expanded(
                    flex: _paneWidth(context) > 1000 ? 2 : 0,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Only for a login that has an action to take.
                        if (sells || staffCan(me, 'bookings.update')) ...[
                          DashboardPanel(
                            title: 'Quick actions',
                            child: _QuickActions(
                                onOpenSection: onOpenSection),
                          ),
                          if (canSeeAccounts)
                            const SizedBox(height: AppSpace.lg),
                        ],
                        if (canSeeAccounts) ...[
                          // NOT const (tour fix 2026-12-05): this
                          // card paints from `cc`, and a const
                          // widget is skipped when the console
                          // root rebuilds on a brightness toggle —
                          // it would keep its light-mode paint
                          // (white panel in dark mode). Same for
                          // the pulses below.
                          _CollectionCard(
                              onOpenSection: onOpenSection,
                              canOpenSection: canOpenSection),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              // Below the main split (slice-09 §2.1): the pulses
              // keep their shared StatCard rows — the tile is
              // unified centrally, so no second tile grammar here.
              // Department pulses. Gated on the SAME checks the sidebar
              // uses, and the gate sits OUTSIDE the widget: a panel that
              // is never built never subscribes to streams this login
              // cannot read (procurement/finance rules would reject the
              // reads and the console would log permission errors on
              // every dashboard visit).
              // Operations today (owner brief 2026-12-08): the day's
              // departures, hotel check-ins and supplier chasing, on
              // the first screen instead of two clicks away. Same
              // gate as the Booking CRM rail entry, and the same lens
              // function its tiles use, so the two can never disagree.
              if (!opsFirst &&
                  !isSuper &&
                  me != null &&
                  staffCan(me, 'bookings.view')) ...[
                const SizedBox(height: AppSpace.xl),
                _OperationsToday(
                    onOpenSection: onOpenSection,
                    canOpenSection: canOpenSection),
              ],
              if (canSeeProcurement && !isSuper) ...[
                const SizedBox(height: AppSpace.xl),
                _ProcurementPulse(),
              ],
              if (canSeeAccounts && !isSuper) ...[
                const SizedBox(height: AppSpace.xl),
                _AccountsPulse(
                    onOpenSection: onOpenSection,
                    canOpenSection: canOpenSection),
                if (canPostLedger(me)) ...[
                  const SizedBox(height: AppSpace.md),
                  const AccountsQueue(),
                ],
              ],
              const SizedBox(height: AppSpace.xl),
              // Secondary zone (slice-09 §2.1): staff/campaign and
              // follow-ups/activity detail, demoted below the main
              // split with compact panels so the page reads
              // band → work → detail.
              Row(
                children: [
                  Text('TEAM & ACTIVITY DETAIL',
                      style: AppType.eyebrow(color: cc.textTertiary)
                          .copyWith(fontSize: 10, letterSpacing: 1.4)),
                  const SizedBox(width: AppSpace.smd),
                  Expanded(
                      child: Container(height: 1, color: cc.line)),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              // Staff & campaign performance — the Main Admin's view of
              // who is handling what and which marketing pays off.
              if (sells) ...[Flex(
                direction: _paneWidth(context) > 1000
                    ? Axis.horizontal
                    : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: _paneWidth(context) > 1000 ? 1 : 0,
                    child: DashboardPanel(
                      title: 'Staff performance',
                      compact: true,
                      child: byStaff.isEmpty
                          ? _DashboardEmpty(
                              icon: Icons.group_outlined,
                              message: 'Assign leads to staff to see '
                                  'performance here.',
                            )
                          : Column(children: [
                              for (var si = 0;
                                  si < staffKeys.take(8).length;
                                  si++)
                                Builder(builder: (_) {
                                  final k =
                                      staffKeys.take(8).elementAt(si);
                                  final s = byStaff[k]!;
                                  // Win rate is computed from the very
                                  // figures displayed beside it — never
                                  // invented, never fetched.
                                  final winRate = s.total == 0
                                      ? 0.0
                                      : s.won / s.total;
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (si > 0)
                                        const Divider(height: 17),
                                      Row(children: [
                                        Expanded(
                                          child: Text(k,
                                              maxLines: 1,
                                              overflow:
                                                  TextOverflow.ellipsis,
                                              style: AppType.bodySmall(
                                                      color: cc.textPrimary)
                                                  .copyWith(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight
                                                              .w600)),
                                        ),
                                        // The win % in words beside
                                        // the bar: a bare bar asks
                                        // the reader to estimate a
                                        // ratio the screen already
                                        // computed exactly.
                                        Text(
                                            '${s.total} leads · '
                                            '${s.won} won · '
                                            '${s.open} open · '
                                            '${(winRate * 100).round()}% win',
                                            style: AppType.bodySmall()
                                                .copyWith(
                                                    fontSize: 11.5)),
                                      ]),
                                      const SizedBox(height: AppSpace.xs2),
                                      DashboardProgressBar(
                                          value: winRate),
                                      const SizedBox(height: 2),
                                    ],
                                  );
                                }),
                            ]),
                    ),
                  ),
                  const SizedBox(
                      width: AppSpace.lg, height: AppSpace.lg),
                  Expanded(
                    flex: _paneWidth(context) > 1000 ? 1 : 0,
                    child: DashboardPanel(
                      title: 'Campaign & source performance',
                      compact: true,
                      child: byCampaign.isEmpty
                          ? _DashboardEmpty(
                              icon: Icons.campaign_outlined,
                              message: 'No leads yet — campaigns that '
                                  'bring leads will rank here.',
                            )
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
                                                  color: cc.textPrimary)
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
              ],
              Flex(
                direction: _paneWidth(context) > 1000
                    ? Axis.horizontal
                    : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: _paneWidth(context) > 1000 ? 1 : 0,
                    child: DashboardPanel(
                      title: 'Follow-ups due',
                      compact: true,
                      child: dueFollowUps.isEmpty
                          // NOT const: reads `cc` — see
                          // _CollectionCard note (brightness
                          // toggle repaint).
                          ? _DashboardEmpty(
                              icon: Icons.check_circle_outline,
                              message: 'Nothing due — clear desk! '
                                  'Follow-ups you set on leads will '
                                  'appear here when they fall due.',
                            )
                          : Column(children: [
                              for (final l in dueFollowUps.take(8))
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  // A ListTile with no onTap is a row
                                  // that looks tappable and is not —
                                  // and the attention queue above
                                  // sends the operator here ("see
                                  // the list below") with nowhere to
                                  // go next. Same gated jump as the
                                  // queue's Review buttons; null (no
                                  // ripple, display-only) when this
                                  // login cannot open Leads & CRM.
                                  onTap: (onOpenSection != null &&
                                          (canOpenSection == null ||
                                              canOpenSection!(
                                                  'Website Leads')))
                                      ? () => onOpenSection!(
                                          'Website Leads')
                                      : null,
                                  leading: Icon(Icons.alarm,
                                      size: 16, color: cc.error),
                                  title: Text(l.name,
                                      style: AppType.h3()
                                          .copyWith(fontSize: 13.5)),
                                  subtitle: Text(
                                      // Phone can be empty; the old
                                      // interpolation then led with
                                      // a stray "· due …".
                                      [
                                        if (l.phone.isNotEmpty) l.phone,
                                        'due ${_fmt.format(l.followUpAt!)}',
                                      ].join(' · '),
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
                    child: DashboardPanel(
                      title: 'Daily work report',
                      compact: true,
                      child: activity.when(
                        loading: () => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var i = 0; i < 3; i++)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: AppSpace.xs),
                                  child: Container(
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: cc.mist,
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.xs),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: AppSpace.sm),
                              Text('Loading today\'s activity…',
                                  style: AppType.bodySmall(
                                      color: cc.textTertiary)),
                            ],
                          ),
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
                            ? _DashboardEmpty(
                                icon: Icons.history,
                                message: 'No activity yet — status '
                                    'changes, notes and assignments '
                                    'will appear here as the team works.',
                              )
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
                                                color: cc.textPrimary)),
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

/// Responsive KPI row for the department pulses — shared column math,
/// by the department pulses so every card row breaks at the same widths.
/// The width of the CONTENT PANE — which is not the width of the window.
///
/// The console's rail is 248px wide and it appears at a 1100px window
/// (admin_dashboard.dart's `wide` breakpoint; this comment and the
/// fallback below said 980 until the 2026-12-07 audit, so between
/// 980px and 1100px the page subtracted a rail that was actually a
/// drawer and collapsed its panels 120px early), so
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
  // The rail is only mounted above the dashboard's own breakpoint
  // (1100 in admin_dashboard.dart — keep these two in step).
  return window >= 1100 ? window - 248 : window;
}

/// Command band (layout restructure, slice-09 §2.1): the
/// dashboard's raised navy hero. Greeting left, the four Leads Pulse
/// numbers right as large tabular figures ON the gradient (no card
/// chrome), and "New quotation" as the band's single ice primary.
/// Sync/Refresh are demoted to outlined on-band actions with their
/// handlers unchanged.
///
/// The band and its type use fixed brand colours ([AppColors] hero
/// tokens), NOT `cc`: it is the console's one brand surface and stays
/// navy in both brightnesses, while `cc`'s ink ramp inverts in dark
/// mode and would paint it near-white. The numbers are the same scoped
/// counts the retired StatCards read — no new providers, no new reads.
class _CommandBand extends StatelessWidget {
  const _CommandBand({
    required this.wide,
    required this.greeting,
    required this.firstName,
    required this.isSuper,
    required this.departmentLabel,
    required this.roleLine,
    required this.dateLabel,
    required this.metrics,
    required this.onRefresh,
    this.onSync,
    this.onNewQuotation,
  });

  /// Greeting beside numbers when the pane allows it, stacked
  /// otherwise — decided by the caller with the same _paneWidth
  /// measure the retired greeting Flex used.
  final bool wide;
  final String greeting;
  final String firstName;
  final bool isSuper;
  final String departmentLabel;
  final String roleLine;
  final String dateLabel;
  final List<({String label, String value, String caption})> metrics;
  final VoidCallback onRefresh;
  final VoidCallback? onSync;
  final VoidCallback? onNewQuotation;

  @override
  Widget build(BuildContext context) {
    // 2026-12-08 (owner brief: mostly white and neutral, navy for about
    // a sixth of the screen): the dashboard's navy is spent here, on
    // the shared ConsoleHero band, and nowhere else on the page. The
    // rail, the top bar and every panel below are white.
    final actions = Wrap(
      spacing: AppSpace.smd,
      runSpacing: AppSpace.smd,
      children: [
        if (onNewQuotation != null)
          FilledButton.icon(
            // The band's one primary: white on navy, the strongest
            // thing on the screen. Fixed colours (not cc), like the
            // band, so it reads the same in both brightnesses; its
            // focus ring is the band's own (see HeroButtons).
            style: HeroButtons.primary(),
            onPressed: onNewQuotation,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('New quotation'),
          ),
        OutlinedButton.icon(
          style: HeroButtons.secondary(),
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('Refresh'),
        ),
        if (onSync != null)
          OutlinedButton.icon(
            style: HeroButtons.secondary(),
            onPressed: onSync,
            icon: const Icon(Icons.cloud_download_outlined, size: 16),
            label: const Text('Sync website content'),
          ),
      ],
    );
    return LayoutBuilder(builder: (context, constraints) {
      // On a phone the band is the screen's header and nothing more:
      // the greeting and the buttons. The four figures follow it as
      // white tiles. With the figures inside it the band filled two
      // thirds of a phone's first screen with navy, against a brief
      // that asks for about a sixth.
      if (constraints.maxWidth < 560) {
        final tile = ((constraints.maxWidth - AppSpace.smd) / 2)
            .clamp(0.0, double.infinity);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ConsoleHero(
              padding: const EdgeInsets.all(AppSpace.md + 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // No role sentence here: four lines of it made the
                  // band two fifths of a phone's first screen.
                  _bandGreeting(compact: true),
                  const SizedBox(height: AppSpace.md),
                  actions,
                ],
              ),
            ),
            const SizedBox(height: AppSpace.smd),
            Wrap(
              spacing: AppSpace.smd,
              runSpacing: AppSpace.smd,
              children: [
                for (final m in metrics)
                  SizedBox(
                    width: tile,
                    child: StatCard(
                        label: m.label, value: m.value, caption: m.caption),
                  ),
              ],
            ),
          ],
        );
      }
      return ConsoleHero(
      child: wide
          // Wide: the greeting and its buttons on the left, the four
          // figures as a block on the right, centred on each other.
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _bandGreeting(),
                      const SizedBox(height: AppSpace.lg),
                      actions,
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.xl),
                Expanded(
                    flex: 6, child: _BandMetrics(metrics: metrics)),
              ],
            )
          // Narrow: greeting, figures, then the buttons under the
          // thumb.
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _bandGreeting(),
                const SizedBox(height: AppSpace.lg),
                _BandMetrics(metrics: metrics),
                const SizedBox(height: AppSpace.lg),
                actions,
              ],
            ),
      );
    });
  }

  /// [compact] is the phone band: the chip, the greeting and the date,
  /// without the role sentence.
  Widget _bandGreeting({bool compact = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeroChip(
          // The rosette is the CEO's; a department wears a staff badge.
          icon: isSuper
              ? Icons.workspace_premium_outlined
              : Icons.badge_outlined,
          label: isSuper ? 'CEO · SUPER ADMIN' : departmentLabel,
        ),
        const SizedBox(height: AppSpace.md),
        RichText(
          text: TextSpan(
            style: AppType.h1(color: AppColors.textOnDark)
                .copyWith(fontSize: 30, letterSpacing: -0.8),
            children: [
              TextSpan(
                  text: firstName.isEmpty ? greeting : '$greeting, '),
              // The one coloured word on the band.
              if (firstName.isNotEmpty)
                TextSpan(
                    text: firstName,
                    style: const TextStyle(color: AppColors.heroAccent)),
            ],
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: AppSpace.sm),
          Text(roleLine,
              style: AppType.bodySmall(color: AppColors.textOnDarkMuted)),
        ],
        const SizedBox(height: AppSpace.sm),
        // Real context, not decoration: the actual calendar date the
        // figures on screen belong to.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_today_outlined,
                size: 13, color: AppColors.heroAccent),
            const SizedBox(width: 6),
            Text(
              dateLabel,
              style: AppType.bodySmall(color: AppColors.textOnDarkFaint)
                  .copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ],
    );
  }
}

/// The band's four headline numbers as glass panes ([HeroStat]).
/// Widths come from the parent (never a fixed tile width), so the grid
/// is 4-across when there is room and 2×2 otherwise.
class _BandMetrics extends StatelessWidget {
  const _BandMetrics({required this.metrics});

  final List<({String label, String value, String caption})> metrics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 680 ? 4 : 2;
      final width =
          ((constraints.maxWidth - (columns - 1) * AppSpace.smd) /
                  columns)
              .clamp(0.0, double.infinity);
      return Wrap(
        spacing: AppSpace.smd,
        runSpacing: AppSpace.smd,
        children: [
          for (final m in metrics)
            SizedBox(
              width: width,
              child: HeroStat(
                  label: m.label, value: m.value, caption: m.caption),
            ),
        ],
      );
    });
  }
}

/// One figure of the month so far against the same days of last month.
({String delta, KpiDeltaTone tone}) monthTrend(int now, int before) {
  if (before == 0) {
    return (
      delta: now == 0 ? 'Same as last month' : 'None by this day last month',
      tone: now == 0 ? KpiDeltaTone.flat : KpiDeltaTone.up,
    );
  }
  final pct = ((now - before) * 100 / before).round();
  if (pct == 0) return (delta: 'Same as last month', tone: KpiDeltaTone.flat);
  return (
    delta: '${pct > 0 ? '+' : ''}$pct% vs last month',
    tone: pct > 0 ? KpiDeltaTone.up : KpiDeltaTone.warn,
  );
}

/// This month so far beside the same days of last month, from the
/// leads the page already holds.
class _MonthTrend extends StatelessWidget {
  const _MonthTrend({required this.leads, required this.now});

  final List<Lead> leads;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final start = DateTime(now.year, now.month);
    final lastStart = DateTime(now.year, now.month - 1);
    // The same day of last month, or its last day when it is shorter.
    final lastDays = DateTime(now.year, now.month, 0).day;
    final lastEnd = DateTime(now.year, now.month - 1,
        now.day > lastDays ? lastDays : now.day, 23, 59, 59);
    bool thisMonth(DateTime? t) => t != null && !t.isBefore(start);
    bool lastMonth(DateTime? t) =>
        t != null && !t.isBefore(lastStart) && !t.isAfter(lastEnd);
    DateTime? won(Lead l) =>
        l.status == LeadStatus.won ? (l.wonAt ?? l.createdAt) : null;
    final enquiries = leads.where((l) => thisMonth(l.createdAt)).length;
    final enquiriesBefore =
        leads.where((l) => lastMonth(l.createdAt)).length;
    final wins = leads.where((l) => thisMonth(won(l))).length;
    final winsBefore = leads.where((l) => lastMonth(won(l))).length;
    int rate(int w, int e) => e == 0 ? 0 : (w * 100 / e).round();
    final r = rate(wins, enquiries);
    final rBefore = rate(winsBefore, enquiriesBefore);
    final e = monthTrend(enquiries, enquiriesBefore);
    final w = monthTrend(wins, winsBefore);
    final points = r - rBefore;
    final tiles = [
      (
        label: 'Enquiries this month',
        value: '$enquiries',
        delta: e.delta,
        tone: e.tone,
        caption: '$enquiriesBefore by this day last month',
      ),
      (
        label: 'Confirmed this month',
        value: '$wins',
        delta: w.delta,
        tone: w.tone,
        caption: '$winsBefore by this day last month',
      ),
      (
        label: 'Conversion this month',
        value: '$r%',
        delta: points == 0
            ? 'Same as last month'
            : '${points > 0 ? '+' : ''}$points points vs last month',
        tone: points == 0
            ? KpiDeltaTone.flat
            : points > 0
                ? KpiDeltaTone.up
                : KpiDeltaTone.warn,
        caption: '$rBefore% by this day last month',
      ),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 640 ? 3 : 1;
      final width =
          ((constraints.maxWidth - (columns - 1) * AppSpace.md) / columns)
              .clamp(0.0, double.infinity);
      return Wrap(
        key: const ValueKey('dashboard-month-trend'),
        spacing: AppSpace.md,
        runSpacing: AppSpace.sm,
        children: [
          for (final t in tiles)
            SizedBox(
              width: width,
              child: StatCard(
                  label: t.label,
                  value: t.value,
                  delta: t.delta,
                  deltaTone: t.tone,
                  caption: t.caption),
            ),
        ],
      );
    });
  }
}

class _KpiWrap extends StatelessWidget {
  const _KpiWrap({required this.cards, this.fiveFrom = 1180});

  /// A null icon is a tile of label and figure only, which leaves the
  /// label the tile's whole width.
  final List<
      ({
        String label,
        String value,
        Color color,
        IconData? icon,
        String? caption
      })> cards;

  /// The pane width from which the strip is five tiles across. A strip
  /// of five without icons can ask for it earlier (see
  /// [_OperationsToday]).
  final double fiveFrom;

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
      final columns = w >= fiveFrom ? 5 : w >= 900 ? 4 : w >= 640 ? 3 : 2;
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
              // B2's StatCard (redesign spec §3 KpiTile): cc tokens, so
              // the tiles follow dark mode; tabular value; caption
              // carries the secondary figure the old extra tiles held.
              child: StatCard(
                  label: c.label,
                  value: c.value,
                  color: c.color,
                  icon: c.icon,
                  caption: c.caption),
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
    // deskMetricsProvider folds a still-loading stream into empty
    // lists (`?? const []`), so without this check the pulse showed
    // five real-looking zeroes — and the attention queue an "All
    // clear" — for as long as the desk streams took to arrive. A
    // KPI that is not a live count yet must say so, not print 0
    // (premium-design-master §9). Watching the two streams here
    // adds no read: deskMetricsProvider already subscribes to both.
    final requestsAsync = ref.watch(hotelRequestsProvider);
    final quotesAsync = ref.watch(hotelQuotesProvider);
    if (!requestsAsync.hasValue || !quotesAsync.hasValue) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DashboardSectionHeader(
              icon: Icons.hotel_outlined, title: 'Procurement Pulse'),
          const SizedBox(height: AppSpace.md),
          Text(
              requestsAsync.hasError || quotesAsync.hasError
                  ? 'Could not load the desk — open the Procurement '
                      'Desk for details.'
                  : 'Loading the desk…',
              style: AppType.bodySmall()),
        ],
      );
    }
    final m = ref.watch(deskMetricsProvider);
    final needBooking = (m.byStatus[RequestStatus.rateSelected] ?? 0) +
        (m.byStatus[RequestStatus.awaitingCustomer] ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // NOT const: the header title reads `cc.textPrimary`;
        // a const instance would keep its light-mode colour
        // after a brightness toggle (dark-on-dark heading).
        DashboardSectionHeader(
            icon: Icons.hotel_outlined, title: 'Procurement Pulse'),
        const SizedBox(height: AppSpace.md),
        // Five in one row from a 980 px pane and no icons, like
        // Operations today above it: with the usual 1180 this strip
        // was four tiles and one alone right under a row of five.
        _KpiWrap(fiveFrom: 980, cards: [
          (
            label: 'New requests',
            value: '${m.byStatus[RequestStatus.newRequest] ?? 0}',
            color: cc.gold600,
            icon: null,
            caption: null
          ),
          (
            label: 'Awaiting vendors',
            value: '${m.awaitingVendors}',
            color: cc.ink500,
            icon: null,
            caption: null
          ),
          (
            label: 'Need booking',
            value: '$needBooking',
            color: cc.gold700,
            icon: null,
            caption: null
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
            icon: null,
            caption: null
          ),
          (
            label: 'Availability rate',
            value: m.responseRate == null
                ? '—'
                : '${(m.responseRate! * 100).round()}%',
            color: cc.success,
            icon: null,
            caption: null
          ),
        ]),
      ],
    );
  }
}

/// Today's operations for anyone who works bookings: who departs today
/// and tomorrow, which hotels expect a check-in today, which services
/// a supplier has not confirmed, and which booking tasks are overdue.
///
/// Every figure is `applyLens` over the same department-scoped list
/// the Booking CRM shows — the function its own tiles call — so a
/// number here is exactly the number of rows the Booking CRM opens.
/// Nothing is stored and nothing is marked: this only reads.
class _OperationsToday extends ConsumerWidget {
  const _OperationsToday({this.onOpenSection, this.canOpenSection});

  final void Function(String label)? onOpenSection;
  final bool Function(String label)? canOpenSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(confirmedBookingsProvider);
    final canOpen = onOpenSection != null &&
        (canOpenSection == null || canOpenSection!('Booking CRM'));
    final header = Row(
      children: [
        Expanded(
          child: DashboardSectionHeader(
              icon: Icons.event_available_outlined,
              title: 'Operations today'),
        ),
        if (canOpen)
          TextButton(
            onPressed: () => onOpenSection!('Booking CRM'),
            child: const Text('Open Booking CRM'),
          ),
      ],
    );
    // The two operations boards, offered only to a login that can open
    // them (the same gate as the header's button), under the tiles in
    // both branches below.
    bool canOpenBoard(String label) =>
        onOpenSection != null &&
        (canOpenSection == null || canOpenSection!(label));
    final links = <Widget>[
      if (canOpenBoard('Transport dispatch'))
        TextButton.icon(
          icon: const Icon(Icons.directions_bus_outlined, size: 16),
          label: const Text('Open Transport dispatch'),
          onPressed: () => onOpenSection!('Transport dispatch'),
        ),
      if (canOpenBoard('Hotel check-ins'))
        // The tile above counts bookings through the Booking CRM's lens;
        // the board counts each hotel stay, so the two figures can
        // differ (design 5.11.3, R20).
        Tooltip(
          message:
              'The board counts each hotel stay. This panel counts bookings.',
          child: TextButton.icon(
            icon: const Icon(Icons.bed_outlined, size: 16),
            label: const Text('Open Hotel check-ins'),
            onPressed: () => onOpenSection!('Hotel check-ins'),
          ),
        ),
    ];
    // Not a live count yet is said, never printed as 0.
    if (!async.hasValue) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: AppSpace.md),
          Text(
              async.hasError
                  ? 'Could not load the bookings. Open the Booking CRM '
                      'for details.'
                  : 'Loading the bookings…',
              style: AppType.bodySmall()),
          if (links.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                children: links),
          ],
        ],
      );
    }
    final mine = ref.watch(myBookingsProvider);
    final now = DateTime.now();
    int count(BookingLens lens) => applyLens(mine, lens, now).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: AppSpace.md),
        // Five tiles in ONE row from a 980 px pane, which is what a
        // 1280 px laptop window leaves beside the side menu (984). At
        // the usual 1180 the strip was four tiles and one alone on a
        // second row on every laptop. No icons here: a 184 px tile
        // then has room for "DEPARTING TOMORROW" in full.
        _KpiWrap(fiveFrom: 980, cards: [
          (
            label: 'Departing today',
            value: '${count(BookingLens.departingToday)}',
            color: cc.gold600,
            icon: null,
            caption: null
          ),
          (
            label: 'Departing tomorrow',
            value: '${count(BookingLens.departingTomorrow)}',
            color: cc.ink500,
            icon: null,
            caption: null
          ),
          (
            // The Booking CRM's own name for this list. ("Hotel
            // check-ins today" was wider than the tile.)
            label: 'Check-ins today',
            value: '${count(BookingLens.checkInsToday)}',
            color: cc.gold700,
            icon: null,
            caption: null
          ),
          (
            label: 'Awaiting supplier',
            value: '${count(BookingLens.unconfirmed)}',
            color: cc.ink800,
            icon: null,
            caption: null
          ),
          (
            label: 'Overdue tasks',
            value: '${count(BookingLens.overdueTasks)}',
            color: cc.error,
            icon: null,
            caption: null
          ),
        ]),
        if (links.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          Wrap(
              spacing: AppSpace.sm, runSpacing: AppSpace.xs, children: links),
        ],
      ],
    );
  }
}

/// Today's money for accounts/super logins: sales and receipts booked
/// today, what customers still owe, and what is in the till — from the
/// same ledger stream the finance screens use, so the numbers agree.
class _AccountsPulse extends ConsumerWidget {
  const _AccountsPulse({this.onOpenSection, this.canOpenSection});

  /// Section jump for the error state's "Open Finance Dashboard"
  /// action (2026-12-07 audit: the copy named a destination the
  /// operator then had to hunt for in the rail). Same contract as
  /// [AdminDashboardHome.onOpenSection]; null = no button.
  final void Function(String label)? onOpenSection;
  final bool Function(String label)? canOpenSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // NOT const: see _ProcurementPulse — the header title
    // reads `cc`, so it must rebuild on a brightness toggle.
    final header = DashboardSectionHeader(
        icon: Icons.account_balance_outlined, title: 'Accounts Pulse');
    final txnsAsync = ref.watch(finTxnsProvider);
    final partiesAsync = ref.watch(partiesProvider);
    final accountsAsync = ref.watch(finAccountsProvider);
    // Parties/accounts were `?? const []` below this check, so while
    // either stream was still loading the pulse printed a real-
    // looking "Outstanding Rs 0 / Bank & cash Rs 0" — a fake zero
    // on a money tile. All three streams must have landed before
    // any figure here is shown as a figure.
    if (!txnsAsync.hasValue ||
        !partiesAsync.hasValue ||
        !accountsAsync.hasValue) {
      final failed = txnsAsync.hasError ||
          partiesAsync.hasError ||
          accountsAsync.hasError;
      final canOpenFinance = onOpenSection != null &&
          (canOpenSection == null ||
              canOpenSection!('Finance Dashboard'));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: AppSpace.md),
          Text(
              failed
                  ? 'Could not load the books — open the Finance '
                      'Dashboard for details.'
                  : 'Loading the books…',
              style: AppType.bodySmall()),
          if (failed && canOpenFinance) ...[
            const SizedBox(height: AppSpace.sm),
            TextButton(
              onPressed: () => onOpenSection!('Finance Dashboard'),
              style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44)),
              child: const Text('Open Finance Dashboard'),
            ),
          ],
        ],
      );
    }
    final txns = txnsAsync.value!;
    final parties = partiesAsync.value!;
    final accounts = accountsAsync.value!;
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
            icon: Icons.point_of_sale_outlined,
            caption: null
          ),
          (
            label: 'Received today',
            value: rs(sumToday(VoucherType.receipt)),
            color: cc.success,
            icon: Icons.call_received,
            caption: null
          ),
          (
            label: 'Outstanding',
            value: rs(receivable),
            color: cc.error,
            icon: Icons.pending_actions_outlined,
            caption: null
          ),
          (
            label: 'Bank & cash',
            value: rs(cash),
            color: cc.ink500,
            icon: Icons.account_balance_wallet_outlined,
            caption: null
          ),
        ]),
      ],
    );
  }
}

/// Illustrated empty state for dashboard panels — an invitation, not a
/// dead end. Icon + helpful copy, centered; never a blank panel, never
/// a fake row.
class _DashboardEmpty extends StatelessWidget {
  const _DashboardEmpty({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: cc.mist,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 24, color: cc.ink500),
            ),
            const SizedBox(height: AppSpace.smd),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The dashboard's "New quotation" — the SAME entry B1's sidebar CTA
/// uses: the popup-guided flow, then the builder. When the console
/// supplies [onOpenSection] (B1.1), the operator lands on Quotations
/// after the builder pops, exactly as the sidebar CTA lands them:
/// the section switch rebuilds the list, so a just-saved quotation
/// is there from the real refetch. Without it the operator returns
/// here, as before B1.1. The builder numbers and saves exactly as
/// from the list either way.
Future<void> _openNewQuotation(BuildContext context, StaffMember me,
    {void Function(String label)? onOpenSection}) async {
  final choice = await showNewQuotationFlow(context, viewer: me);
  if (choice == null || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => AdminQuotationBuilder(
        viewer: me,
        type: choice.type,
        header: choice.header,
      ),
    ),
  );
  if (!context.mounted) return;
  onOpenSection?.call('Quotations');
}

/// One line of the attention queue: tinted icon, what, and why it
/// matters. A Review button appears only when [onReview] is given —
/// [_AttentionQueue] passes one only when the console supplied a
/// section-jump callback AND this login can open the row's section;
/// otherwise the row is display-only, exactly as before B1.1.
class _AttentionRow extends StatelessWidget {
  const _AttentionRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.onReview,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.smd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: cc.mist,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: AppSpace.sm2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 11.5)),
              ],
            ),
          ),
          if (onReview != null)
            TextButton(
              onPressed: onReview,
              style: TextButton.styleFrom(
                // 44px floor: padding alone rendered this ~36px
                // tall, under the console's tap-target minimum.
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.sm, vertical: 8),
              ),
              child: const Text('Review ›'),
            ),
        ],
      ),
    );
  }
}

/// The queue's empty state: nothing anywhere needs a human.
class _AllClear extends StatelessWidget {
  const _AllClear();

  @override
  Widget build(BuildContext context) {
    // NOT const: EmptyState paints from `cc`; a const instance
    // would keep light-mode colours after a brightness toggle.
    return EmptyState.noneExist(
      icon: Icons.check_circle_outline,
      title: 'All clear',
      message: 'Nothing needs attention right now.',
    );
  }
}

/// "What needs attention" (spec §4.1): actionable rows backed only by
/// counts this screen already computes. A zero is not a row — the
/// queue's job is to be empty on a clear desk, and the all-clear state
/// says so in words instead of showing zeroes.
///
/// Review buttons (B1.1): each row jumps by exact sidebar label via
/// [onOpenSection] — lead work to Leads & CRM, payments pending to
/// Leads & CRM too (2026-12-07 audit: the count behind that row is
/// WON LEADS with money outstanding, and the old jump to Invoices &
/// Receipts landed the operator on a list that does not contain
/// them — a Review button must land where its count lives), the
/// procurement line to Procurement Desk. A button renders only when
/// the console supplied the callback and [canOpenSection] says this
/// login can open that section — the same permission-filtered list
/// the sidebar renders — so the queue never promises a jump the
/// sidebar would not offer. Without the callback the rows are
/// display-only, as in B3.
///
/// Spec's "vouchers ready" row is the procurement line below: the
/// home loads no voucher data, and requests awaiting booking are
/// the desk's actionable count.
class _AttentionQueue extends StatelessWidget {
  const _AttentionQueue({
    required this.quotedCount,
    required this.freshCount,
    required this.unassignedFresh,
    required this.followUpsDue,
    required this.paymentPending,
    required this.canSeeProcurement,
    this.onOpenSection,
    this.canOpenSection,
  });

  final int quotedCount;
  final int freshCount;
  final int unassignedFresh;
  final int followUpsDue;
  final int paymentPending;
  final bool canSeeProcurement;
  final void Function(String label)? onOpenSection;
  final bool Function(String label)? canOpenSection;

  /// The Review action for a row, or null when the row must stay
  /// display-only: no callback from the console, or this login
  /// cannot open the row's section.
  VoidCallback? _review(String label) {
    final open = onOpenSection;
    if (open == null) return null;
    if (canOpenSection != null && !canOpenSection!(label)) return null;
    return () => open(label);
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      if (quotedCount > 0)
        _AttentionRow(
          icon: Icons.request_quote_outlined,
          color: cc.warning,
          title: '$quotedCount quotes awaiting decision',
          subtitle: 'Customers have the price — chase the reply',
          onReview: _review('Website Leads'),
        ),
      if (freshCount > 0)
        _AttentionRow(
          icon: Icons.bolt_outlined,
          color: cc.gold600,
          title: '$freshCount new enquiries',
          subtitle: unassignedFresh > 0
              ? '$unassignedFresh unassigned — assign an owner'
              : 'All assigned — first touch pending',
          onReview: _review('Website Leads'),
        ),
      if (followUpsDue > 0)
        _AttentionRow(
          icon: Icons.alarm,
          color: cc.error,
          title: '$followUpsDue follow-ups due',
          subtitle: 'Due today or overdue — see the list below',
          onReview: _review('Website Leads'),
        ),
      if (paymentPending > 0)
        _AttentionRow(
          icon: Icons.paid_outlined,
          color: cc.error,
          title: '$paymentPending payments pending',
          subtitle: 'Won leads with money still to receive',
          onReview: _review('Website Leads'),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          rows[i],
        ],
        if (canSeeProcurement)
          _ProcurementAttentionRow(
            showDivider: rows.isNotEmpty,
            showAllClearIfZero: rows.isEmpty,
            onReview: _review('Procurement Desk'),
          ),
        if (rows.isEmpty && !canSeeProcurement) _AllClear(),
      ],
    );
  }
}

/// The procurement line of the attention queue — its own widget so the
/// deskMetrics subscription happens only for procurement.view holders
/// (the gate-outside-widget rule the pulses follow).
class _ProcurementAttentionRow extends ConsumerWidget {
  const _ProcurementAttentionRow({
    required this.showDivider,
    required this.showAllClearIfZero,
    this.onReview,
  });

  final bool showDivider;
  final bool showAllClearIfZero;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Same still-loading fold as _ProcurementPulse: deskMetrics
    // reads empty lists until the streams land, which here meant a
    // false "All clear" on a desk that had not loaded yet. While
    // loading, say so in one muted line (only when this row owns
    // the empty state) instead of declaring the desk clear.
    final requestsAsync = ref.watch(hotelRequestsProvider);
    final quotesAsync = ref.watch(hotelQuotesProvider);
    if (!requestsAsync.hasValue || !quotesAsync.hasValue) {
      if (!showAllClearIfZero) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.smd),
        child: Text(
            requestsAsync.hasError || quotesAsync.hasError
                ? 'Could not check the procurement desk.'
                : 'Checking the procurement desk…',
            style: AppType.bodySmall(color: cc.textTertiary)),
      );
    }
    final m = ref.watch(deskMetricsProvider);
    final needBooking = (m.byStatus[RequestStatus.rateSelected] ?? 0) +
        (m.byStatus[RequestStatus.awaitingCustomer] ?? 0);
    if (needBooking == 0) {
      return showAllClearIfZero
          ? _AllClear()
          : const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showDivider) const Divider(height: 1),
        _AttentionRow(
          icon: Icons.event_available_outlined,
          color: cc.gold700,
          title: '$needBooking requests need booking',
          subtitle: 'Rates selected — book them before they lapse',
          onReview: onReview,
        ),
      ],
    );
  }
}

/// The sales pipeline as one strip (spec §4.1): every stage's count
/// from the same scoped lead list. Enquiries/Bookings split by lead
/// kind; the middle stages by status. Contacted and Lost are here
/// because the old KPI tiles carried them — the strip is where they
/// live now, not dropped.
class _PipelineStrip extends StatelessWidget {
  const _PipelineStrip({required this.stages});

  final List<({String label, int value, Color color})> stages;

  @override
  Widget build(BuildContext context) {
    Widget cell(({String label, int value, Color color}) s) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${s.value}',
                style: AppType.price(color: s.color).copyWith(
                    fontSize: 21,
                    fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(height: 2),
            Text(s.label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppType.eyebrow(color: cc.textTertiary)
                    .copyWith(fontSize: 9.5, letterSpacing: 1.0)),
          ],
        );
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 540) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < stages.length; i++) ...[
              Expanded(child: cell(stages[i])),
              // A dot, not a chevron (2026-12-07 audit): chevrons
              // promised a funnel sequence, but "Bookings" is a lead
              // KIND overlapping every status and "Lost" is an exit,
              // not a stage after Confirmed — the counts were never
              // monotonic and the arrows said they should be.
              if (i < stages.length - 1)
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: cc.lineStrong,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ],
        );
      }
      return Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.sm,
        children: [
          for (final s in stages) SizedBox(width: 92, child: cell(s)),
        ],
      );
    });
  }
}

/// Quick actions (spec §4.1) — only the actions that have a real
/// entry point reachable from the dashboard: New quotation (the B1
/// flow) and New booking (the Booking CRM quick-add dialog, which
/// re-checks bookings.update itself). The spec's Issue voucher has no
/// standalone entry (issuing needs a booking in hand) and Add lead's
/// dialog is private to the Leads section — both flagged in the B3
/// report rather than faked here.
class _QuickActions extends ConsumerWidget {
  const _QuickActions({this.onOpenSection});

  /// Section jump for the post-builder Quotations landing (B1.1);
  /// see [AdminDashboardHome.onOpenSection].
  final void Function(String label)? onOpenSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(staffSelfProvider).value;
    final canBook = staffCan(me, 'bookings.update');
    if (me == null && !canBook) {
      return Text('No quick actions for this account.',
          style: AppType.bodySmall(color: cc.textTertiary));
    }
    // Demoted: the command band above already carries the screen's
    // one Filled "New quotation" primary — two filled primaries for
    // one action split the accent.
    final quotationButton = me == null || !staffCan(me, 'quotations.manage')
        ? null
        : OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
            ),
            onPressed: () => _openNewQuotation(context, me,
                onOpenSection: onOpenSection),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('New quotation'),
          );
    final bookingButton = !canBook
        ? null
        : OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
            ),
            onPressed: () => showNewBooking(context, ref),
            icon: const Icon(Icons.event_available_outlined, size: 16),
            label: const Text('New booking'),
          );
    // Narrow panes stack the pair full-width (2026-12-07 audit):
    // side by side in a ~290px phone panel each button got ~140px
    // and "New quotation" truncated to an ellipsis — the console's
    // most-used action, unreadable at the width staff actually hold.
    return LayoutBuilder(builder: (context, constraints) {
      final buttons = [?quotationButton, ?bookingButton];
      if (buttons.length == 2 && constraints.maxWidth < 420) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            buttons[0],
            const SizedBox(height: AppSpace.sm),
            buttons[1],
          ],
        );
      }
      return Row(
        children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.sm),
            Expanded(child: buttons[i]),
          ],
        ],
      );
    });
  }
}

/// Collection at a glance (spec §4.1) for the same logins as the
/// Accounts Pulse — it watches the same providers, so it adds no new
/// read and no new subscription for anyone the gate excludes.
///
/// The rate is all-time receipts over (receipts + outstanding),
/// computed from the ledger list already loaded here. The old home
/// computed no rate; the formula is stated on the card so the number
/// never pretends to be Finance's own definition.
class _CollectionCard extends ConsumerWidget {
  const _CollectionCard({this.onOpenSection, this.canOpenSection});

  /// See [_AccountsPulse.onOpenSection] — same error-state jump.
  final void Function(String label)? onOpenSection;
  final bool Function(String label)? canOpenSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txnsAsync = ref.watch(finTxnsProvider);
    final partiesAsync = ref.watch(partiesProvider);
    // Same fake-zero guard as _AccountsPulse: with parties still
    // loading, outstanding read Rs 0 and the rate read a perfect
    // 100% — the best-looking lie on the page.
    if (!txnsAsync.hasValue || !partiesAsync.hasValue) {
      final failed = txnsAsync.hasError || partiesAsync.hasError;
      final canOpenFinance = onOpenSection != null &&
          (canOpenSection == null ||
              canOpenSection!('Finance Dashboard'));
      return DashboardPanel(
        title: 'Collection',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                failed
                    ? 'Could not load the books — open the Finance '
                        'Dashboard for details.'
                    : 'Loading the books…',
                style: AppType.bodySmall()),
            if (failed && canOpenFinance) ...[
              const SizedBox(height: AppSpace.sm),
              TextButton(
                onPressed: () => onOpenSection!('Finance Dashboard'),
                style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44)),
                child: const Text('Open Finance Dashboard'),
              ),
            ],
          ],
        ),
      );
    }
    final txns = txnsAsync.value!;
    final parties = partiesAsync.value!;
    final received = txns
        .where((x) => x.voucher == VoucherType.receipt && isLiveTxn(x))
        .fold(0, (s, x) => s + x.amountPkr);
    final outstanding = parties
        .where((p) => p.isReceivable && p.enabled)
        .fold(0, (s, p) => s + partyBalance(p, txns));
    final denom = received + outstanding;
    final double? rate =
        denom > 0 ? (received / denom).clamp(0.0, 1.0).toDouble() : null;
    Widget kv(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    style: AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontSize: 12.5)),
              ),
              Text(value,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [
                            FontFeature.tabularFigures()
                          ])),
            ],
          ),
        );
    return DashboardPanel(
      title: 'Collection',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // No rate is said in words. A lone 26 px dash above an
          // empty bar read as a broken card. (There can be receipts
          // and still no rate, when customers are in credit overall.)
          if (rate == null)
            Text(received > 0 ? 'No rate yet' : 'No receipts yet',
                style: AppType.body(color: cc.textSecondary))
          else
            Text('${(rate * 100).round()}%',
                style: AppType.price().copyWith(
                    fontSize: 26,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(height: AppSpace.sm),
          DashboardProgressBar(value: rate ?? 0.0),
          const SizedBox(height: AppSpace.md),
          kv('Received (all time)', rs(received)),
          kv('Outstanding', rs(outstanding)),
          const SizedBox(height: AppSpace.sm),
          Text('Rate: receipts against receipts + outstanding, '
              'all time.',
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 10.5)),
        ],
      ),
    );
  }
}
