/// Leads & CRM — the working pipeline for every department.
///
/// CEO/Super Admin (and Accounts) see all leads with bulk multi-select
/// assignment to departments and staff; department users see only their
/// own queue. Every lead carries campaign + sheet source, custom form
/// answers, payment/document tracking and a full history thread.
library;

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_spec.dart';
import 'booking_detail.dart' show showBookingDetail;
import 'booking_quick_add.dart';
import 'booking_repo.dart';
import '../../core/marketing/attribution_labels.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/import_preview.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/inquiry.dart';
import '../../data/models/permissions.dart';
import 'admin_invoices.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_save.dart';
import 'widgets/app_table.dart';

final _fmt = DateFormat('d MMM, h:mm a');
String _when(DateTime? dt) => dt == null ? '—' : _fmt.format(dt);

// What the status MEANS; the tone owns the colour (widgets/admin_ui).
// `quoted` was ink800 here and `partial` was ink500 on the invoices
// board — one meaning, two blues.
Color _statusColor(LeadStatus s) => switch (s) {
      LeadStatus.fresh => StatusTone.waiting,
      LeadStatus.contacted => StatusTone.working,
      LeadStatus.quoted => StatusTone.working,
      LeadStatus.won => StatusTone.good,
      LeadStatus.lost => StatusTone.bad,
    }
        .color;

bool _isOverseer(StaffMember? me) =>
    me != null &&
    (me.department == Department.superAdmin ||
        me.department == Department.accounts);

class AdminLeadsSection extends ConsumerStatefulWidget {
  const AdminLeadsSection({super.key});

  @override
  ConsumerState<AdminLeadsSection> createState() =>
      _AdminLeadsSectionState();
}

/// The Leads columns.
///
/// Top-level so the properties can be asserted without pumping a
/// screen — the same shape the Booking CRM uses.
///
/// The visible set is what a desk works from at a glance; everything
/// else is one tick away in Columns and is searched whether shown or
/// not. The old list had no columns at all, so nothing here is being
/// taken away — this is the first time any of it is sortable.
List<AppColumn<Lead>> leadColumns(DateTime now) {
  bool overdue(Lead l) =>
      l.followUpAt != null &&
      l.followUpAt!.isBefore(now) &&
      l.status != LeadStatus.won &&
      l.status != LeadStatus.lost;

  return [
    AppColumn(
      id: 'created',
      label: 'Date',
      width: 96,
      text: (l) => _when(l.createdAt),
      // A date rendered "23 Aug" sorts alphabetically into nonsense.
      sortKey: (l) =>
          l.createdAt?.millisecondsSinceEpoch ?? -(1 << 62),
    ),
    AppColumn(id: 'name', label: 'Name', flex: 3, text: (l) => l.name),
    AppColumn(id: 'phone', label: 'Phone', flex: 2, text: (l) => l.phone),
    AppColumn(
      id: 'service',
      label: 'Service',
      flex: 2,
      text: (l) => l.service,
    ),
    AppColumn(
      id: 'value',
      label: 'Value (PKR)',
      width: 108,
      numeric: true,
      text: (l) => l.valuePkr == 0 ? '' : '${l.valuePkr}',
      sortKey: (l) => l.valuePkr,
    ),
    AppColumn(
      id: 'status',
      label: 'Status',
      width: 118,
      text: (l) => l.status.label,
      cell: (context, l) => Row(mainAxisSize: MainAxisSize.min, children: [
        StatusPill(l.status.label, _statusColor(l.status)),
        if (overdue(l)) ...[
          const SizedBox(width: 4),
          StatusPill('due', cc.error),
        ],
      ]),
    ),
    AppColumn(
      id: 'dept',
      label: 'Department',
      flex: 2,
      text: (l) => Department.byId(l.dept).label,
    ),
    AppColumn(
      id: 'assigned',
      label: 'Assigned',
      flex: 2,
      text: (l) => l.assignedTo,
    ),
    AppColumn(
      id: 'followUp',
      label: 'Follow-up',
      width: 106,
      hiddenByDefault: true,
      text: (l) => _when(l.followUpAt),
      sortKey: (l) => l.followUpAt?.millisecondsSinceEpoch ?? 1 << 62,
    ),
    AppColumn(
      id: 'ref',
      label: 'Reference',
      flex: 2,
      hiddenByDefault: true,
      text: (l) => l.requestRef,
    ),
    AppColumn(
      id: 'email',
      label: 'Email',
      flex: 2,
      hiddenByDefault: true,
      text: (l) => l.email,
    ),
    AppColumn(
      id: 'city',
      label: 'City',
      hiddenByDefault: true,
      text: (l) => l.city,
    ),
    AppColumn(
      id: 'source',
      label: 'Source',
      hiddenByDefault: true,
      text: (l) => l.source,
    ),
    AppColumn(
      id: 'campaign',
      label: 'Campaign',
      flex: 2,
      hiddenByDefault: true,
      text: (l) => l.campaign,
    ),
    AppColumn(
      id: 'payment',
      label: 'Payment',
      hiddenByDefault: true,
      text: (l) => l.paymentStatus,
    ),
    AppColumn(
      id: 'kind',
      label: 'Type',
      hiddenByDefault: true,
      text: (l) => l.kind.name,
    ),
    AppColumn(
      id: 'summary',
      label: 'Details',
      flex: 3,
      hiddenByDefault: true,
      text: (l) => l.summary,
    ),
  ];
}

class _AdminLeadsSectionState extends ConsumerState<AdminLeadsSection> {
  String _search = '';
  LeadStatus? _status;
  String? _dept;
  LeadKind? _kind;
  String? _source;
  String? _campaign;
  String? _payment;

  /// Selected lead keys ("collection/id") for bulk actions.
  final _selected = <String>{};
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  String _key(Lead l) => '${l.collection}/${l.id}';

  /// A department slice smaller than this, while the raw window is
  /// full, means the window is the reason — not the pipeline.
  static const _starvedBelow = 25;

  /// Where the automatic reach-back stops. Four pages is enough to find
  /// a quiet department's leads on a busy day; past it the honest answer
  /// is that they should search rather than scroll, and the button is
  /// still there.
  static const _autoWidenCeiling = 1000;

