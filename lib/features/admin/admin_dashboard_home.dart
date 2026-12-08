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
import 'admin_booking_crm.dart' show BookingLens, applyLens;
import 'admin_hotel_desk.dart';
import 'admin_providers.dart';
import 'booking_providers.dart';
import 'booking_quick_add.dart';
import 'dashboard/dashboard_panel.dart';
import 'dashboard/dashboard_progress_bar.dart';
import 'dashboard/dashboard_section_header.dart';
import 'quotation/admin_quotation_builder.dart';
import 'quotation/quotation_new_flow.dart';
import 'widgets/admin_ui.dart';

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
        final canSeeProcurement =
            me != null && staffCan(me, 'procurement.view');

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
          padding: const EdgeInsets.all(AppSpace.lg),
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
                departmentLabel: me?.department.label ?? '',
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
                        : 'Your ${me.department.label} '
                            'workspace — leads, follow-ups '
                            'and documents in real time.'),
                dateLabel:
                    DateFormat('EEEE, d MMMM yyyy').format(now),
                metrics: [
                  (
                    label: 'Total enquiries',
                    value: '${scoped.length}',
                    caption: '$leadsToday today',
                  ),
                  (
                    label: 'Awaiting decision',
                    value: '$quotedCount',
                    caption: 'quoted, awaiting reply',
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
                onNewQuotation: me != null
                    ? () => _openNewQuotation(context, me,
                        onOpenSection: onOpenSection)
                    : null,
              ),
              const SizedBox(height: AppSpace.xl),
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
                    ),
                  ),
                  const SizedBox(width: AppSpace.lg, height: AppSpace.lg),
                  Expanded(
                    flex: _paneWidth(context) > 1000 ? 2 : 0,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DashboardPanel(
                          title: 'Quick actions',
                          child: _QuickActions(
                              onOpenSection: onOpenSection),
                        ),
                        if (canSeeAccounts) ...[
                          const SizedBox(height: AppSpace.lg),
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
              if (me != null && staffCan(me, 'bookings.view')) ...[
                const SizedBox(height: AppSpace.xl),
                _OperationsToday(
                    onOpenSection: onOpenSection,
                    canOpenSection: canOpenSection),
              ],
              if (canSeeProcurement) ...[
                const SizedBox(height: AppSpace.xl),
                _ProcurementPulse(),
              ],
              if (canSeeAccounts) ...[
                const SizedBox(height: AppSpace.xl),
                _AccountsPulse(
                    onOpenSection: onOpenSection,
                    canOpenSection: canOpenSection),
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
              Flex(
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
                                                  'Leads & CRM')))
                                      ? () => onOpenSection!(
                                          'Leads & CRM')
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
/// The gradient and type use [AppColors] directly, NOT `cc`: the band
/// is a brand surface that stays dark in both brightnesses (like the
/// sidebar rail), while `cc`'s ink ramp inverts in dark mode and
/// would paint the band near-white. The numbers are the same scoped
/// counts the retired StatCards read — no new providers, no new
/// reads. Elevation is e2 (raised) over the panels' e1.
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.ink900, AppColors.ink800, AppColors.ink500],
          stops: [0.0, 0.55, 1.0],
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.e2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: wide ? 5 : 0,
                child: _bandGreeting(),
              ),
              SizedBox(
                width: wide ? AppSpace.xl : 0,
                height: wide ? 0 : AppSpace.lg,
              ),
              Expanded(
                flex: wide ? 6 : 0,
                child: _BandMetrics(metrics: metrics),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          Wrap(
            spacing: AppSpace.smd,
            runSpacing: AppSpace.smd,
            children: [
              if (onNewQuotation != null)
                FilledButton.icon(
                  // gold600, not gold500: white on gold500 is 4.32:1,
                  // under AA — the same call B1 made for the sidebar
                  // CTA. AppColors (not cc) so the primary reads the
                  // same on the always-dark band in both brightnesses.
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold600,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: onNewQuotation,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('New quotation'),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(
                      color: Colors.white.withValues(alpha: .45)),
                  minimumSize: const Size(0, 44),
                ),
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh'),
              ),
              if (onSync != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                        color: Colors.white.withValues(alpha: .45)),
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: onSync,
                  icon: const Icon(Icons.cloud_download_outlined,
                      size: 16),
                  label: const Text('Sync website content'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bandGreeting() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border:
                Border.all(color: Colors.white.withValues(alpha: .22)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.workspace_premium_outlined,
                size: 12, color: AppColors.gold300),
            const SizedBox(width: 5),
            Text(
                isSuper
                    ? 'CEO · SUPER ADMIN'
                    : departmentLabel.toUpperCase(),
                style: AppType.eyebrow(color: AppColors.gold300)
                    .copyWith(fontSize: 9, letterSpacing: 1.6)),
          ]),
        ),
        const SizedBox(height: AppSpace.md),
        RichText(
          text: TextSpan(
            style:
                AppType.h1(color: Colors.white).copyWith(fontSize: 30),
            children: [
              TextSpan(
                  text: firstName.isEmpty ? greeting : '$greeting, '),
              if (firstName.isNotEmpty)
                TextSpan(
                    text: firstName,
                    style: const TextStyle(
                        fontStyle: FontStyle.italic,
                        color: AppColors.gold300)),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        Text(roleLine,
            style: AppType.bodySmall(
                color: AppColors.textOnDarkMuted)),
        const SizedBox(height: AppSpace.sm),
        // Real context, not decoration: the actual calendar date the
        // figures on screen belong to.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_today_outlined,
                size: 13, color: AppColors.gold300),
            const SizedBox(width: 6),
            Text(
              dateLabel,
              style: AppType.labelSmall(
                      color: AppColors.textOnDarkMuted)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ],
    );
  }
}

