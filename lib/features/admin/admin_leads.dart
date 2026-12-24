/// Leads & CRM — the working pipeline for every department.
///
/// CEO/Super Admin (and Accounts) see all leads with bulk multi-select
/// assignment to departments and staff; department users see only their
/// own queue. Every lead carries campaign + sheet source, custom form
/// answers, payment/document tracking and a full history thread.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart' show ConfirmedBooking;
import '../../data/models/booking_spec.dart';
import 'booking_detail.dart' show showBookingDetail;
import 'booking_quick_add.dart';
import 'booking_repo.dart';
import '../../core/marketing/attribution_labels.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/export/import_preview.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/inquiry.dart';
import '../../data/models/permissions.dart';
import 'admin_invoices.dart';
import '../../data/lead_ownership.dart';
import 'admin_providers.dart';
import 'lead_ownership_widgets.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/app_table.dart';
import 'widgets/console_components.dart';
import 'widgets/file_viewer.dart' show noPicture;

final _fmt = DateFormat('d MMM, h:mm a');
String _when(DateTime? dt) => dt == null ? '—' : _fmt.format(dt);

/// A follow-up is a day; the hour stands beside it only when one was
/// chosen.
String _followUpText(DateTime? dt) => dt == null
    ? '—'
    : dt.hour == 0 && dt.minute == 0
        ? DateFormat('d MMM').format(dt)
        : _fmt.format(dt);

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