  List<Lead> _filter(List<Lead> all, StaffMember? me) {
    Iterable<Lead> out = all;
    if (!_isOverseer(me)) {
      out = out.where((l) => l.dept == me?.department.id);
    } else if (_dept != null) {
      out = out.where((l) => l.dept == _dept);
    }
    if (_status != null) out = out.where((l) => l.status == _status);
    if (_kind != null) out = out.where((l) => l.kind == _kind);
    if (_source != null) out = out.where((l) => l.source == _source);
    if (_campaign != null) {
      out = out.where((l) => l.campaign == _campaign);
    }
    if (_payment != null) {
      out = out.where((l) => l.paymentStatus == _payment);
    }
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      out = out.where((l) =>
          l.name.toLowerCase().contains(q) ||
          // "MF-REQ-20260821-0007" is what the customer reads off their
          // WhatsApp thread. The search could not find it.
          l.requestRef.toLowerCase().contains(q) ||
          l.phone.contains(q) ||
          l.email.toLowerCase().contains(q) ||
          l.city.toLowerCase().contains(q) ||
          l.campaign.toLowerCase().contains(q) ||
          l.summary.toLowerCase().contains(q));
    }
    return out.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final leadsAsync = ref.watch(leadsProvider);
    // `Cannot load leads: [cloud_firestore/permission-denied] …` is
    // not something a desk staffer can act on. AsyncSection says which
    // section failed, distinguishes a locked door from a dropped
    // connection, and offers Try again.
    return AsyncSection<List<Lead>>(
      value: leadsAsync,
      what: 'the leads',
      onRetry: () => ref.invalidate(leadsProvider),
      builder: (all) {
        final scoped = _isOverseer(me)
            ? all
            : all
                .where((l) => l.dept == me?.department.id)
                .toList(growable: false);
        final leads = _filter(all, me);
        // ── The window truncates BEFORE the department filter ────────
        //
        // The two streams fetch the newest 250 leads ACROSS ALL
        // DEPARTMENTS, and the department narrowing happens here, in
        // Dart, afterwards. On a busy day 250 newest leads can be
        // entirely other departments' — so a Visa-desk user opened this
        // screen, saw nothing, and reasonably concluded they had no
        // leads. The archive was there the whole time, one press of a
        // button they had no reason to press.
        //
        // The right fix is `.where('dept', …)` in the query, but that is
        // the first composite index this codebase would need, indexes
        // are deployed BY HAND here (deploy.yml says so, deliberately),
        // and until one exists the query throws FAILED_PRECONDITION for
        // every department user. Trading silence for an error page is
        // not an improvement.
        //
        // So: reach further back automatically when a user's own slice
        // is starved while the raw window is full. Bounded, so it always
        // terminates, and the strip below states what is loaded rather
        // than leaving the count to be inferred from an empty list.
        if (!_isOverseer(me) &&
            all.length >= ref.read(leadsWindowProvider) &&
            scoped.length < _starvedBelow &&
            ref.read(leadsWindowProvider) < _autoWidenCeiling) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) ref.read(leadsWindowProvider.notifier).widen();
          });
        }
        // The header (toolbar, KPIs, filters) is item 0 of one
        // virtualized list; each lead tile is built only when scrolled
        // into view. The old SingleChildScrollView built every tile
        // eagerly — and "Load older" made that WORSE with each press.
        final headerChildren = <Widget>[
                  SectionToolbar(
                    title: 'Leads & CRM',
                    subtitle: _isOverseer(me)
                        ? 'All departments — select leads to assign '
                            'them to a department or staff member.'
                        : '${me?.department.label ?? ''} pipeline',
                    count: leads.length,
                    actions: [
                      // Actions the user's PERMISSIONS actually allow —
                      // showing a crm.view-only account an Import
                      // button whose write the server will deny is a
                      // broken button, not a feature.
                      if (staffCan(me, 'crm.import'))
                        OutlinedButton.icon(
                          onPressed: () => _import(context),
                          icon: const Icon(Icons.upload_file_outlined,
                              size: 16),
                          label: const Text('Import Excel'),
                        ),
                      if (staffCan(me, 'crm.export')) ...[
                        OutlinedButton.icon(
                          onPressed: () => _export(leads, pdf: false),
                          icon: const Icon(Icons.grid_on, size: 16),
                          label: const Text('Excel'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _export(leads, pdf: true),
                          icon: const Icon(
                              Icons.picture_as_pdf_outlined,
                              size: 16),
                          label: const Text('PDF'),
                        ),
                      ],
                      if (staffCan(me, 'crm.create'))
                        FilledButton.icon(
                          onPressed: () => _newManualLead(context, me),
                          icon: const Icon(
                              Icons.person_add_alt_outlined,
                              size: 18),
                          label: const Text('New Lead'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.md),
                  _kpiRow(scoped),
                  const SizedBox(height: AppSpace.md),
                  _filters(all, me),
                  const SizedBox(height: AppSpace.md),
                  if (leads.isNotEmpty) ...[
                    _selectAllRow(leads),
                    const SizedBox(height: AppSpace.xs),
                  ],
        ];
        final canWiden = all.length >= ref.watch(leadsWindowProvider);
        final overseer = _isOverseer(me);
        return Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...headerChildren,
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppTable<Lead>(
                        stateKey: 'leads',
                        rows: leads,
                        rowId: _key,
                        columns: leadColumns(DateTime.now()),
                        searchHint: 'Search name / phone / campaign…',
                        initialSortId: 'created',
                        initialAscending: false,
                        // NO export here, deliberately. The toolbar
                        // already has Excel and PDF, they are gated on
                        // `crm.export`, and they carry nineteen columns
                        // including Reference and Value — both of which
                        // were added because their absence made the
                        // export useless. Two export buttons that
                        // produce different files is worse than one.
                        onOpen: (l) => showDialog<void>(
                          context: context,
                          builder: (context) => LeadDetailDialog(lead: l),
                        ),
                        quickView: (context, l) => _leadPeek(l),
                        // Bulk is an OVERSEER capability, exactly as it
                        // was: an empty list means the table renders no
                        // checkbox column at all.
                        bulkActions:
                            overseer ? _bulkActions(context) : const [],
                        emptyTitle: 'No leads match the filters',
                        emptyHint: 'New website inquiries, bookings, '
                            'Google Sheet campaign leads and manual '
                            'entries all land here automatically.',
                      ),
                      if (canWiden)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                vertical: AppSpace.md),
                            child: OutlinedButton.icon(
                              onPressed: () => ref
                                  .read(leadsWindowProvider.notifier)
                                  .widen(),
                              icon: const Icon(Icons.history, size: 16),
                              label: const Text('Load older leads'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Deleting leads asks first — the only bulk action with no undo.
  ///
  /// Moved off `_BulkBar` when the list became a table, and moved
  /// WHOLE. It counts each kind and names the documents that go with a
  /// booking, because "Delete 4 rows?" does not tell somebody that four
  /// customers' passport scans are about to go with them.
  Future<bool> _confirmDeleteLeads(
      BuildContext context, List<Lead> leads) async {
    final inquiries = leads.where((l) => l.kind == LeadKind.inquiry).length;
    final bookings = leads.length - inquiries;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Delete ${leads.length} '
                'lead${leads.length == 1 ? '' : 's'}?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text([
                  if (inquiries > 0)
                    '$inquiries inquir${inquiries == 1 ? 'y' : 'ies'}',
                  if (bookings > 0)
                    '$bookings booking${bookings == 1 ? '' : 's'}',
                ].join(' and ')),
                const SizedBox(height: 8),
                const Text('This is permanent — the lead, its notes '
                    'thread and its history are removed and there is '
                    'no undo.'),
                if (bookings > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'The $bookings booking${bookings == 1 ? '' : 's'} '
                    'may carry customer-uploaded passport / CNIC '
                    'documents. Those are deleted too.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep them')),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                    backgroundColor: cc.error),
                child: Text('Delete ${leads.length}'),
              ),
            ],
          ),
        ) ??
        false;
  }

  /// The peek: enough to decide whether to open the lead.
  Widget _leadPeek(Lead l) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.name, style: AppType.h3().copyWith(fontSize: 15)),
          if (l.requestRef.isNotEmpty)
            Text(l.requestRef, style: AppType.labelSmall()),
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: 4, runSpacing: 4, children: [
            StatusPill(l.status.label, _statusColor(l.status)),
            StatusPill(
                Department.byId(l.dept).label, cc.textTertiary),
            if (l.campaign.isNotEmpty)
              StatusPill(l.campaign, cc.ink500),
          ]),
          const SizedBox(height: AppSpace.sm),
          DetailRow('Phone', l.phone.isEmpty ? '—' : l.phone),
          DetailRow('Email', l.email.isEmpty ? '—' : l.email),
          DetailRow('City', l.city.isEmpty ? '—' : l.city),
          DetailRow('Service', l.service.isEmpty ? '—' : l.service),
          DetailRow('Value',
              l.valuePkr == 0 ? '—' : 'PKR ${l.valuePkr}'),
          DetailRow('Assigned', l.assignedTo.isEmpty ? '—' : l.assignedTo),
          DetailRow('Follow-up', _when(l.followUpAt)),
          if (l.summary.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            Text(l.summary, style: AppType.bodyDense()),
          ],
        ],
      );

  /// The four bulk actions, moved off the bespoke bar and onto the
  /// shared table's.
  ///
  /// Every one of them keeps the behaviour it had: `runGuarded` so a
  /// rules refusal says so instead of closing the bar and changing
  /// nothing, ONE batched write and one summary ping rather than a
  /// per-lead loop, and the delete naming the signed-in account when
  /// the rules refuse it — deleting leads is Super Admin only, and
  /// "log in as the right one" is the fix worth stating.
  List<AppBulkAction<Lead>> _bulkActions(BuildContext context) {
    final repo = ref.read(adminRepoProvider);
    return [
      AppBulkAction(
        label: 'Assign department',
        icon: Icons.apartment_outlined,
        onRun: (leads) async {
          final dept = await _pickDept(context);
          if (dept == null || !context.mounted) return;
          await runGuarded(
              context, () => repo.bulkAssignLeads(leads, dept: dept),
              success: '${leads.length} lead'
                  '${leads.length == 1 ? '' : 's'} moved to $dept.');
        },
      ),
      AppBulkAction(
        label: 'Assign staff',
        icon: Icons.person_pin_outlined,
        onRun: (leads) async {
          final staff = ref.read(staffListProvider).value ?? const [];
          final email = await _pickStaff(context, staff);
          if (email == null || !context.mounted) return;
          await runGuarded(
              context,
              () => repo.bulkAssignLeads(leads, staffEmail: email),
              success: '${leads.length} lead'
                  '${leads.length == 1 ? '' : 's'} assigned to $email.');
        },
      ),
      AppBulkAction(
        label: 'Set status',
        icon: Icons.flag_outlined,
        onRun: (leads) async {
          final picked = await showDialog<LeadStatus>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Set status for selection'),
              children: [
                for (final v in LeadStatus.values)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, v),
                    child: Text(v.label),
                  ),
              ],
            ),
          );
          if (picked == null || !context.mounted) return;
          // A booking-kind lead lives in /bookings, whose rules ask for
          // bookings.update, not crm.edit — and a batch is atomic, so
          // one such row used to fail the whole selection. Rows this
          // account cannot change are left out and counted.
          final me = ref.read(staffSelfProvider).value;
          final allowed = leads.where((l) => canChangeStatus(me, l)).toList();
          final skipped = leads.length - allowed.length;
          if (allowed.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('None of the selected leads can be changed '
                    'by this account — booking leads need the '
                    'bookings.update permission.')));
            return;
          }
          await runGuarded(
              context, () => repo.bulkSetLeadStatus(allowed, picked),
              success: '${allowed.length} lead'
                  '${allowed.length == 1 ? '' : 's'} set to '
                  '${picked.label}.'
                  '${skipped == 0 ? '' : ' $skipped booking lead'
                      '${skipped == 1 ? '' : 's'} skipped — '
                      'bookings.update needed.'}');
        },
      ),
      AppBulkAction(
        label: 'Delete',
        icon: Icons.delete_outline,
        destructive: true,
        // The table's generic confirm can only say "Delete 4 rows?".
        // This one counts the inquiries and the bookings separately and
        // warns that bookings carry customer-uploaded passport and CNIC
        // scans, which are deleted with them. That is not a detail to
        // trade for consistency.
        confirms: false,
        onRun: (leads) async {
          if (!await _confirmDeleteLeads(context, leads)) return;
          if (!context.mounted) return;
          try {
            final n = await repo.bulkDeleteLeads(leads);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('Deleted $n lead${n == 1 ? '' : 's'} '
                      'with their notes and documents.')));
            }
          } catch (e) {
            final who =
                FirebaseAuth.instance.currentUser?.email ?? 'nobody';
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('Delete failed: $e — you are signed in '
                      'as $who; deleting leads needs the Super Admin '
                      'account.')));
            }
          }
        },
      ),
    ];
  }

  Widget _kpiRow(List<Lead> scoped) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    bool isToday(DateTime? d) => d != null && !d.isBefore(today);
    final open = scoped.where((l) =>
        l.status != LeadStatus.won && l.status != LeadStatus.lost);
    final followupsDue = open.where((l) =>
        l.followUpAt != null &&
        l.followUpAt!.isBefore(now.add(const Duration(days: 1))));
    return Wrap(
      spacing: AppSpace.sm + 4,
      runSpacing: AppSpace.sm + 4,
      children: [
        StatCard(
            label: "Today's leads",
            value: '${scoped.where((l) => isToday(l.createdAt)).length}',
            icon: Icons.today_outlined),
        StatCard(
            label: 'New / untouched',
            value:
                '${scoped.where((l) => l.status == LeadStatus.fresh).length}',
            icon: Icons.fiber_new_outlined,
            color: cc.gold600),
        StatCard(
            label: 'Follow-ups due',
            value: '${followupsDue.length}',
            icon: Icons.alarm_outlined,
            color: cc.error),
        StatCard(
            label: 'Converted',
            value:
                '${scoped.where((l) => l.status == LeadStatus.won).length}',
            icon: Icons.emoji_events_outlined,
            color: cc.success),
        StatCard(
            label: 'Lost',
            value:
                '${scoped.where((l) => l.status == LeadStatus.lost).length}',
            icon: Icons.trending_down,
            color: cc.textTertiary),
        StatCard(
            label: 'Payment pending',
            value: '${scoped.where((l) => l.paymentPending).length}',
            icon: Icons.hourglass_bottom_outlined,
            color: cc.ink500),
      ],
    );
  }

  Widget _filters(List<Lead> all, StaffMember? me) {
    final sources = {for (final l in all) l.source}.toList()..sort();
    final campaigns = {
      for (final l in all)
        if (l.campaign.isNotEmpty) l.campaign
    }.toList()
      ..sort();
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ToolbarSearch(
          hint: 'Search name / phone / campaign…',
          // Debounced: every keystroke used to re-filter the whole list
          // and rebuild every row widget synchronously, so typing a
          // phone number was ten full-screen rebuilds in a second.
          onChanged: (v) {
            _searchDebounce?.cancel();
            _searchDebounce = Timer(const Duration(milliseconds: 250),
                () {
              if (mounted) setState(() => _search = v);
            });
          },
        ),
        FilterDropdown<LeadStatus?>(
          label: 'Status',
          value: _status,
          items: [null, ...LeadStatus.values],
          display: (s) => s?.label ?? 'All',
          onChanged: (v) => setState(() => _status = v),
        ),
        if (_isOverseer(me))
          FilterDropdown<String?>(
            label: 'Dept',
            value: _dept,
            items: [
              null,
              for (final d in Department.values)
                if (d != Department.superAdmin) d.id
            ],
            display: (d) => d == null ? 'All' : Department.byId(d).label,
            onChanged: (v) => setState(() => _dept = v),
          ),
        FilterDropdown<String?>(
          label: 'Source',
          value: _source,
          items: [null, ...sources],
          // The stored value is a slug — filtering must keep matching
          // on it — but nobody scans a list for "microsoft-ads".
          display: (s) => s == null ? 'All' : sourceLabel(s),
          onChanged: (v) => setState(() => _source = v),
        ),
        if (campaigns.isNotEmpty)
          FilterDropdown<String?>(
            label: 'Campaign',
            value: _campaign,
            items: [null, ...campaigns],
            display: (s) => s ?? 'All',
            onChanged: (v) => setState(() => _campaign = v),
          ),
        FilterDropdown<String?>(
          label: 'Payment',
          value: _payment,
          items: const [null, 'pending', 'received'],
          display: (s) => s ?? 'All',
          onChanged: (v) => setState(() => _payment = v),
        ),
        FilterDropdown<LeadKind?>(
          label: 'Type',
          value: _kind,
          items: const [null, LeadKind.inquiry, LeadKind.booking],
          display: (k) => switch (k) {
            null => 'All',
            LeadKind.inquiry => 'Inquiries',
            LeadKind.booking => 'Bookings',
          },
          onChanged: (v) => setState(() => _kind = v),
        ),
      ],
    );
  }

  Widget _selectAllRow(List<Lead> leads) {
    final me = ref.read(staffSelfProvider).value;
    if (!_isOverseer(me)) return const SizedBox.shrink();
    final allSelected = leads.isNotEmpty &&
        leads.every((l) => _selected.contains(_key(l)));
    return Row(children: [
      Checkbox(
        value: allSelected,
        tristate: false,
        onChanged: (v) => setState(() {
          if (v == true) {
            _selected.addAll(leads.map(_key));
          } else {
            _selected.removeAll(leads.map(_key).toSet());
          }
        }),
      ),
      Text(
          allSelected
              ? 'All ${leads.length} selected'
              : 'Select all in view',
          style: AppType.bodySmall()),
      if (_selected.isNotEmpty) ...[
        const SizedBox(width: AppSpace.md),
        Text('${_selected.length} selected',
            style: AppType.bodySmall(color: cc.gold700)
                .copyWith(fontWeight: FontWeight.w700)),
      ],
    ]);
  }

  Future<void> _import(BuildContext context) {
    return showCsvImportDialog(
      context,
      title: 'Import Leads',
      templateFilename: 'mavensfly-leads-template.csv',
      columns: const [
        ImportColumn('Name', required: true, example: 'Ahmed Raza'),
        ImportColumn('Phone', required: true, example: '03001234567'),
        ImportColumn('Email', example: 'ahmed@email.com'),
        ImportColumn('City', example: 'Lahore'),
        ImportColumn('Service', example: 'Umrah 15-day package'),
        ImportColumn('Campaign', example: 'Ramadan Meta Campaign'),
        ImportColumn('Source', example: 'meta'),
        ImportColumn('Department', example: 'sales'),
        ImportColumn('Notes', example: 'Family of 4, flexible dates'),
      ],
      onImport: (rows) => ref.read(adminRepoProvider).importLeads([
        for (final r in rows)
          Inquiry(
            name: r['Name'] ?? '',
            phone: r['Phone'] ?? '',
            email: r['Email'] ?? '',
            city: r['City'] ?? '',
            service: r['Service'] ?? '',
            campaign: r['Campaign'] ?? '',
            source: (r['Source'] ?? '').isEmpty
                ? 'excel-import'
                : r['Source']!,
            message: r['Notes'] ?? '',
            dept: Department.byId(r['Department']).id,
          ).toMap(),
      ]),
    );
  }

  /// Manual CRM entry: walk-ins, phone calls, Meta/campaign leads.
  void _newManualLead(BuildContext context, StaffMember? me) {
    final name = TextEditingController();
    final phone = TextEditingController();
    final email = TextEditingController();
    final city = TextEditingController();
    final service = TextEditingController();
    final campaign = TextEditingController();
    final message = TextEditingController();
    var dept =
        _isOverseer(me) ? 'sales' : (me?.department.id ?? 'sales');
    var source = 'manual';
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('New Lead'),
          content: SizedBox(
            width: dialogWidth(context, 500),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Expanded(
                      child: TextField(
                          controller: name,
                          decoration: const InputDecoration(
                              labelText: 'Customer name *')),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: TextField(
                          controller: phone,
                          decoration: const InputDecoration(
                              labelText: 'Phone / WhatsApp *')),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.md),
                  Row(children: [
                    Expanded(
                      child: TextField(
                          controller: email,
                          decoration: const InputDecoration(
                              labelText: 'Email')),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: TextField(
                          controller: city,
                          decoration: const InputDecoration(
                              labelText: 'City')),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                      controller: service,
                      decoration: const InputDecoration(
                          labelText:
                              'Required service (Umrah 15-day, Turkey '
                              'visa…)')),
                  const SizedBox(height: AppSpace.md),
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: dept,
                        decoration: const InputDecoration(
                            labelText: 'Department'),
                        items: [
                          for (final d in Department.values)
                            if (d != Department.superAdmin &&
                                d != Department.hr)
                              DropdownMenuItem(
                                  value: d.id, child: Text(d.label)),
                        ],
                        onChanged: (v) =>
                            setDialogState(() => dept = v ?? 'sales'),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: source,
                        decoration:
                            const InputDecoration(labelText: 'Source'),
                        items: const [
                          DropdownMenuItem(
                              value: 'manual', child: Text('Manual')),
                          DropdownMenuItem(
                              value: 'meta', child: Text('Meta ads')),
                          DropdownMenuItem(
                              value: 'campaign',
                              child: Text('Campaign form')),
                          DropdownMenuItem(
                              value: 'referral',
                              child: Text('Referral')),
                          DropdownMenuItem(
                              value: 'walk-in',
                              child: Text('Walk-in')),
                          DropdownMenuItem(
                              value: 'call', child: Text('Phone call')),
                        ],
                        onChanged: (v) =>
                            setDialogState(() => source = v ?? 'manual'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                      controller: campaign,
                      decoration: const InputDecoration(
                          labelText: 'Campaign name (if from ads)')),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                      controller: message,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          labelText: 'Notes / requirement details')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                // Say WHY nothing happened: the silent return read as
                // a dead button, and operators pressed it repeatedly.
                if (name.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Enter the customer\'s name '
                              'before adding the lead.')));
                  return;
                }
                if (phone.text.trim().length < 7) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Enter a real phone number — '
                              'at least 7 digits.')));
                  return;
                }
                // The whole form's typing lives in this dialog. It
                // must not close on a save that did not happen.
                final added = await runGuarded(
                    context,
                    () => ref.read(adminRepoProvider).createManualLead(
                        Inquiry(
                          name: name.text.trim(),
                          phone: phone.text.trim(),
                          email: email.text.trim(),
                          city: city.text.trim(),
                          service: service.text.trim(),
                          campaign: campaign.text.trim(),
                          source: source,
                          message: message.text.trim(),
                          dept: dept,
                        ).toMap()),
                    success: '${name.text.trim()} added to the CRM.');
                if (added && context.mounted) Navigator.pop(context);
              },
              child: const Text('Add Lead'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export(List<Lead> leads, {required bool pdf}) async {
    // `Reference` and `Value` were both missing: the MF-REQ- number is
    // what a customer quotes on WhatsApp, and the deal value is the
    // whole point of exporting a pipeline to a spreadsheet.
    final headers = [
      'Date', 'Reference', 'Type', 'Name', 'Phone', 'Email', 'City',
      'Service', 'Value (PKR)', 'Source', 'Sheet', 'Campaign',
      'Department', 'Assigned', 'Status', 'Payment', 'Docs', 'Follow-up',
      'Details'
    ];
    final rows = [
      for (final l in leads)
        [
          _when(l.createdAt),
          l.requestRef,
          l.kind.name,
          l.name,
          l.phone,
          l.email,
          l.city,
          l.service,
          l.valuePkr == 0 ? '' : '${l.valuePkr}',
          l.source,
          l.sheetSource,
          l.campaign,
          Department.byId(l.dept).label,
          l.assignedTo,
          l.status.label,
          l.paymentStatus,
          l.docsStatus,
          _when(l.followUpAt),
          l.summary,
        ]
    ];
    if (pdf) {
      await exportPdf('Leads & CRM Report', headers, rows);
    } else {
      await exportSheet(
          'mavensfly-leads-${DateTime.now().toString().substring(0, 10)}.csv',
          headers,
          rows);
    }
  }
}

