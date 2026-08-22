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

import '../../core/constants/app_constants.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_spec.dart';
import 'booking_repo.dart';
import '../../core/marketing/attribution_labels.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/import_preview.dart';
import '../../core/widgets/external_links.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/inquiry.dart';
import '../../data/models/permissions.dart';
import 'admin_invoices.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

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
        final selectedLeads = [
          for (final l in leads)
            if (_selected.contains(_key(l))) l
        ];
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
        return Column(children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(AppSpace.lg),
              itemCount: 1 + (leads.isEmpty ? 1 : leads.length + 1),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: headerChildren);
                }
                if (leads.isEmpty) {
                  return const SizedBox(
                    height: 320,
                    child: EmptyState(
                      icon: Icons.people_alt_outlined,
                      title: 'No leads match the filters',
                      message:
                          'New website inquiries, bookings, Google '
                          'Sheet campaign leads and manual entries '
                          'all land here automatically.',
                    ),
                  );
                }
                if (i == leads.length + 1) {
                  // The list is a WINDOW over the newest leads, not
                  // the archive (see leadsWindowProvider). A full
                  // window may hide older leads, so say so and offer
                  // the next page; a part-filled one already has
                  // everything and the button would be a lie.
                  return canWiden
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.only(
                                top: AppSpace.sm),
                            child: Column(children: [
                              // What is actually loaded, and how much of
                              // it is theirs. "Showing newest 250" told
                              // a department user nothing about why
                              // their own list was short.
                              Text(
                                  _isOverseer(me)
                                      ? 'Newest ${all.length} leads loaded'
                                      : 'Newest ${all.length} leads loaded '
                                          'across all departments — '
                                          '${scoped.length} of them are '
                                          '${me?.department.label ?? "yours"}',
                                  style: AppType.bodyDense()),
                              const SizedBox(height: AppSpace.xs),
                              OutlinedButton.icon(
                                onPressed: () => ref
                                    .read(leadsWindowProvider.notifier)
                                    .widen(),
                                icon:
                                    const Icon(Icons.history, size: 16),
                                label: const Text('Load older leads'),
                              ),
                            ]),
                          ),
                        )
                      : const SizedBox.shrink();
                }
                final l = leads[i - 1];
                return Padding(
                  padding:
                      const EdgeInsets.only(bottom: AppSpace.sm),
                  child: _LeadTile(
                    lead: l,
                    selected: _selected.contains(_key(l)),
                    showSelect: _isOverseer(me),
                    onSelect: (v) => setState(() {
                      if (v) {
                        _selected.add(_key(l));
                      } else {
                        _selected.remove(_key(l));
                      }
                    }),
                  ),
                );
              },
            ),
          ),
          if (selectedLeads.isNotEmpty)
            _BulkBar(
              leads: selectedLeads,
              onDone: () => setState(_selected.clear),
            ),
        ]);
      },
    );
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
            color: AppColors.gold600),
        StatCard(
            label: 'Follow-ups due',
            value: '${followupsDue.length}',
            icon: Icons.alarm_outlined,
            color: AppColors.error),
        StatCard(
            label: 'Converted',
            value:
                '${scoped.where((l) => l.status == LeadStatus.won).length}',
            icon: Icons.emoji_events_outlined,
            color: AppColors.success),
        StatCard(
            label: 'Lost',
            value:
                '${scoped.where((l) => l.status == LeadStatus.lost).length}',
            icon: Icons.trending_down,
            color: AppColors.textTertiary),
        StatCard(
            label: 'Payment pending',
            value: '${scoped.where((l) => l.paymentPending).length}',
            icon: Icons.hourglass_bottom_outlined,
            color: AppColors.ink500),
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
            style: AppType.bodySmall(color: AppColors.gold700)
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
      await exportCsv(
          'mavensfly-leads-${DateTime.now().toString().substring(0, 10)}.csv',
          headers,
          rows);
    }
  }
}

/// Floating bulk-action bar shown while leads are selected.
class _BulkBar extends ConsumerWidget {
  const _BulkBar({required this.leads, required this.onDone});