/// The band's four headline numbers: label + large tabular value +
/// caption, set directly on the gradient. Widths come from the
/// parent (never a fixed tile width), so the grid is 4-across when
/// there is room and 2×2 on a phone.
class _BandMetrics extends StatelessWidget {
  const _BandMetrics({required this.metrics});

  final List<({String label, String value, String caption})> metrics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 680 ? 4 : 2;
      final width =
          ((constraints.maxWidth - (columns - 1) * AppSpace.md) /
                  columns)
              .clamp(0.0, double.infinity);
      return Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.lg,
        children: [
          for (final m in metrics)
            SizedBox(width: width, child: _BandMetric(metric: m)),
        ],
      );
    });
  }
}

class _BandMetric extends StatelessWidget {
  const _BandMetric({required this.metric});

  final ({String label, String value, String caption}) metric;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(metric.label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.eyebrow(color: AppColors.gold300)
                .copyWith(fontSize: 10, letterSpacing: 1.4)),
        const SizedBox(height: AppSpace.xs),
        Text(metric.value,
            style: AppType.price(color: Colors.white)
                .copyWith(fontSize: 34, height: 1)),
        const SizedBox(height: AppSpace.xs),
        Text(metric.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall(
                    color: AppColors.textOnDarkMuted)
                .copyWith(fontSize: 11.5)),
      ],
    );
  }
}

class _KpiWrap extends StatelessWidget {
  const _KpiWrap({required this.cards});

  final List<
      ({
        String label,
        String value,
        Color color,
        IconData icon,
        String? caption
      })> cards;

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
        _KpiWrap(cards: [
          (
            label: 'New requests',
            value: '${m.byStatus[RequestStatus.newRequest] ?? 0}',
            color: cc.gold600,
            icon: Icons.fiber_new_outlined,
            caption: null
          ),
          (
            label: 'Awaiting vendors',
            value: '${m.awaitingVendors}',
            color: cc.ink500,
            icon: Icons.hourglass_top_outlined,
            caption: null
          ),
          (
            label: 'Need booking',
            value: '$needBooking',
            color: cc.gold700,
            icon: Icons.event_available_outlined,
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
            icon: Icons.paid_outlined,
            caption: null
          ),
          (
            label: 'Availability rate',
            value: m.responseRate == null
                ? '—'
                : '${(m.responseRate! * 100).round()}%',
            color: cc.success,
            icon: Icons.percent_outlined,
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
        _KpiWrap(cards: [
          (
            label: 'Departing today',
            value: '${count(BookingLens.departingToday)}',
            color: cc.gold600,
            icon: Icons.flight_takeoff_outlined,
            caption: null
          ),
          (
            label: 'Departing tomorrow',
            value: '${count(BookingLens.departingTomorrow)}',
            color: cc.ink500,
            icon: Icons.event_outlined,
            caption: null
          ),
          (
            label: 'Hotel check-ins today',
            value: '${count(BookingLens.checkInsToday)}',
            color: cc.gold700,
            icon: Icons.hotel_outlined,
            caption: null
          ),
          (
            label: 'Awaiting supplier',
            value: '${count(BookingLens.unconfirmed)}',
            color: cc.ink800,
            icon: Icons.hourglass_top_outlined,
            caption: null
          ),
          (
            label: 'Overdue tasks',
            value: '${count(BookingLens.overdueTasks)}',
            color: cc.error,
            icon: Icons.assignment_late_outlined,
            caption: null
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
          onReview: _review('Leads & CRM'),
        ),
      if (freshCount > 0)
        _AttentionRow(
          icon: Icons.bolt_outlined,
          color: cc.gold600,
          title: '$freshCount new enquiries',
          subtitle: unassignedFresh > 0
              ? '$unassignedFresh unassigned — assign an owner'
              : 'All assigned — first touch pending',
          onReview: _review('Leads & CRM'),
        ),
      if (followUpsDue > 0)
        _AttentionRow(
          icon: Icons.alarm,
          color: cc.error,
          title: '$followUpsDue follow-ups due',
          subtitle: 'Due today or overdue — see the list below',
          onReview: _review('Leads & CRM'),
        ),
      if (paymentPending > 0)
        _AttentionRow(
          icon: Icons.paid_outlined,
          color: cc.error,
          title: '$paymentPending payments pending',
          subtitle: 'Won leads with money still to receive',
          onReview: _review('Leads & CRM'),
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
    final quotationButton = me == null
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
          Text(rate == null ? '—' : '${(rate * 100).round()}%',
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