/// Floating bulk-action bar shown while leads are selected.


/// Full lead workspace: contact & campaign info, custom form answers,
/// status/assignment controls, payment & documents, requirements and the
/// complete history thread.
class LeadDetailDialog extends ConsumerStatefulWidget {
  const LeadDetailDialog({super.key, required this.lead});
  final Lead lead;

  @override
  ConsumerState<LeadDetailDialog> createState() =>
      _LeadDetailDialogState();
}

class _LeadDetailDialogState extends ConsumerState<LeadDetailDialog> {
  final _note = TextEditingController();

  /// The lead as this sitting has saved it (G12-P2). The panel used to
  /// close after every change, so each change started from a fresh copy;
  /// now it stays open, and every write is handed the values already
  /// confirmed here, so the notifications and history lines the
  /// repository writes are the ones a fresh copy would have given.
  late Lead _lead = widget.lead;

  /// A write is running: nothing closes the panel and nothing else
  /// writes until it answers.
  bool _busy = false;

  /// What the last department, assignee, payment or documents change did.
  SaveLine? _line;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// The same lead with the values the database now holds. No model
  /// change: the lead's own constructor and the map it was read from.
  Lead _with({String? dept, Map<String, Object?> raw = const {}}) => Lead(
        id: _lead.id,
        kind: _lead.kind,
        name: _lead.name,
        phone: _lead.phone,
        summary: _lead.summary,
        dept: dept ?? _lead.dept,
        status: _lead.status,
        followUpAt: _lead.followUpAt,
        createdAt: _lead.createdAt,
        raw: {..._lead.raw, 'dept': ?dept, ...raw},
      );