  final List<Lead> leads;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepoProvider);
    final staff = ref.watch(staffListProvider).value ?? const [];
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg, vertical: AppSpace.sm2),
      decoration: const BoxDecoration(
        gradient: AppColors.inkGradient,
        boxShadow: [
          BoxShadow(
              color: Color(0x33000000),
              blurRadius: 18,
              offset: Offset(0, -4)),
        ],
      ),
      child: Row(children: [
        Text('${leads.length} lead(s) selected',
            style: AppType.h3(color: Colors.white)
                .copyWith(fontSize: 13.5)),
        const Spacer(),
        _bulkAction(
          context,
          icon: Icons.apartment_outlined,
          label: 'Assign department',
          onTap: () async {
            final dept = await _pickDept(context);
            if (dept == null || !context.mounted) return;
            // A bulk action that the rules refuse used to close the
            // selection bar and change nothing — on a screen where the
            // operator had just ticked twenty leads.
            await runGuarded(
                context, () => repo.bulkAssignLeads(leads, dept: dept),
                success: '${leads.length} lead'
                    '${leads.length == 1 ? '' : 's'} moved to '
                    '$dept.');
            onDone();
          },
        ),
        const SizedBox(width: AppSpace.sm),
        _bulkAction(
          context,
          icon: Icons.person_pin_outlined,
          label: 'Assign staff',
          onTap: () async {
            final email = await _pickStaff(context, staff);
            if (email == null || !context.mounted) return;
            await runGuarded(
                context,
                () => repo.bulkAssignLeads(leads, staffEmail: email),
                success: '${leads.length} lead'
                    '${leads.length == 1 ? '' : 's'} assigned to $email.');
            onDone();
          },
        ),
        const SizedBox(width: AppSpace.sm),
        _bulkAction(
          context,
          icon: Icons.flag_outlined,
          label: 'Set status',
          onTap: () async {
            final s = await showDialog<LeadStatus>(
              context: context,
              builder: (context) => SimpleDialog(
                title: const Text('Set status for selection'),
                children: [
                  for (final s in LeadStatus.values)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, s),
                      child: Text(s.label),
                    ),
                ],
              ),
            );
            if (s == null || !context.mounted) return;
            // One batch, one summary ping — the per-lead loop made
            // four writes and a phone notification per selected lead.
            await runGuarded(
                context, () => repo.bulkSetLeadStatus(leads, s),
                success: '${leads.length} lead'
                    '${leads.length == 1 ? '' : 's'} set to ${s.label}.');
            onDone();
          },
        ),
        const SizedBox(width: AppSpace.sm),
        // The one that was missing: select-all offered assignment and
        // status but no way to clear out junk — and a CRM that cannot
        // shed its test entries fills up with exactly the 38 the owner
        // was looking at when they asked for this.
        _bulkAction(
          context,
          icon: Icons.delete_outline,
          label: 'Delete',
          onTap: () async {
            if (!await _confirmDelete(context)) return;
            try {
              final n = await repo.bulkDeleteLeads(leads);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Deleted $n lead${n == 1 ? '' : 's'} '
                        'with their notes and documents.')));
              }
              onDone();
            } catch (e) {
              // Rules allow deletes for the Super Admin only — anyone
              // else lands here, and the verbatim error says so rather
              // than pretending the button did nothing. Naming the
              // signed-in account makes the fix obvious: log in as the
              // right one.
              final who =
                  FirebaseAuth.instance.currentUser?.email ?? 'nobody';
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Delete failed: $e — you are signed '
                        'in as $who; deleting leads needs the Super '
                        'Admin account.')));
              }
            }
          },
        ),
        const SizedBox(width: AppSpace.md),
        TextButton(
          onPressed: onDone,
          child: const Text('Clear',
              style: TextStyle(color: Colors.white70)),
        ),
      ]),
    );
  }

  /// Deleting is the only bulk action with no undo, so it is the only
  /// one that asks — and it asks with the facts: how many of each kind,
  /// and that a booking takes its uploaded passport/CNIC scans with it.
  Future<bool> _confirmDelete(BuildContext context) async {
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
                    backgroundColor: AppColors.error),
                child: Text('Delete ${leads.length}'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Widget _bulkAction(BuildContext context,
      {required IconData icon,
      required String label,
      required VoidCallback onTap}) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white38),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label),
    );
  }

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
}