/// Sees every lead whoever holds it; everybody else is sent only the
/// leads they hold and the ones still available to them.
bool _isOverseer(StaffMember? me) => isLeadManager(me);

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
List<AppColumn<Lead>> leadColumns(DateTime now, {bool manager = true}) {
  // An available lead's contact details are for whoever claims it.
  bool masked(Lead l) => !manager && l.owner.isEmpty;
  // The day that counts, as on the tiles above: today's is not late.
  bool overdue(Lead l) => l.followUpOverdue(now);

  return [
    AppColumn(
      id: 'created',
      label: 'Date',
      // 118, not 96: `_fmt` renders `5 Dec, 11:59 PM` (15-16 chars)
      // at 11.5px with 8px cell padding each side — ~110px of text.
      // At 96 every PM row ellipsized (2026-12-06 leads audit D1).
      width: 118,
      text: (l) => _when(l.createdAt),
      // A date rendered "23 Aug" sorts alphabetically into nonsense.
      sortKey: (l) =>
          l.createdAt?.millisecondsSinceEpoch ?? -(1 << 62),
    ),
    AppColumn(id: 'name', label: 'Name', flex: 3, text: (l) => l.name),
    AppColumn(
      id: 'phone',
      label: 'Phone',
      flex: 2,
      text: (l) => masked(l) ? '' : l.phone,
      cell: (context, l) => Text(masked(l) ? 'Claim to view' : l.phone,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall(
              color: masked(l) ? cc.textTertiary : cc.textPrimary)
              .copyWith(fontSize: 11.5)),
    ),
    AppColumn(
      id: 'service',
      label: 'Service',
      flex: 2,
      // Service strings run long ("Umrah package with transport…")
      // and this column was pinned at the table's 120px flex floor
      // on laptop widths, ellipsizing at ~20 chars (audit D2). The
      // higher floor is per-column; other tables keep 120.
      minWidth: 170,
      text: (l) => l.service,
    ),
    AppColumn(
      id: 'value',
      label: 'Value (PKR)',
      width: 108,
      numeric: true,
      // `text` stays raw for search/sort/export; the cell carries
      // the console money shape (rs + tabular, no wrap).
      text: (l) => l.valuePkr == 0 ? '' : '${l.valuePkr}',
      sortKey: (l) => l.valuePkr,
      cell: (context, l) => Text(
        l.valuePkr == 0 ? '—' : rs(l.valuePkr),
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: AppType.body(color: cc.textPrimary).copyWith(
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
    AppColumn(
      id: 'status',
      label: 'Status',
      // 150, not 118: an overdue row carries the status pill AND
      // the red `due` pill side by side (~145px with gap + cell
      // padding), which clipped inside 118 (audit D3).
      width: 150,
      text: (l) => l.stage.label,
      cell: (context, l) => Row(mainAxisSize: MainAxisSize.min, children: [
        // Flexible: at a larger browser text size the status shortens
        // with an ellipsis and the red `due` pill stays whole, instead
        // of the pair painting over the next column.
        Flexible(child: StatusPill(l.stage.label, leadStageColor(l.stage))),
        if (overdue(l)) ...[
          const SizedBox(width: 4),
          StatusPill('due', cc.error),
        ],
      ]),
    ),
    AppColumn(
      id: 'dept',
      label: 'Category',
      flex: 2,
      text: (l) => serviceCategoryLabel(l.dept),
    ),
    AppColumn(
      id: 'assigned',
      label: 'Owner',
      flex: 2,
      text: (l) => l.owner.isEmpty ? 'Available' : l.ownerName,
    ),
    AppColumn(
      id: 'followUp',
      label: 'Follow-up',
      // Same `d MMM, h:mm a` format as Date — same 118 it needs
      // (106 was borderline, audit D1).
      width: 118,
      // The follow-up date IS the leads workflow — visible by
      // default (2026-12-06 sweep; was hidden).
      text: (l) => _followUpText(l.followUpAt),
      sortKey: (l) => l.followUpAt?.millisecondsSinceEpoch ?? 1 << 62,
    ),
    AppColumn(
      id: 'lastActivity',
      label: 'Last activity',
      width: 118,
      text: (l) => _when(l.lastActivityAt),
      sortKey: (l) => l.lastActivityAt?.millisecondsSinceEpoch ?? 0,
    ),
    AppColumn(
      id: 'ref',
      label: 'Lead ID',
      flex: 2,
      hiddenByDefault: true,
      text: (l) => l.requestRef,
    ),
    AppColumn(
      id: 'email',
      label: 'Email',
      flex: 2,
      hiddenByDefault: true,
      text: (l) => masked(l) ? '' : l.email,
    ),
    AppColumn(
      id: 'whatsapp',
      label: 'WhatsApp',
      flex: 2,
      hiddenByDefault: true,
      text: (l) => masked(l) ? '' : l.whatsapp,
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
  LeadStage? _stage;
  String? _owner;
  DateTimeRange? _dates;

  /// A dashboard counter was tapped: 'available', 'overdue', …
  String _bucket = 'all';

  bool _inBucket(Lead l, DateTime now) => switch (_bucket) {
        'new' => l.isAvailable && l.status == LeadStatus.fresh,
        'available' => l.isAvailable,
        'assigned' => l.owner.isNotEmpty && l.isOpen,
        'handling' =>
          l.owner.isNotEmpty && l.isOpen && l.status != LeadStatus.fresh,
        'due' => l.followUpToday(now),
        'overdue' => l.followUpOverdue(now),
        'converted' => l.stage == LeadStage.converted,
        'lost' => l.stage == LeadStage.lost,
        'closed' => l.stage == LeadStage.closed,
        _ => true,
      };

  // Selection lives in AppTable (header select-all + bulk bar) —
  // the screen's old parallel selection set is gone (layout
  // restructure §2.16).
  Timer? _searchDebounce;

  /// Keeps the screen's column, and the text typed in its search box,
  /// when a window is dragged across the phone width and the column
  /// moves between the pinned layout and the scrolling one.
  final _pageKey = GlobalKey();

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
    if (_dept != null) out = out.where((l) => l.dept == _dept);
    final now = DateTime.now();
    if (_bucket != 'all') out = out.where((l) => _inBucket(l, now));
    if (_stage != null) out = out.where((l) => l.stage == _stage);
    if (_owner != null) out = out.where((l) => l.owner == _owner);
    if (_dates != null) {
      final from = _dates!.start;
      final to = _dates!.end.add(const Duration(days: 1));
      out = out.where((l) =>
          l.createdAt != null &&
          !l.createdAt!.isBefore(from) &&
          l.createdAt!.isBefore(to));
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
          // Service, assignee and source are visible columns — a
          // search that cannot find what is on screen reads as a
          // broken search (2026-12-07 A-to-Z audit).
          l.service.toLowerCase().contains(q) ||
          l.assignedTo.toLowerCase().contains(q) ||
          l.source.toLowerCase().contains(q) ||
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
        // The database already sent only what this login may read.
        final scoped = all;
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
        // are deployed BY HAND here (checks.yml says so, deliberately),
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
        final phone = appTableOnPhone(context);
        // The header (toolbar, KPIs, filters) is item 0 of one
        // virtualized list; each lead tile is built only when scrolled
        // into view. The old SingleChildScrollView built every tile
        // eagerly — and "Load older" made that WORSE with each press.
        final headerChildren = <Widget>[
                  SectionToolbar(
                    title: 'Website Leads',
                    subtitle: _isOverseer(me)
                        ? 'Every lead and who holds it — assign, '
                            'reassign and review the team.'
                        : 'Available leads and the ones you hold. '
                            'Claim a lead to work it.',
                    count: leads.length,
                    actions: [
                      if (_isOverseer(me))
                        OutlinedButton.icon(
                          key: const ValueKey('lead-performance'),
                          onPressed: () => showLeadPerformance(context, all),
                          icon: const Icon(Icons.leaderboard_outlined,
                              size: 16),
                          label: const Text('Team performance'),
                        ),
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
                  const SizedBox(height: AppSpace.smd),
                  LeadCountsStrip(
                    counts: LeadCounts(scoped, DateTime.now()),
                    manager: _isOverseer(me),
                    onPick: (k) => setState(
                        () => _bucket = _bucket == k ? 'all' : k),
                  ),
                  if (_bucket != 'all')
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.sm),
                      child: InputChip(
                        label: Text('Showing: ${switch (_bucket) {
                          'new' => 'New / unassigned',
                          'available' => 'Available',
                          'assigned' => 'Assigned',
                          'handling' => 'Being handled',
                          'due' => 'Follow-ups due',
                          'overdue' => 'Overdue follow-ups',
                          'converted' => 'Converted',
                          'lost' => 'Lost',
                          _ => 'Closed',
                        }}'),
                        onDeleted: () => setState(() => _bucket = 'all'),
                      ),
                    ),
                  const SizedBox(height: AppSpace.smd),
                  // The debounced search stays pinned here (it
                  // pre-filters the rows); the selects move into
                  // the table's own toolbar (layout restructure
                  // §2.16). Select-all lives in the table header +
                  // bulk bar — the old second selection row is gone.
                  Row(children: [
                    Flexible(child: ToolbarSearch(
                    hint: 'Search name / phone / campaign…',
                    // The full width on a phone; 230 everywhere else,
                    // as it was.
                    width: phone ? double.infinity : 230,
                    // Debounced: every keystroke used to re-filter
                    // the whole list and rebuild every row widget
                    // synchronously, so typing a phone number was
                    // ten full-screen rebuilds in a second.
                    onChanged: (v) {
                      _searchDebounce?.cancel();
                      _searchDebounce =
                          Timer(const Duration(milliseconds: 250), () {
                        if (mounted) setState(() => _search = v);
                      });
                    },
                  )),
                    if (!phone) ...[
                      const SizedBox(width: AppSpace.sm),
                      _dateButton(),
                    ],
                  ]),
                  if (phone) ...[
                    const SizedBox(height: AppSpace.sm),
                    _dateButton(),
                  ],
                  const SizedBox(height: AppSpace.smd),
        ];
        final canWiden = all.length >= ref.watch(leadsWindowProvider);
        final overseer = _isOverseer(me);
        // ── ON A PHONE THE SCREEN SCROLLS, AND NOTHING IS PINNED ────
        //
        // The title, four buttons, the number strip and the search
        // take about 480 px on a phone. Pinned, they left the table
        // some 310 of an 844 px screen, most of that its own filters: the
        // rows had a strip under two rows high, and until the table
        // learned to measure its slot they drew across the bottom of
        // it (the overflow stripe, 2026-12-08). Below 600 px the whole
        // screen scrolls and the table lays its rows out in the page.
        // From 600 px up nothing changes.
        Widget slot(Widget table) => phone ? table : Expanded(child: table);
        final page = Column(
            key: _pageKey,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...headerChildren,
              // From 600 px up, layout restructure (§2.16): no outer
              // page scroll — header/KPI/search stay pinned, the table
              // owns its scroll with sticky header + pager. At every
              // width: selects in its toolbar, select-all in its
              // header/bulk bar.
              slot(
                AppTable<Lead>(
                        stateKey: 'leads',
                        rows: leads,
                        rowId: _key,
                        columns: leadColumns(DateTime.now(),
                            manager: _isOverseer(me)),
                        // One search box: the pinned ToolbarSearch
                        // above pre-filters the rows, so the table's
                        // built-in field stays hidden.
                        showSearch: false,
                        searchHint: 'Search name / phone / campaign…',
                        initialSortId: 'created',
                        initialAscending: false,
                        // Not pinned on a phone: the rows are part
                        // of the page there, so the sideways thumb
                        // comes after the last row on the page. A
                        // finger drags the table itself. A mouse in a
                        // window this narrow scrolls down to the thumb
                        // or uses shift + wheel: accepted, because a
                        // body with its own height here would be a
                        // scroller inside a scroller, and a thumb that
                        // lands on the rows could not move the page.
                        stickyHeader: !phone,
                        // Two filters to a row on a phone, each one
                        // 44 px high (they wrapped to four lines of
                        // 26 px).
                        phoneToolbarGrid: true,
                        toolbarExtras: _filterExtras(all, me, phone),
                        // NO export here, deliberately. The toolbar
                        // already has Excel and PDF, they are gated on
                        // `crm.export`, and they carry nineteen columns
                        // including Reference and Value — both of which
                        // were added because their absence made the
                        // export useless. Two export buttons that
                        // produce different files is worse than one.
                        onOpen: (l) => _open(l, me),
                        quickView: (context, l) =>
                            _leadPeek(l, _isOverseer(me)),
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
              ),
              if (canWiden)
                Center(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: AppSpace.smd),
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
          );
        const around = EdgeInsets.all(AppSpace.md);
        return phone
            ? SingleChildScrollView(padding: around, child: page)
            : Padding(padding: around, child: page);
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

  /// Opens a lead. One nobody holds is claimed first, unless this
  /// login manages leads: the details are for whoever takes it.
  Future<void> _open(Lead l, StaffMember? me) async {
    if (!_isOverseer(me) && l.owner.isEmpty) {
      if (!l.isOpen) return;
      final mine = await showLeadClaimDialog(context, ref, l);
      if (!mine || !mounted) return;
      l = Lead(
          id: l.id,
          kind: l.kind,
          name: l.name,
          phone: l.phone,
          summary: l.summary,
          dept: l.dept,
          status: l.status,
          followUpAt: l.followUpAt,
          createdAt: l.createdAt,
          raw: {
            ...l.raw,
            'handledBy': me?.email.toLowerCase() ?? '',
            'handledByName': me?.name ?? '',
          });
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => LeadDetailDialog(lead: l),
    );
  }

  /// The peek: enough to decide whether to open the lead.
  Widget _leadPeek(Lead l, bool manager) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.name, style: AppType.h3().copyWith(fontSize: 15)),
          if (l.requestRef.isNotEmpty)
            Text(l.requestRef, style: AppType.labelSmall()),
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: 4, runSpacing: 4, children: [
            StatusPill(l.stage.label, leadStageColor(l.stage)),
            StatusPill(
                Department.byId(l.dept).label, cc.textTertiary),
            if (l.campaign.isNotEmpty)
              StatusPill(l.campaign, cc.ink500),
          ]),
          const SizedBox(height: AppSpace.sm),
          if (!manager && l.owner.isEmpty)
            const DetailRow('Contact', 'Claim the lead to view')
          else ...[
            DetailRow('Phone', l.phone.isEmpty ? '—' : l.phone),
            DetailRow('Email', l.email.isEmpty ? '—' : l.email),
          ],
          DetailRow('City', l.city.isEmpty ? '—' : l.city),
          DetailRow('Service', l.service.isEmpty ? '—' : l.service),
          DetailRow('Value',
              l.valuePkr == 0 ? '—' : rs(l.valuePkr)),
          DetailRow('Owner', l.owner.isEmpty ? 'Available' : l.ownerName),
          DetailRow('Follow-up', _followUpText(l.followUpAt)),
          if (l.summary.isNotEmpty && (manager || l.owner.isNotEmpty)) ...[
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
          final to = await _pickStaff(context, leads);
          if (to == null || !context.mounted) return;
          final n = '${leads.length} lead${leads.length == 1 ? '' : 's'}';
          await runGuarded(
              context,
              () => repo.bulkAssignLeads(leads,
                  staffEmail: to.email,
                  staffName: to.name.isEmpty ? null : to.name),
              success: to.email.isEmpty
                  ? '$n ${leads.length == 1 ? 'is' : 'are'} available again.'
                  : '$n assigned to '
                      '${to.name.isEmpty ? to.email : to.name}.');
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
                    child: Row(children: [
                      StatusPill(v.label, _statusColor(v)),
                      const SizedBox(width: AppSpace.sm),
                      Text(v.label,
                          style: AppType.body(color: cc.textPrimary)),
                    ]),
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

  /// Slim KPI strip (layout restructure §2.16): the six StatCards
  /// become one bar of tabular numbers — same counts, no card
  /// chrome per number.
  Widget _dateButton() => OutlinedButton.icon(
          key: const ValueKey('lead-dates'),
          icon: const Icon(Icons.date_range_outlined, size: 16),
          label: Text(_dates == null
              ? 'Any date'
              : '${DateFormat('d MMM').format(_dates!.start)} – '
                  '${DateFormat('d MMM').format(_dates!.end)}'),
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime(now.year + 1),
                initialDateRange: _dates);
            if (mounted) setState(() => _dates = picked);
          },
        );

  /// The table-toolbar selects (layout restructure §2.16). The
  /// debounced search stays pinned in the header — it pre-filters
  /// the rows before the table ever sees them.
  ///
  /// On a [phone] each one is a [_PhoneFilter], which fits the half
  /// row the table gives it; everywhere else the FilterDropdown it
  /// always was.
  List<Widget> _filterExtras(List<Lead> all, StaffMember? me, bool phone) {
    Widget filter<V>({
      required String label,
      required V value,
      required List<V> items,
      required String Function(V) display,
      required void Function(V) onChanged,
    }) =>
        phone
            ? _PhoneFilter<V>(
                label: label,
                value: value,
                items: items,
                display: display,
                onChanged: onChanged)
            : FilterDropdown<V>(
                label: label,
                value: value,
                items: items,
                display: display,
                onChanged: onChanged);
    final sources = {for (final l in all) l.source}.toList()..sort();
    final campaigns = {
      for (final l in all)
        if (l.campaign.isNotEmpty) l.campaign
    }.toList()
      ..sort();
    final owners = <String, String>{
      for (final l in all)
        if (l.owner.isNotEmpty) l.owner: l.ownerName,
    };
    final ownerIds = owners.keys.toList()
      ..sort((a, b) => owners[a]!.compareTo(owners[b]!));
    return [
        filter<LeadStage?>(
          label: 'Status',
          value: _stage,
          items: [null, ...LeadStage.values],
          display: (s) => s?.label ?? 'All',
          onChanged: (v) => setState(() => _stage = v),
        ),
        if (_isOverseer(me))
          filter<String?>(
            label: 'Employee',
            value: _owner,
            items: [null, ...ownerIds],
            display: (e) => e == null ? 'All' : owners[e] ?? e,
            onChanged: (v) => setState(() => _owner = v),
          ),
        filter<LeadStatus?>(
          label: 'Pipeline',
          value: _status,
          items: [null, ...LeadStatus.values],
          display: (s) => s?.label ?? 'All',
          onChanged: (v) => setState(() => _status = v),
        ),
        if (_isOverseer(me))
          filter<String?>(
            label: 'Category',
            value: _dept,
            items: [null, ...kServiceCategories.keys],
            display: (d) => d == null ? 'All' : serviceCategoryLabel(d),
            onChanged: (v) => setState(() => _dept = v),
          ),
        filter<String?>(
          label: 'Source',
          value: _source,
          items: [null, ...sources],
          // The stored value is a slug — filtering must keep matching
          // on it — but nobody scans a list for "microsoft-ads".
          display: (s) => s == null ? 'All' : sourceLabel(s),
          onChanged: (v) => setState(() => _source = v),
        ),
        if (campaigns.isNotEmpty)
          filter<String?>(
            label: 'Campaign',
            value: _campaign,
            items: [null, ...campaigns],
            display: (s) => s ?? 'All',
            onChanged: (v) => setState(() => _campaign = v),
          ),
        filter<String?>(
          label: 'Payment',
          value: _payment,
          items: const [null, 'pending', 'received'],
          display: (s) => s ?? 'All',
          onChanged: (v) => setState(() => _payment = v),
        ),
        filter<LeadKind?>(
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
    ];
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
  Future<void> _newManualLead(
      BuildContext context, StaffMember? me) async {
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
    // S1-09: create in flight — Add Lead (and Cancel) stay off so
    // a double-tap cannot create the lead twice.
    var saving = false;
    String? formError;
    // N-12 + barrier guard (close-out).
    try {
      await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => PopScope(
          canPop: !saving,
          child: AlertDialog(
          title: const Text('New Lead'),
          content: SizedBox(
            width: dialogWidth(context, 500),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('CUSTOMER',
                        style: AppType.eyebrow(color: cc.textTertiary)),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  AdaptiveRow(spacing: AppSpace.sm, children: [
                    Expanded(
                      child: TextField(
                          controller: name,
                          decoration: const InputDecoration(
                              labelText: 'Customer name *',
                              helperText: 'As the customer gives it')),
                    ),
                    Expanded(
                      child: TextField(
                          controller: phone,
                          decoration: const InputDecoration(
                              labelText: 'Phone / WhatsApp *',
                              helperText: 'At least 7 digits — quotes go here')),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.md),
                  AdaptiveRow(spacing: AppSpace.sm, children: [
                    Expanded(
                      child: TextField(
                          controller: email,
                          decoration: const InputDecoration(
                              labelText: 'Email')),
                    ),
                    Expanded(
                      child: TextField(
                          controller: city,
                          decoration: const InputDecoration(
                              labelText: 'City')),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.md),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('REQUIREMENT & ROUTING',
                        style: AppType.eyebrow(color: cc.textTertiary)),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  TextField(
                      controller: service,
                      decoration: const InputDecoration(
                          labelText:
                              'Required service (Umrah 15-day, Turkey '
                              'visa…)',
                          helperText: 'What they asked for, in their words')),
                  const SizedBox(height: AppSpace.md),
                  AdaptiveRow(spacing: AppSpace.sm, children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: serviceCategoryOf(dept),
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Category'),
                        items: [
                          for (final c in kServiceCategories.entries)
                            DropdownMenuItem(
                                value: c.key, child: Text(c.value)),
                        ],
                        onChanged: (v) =>
                            setDialogState(() => dept = v ?? 'sales'),
                      ),
                    ),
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
                          labelText: 'Notes / requirement details',
                          helperText: 'Anything the next person must know')),
                  if (formError != null) ...[
                    const SizedBox(height: AppSpace.md),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm, vertical: 8),
                      decoration: BoxDecoration(
                        color: cc.error.withValues(alpha: .08),
                        border: Border.all(
                            color: cc.error.withValues(alpha: .45)),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Row(children: [
                        Icon(Icons.error_outline, size: 16, color: cc.error),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(formError!,
                              style: AppType.bodySmall(color: cc.error)
                                  .copyWith(fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed:
                    saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                // Say WHY nothing happened: the silent return read as
                // a dead button, and operators pressed it repeatedly.
                if (name.text.trim().isEmpty) {
                  setDialogState(() => formError =
                      'Enter the customer\'s name before adding the lead.');
                  return;
                }
                // The helper promises digits, so count digits — a
                // length check let "abc-defg" through as a phone
                // number (2026-12-07 A-to-Z audit).
                if (phone.text.replaceAll(RegExp(r'\D'), '').length < 7) {
                  setDialogState(() => formError =
                      'Enter a real phone number — at least 7 digits.');
                  return;
                }
                setDialogState(() => formError = null);
                // The whole form's typing lives in this dialog. It
                // must not close on a save that did not happen.
                setDialogState(() => saving = true);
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
                if (context.mounted) {
                  setDialogState(() => saving = false);
                }
                if (added && context.mounted) Navigator.pop(context);
              },
              child: const Text('Add Lead'),
            ),
          ],
          ),
        ),
      ),
      );
    } finally {
      name.dispose();
      phone.dispose();
      email.dispose();
      city.dispose();
      service.dispose();
      campaign.dispose();
      message.dispose();
    }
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
    // What the list hides as "Claim to view" stays hidden in the file.
    final me = ref.read(staffSelfProvider).value;
    bool masked(Lead l) => !isLeadManager(me) && l.owner.isEmpty;
    final rows = [
      for (final l in leads)
        [
          _when(l.createdAt),
          l.requestRef,
          l.kind.name,
          l.name,
          masked(l) ? 'Claim to view' : l.phone,
          masked(l) ? '' : l.email,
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
          _followUpText(l.followUpAt),
          masked(l) ? '' : l.summary,
        ]
    ];
    if (pdf) {
      await runPdfGuarded(
          () => exportPdf('Leads & CRM Report', headers, rows));
    } else {
      await exportSheet(
          'mavensfly-leads-${DateTime.now().toString().substring(0, 10)}.csv',
          headers,
          rows);
    }
  }
}

/// A [FilterDropdown] that fits the cell it is given.
///
/// FilterDropdown is as wide as its longest option, and in half a
/// phone's width that is an overflow. This one fills its cell, frame
/// and all: the chosen value shortens with an ellipsis when it has to,
/// and in the open list a long option runs onto a second line, so it
/// can still be read in full. Same frame, same type, same wording.
class _PhoneFilter<T> extends StatelessWidget {
  const _PhoneFilter({
    required this.label,
    required this.value,
    required this.items,
    required this.display,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) display;
  final void Function(T) onChanged;

  @override
  Widget build(BuildContext context) {
    final style = AppType.bodySmall().copyWith(color: cc.textPrimary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm2),
      decoration: BoxDecoration(
        border: Border.all(color: cc.lineStrong),
        borderRadius: BorderRadius.circular(AppRadius.xs),
        color: cc.surface,
      ),
      // No underline at all, rather than an empty one: the button
      // keeps a place for an underline in a Stack, and a Stack would
      // let the label sit at the top of a 44 px cell instead of in
      // the middle of it.
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          isExpanded: true,
          // Null lets a wrapped option be as tall as its two lines.
          itemHeight: null,
          borderRadius: BorderRadius.circular(AppRadius.xs),
          hint: Text(label),
          selectedItemBuilder: (context) => [
            for (final item in items)
              Text('$label: ${display(item)}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          ],
          items: [
            for (final item in items)
              DropdownMenuItem(
                  value: item,
                  child: Text('$label: ${display(item)}', style: style)),
          ],
          onChanged: (v) => onChanged(v as T),
        ),
      ),
    );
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

  /// S1-03: convert-to-booking in flight — the button stays off
  /// during the already-converted check so a double-tap cannot
  /// stack two booking forms.
  bool _converting = false;

  /// S1-09: note-add / delete in flight, so impatient double-taps
  /// cannot file the same note (or delete) twice.
  bool _addingNote = false;
  bool _deleting = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lead = widget.lead;
    final repo = ref.read(adminRepoProvider);
    final me = ref.watch(staffSelfProvider).value;
    final notes =
        ref.watch(leadNotesProvider((lead.collection, lead.id)));
    final receipt = lead.receiptUrl;
    final answers = lead.formAnswers;
    final attribution = attributionRows(lead.attribution);
    return AlertDialog(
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
              LeadOwnershipBar(
                  lead: lead, onChanged: () => Navigator.pop(context)),
              if (canWorkLead(me, lead)) ...[
                const SizedBox(height: AppSpace.sm),
                LeadWorkBar(
                    lead: lead, onClosed: () => Navigator.pop(context)),
              ],
              const SizedBox(height: AppSpace.md),
              Text('CONTACT & CAMPAIGN',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.sm),
              DetailRow('Lead ID', lead.requestRef),
              DetailRow('Phone', lead.phone),
              DetailRow('WhatsApp', lead.whatsapp),
              DetailRow('Email', lead.email),
              DetailRow('City', lead.city),
              DetailRow('Service required', lead.service),
              DetailRow('Campaign', lead.campaign),
              DetailRow('Source', sourceLabel(lead.source)),
              DetailRow('Google Sheet', lead.sheetSource),
              DetailRow('Submitted', _when(lead.createdAt)),
              DetailRow('Owner',
                  lead.owner.isEmpty ? 'Available' : lead.ownerName),
              DetailRow('Claimed', _when(lead.claimedAt)),
              DetailRow('Last activity', _when(lead.lastActivityAt)),
              DetailRow('Closed because', lead.closeReason),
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
                    style: AppType.eyebrow(color: cc.textTertiary)),
                const SizedBox(height: AppSpace.sm),
                for (final r in attribution)
                  DetailRow(r.label, r.value),
              ],
              if (answers.isNotEmpty) ...[
                const Divider(height: AppSpace.lg * 2),
                Text('FORM QUESTIONS & ANSWERS',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                const SizedBox(height: AppSpace.sm),
                for (final e in answers.entries)
                  DetailRow(e.key, e.value),
              ],
              const Divider(height: AppSpace.lg * 2),
              Text('PIPELINE ACTIONS',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Premium field treatment (close-out): bare
                  // DropdownButtons → DropdownButtonFormFields in
                  // the console field grammar. Same values, same
                  // onChanged (awaited + pop-on-success), same
                  // disabled state; only the frame + label are new.
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<LeadStatus>(
                      initialValue: lead.status,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Status', isDense: true),
                      items: [
                        for (final s in LeadStatus.values)
                          DropdownMenuItem(
                              value: s, child: Text(s.label)),
                      ],
                    // The permission the rules read for THIS row:
                    // bookings.update on a booking-kind lead, crm.edit
                    // on an inquiry. Disabled, and named, rather than
                    // refused after the choice.
                    onChanged: !canChangeStatus(
                            ref.read(staffSelfProvider).value, lead)
                        ? null
                        : (s) async {
                            if (s == null) return;
                            // S1-02: await BEFORE popping — the old
                            // unawaited call popped instantly, so the
                            // guarded failure snack died with this
                            // dialog's context and a refused write
                            // looked exactly like success.
                            final done = await runGuarded(context,
                                () => repo.setLeadStatus(lead, s),
                                denied: 'Changing this lead\'s status '
                                    'needs the '
                                    '${lead.kind == LeadKind.booking ? 'bookings.update' : 'crm.edit'} '
                                    'permission.');
                            if (done && context.mounted) {
                              Navigator.pop(context);
                            }
                          },
                    ),
                  ),
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<String>(
                      initialValue: serviceCategoryOf(lead.dept),
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Category', isDense: true),
                      items: [
                        for (final c in kServiceCategories.entries)
                            DropdownMenuItem(
                                value: c.key, child: Text(c.value)),
                      ],
                      onChanged: (d) async {
                        if (d == null) return;
                        // S1-02: awaited + guarded, pop only on
                        // success — a refused dept change must not
                        // look filed.
                        final done = await runGuarded(
                            context, () => repo.setLeadDept(lead, d));
                        if (done && context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.alarm, size: 16),
                    label: Text(lead.followUpAt == null
                        ? 'Set follow-up'
                        : 'Follow-up: ${_followUpText(lead.followUpAt)}'),
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        firstDate: DateTime.now()
                            .subtract(const Duration(days: 1)),
                        lastDate: DateTime.now()
                            .add(const Duration(days: 365)),
                        // Open on the follow-up already set, not
                        // always tomorrow — re-picking from tomorrow
                        // made an existing date look unset
                        // (2026-12-07 A-to-Z audit). An overdue
                        // follow-up is outside the picker's range,
                        // so it falls back to tomorrow.
                        initialDate: lead.followUpAt != null &&
                                lead.followUpAt!.isAfter(DateTime.now()
                                    .subtract(const Duration(days: 1)))
                            ? lead.followUpAt!
                            : DateTime.now()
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
                  // A follow-up could be set but never cleared —
                  // the repository already accepts null and logs
                  // "cleared"; the button was simply missing
                  // (2026-12-07 A-to-Z audit).
                  if (lead.followUpAt != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.alarm_off_outlined,
                          size: 16),
                      label: const Text('Clear follow-up'),
                      onPressed: () async {
                        final cleared = await runGuarded(
                            context,
                            () => repo.setFollowUp(lead, null),
                            success: 'Follow-up cleared.');
                        if (cleared && context.mounted) {
                          Navigator.pop(context);
                        }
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
                    label: Text(_converting
                        ? 'Converting…'
                        : 'Convert to booking'),
                    onPressed: _converting
                        ? null
                        : () async {
                            setState(() => _converting = true);
                            try {
                              await _convertToBooking(context, ref, lead);
                            } finally {
                              if (mounted) {
                                setState(() => _converting = false);
                              }
                            }
                          },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.request_quote_outlined,
                        size: 16),
                    label: const Text('Create invoice'),
                    onPressed: () => showInvoiceEditor(
                      context,
                      ProviderScope.containerOf(context),
                      prefillName: lead.name,
                      prefillPhone: lead.phone,
                      prefillDept: lead.dept,
                      prefillItem: lead.packageTitle.isNotEmpty
                          ? lead.packageTitle
                          : lead.service.isNotEmpty
                              ? lead.service
                              : lead.summary,
                    ),
                  ),
                  if (receipt.startsWith('data:'))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.receipt_long_outlined,
                          size: 16),
                      label: const Text('Receipt'),
                      // S1-16: decode BEFORE the dialog, guarded — a
                      // corrupt stored receipt must say so, not throw
                      // inside build.
                      onPressed: () {
                        final bytes = _tryDecodeDataUri(receipt);
                        if (bytes == null) {
                          showRootSnack(
                              'This receipt could not be opened — the '
                              'stored copy looks damaged.',
                              error: true);
                          return;
                        }
                        showDialog(
                          context: context,
                          builder: (_) => Dialog(
                            child: InteractiveViewer(
                              child: Image.memory(bytes,
                                  errorBuilder: noPicture(
                                      name: 'receipt.jpg', bytes: bytes)),
                            ),
                          ),
                        );
                      },
                    ),
                  if (lead.kind == LeadKind.booking)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.folder_open_outlined,
                          size: 16),
                      label: const Text('Documents'),
                      onPressed: () =>
                          _showBookingDocuments(context, lead.id),
                    ),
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
                    onPressed: () async {
                      final next = lead.paymentStatus == 'received'
                          ? 'pending'
                          : 'received';
                      // S1-02: this toggle records money received —
                      // await it, and only close on success.
                      final done = await runGuarded(
                          context,
                          () => repo.setLeadFields(
                              lead, {'paymentStatus': next},
                              logAs: 'Payment › $next'));
                      if (done && context.mounted) {
                        Navigator.pop(context);
                      }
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
                    onPressed: () async {
                      final next = lead.docsStatus == 'received'
                          ? 'pending'
                          : 'received';
                      // S1-02: awaited + guarded, pop only on
                      // success.
                      final done = await runGuarded(
                          context,
                          () => repo.setLeadFields(
                              lead, {'docsStatus': next},
                              logAs: 'Documents › $next'));
                      if (done && context.mounted) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                ],
              ),
              const Divider(height: AppSpace.lg * 2),
              _EditableField(
                label: 'CUSTOMER REQUIREMENTS',
                value: lead.requirements,
                hint: 'What exactly does the customer need?',
                onSave: (v) async {
                  await repo.setLeadFields(lead, {'requirements': v},
                      logAs: 'Requirements updated', history: false);
                  return true;
                },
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
                onSave: (v) async {
                  // Typed as "450,000" or "450000" or "Rs 450,000" — a
                  // person entering money should not have to think about
                  // which. The Rs prefix is stripped, then the one
                  // money parser reads it: the old all-non-digit strip
                  // turned "450,000.50" into 45000050 and garbage
                  // into a silent 0 (audit M-7). An amount that
                  // cannot be read is refused out loud, and nothing
                  // is written.
                  final cleaned = v.replaceFirst(
                      RegExp(r'^\s*Rs\.?\s*', caseSensitive: false), '');
                  final parsed = parseMoneyInput(cleaned);
                  if (!parsed.isValid) {
                    showRootSnack(
                        'Deal value not saved: ${parsed.error}',
                        error: true);
                    // False: explained above; the field stays dirty
                    // instead of reading as filed (S1-06).
                    return false;
                  }
                  final n = parsed.value ?? 0;
                  await repo.setLeadFields(lead, {'valuePkr': n},
                      logAs: n == 0
                          ? 'Deal value cleared'
                          : 'Deal value ${rs(n)}');
                  return true;
                },
              ),
              const SizedBox(height: AppSpace.sm),
              _EditableField(
                label: 'FINAL RESULT',
                value: lead.finalResult,
                hint: 'Outcome — package sold, visa filed, not '
                    'interested…',
                onSave: (v) async {
                  await repo.setLeadFields(lead, {'finalResult': v},
                      logAs: 'Final result: $v');
                  return true;
                },
              ),
              const Divider(height: AppSpace.lg * 2),
              Text('ACTIVITY TIMELINE',
                  style: AppType.eyebrow(color: cc.textTertiary)),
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
                  // S1-09: off while the note is being filed, so a
                  // double-tap cannot file it twice.
                  onPressed: _addingNote
                      ? null
                      : () async {
                          if (_note.text.trim().isEmpty) return;
                          setState(() => _addingNote = true);
                          // The box used to empty itself whatever
                          // happened, so a refused note looked filed
                          // and the typing was gone. It clears only
                          // once the note is in.
                          final added = await runGuarded(
                              context,
                              () =>
                                  repo.addNote(lead, _note.text.trim()));
                          if (mounted) {
                            setState(() => _addingNote = false);
                          }
                          if (added) _note.clear();
                        },
                  child: const Text('Add'),
                ),
              ]),
              const SizedBox(height: AppSpace.sm),
              notes.when(
                loading: () => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < 2; i++)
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
                      Text('Loading notes…',
                          style: AppType.bodySmall(color: cc.textTertiary)),
                    ]),
                error: (e, _) => Text(
                    e.toString().contains('permission-denied')
                        ? 'Your account cannot read this lead\'s notes.'
                        : 'Could not load the notes — a connection '
                            'problem, not lost notes.',
                    style: AppType.bodySmall(color: cc.error)),
                data: (items) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // An empty thread rendered as blank space —
                    // indistinguishable from a load that produced
                    // nothing (2026-12-07 A-to-Z audit).
                    if (items.isEmpty)
                      Text('No notes yet — add the first one above.',
                          style: AppType.bodySmall(
                              color: cc.textTertiary)),
                    for (final n in items)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(leadNoteIcon(n.kind),
                            size: 16, color: cc.gold600),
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
            // S1-09: off while the delete is in flight.
            onPressed: _deleting
                ? null
                : () async {
                    final ok = await confirmDialog(context,
                        title: 'Delete lead?',
                        message:
                            'This permanently removes "${lead.name}" and its '
                            'history.');
                    if (!ok || !context.mounted) return;
                    setState(() => _deleting = true);
                    // Closing the panel is the confirmation that it
                    // worked, so it must not close when it did not.
                    final gone = await runGuarded(
                        context, () => repo.deleteLead(lead),
                        success: '"${lead.name}" deleted.');
                    if (mounted) setState(() => _deleting = false);
                    if (gone && context.mounted) Navigator.pop(context);
                  },
            child: Text('Delete',
                style: TextStyle(color: cc.error)),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}