  /// Runs one write with the panel held open, and answers what happened.
  Future<WriteProblem?> _guard(Future<void> Function() op) async {
    setState(() => _busy = true);
    final problem = await guardedWrite(op);
    if (mounted) setState(() => _busy = false);
    return problem;
  }

  /// One of the four controls: waits for the write, keeps the panel open
  /// and says what happened under the controls. A failure never claims
  /// the value either way: each of these is several writes in a row, and
  /// the first may have landed before a later one failed.
  Future<void> _change({
    required String saving,
    required String what,
    required String done,
    required Future<void> Function(Lead lead) write,
    required Lead Function() after,
  }) async {
    if (_busy) return;
    setState(() => _line = SaveLine(saving, SaveTone.working));
    final problem = await _guard(() => write(_lead));
    if (!mounted) return;
    setState(() {
      if (problem == null) {
        _lead = after();
        _line = SaveLine(done, SaveTone.done);
      } else {
        _line = SaveLine(
            '$what change not confirmed. ${problem.reason} Close and '
            'reopen the lead to see what was saved.',
            SaveTone.problem);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final lead = _lead;
    final repo = ref.read(adminRepoProvider);
    final me = ref.watch(staffSelfProvider).value;
    final notes =
        ref.watch(leadNotesProvider((lead.collection, lead.id)));
    final receipt = lead.raw['receiptUrl'] as String?;
    final answers = lead.formAnswers;
    final attribution = attributionRows(lead.attribution);
    // Esc and a click outside wait while a write runs (G12-P2): closing
    // mid-write lost its answer, which is the silence this repairs.
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
      title: Row(children: [
        Expanded(child: Text(lead.name)),
        StatusPill(
            lead.kind == LeadKind.booking ? 'booking' : 'inquiry',
            cc.gold600),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 600),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              DetailRow('Phone', lead.phone),
              DetailRow('Email', lead.email),
              DetailRow('City', lead.city),
              DetailRow('Service required', lead.service),
              DetailRow('Campaign', lead.campaign),
              DetailRow('Source', sourceLabel(lead.source)),
              DetailRow('Google Sheet', lead.sheetSource),
              DetailRow('Submitted', _when(lead.createdAt)),
              DetailRow('Assigned staff', lead.assignedTo),
              DetailRow('Message', lead.summary),
              // WHERE THIS LEAD CAME FROM, in words.
              //
              // Every paid click has carried the whole picture since
              // attribution shipped — source, medium, campaign, campaign
              // id, ad set, ad, landing page — and the dialog showed one
              // line of it. The rest was in the document and on no
              // screen, which meant "which ad set should we keep paying
              // for" could not be answered from the CRM at all.
              if (attribution.isNotEmpty) ...[
                const Divider(height: AppSpace.lg * 2),
                Text('WHERE THIS LEAD CAME FROM',
                    style: AppType.eyebrow(color: cc.gold600)),
                const SizedBox(height: AppSpace.sm),
                for (final r in attribution)
                  DetailRow(r.label, r.value),
              ],
              if (answers.isNotEmpty) ...[
                const Divider(height: AppSpace.lg * 2),
                Text('FORM QUESTIONS & ANSWERS',
                    style: AppType.eyebrow(color: cc.gold600)),
                const SizedBox(height: AppSpace.sm),
                for (final e in answers.entries)
                  DetailRow(e.key, e.value),
              ],
              const Divider(height: AppSpace.lg * 2),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownButton<LeadStatus>(
                    value: lead.status,
                    underline: const SizedBox(),
                    items: [
                      for (final s in LeadStatus.values)
                        DropdownMenuItem(
                            value: s, child: Text('Status: ${s.label}')),
                    ],
                    // The permission the rules read for THIS row:
                    // bookings.update on a booking-kind lead, crm.edit
                    // on an inquiry. Disabled, and named, rather than
                    // refused after the choice.
                    onChanged: _busy ||
                            !canChangeStatus(
                                ref.read(staffSelfProvider).value, lead)
                        ? null
                        : (s) {
                            if (s != null) {
                              runGuarded(context,
                                  () => repo.setLeadStatus(lead, s),
                                  denied: 'Changing this lead\'s status '
                                      'needs the '
                                      '${lead.kind == LeadKind.booking ? 'bookings.update' : 'crm.edit'} '
                                      'permission.');
                            }
                            Navigator.pop(context);
                          },
                  ),
                  DropdownButton<String>(
                    value: lead.dept,
                    underline: const SizedBox(),
                    items: [
                      for (final d in Department.values)
                        if (d != Department.superAdmin)
                          DropdownMenuItem(
                              value: d.id,
                              child: Text('Dept: ${d.label}')),
                    ],
                    onChanged: _busy
                        ? null
                        : (d) {
                            if (d == null) return;
                            _change(
                              saving: 'Saving department…',
                              what: 'Department',
                              done: 'Department saved: '
                                  '${Department.byId(d).label}.',
                              write: (l) => repo.setLeadDept(l, d),
                              after: () => _with(dept: d),
                            );
                          },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.alarm, size: 16),
                    label: Text(lead.followUpAt == null
                        ? 'Set follow-up'
                        : 'Follow-up: ${_when(lead.followUpAt)}'),
                    onPressed: _busy
                        ? null
                        : () async {
                      final date = await showDatePicker(
                        context: context,
                        firstDate: DateTime.now()
                            .subtract(const Duration(days: 1)),
                        lastDate: DateTime.now()
                            .add(const Duration(days: 365)),
                        initialDate: DateTime.now()
                            .add(const Duration(days: 1)),
                      );
                      if (date == null || !context.mounted) return;
                      final set = await runGuarded(
                          context, () => repo.setFollowUp(lead, date),
                          success: 'Follow-up set for '
                              '${dayOf(date)}.');
                      if (set && context.mounted) Navigator.pop(context);
                    },
                  ),
                  // CONVERT TO BOOKING — beside Create invoice, because
                  // they are the two things that happen to a won lead
                  // and an operator looks for them in the same place.
                  //
                  // It is idempotent by construction: the repository
                  // refuses to convert a lead that already has a
                  // booking and returns the existing one instead. The
                  // second press of a button that took three seconds
                  // the first time is how duplicates are made, and the
                  // operator will press it.
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_available_outlined,
                        size: 16),
                    label: const Text('Convert to booking'),
                    onPressed: _busy
                        ? null
                        : () => _convertToBooking(context, ref, lead),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.request_quote_outlined,
                        size: 16),
                    label: const Text('Create invoice'),
                    onPressed: _busy
                        ? null
                        : () => showInvoiceEditor(
                      context,
                      ref,
                      prefillName: lead.name,
                      prefillPhone: lead.phone,
                      prefillDept: lead.dept,
                      prefillItem: lead.raw['packageTitle']
                              as String? ??
                          (lead.service.isNotEmpty
                              ? lead.service
                              : lead.summary),
                    ),
                  ),
                  if (receipt != null && receipt.startsWith('data:'))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.receipt_long_outlined,
                          size: 16),
                      label: const Text('Receipt'),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => Dialog(
                          child: InteractiveViewer(
                            child: Image.memory(base64Decode(receipt
                                .substring(receipt.indexOf(',') + 1))),
                          ),
                        ),
                      ),
                    ),
                  if (lead.kind == LeadKind.booking)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.folder_open_outlined,
                          size: 16),
                      label: const Text('Documents'),
                      onPressed: () =>
                          _showBookingDocuments(context, lead.id),
                    ),
                  Builder(builder: (context) {
                    final staff =
                        ref.watch(staffListProvider).value ?? const [];
                    final known = staff
                        .where((s) => s.enabled)
                        .map((s) => s.email)
                        .toSet();
                    return DropdownButton<String>(
                      value: known.contains(lead.assignedTo)
                          ? lead.assignedTo
                          : '',
                      underline: const SizedBox(),
                      items: [
                        const DropdownMenuItem(
                            value: '',
                            child: Text('Assign: nobody')),
                        for (final s in staff.where((s) => s.enabled))
                          DropdownMenuItem(
                              value: s.email,
                              child: Text('Assign: ${s.email}')),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) {
                              final to = (v ?? '').trim();
                              _change(
                                saving: 'Saving the assignee…',
                                what: 'Assignee',
                                done: to.isEmpty
                                    ? 'Assigned to nobody.'
                                    : 'Assigned to $to.',
                                write: (l) => repo.assignLead(l, v),
                                after: () => _with(raw: {'assignedTo': to}),
                              );
                            },
                    );
                  }),
                  OutlinedButton.icon(
                    icon: Icon(
                        lead.paymentStatus == 'received'
                            ? Icons.paid
                            : Icons.paid_outlined,
                        size: 16,
                        color: lead.paymentStatus == 'received'
                            ? cc.success
                            : cc.error),
                    label: Text(lead.paymentStatus == 'received'
                        ? 'Payment received'
                        : 'Payment pending'),
                    onPressed: _busy
                        ? null
                        : () {
                            final next = lead.paymentStatus == 'received'
                                ? 'pending'
                                : 'received';
                            _change(
                              saving: 'Saving payment…',
                              what: 'Payment',
                              done: 'Payment marked $next.',
                              write: (l) => repo.setLeadFields(
                                  l, {'paymentStatus': next},
                                  logAs: 'Payment › $next'),
                              after: () =>
                                  _with(raw: {'paymentStatus': next}),
                            );
                          },
                  ),
                  OutlinedButton.icon(
                    icon: Icon(
                        lead.docsStatus == 'received'
                            ? Icons.task
                            : Icons.task_outlined,
                        size: 16,
                        color: lead.docsStatus == 'received'
                            ? cc.success
                            : cc.error),
                    label: Text(lead.docsStatus == 'received'
                        ? 'Docs received'
                        : 'Docs pending'),
                    onPressed: _busy
                        ? null
                        : () {
                            final next = lead.docsStatus == 'received'
                                ? 'pending'
                                : 'received';
                            _change(
                              saving: 'Saving documents…',
                              what: 'Documents',
                              done: 'Documents marked $next.',
                              write: (l) => repo.setLeadFields(
                                  l, {'docsStatus': next},
                                  logAs: 'Documents › $next'),
                              after: () => _with(raw: {'docsStatus': next}),
                            );
                          },
                  ),
                ],
              ),
              // One line under the controls: what the last change did.
              SaveStatusLine(_line),
              const Divider(height: AppSpace.lg * 2),
              _EditableField(
                label: 'CUSTOMER REQUIREMENTS',
                value: lead.requirements,
                hint: 'What exactly does the customer need?',
                busy: _busy,
                guard: _guard,
                onSave: (v) => repo.setLeadFields(
                    lead, {'requirements': v},
                    logAs: 'Requirements updated', history: false),
              ),
              const SizedBox(height: AppSpace.sm),
              // The number that decides where next month's marketing
              // money goes. A lead that records which ad it came from
              // and nothing about what it is worth answers "we got 40
              // leads from that campaign" but never "that campaign paid
              // for itself" — and only the second sentence is a
              // decision. Typed when the lead is quoted, corrected when
              // it is won.
              _EditableField(
                label: 'DEAL VALUE (PKR)',
                value: lead.valuePkr == 0 ? '' : '${lead.valuePkr}',
                hint: 'What this is worth if it closes — an estimate is '
                    'worth more than a blank',
                busy: _busy,
                guard: _guard,
                // Says the number it stored, from the same reading the
                // save uses: "185000.50" is stored as 18,500,050 until
                // the deal value gets the shared box (D-5, BF-18), and a
                // bare "Saved." beside it would vouch for that.
                savedLine: (v) {
                  final n = _dealValue(v);
                  return n == 0 ? 'Saved: no deal value.' : 'Saved as ${rs(n)}.';
                },
                onSave: (v) {
                  // Typed as "450,000" or "450000" or "Rs 450,000" — a
                  // person entering money should not have to think about
                  // which.
                  final n = _dealValue(v);
                  return repo.setLeadFields(lead, {'valuePkr': n},
                      logAs: n == 0
                          ? 'Deal value cleared'
                          : 'Deal value ${rs(n)}');
                },
              ),
              const SizedBox(height: AppSpace.sm),
              _EditableField(
                label: 'FINAL RESULT',
                value: lead.finalResult,
                hint: 'Outcome — package sold, visa filed, not '
                    'interested…',
                busy: _busy,
                guard: _guard,
                onSave: (v) => repo.setLeadFields(
                    lead, {'finalResult': v},
                    logAs: 'Final result: $v'),
              ),
              const Divider(height: AppSpace.lg * 2),
              Text('HISTORY & NOTES',
                  style: AppType.eyebrow(color: cc.gold600)),
              const SizedBox(height: AppSpace.sm),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _note,
                    decoration: const InputDecoration(
                        hintText: 'Add a note…', isDense: true),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () async {
                    if (_note.text.trim().isEmpty) return;
                    // The box used to empty itself whatever happened,
                    // so a refused note looked filed and the typing was
                    // gone. It clears only once the note is in.
                    final added = await runGuarded(
                        context,
                        () => repo.addNote(lead, _note.text.trim()));
                    if (added) _note.clear();
                  },
                  child: const Text('Add'),
                ),
              ]),
              const SizedBox(height: AppSpace.sm),
              notes.when(
                loading: () => const Padding(
                    padding: EdgeInsets.all(8),
                    child: LinearProgressIndicator()),
                error: (e, _) => Text(
                    e.toString().contains('permission-denied')
                        ? 'Your account cannot read this lead\'s notes.'
                        : 'Could not load the notes — a connection '
                            'problem, not lost notes.',
                    style: AppType.bodySmall(color: cc.error)),
                data: (items) => Column(
                  children: [
                    for (final n in items)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                            Icons.history_outlined,
                            size: 16,
                            color: cc.gold600),
                        title: Text(n.text, style: AppType.bodySmall()),
                        subtitle: Text('${n.byEmail} · ${_when(n.at)}',
                            style: AppType.bodySmall(
                                    color: cc.textTertiary)
                                .copyWith(fontSize: 10.5)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (me?.department == Department.superAdmin)
          TextButton(
            onPressed: _busy
                ? null
                : () async {
              final ok = await confirmDialog(context,
                  title: 'Delete lead?',
                  message:
                      'This permanently removes "${lead.name}" and its '
                      'history.');
              if (!ok || !context.mounted) return;
              // Closing the panel is the confirmation that it worked,
              // so it must not close when it did not.
              final gone = await runGuarded(
                  context, () => repo.deleteLead(lead),
                  success: '"${lead.name}" deleted.');
              if (gone && context.mounted) Navigator.pop(context);
            },
            child: Text('Delete',
                style: TextStyle(color: cc.error)),
          ),
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    ),
    );
  }
}