class _LeadTile extends ConsumerWidget {
  const _LeadTile({
    required this.lead,
    required this.selected,
    required this.showSelect,
    required this.onSelect,
  });

  final Lead lead;
  final bool selected;
  final bool showSelect;
  final ValueChanged<bool> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepoProvider);
    final overdue = lead.followUpAt != null &&
        lead.followUpAt!.isBefore(DateTime.now()) &&
        lead.status != LeadStatus.won &&
        lead.status != LeadStatus.lost;
    return AdminPanel(
      child: ListTile(
        onTap: () => showDialog(
            context: context,
            builder: (_) => LeadDetailDialog(lead: lead)),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm, vertical: 2),
        leading: Row(mainAxisSize: MainAxisSize.min, children: [
          if (showSelect)
            Checkbox(
                value: selected,
                onChanged: (v) => onSelect(v ?? false)),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _statusColor(lead.status).withValues(alpha: .12),
              border: Border.all(color: _statusColor(lead.status)),
            ),
            child: Icon(
              // Social-campaign leads (Meta's platform column, imported
              // through the sheet sync) get the campaign icon too.
              lead.source == 'google-sheet' ||
                      lead.source == 'facebook' ||
                      lead.source == 'instagram'
                  ? Icons.table_chart_outlined
                  : lead.kind == LeadKind.booking
                      ? Icons.event_available_outlined
                      : Icons.mark_email_unread_outlined,
              size: 18,
              color: _statusColor(lead.status),
            ),
          ),
        ]),
        title: Row(children: [
          Flexible(
              child: Text(lead.name,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 15))),
          const SizedBox(width: 8),
          StatusPill(lead.status.label, _statusColor(lead.status)),
          const SizedBox(width: 6),
          StatusPill(Department.byId(lead.dept).label,
              AppColors.textTertiary),
          if (lead.campaign.isNotEmpty) ...[
            const SizedBox(width: 6),
            StatusPill(lead.campaign, AppColors.ink500),
          ],
          if (overdue) ...[
            const SizedBox(width: 6),
            const StatusPill('follow-up due', AppColors.error),
          ],
        ]),
        subtitle: Text(
            [
              lead.phone,
              if (lead.city.isNotEmpty) lead.city,
              if (lead.assignedTo.isNotEmpty) '› ${lead.assignedTo}',
              if (lead.summary.isNotEmpty) lead.summary,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall()),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_when(lead.createdAt),
                style: AppType.bodySmall(color: AppColors.textTertiary)
                    .copyWith(fontSize: 11)),
            IconButton(
              tooltip: 'Quote on WhatsApp (opens chat with customer)',
              icon: const Icon(Icons.chat,
                  size: 18, color: AppColors.whatsapp),
              onPressed: () {
                // Message the CUSTOMER's number, prefilled with a
                // quote template that carries their own inquiry back.
                final digits =
                    lead.phone.replaceAll(RegExp(r'[^0-9]'), '');
                final text = Uri.encodeComponent(
                    'Assalam o Alaikum ${lead.name}! MavensFly Travel '
                    'here regarding your inquiry'
                    '${lead.service.isEmpty ? '' : ' (${lead.service})'}.'
                    '\n\nYour request:\n${lead.summary}\n\nOur quote: ');
                openExternal(digits.length >= 10
                    ? 'https://wa.me/$digits?text=$text'
                    : 'https://wa.me/?text=$text');
              },
            ),
            if (lead.email.isNotEmpty)
              IconButton(
                tooltip: 'Quote by email',
                icon: const Icon(Icons.mail_outline,
                    size: 18, color: AppColors.ink600),
                onPressed: () {
                  final subject = Uri.encodeComponent(
                      'Your MavensFly quote'
                      '${lead.service.isEmpty ? '' : ' — ${lead.service}'}');
                  final body = Uri.encodeComponent(
                      'Assalam o Alaikum ${lead.name},\n\nThank you '
                      'for your inquiry with MavensFly Travel & Tours.'
                      '\n\nYour request:\n${lead.summary}\n\nOur quote:'
                      '\n\n\nBest regards,\nMavensFly Travel & Tours\n'
                      'WhatsApp ${AppConstants.whatsappDisplay}');
                  openExternal(
                      'mailto:${lead.email}?subject=$subject&body=$body');
                },
              ),
            IconButton(
              tooltip: 'Call ${lead.phone}',
              icon: const Icon(Icons.call,
                  size: 18, color: AppColors.ink600),
              // Dial THE LEAD. `openPhone` (the storefront helper) dials
              // the company's own number — every press rang the office
              // and, via the storefront's lead capture, filed a junk
              // lead. Same digit handling as the WhatsApp button.
              onPressed: lead.phone.trim().isEmpty
                  ? null
                  : () => openExternal(
                      'tel:${lead.phone.replaceAll(RegExp(r'[^0-9+]'), '')}'),
            ),
            PopupMenuButton<LeadStatus>(
              tooltip: 'Set status',
              icon: const Icon(Icons.flag_outlined, size: 18),
              onSelected: (s) => runGuarded(
                  context, () => repo.setLeadStatus(lead, s),
                  denied: 'Changing a lead status needs the '
                      '"Edit / update status" (crm.edit) permission.'),
              itemBuilder: (_) => [
                for (final s in LeadStatus.values)
                  PopupMenuItem(value: s, child: Text(s.label)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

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
    final receipt = lead.raw['receiptUrl'] as String?;
    final answers = lead.formAnswers;
    final attribution = attributionRows(lead.attribution);
    return AlertDialog(
      title: Row(children: [
        Expanded(child: Text(lead.name)),
        StatusPill(
            lead.kind == LeadKind.booking ? 'booking' : 'inquiry',
            AppColors.gold600),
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
                    style: AppType.eyebrow(color: AppColors.gold600)),
                const SizedBox(height: AppSpace.sm),
                for (final r in attribution)
                  DetailRow(r.label, r.value),
              ],
              if (answers.isNotEmpty) ...[
                const Divider(height: AppSpace.lg * 2),
                Text('FORM QUESTIONS & ANSWERS',
                    style: AppType.eyebrow(color: AppColors.gold600)),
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
                    onChanged: (s) {
                      if (s != null) {
                        runGuarded(context,
                            () => repo.setLeadStatus(lead, s),
                            denied: 'Changing a lead status needs the '
                                'crm.edit permission.');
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
                    onChanged: (d) {
                      if (d != null) repo.setLeadDept(lead, d);
                      Navigator.pop(context);
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.alarm, size: 16),
                    label: Text(lead.followUpAt == null
                        ? 'Set follow-up'
                        : 'Follow-up: ${_when(lead.followUpAt)}'),
                    onPressed: () async {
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
                    onPressed: () => _convertToBooking(context, ref, lead),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.request_quote_outlined,
                        size: 16),
                    label: const Text('Create invoice'),
                    onPressed: () => showInvoiceEditor(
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
                      onChanged: (v) {
                        repo.setLeadFields(lead, {'assignedTo': v},
                            logAs:
                                'Assigned to ${v!.isEmpty ? 'nobody' : v}');
                        Navigator.pop(context);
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
                            ? AppColors.success
                            : AppColors.error),
                    label: Text(lead.paymentStatus == 'received'
                        ? 'Payment received'
                        : 'Payment pending'),
                    onPressed: () {
                      final next = lead.paymentStatus == 'received'
                          ? 'pending'
                          : 'received';
                      repo.setLeadFields(lead, {'paymentStatus': next},
                          logAs: 'Payment › $next');
                      Navigator.pop(context);
                    },
                  ),
                  OutlinedButton.icon(
                    icon: Icon(
                        lead.docsStatus == 'received'
                            ? Icons.task
                            : Icons.task_outlined,
                        size: 16,
                        color: lead.docsStatus == 'received'
                            ? AppColors.success
                            : AppColors.error),
                    label: Text(lead.docsStatus == 'received'
                        ? 'Docs received'
                        : 'Docs pending'),
                    onPressed: () {
                      final next = lead.docsStatus == 'received'
                          ? 'pending'
                          : 'received';
                      repo.setLeadFields(lead, {'docsStatus': next},
                          logAs: 'Documents › $next');
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
              const Divider(height: AppSpace.lg * 2),
              _EditableField(
                label: 'CUSTOMER REQUIREMENTS',
                value: lead.requirements,
                hint: 'What exactly does the customer need?',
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
                onSave: (v) {
                  // Typed as "450,000" or "450000" or "Rs 450,000" — a
                  // person entering money should not have to think about
                  // which.
                  final n = int.tryParse(
                          v.replaceAll(RegExp(r'[^0-9]'), '')) ??
                      0;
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
                onSave: (v) => repo.setLeadFields(
                    lead, {'finalResult': v},
                    logAs: 'Final result: $v'),
              ),
              const Divider(height: AppSpace.lg * 2),
              Text('HISTORY & NOTES',
                  style: AppType.eyebrow(color: AppColors.gold600)),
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
                  onPressed: () async {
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
                    style: AppType.bodySmall(color: AppColors.error)),
                data: (items) => Column(
                  children: [
                    for (final n in items)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                            Icons.history_outlined,
                            size: 16,
                            color: AppColors.gold600),
                        title: Text(n.text, style: AppType.bodySmall()),
                        subtitle: Text('${n.byEmail} · ${_when(n.at)}',
                            style: AppType.bodySmall(
                                    color: AppColors.textTertiary)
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
            onPressed: () async {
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
            child: const Text('Delete',
                style: TextStyle(color: AppColors.error)),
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
  final Future<void> Function(String) onSave;

  @override
  State<_EditableField> createState() => _EditableFieldState();
}

class _EditableFieldState extends State<_EditableField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);
  bool _dirty = false;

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
            style: AppType.eyebrow(color: AppColors.gold600)),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: TextField(
              controller: _controller,
              maxLines: 2,
              decoration: InputDecoration(
                  hintText: widget.hint, isDense: true),
              onChanged: (_) => setState(() => _dirty = true),
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          OutlinedButton(
            onPressed: _dirty
                ? () async {
                    await widget.onSave(_controller.text.trim());
                    setState(() => _dirty = false);
                  }
                : null,
            child: const Text('Save'),
          ),
        ]),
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
                          color: AppColors.gold600),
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
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        backgroundColor: AppColors.error,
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
  // The service decides the fields, the checklist and the deadlines, so
  // it is the one thing that must be right before the booking exists.
  final guess = departmentServiceGuess(lead.service);
  final kind = await showDialog<String>(
    context: context,
    builder: (context) {
      var picked = guess;
      return StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Convert to booking'),
          content: SizedBox(
            width: dialogWidth(context, 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'Everything on the lead comes across — name, contact, '
                  'department, owner, value and the request reference. '
                  'Choose what was actually sold.',
                  style: AppType.bodySmall()),
              const SizedBox(height: AppSpace.md),
              DropdownButtonFormField<String>(
                initialValue: picked,
                decoration: const InputDecoration(
                    labelText: 'Service booked', isDense: true),
                items: [
                  for (final e in kBookingSpecs.entries)
                    DropdownMenuItem(
                        value: e.key, child: Text(e.value.label)),
                ],
                onChanged: (v) => setLocal(() => picked = v ?? 'other'),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, picked),
                child: const Text('Create booking')),
          ],
        ),
      );
    },
  );
  if (kind == null || !context.mounted) return;

  try {
    final draft = bookingFromLead(lead,
        serviceKind: kind, assignedTo: me?.email ?? '');
    final result = await repo.create(draft);
    // The lead becomes WON through its own choke point, not by a
    // parallel write — that method owns the note, the activity entry
    // and the notification.
    if (lead.status != LeadStatus.won) {
      await ref.read(adminRepoProvider).setLeadStatus(lead, LeadStatus.won);
    }
    if (!context.mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.alreadyExisted
            ? 'Already booking ${result.booking.number}.'
            : 'Booking ${result.booking.number} created — open the '
                'Booking CRM to add the supplier reference and dates.')));
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: AppColors.error,
        content: Text('Could not create the booking. Nothing was '
            'changed. $e')));
  }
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
