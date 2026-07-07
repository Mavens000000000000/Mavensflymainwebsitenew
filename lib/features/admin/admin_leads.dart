import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/widgets/external_links.dart';
import '../../data/models/cms_models.dart';
import 'admin_invoices.dart';
import 'admin_providers.dart';

final _fmt = DateFormat('d MMM, h:mm a');
String _when(DateTime? dt) => dt == null ? '—' : _fmt.format(dt);

/// "Travel: 3 Aug → 15 Aug 2026 · Total: PKR 890,000" — from wizard fields.
String _tripLine(Map<String, dynamic> raw) {
  final d = DateFormat('d MMM y');
  final ci = DateTime.tryParse(raw['checkIn'] as String? ?? '');
  final co = DateTime.tryParse(raw['checkOut'] as String? ?? '');
  final total = (raw['totalPkr'] as num?)?.toInt();
  return [
    if (ci != null && co != null)
      'Travel: ${d.format(ci.toLocal())} → ${d.format(co.toLocal())}',
    if (total != null && total > 0)
      'Total: PKR ${NumberFormat('#,##0').format(total)}',
  ].join('   ·   ');
}

/// Uploaded customer documents (bookings/{id}/documents subcollection).
void _showBookingDocuments(BuildContext context, String bookingId) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Customer documents'),
      content: SizedBox(
        width: 480,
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

Color _statusColor(LeadStatus s) => switch (s) {
      LeadStatus.fresh => AppColors.gold600,
      LeadStatus.contacted => AppColors.ink500,
      LeadStatus.quoted => AppColors.ink800,
      LeadStatus.won => AppColors.success,
      LeadStatus.lost => AppColors.error,
    };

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

  List<Lead> _filter(List<Lead> all, StaffMember? me) {
    Iterable<Lead> out = all;
    // Department scoping: non-super/non-accounts staff see their own dept.
    if (me != null &&
        me.department != Department.superAdmin &&
        me.department != Department.accounts) {
      out = out.where((l) => l.dept == me.department.id);
    } else if (_dept != null) {
      out = out.where((l) => l.dept == _dept);
    }
    if (_status != null) out = out.where((l) => l.status == _status);
    if (_kind != null) out = out.where((l) => l.kind == _kind);
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      out = out.where((l) =>
          l.name.toLowerCase().contains(q) ||
          l.phone.contains(q) ||
          l.summary.toLowerCase().contains(q));
    }
    return out.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final leadsAsync = ref.watch(leadsProvider);
    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: leadsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Cannot load leads: $e')),
        data: (all) {
          final leads = _filter(all, me);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('Leads & Bookings', style: AppType.h2()),
                const SizedBox(width: AppSpace.md),
                Chip(label: Text('${leads.length}')),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: () => _export(leads, pdf: false),
                  icon: const Icon(Icons.grid_on, size: 16),
                  label: const Text('Excel'),
                ),
                const SizedBox(width: AppSpace.sm),
                OutlinedButton.icon(
                  onPressed: () => _export(leads, pdf: true),
                  icon: const Icon(Icons.picture_as_pdf_outlined,
                      size: 16),
                  label: const Text('PDF / Print'),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                      decoration: const InputDecoration(
                          hintText: 'Search name / phone…',
                          prefixIcon: Icon(Icons.search, size: 18),
                          isDense: true),
                      onChanged: (v) => setState(() => _search = v),
                    ),
                  ),
                  _filterChip<LeadStatus?>(
                    label: 'Status',
                    value: _status,
                    items: [null, ...LeadStatus.values],
                    display: (s) => s?.label ?? 'All',
                    onChanged: (v) => setState(() => _status = v),
                  ),
                  if (me?.department == Department.superAdmin ||
                      me?.department == Department.accounts)
                    _filterChip<String?>(
                      label: 'Dept',
                      value: _dept,
                      items: [
                        null,
                        for (final d in Department.values)
                          if (d != Department.superAdmin) d.id
                      ],
                      display: (d) =>
                          d == null ? 'All' : Department.byId(d).label,
                      onChanged: (v) => setState(() => _dept = v),
                    ),
                  _filterChip<LeadKind?>(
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
              ),
              const SizedBox(height: AppSpace.md),
              Expanded(
                child: leads.isEmpty
                    ? Center(
                        child: Text('No leads match the filters.',
                            style: AppType.body()))
                    : ListView.separated(
                        itemCount: leads.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpace.sm),
                        itemBuilder: (context, i) =>
                            _LeadTile(lead: leads[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filterChip<T>({
    required String label,
    required T value,
    required List<T> items,
    required String Function(T) display,
    required void Function(T) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        color: Colors.white,
      ),
      child: DropdownButton<T>(
        value: value,
        underline: const SizedBox(),
        isDense: true,
        hint: Text(label),
        items: [
          for (final item in items)
            DropdownMenuItem(
                value: item,
                child: Text('$label: ${display(item)}',
                    style: AppType.bodySmall()
                        .copyWith(color: AppColors.textPrimary))),
        ],
        onChanged: (v) => onChanged(v as T),
      ),
    );
  }

  Future<void> _export(List<Lead> leads, {required bool pdf}) async {
    final headers = [
      'Date', 'Type', 'Name', 'Phone', 'Department', 'Status',
      'Follow-up', 'Details'
    ];
    final rows = [
      for (final l in leads)
        [
          _when(l.createdAt),
          l.kind.name,
          l.name,
          l.phone,
          Department.byId(l.dept).label,
          l.status.label,
          _when(l.followUpAt),
          l.summary,
        ]
    ];
    if (pdf) {
      await exportPdf('Leads & Bookings Report', headers, rows);
    } else {
      await exportCsv(
          'mavensfly-leads-${DateTime.now().toString().substring(0, 10)}.csv',
          headers,
          rows);
    }
  }
}

class _LeadTile extends ConsumerWidget {
  const _LeadTile({required this.lead});
  final Lead lead;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepoProvider);
    final overdue = lead.followUpAt != null &&
        lead.followUpAt!.isBefore(DateTime.now()) &&
        lead.status != LeadStatus.won &&
        lead.status != LeadStatus.lost;
    return Card(
      child: ListTile(
        onTap: () => showDialog(
            context: context,
            builder: (_) => _LeadDetailDialog(lead: lead)),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _statusColor(lead.status).withValues(alpha: .12),
            border: Border.all(color: _statusColor(lead.status)),
          ),
          child: Icon(
            lead.kind == LeadKind.booking
                ? Icons.event_available_outlined
                : Icons.mark_email_unread_outlined,
            size: 19,
            color: _statusColor(lead.status),
          ),
        ),
        title: Row(children: [
          Flexible(
              child: Text(lead.name,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 15))),
          const SizedBox(width: 8),
          _pill(lead.status.label.toUpperCase(),
              _statusColor(lead.status)),
          const SizedBox(width: 6),
          _pill(Department.byId(lead.dept).label.toUpperCase(),
              AppColors.textTertiary),
          if (overdue) ...[
            const SizedBox(width: 6),
            _pill('FOLLOW-UP DUE', AppColors.error),
          ],
        ]),
        subtitle: Text(
            '${lead.phone} · ${lead.summary}',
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
              tooltip: 'WhatsApp',
              icon: const Icon(Icons.chat,
                  size: 18, color: AppColors.whatsapp),
              onPressed: () => openWhatsApp(
                  message: 'Assalam o Alaikum ${lead.name}! '
                      'MavensFly Travel here regarding your inquiry.'),
            ),
            IconButton(
              tooltip: 'Call',
              icon: const Icon(Icons.call,
                  size: 18, color: AppColors.ink600),
              onPressed: openPhone,
            ),
            PopupMenuButton<LeadStatus>(
              tooltip: 'Set status',
              icon: const Icon(Icons.flag_outlined, size: 18),
              onSelected: (s) => repo.setLeadStatus(lead, s),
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

  Widget _pill(String text, Color color) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: color.withValues(alpha: .45)),
        ),
        child: Text(text,
            style: AppType.eyebrow(color: color)
                .copyWith(fontSize: 8.5, letterSpacing: 1)),
      );
}