/// The deal value as the save reads it: every non-digit dropped (BF-18
/// lists this reading; unchanged in batch S2).
int _dealValue(String v) =>
    int.tryParse(v.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Inline editable text block with its own save button.
class _EditableField extends StatefulWidget {
  const _EditableField({
    required this.label,
    required this.value,
    required this.hint,
    required this.onSave,
    required this.guard,
    this.busy = false,
    this.savedLine,
  });

  final String label;
  final String value;
  final String hint;
  final Future<void> Function(String) onSave;

  /// The panel's guard: holds the panel open while the write runs and
  /// answers what happened (G12-P20).
  final Future<WriteProblem?> Function(Future<void> Function() op) guard;

  /// Another write of the panel is running.
  final bool busy;

  /// The success line for this text; "Saved." when not given.
  final String Function(String text)? savedLine;

  @override
  State<_EditableField> createState() => _EditableFieldState();
}

class _EditableFieldState extends State<_EditableField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);
  bool _dirty = false;
  bool _saving = false;
  SaveLine? _line;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final text = _controller.text.trim();
    setState(() {
      _saving = true;
      _line = null;
    });
    final problem = await widget.guard(() => widget.onSave(text));
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (problem == null) {
        _dirty = false;
        _line = SaveLine(
            widget.savedLine?.call(text) ?? 'Saved.', SaveTone.done);
      } else {
        // The text and Save stay; nothing claims the value either way.
        _line = SaveLine(
            'Not confirmed. ${problem.reason} Close and reopen the lead '
            'to see what was saved.',
            SaveTone.problem);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label,
            style: AppType.eyebrow(color: cc.gold600)),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: TextField(
              controller: _controller,
              maxLines: 2,
              decoration: InputDecoration(
                  hintText: widget.hint, isDense: true),
              onChanged: (_) => setState(() {
                _dirty = true;
                _line = null;
              }),
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          OutlinedButton(
            onPressed: _dirty && !_saving && !widget.busy ? _save : null,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ]),
        SaveStatusLine(_line),
      ],
    );
  }
}