/// Inline editable text block with its own save button.
class _EditableField extends StatefulWidget {
  const _EditableField({
    required this.label,
    required this.value,
    required this.hint,
    required this.onSave,
  });

  final String label;
  final String value;
  final String hint;

  /// Saves [value]; returns true only when the write landed. A
  /// false return means the call site already explained the refusal
  /// (e.g. deal value) — the field then stays dirty, never reads
  /// as filed.
  final Future<bool> Function(String) onSave;

  @override
  State<_EditableField> createState() => _EditableFieldState();
}

class _EditableFieldState extends State<_EditableField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);
  bool _dirty = false;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label,
            style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: TextField(
              controller: _controller,
              maxLines: 2,
              enabled: !_saving,
              decoration: InputDecoration(
                  hintText: widget.hint, isDense: true),
              onChanged: (_) => setState(() => _dirty = true),
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          OutlinedButton(
            // S1-06: dirty clears ONLY on a landed save. A refused
            // or failed save keeps the typing marked unsaved, and
            // a throw is said out loud instead of dying unhandled.
            onPressed: (_dirty && !_saving)
                ? () async {
                    setState(() => _saving = true);
                    try {
                      final saved =
                          await widget.onSave(_controller.text.trim());
                      if (saved && mounted) {
                        setState(() => _dirty = false);
                      }
                    } catch (_) {
                      showRootSnack(
                          '${widget.label} could not be saved — '
                          'check the connection and try again.',
                          error: true);
                    } finally {
                      if (mounted) setState(() => _saving = false);
                    }
                  }
                : null,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ]),
      ],
    );
  }
}