class _LeadDetailDialog extends ConsumerStatefulWidget {
  const _LeadDetailDialog({required this.lead});
  final Lead lead;

  @override
  ConsumerState<_LeadDetailDialog> createState() =>
      _LeadDetailDialogState();
}

class _LeadDetailDialogState extends ConsumerState<_LeadDetailDialog> {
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
    return AlertDialog(
      title: Row(children: [
        Expanded(child: Text(lead.name)),
        Text(lead.kind == LeadKind.booking ? 'BOOKING' : 'INQUIRY',
            style: AppType.eyebrow(color: AppColors.gold600)),
      ]),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${lead.phone} · created ${_when(lead.createdAt)}',
                  style: AppType.bodySmall()),
              const SizedBox(height: AppSpace.sm),
              Text(lead.summary, style: AppType.body()),
              if (_tripLine(lead.raw).isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(_tripLine(lead.raw),
                    style: AppType.bodySmall(color: AppColors.textPrimary)
                        .copyWith(fontWeight: FontWeight.w700)),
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
                      if (s != null) repo.setLeadStatus(lead, s);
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
                      if (date != null) {
                        await repo.setFollowUp(lead, date);
                      }
                      if (context.mounted) Navigator.pop(context);
                    },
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
                      prefillItem:
                          lead.raw['packageTitle'] as String? ??
                              lead.summary,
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
                ],
              ),
              const Divider(height: AppSpace.lg * 2),
              Text('NOTES & FOLLOW-UPS',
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
                    await repo.addNote(lead, _note.text.trim());
                    _note.clear();
                  },
                  child: const Text('Add'),
                ),
              ]),
              const SizedBox(height: AppSpace.sm),
              notes.when(
                loading: () => const Padding(
                    padding: EdgeInsets.all(8),
                    child: LinearProgressIndicator()),
                error: (e, _) => Text('$e'),
                data: (items) => Column(
                  children: [
                    for (final n in items)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.sticky_note_2_outlined,
                            size: 16, color: AppColors.gold600),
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
              await repo.deleteLead(lead);
              if (context.mounted) Navigator.pop(context);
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