/// Uploaded customer documents (bookings/{id}/documents subcollection).
void _showBookingDocuments(BuildContext context, String bookingId) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Customer documents'),
      content: SizedBox(
        width: dialogWidth(context, 480),
        child: FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
          future: FirebaseFirestore.instance
              .collection('bookings')
              .doc(bookingId)
              .collection('documents')
              .get(),
          builder: (context, snap) {
            if (!snap.hasData) {
              return const SizedBox(
                  height: 90,
                  child: Center(child: CircularProgressIndicator()));
            }
            final docs = snap.data!.docs;
            if (docs.isEmpty) {
              return Text('No documents were uploaded with this booking.',
                  style: AppType.bodySmall());
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final d in docs)
                  Builder(builder: (context) {
                    final data = d.data();
                    final content = data['data'] as String? ?? '';
                    final isImage = content.startsWith('data:image');
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                          isImage
                              ? Icons.image_outlined
                              : Icons.picture_as_pdf_outlined,
                          color: cc.gold600),
                      title: Text(data['title'] as String? ?? 'Document',
                          style: AppType.h3().copyWith(fontSize: 14)),
                      subtitle: Text(data['fileName'] as String? ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall()),
                      trailing: isImage
                          ? const Icon(Icons.zoom_out_map, size: 16)
                          : null,
                      onTap: isImage
                          ? () => showDialog<void>(
                                context: context,
                                builder: (_) => Dialog(
                                  child: InteractiveViewer(
                                    child: Image.memory(base64Decode(
                                        content.substring(
                                            content.indexOf(',') + 1))),
                                  ),
                                ),
                              )
                          : null,
                    );
                  }),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    ),
  );
}