/// Decodes a `data:…;base64,…` payload, or null when the stored
/// copy is damaged. S1-16: every stored-blob decode in this file
/// goes through here so corrupt data reads as a plain-words
/// message, never a throw inside build.
Uint8List? _tryDecodeDataUri(String dataUri) {
  try {
    final comma = dataUri.indexOf(',');
    if (comma < 0) return null;
    return base64Decode(dataUri.substring(comma + 1));
  } catch (_) {
    return null;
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
            // S1-07: a failed load must end the spinner with words,
            // not spin forever.
            if (snap.hasError) {
              return Text(
                  'These documents could not be loaded — check the '
                  'connection, close this, and try again.',
                  style: AppType.bodySmall(color: cc.error));
            }
            if (!snap.hasData) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const LinearProgressIndicator(),
                  const SizedBox(height: AppSpace.md),
                  for (var i = 0; i < 2; i++)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpace.sm),
                      child: Container(
                        height: 36,
                        decoration: BoxDecoration(
                          color: cc.mist,
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                        ),
                      ),
                    ),
                  Text('Loading documents…',
                      style: AppType.bodySmall(color: cc.textTertiary)),
                ],
              );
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
                      trailing: const Icon(Icons.open_in_new, size: 16),
                      // S1-07: every row opens. Images zoom in a
                      // dialog; PDFs open in a new tab (previewPdf
                      // itself reports a blocked popup). Decodes are
                      // guarded (S1-16) — a damaged copy says so.
                      onTap: () {
                        final bytes = _tryDecodeDataUri(content);
                        if (bytes == null) {
                          showRootSnack(
                              'This file could not be opened — the '
                              'stored copy looks damaged.',
                              error: true);
                          return;
                        }
                        if (isImage) {
                          showDialog<void>(
                            context: context,
                            builder: (_) => Dialog(
                              child: InteractiveViewer(
                                child: Image.memory(bytes,
                                    errorBuilder: noPicture(
                                        name: data['fileName'] as String? ??
                                            'document.jpg',
                                        bytes: bytes)),
                              ),
                            ),
                          );
                        } else {
                          previewPdf(bytes,
                              data['fileName'] as String? ?? 'document');
                        }
                      },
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
  final repo = BookingRepo(FirebaseFirestore.instance, me?.email ?? '',
        me?.department.id ?? '');

  // Already converted? Say so and stop, rather than making a second.
  // S1-03: a failed check must say so too — pressing on blind could
  // make the duplicate this check exists to prevent.
  ConfirmedBooking? existing;
  try {
    existing = await repo.bookingForLead(lead.id);
  } catch (_) {
    if (!context.mounted) return;
    showRootSnack(
        'Could not check whether this lead already has a booking — '
        'nothing was created. Try again.',
        error: true);
    return;
  }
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
  // S1-03: guarded — if this leg fails the booking still exists, so
  // say exactly that instead of dying as an unhandled error with
  // the dialog stuck open.
  if (lead.status != LeadStatus.won) {
    try {
      await ref.read(adminRepoProvider).setLeadStatus(lead, LeadStatus.won);
    } catch (_) {
      showRootSnack(
          'Booking ${made.number} was created, but this lead could '
          'not be marked Won — set its status to Won from the lead.',
          error: true);
    }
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
      title: const Text('Set the category of the selection'),
      children: [
        for (final d in kServiceCategories.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, d.key),
              child: Row(children: [
                Icon(Icons.category_outlined, size: 18, color: cc.ink500),
                const SizedBox(width: AppSpace.sm),
                Text(d.value, style: AppType.body(color: cc.textPrimary)),
              ]),
            ),
      ],
    ),
  );
}