/// Turns a won lead into a confirmed booking.
///
/// Carries everything the lead already knows — name, phone, email,
/// department, assignee, deal value and, crucially, the lead's EXISTING
/// request reference — so the operator only supplies what is genuinely
/// new: which service this booking is.
///
/// Writes NO second lead and NO second customer. The lead it came from
/// is marked won through `setLeadStatus`, which already stamps `wonAt`,
/// appends a note, logs an activity entry and raises a notification —
/// duplicating any of that here would put two of each on the record.
Future<void> _convertToBooking(
    BuildContext context, WidgetRef ref, Lead lead) async {
  final me = ref.read(staffSelfProvider).value;
  if (!staffCan(me, 'bookings.update')) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: cc.error,
        content: Text('Creating a booking needs the "bookings.update" '
            'permission.')));
    return;
  }
  final repo = BookingRepo(FirebaseFirestore.instance, me?.email ?? '');

  // Already converted? Say so and stop, rather than making a second.
  final existing = await repo.bookingForLead(lead.id);
  if (existing != null) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('This lead is already booking ${existing.number} — '
            'open the Booking CRM to work it.')));
    return;
  }

  if (!context.mounted) return;
  // The FULL booking form, prefilled from the lead.
  //
  // It used to be a one-question dialog — "which service?" — followed by
  // a booking with an empty component and a message telling the operator
  // to go and finish it somewhere else. That message was the two-step
  // this module was asked to remove. Everything the lead knows is handed
  // to the form, so nothing is retyped and the request reference, the
  // lead id and the collection all survive.
  final made = await showNewBooking(
    context,
    ref,
    prefill: BookingPrefill.fromLead(lead,
        kind: departmentServiceGuess(lead.service)),
  );
  if (made == null || !context.mounted) return;

  // The lead becomes WON through its own choke point, not by a parallel
  // write — that method owns the note, the activity entry and the
  // notification.
  if (lead.status != LeadStatus.won) {
    await ref.read(adminRepoProvider).setLeadStatus(lead, LeadStatus.won);
  }
  if (!context.mounted) return;
  Navigator.pop(context);
  await showBookingDetail(context, made.number);
}

/// Maps a lead's free-text service to a booking spec key.
///
/// Through the SHARED matcher, not a private table: there are already
/// two service→department maps in this codebase and a third would be
/// the one that drifts. Falls back to the escape hatch rather than
/// guessing wrong — an operator correcting a dropdown is fine, a
/// silently mis-typed booking is not.
String departmentServiceGuess(String service) {
  final s = service.toLowerCase();
  for (final key in kBookingSpecs.keys) {
    if (key == 'other') continue;
    if (s.contains(key)) return key;
  }
  if (s.contains('ticket') || s.contains('air') || s.contains('flight')) {
    return 'flight';
  }
  if (s.contains('room') || s.contains('accommodation')) return 'hotel';
  return 'other';
}

/// Ask which department. Top-level so the bulk actions can use it from
/// wherever they live — it moved once already when the bespoke bulk bar
/// was replaced by the shared table's.
Future<String?> _pickDept(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Assign selection to department'),
      children: [
        for (final d in Department.values)
          if (d != Department.superAdmin && d != Department.hr)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, d.id),
              child: Text(d.label),
            ),
      ],
    ),
  );
}

/// Ask which staff member.
Future<String?> _pickStaff(
    BuildContext context, List<StaffMember> staff) {
  return showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Assign selection to staff member'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('— Unassign —'),
        ),
        for (final s in staff.where((s) => s.enabled))
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, s.email),
            child: Text(
                '${s.name.isEmpty ? s.email : s.name} · '
                '${s.department.label}'),
          ),
      ],
    ),
  );
}

/// Whether [me] may change [lead]'s status — the permission the rules
/// read for the collection the lead actually lives in. The CRM merges
/// inquiries and bookings into one list, and the two are gated
/// differently on the server.
bool canChangeStatus(StaffMember? me, Lead lead) => lead.kind == LeadKind.booking
    ? staffCan(me, 'bookings.update')
    : staffCan(me, 'crm.edit');