/// Ask which staff member.
Future<({String email, String name})?> _pickStaff(
    BuildContext context, List<Lead> leads) {
  return showDialog<({String email, String name})>(
    context: context,
    builder: (context) => LeadPeople(
      builder: (context, people, note) => SimpleDialog(
        // It stands at the top and keeps its width, so that it grows only
        // downwards: in the middle of the page, names that arrived pushed
        // "Unassign" from under the finger and a colleague's name there.
        alignment: Alignment.topCenter,
        title: const Text('Assign selection to staff member'),
        children: [
          SizedBox(
            width: dialogWidth(context, 440),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SimpleDialogOption(
                    onPressed: () =>
                        Navigator.pop(context, (email: '', name: '')),
                    child: Row(children: [
                      Icon(Icons.person_off_outlined,
                          size: 18, color: cc.textTertiary),
                      const SizedBox(width: AppSpace.sm),
                      Text('— Unassign —',
                          style: AppType.body(color: cc.textPrimary)),
                    ]),
                  ),
                  if (note != null)
                    Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.sm),
                        child: note),
                  for (final s in people)
                    _staffOption(context, s, cannotHandle(s, leads)),
                ]),
          ),
        ],
      ),
    ),
  );
}

/// One name to press; one a lead cannot go to stands in grey and says why.
Widget _staffOption(BuildContext context, StaffMember s, String? why) =>
    SimpleDialogOption(
      onPressed: why == null
          ? () => Navigator.pop(context, (email: s.email, name: s.name))
          : null,
      child: Row(children: [
        Icon(Icons.person_outline,
            size: 18, color: why == null ? cc.ink500 : cc.textTertiary),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${staffShown(s)} · ${s.department.label}',
                    style: AppType.body(
                        color:
                            why == null ? cc.textPrimary : cc.textTertiary)),
                if (why != null)
                  Text(why, style: AppType.bodySmall(color: cc.textTertiary)),
              ]),
        ),
      ]),
    );

/// Whether [me] may change [lead]'s status — the permission the rules
/// read for the collection the lead actually lives in. The CRM merges
/// inquiries and bookings into one list, and the two are gated
/// differently on the server.
bool canChangeStatus(StaffMember? me, Lead lead) => lead.kind == LeadKind.booking
    ? staffCan(me, 'bookings.update')
    : staffCan(me, 'crm.edit');
