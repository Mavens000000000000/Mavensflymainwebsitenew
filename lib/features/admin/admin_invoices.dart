import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/invoice_pdf.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/finance_providers.dart' show docSettingsProvider;
import '../../data/models/cms_models.dart';
import '../../data/repositories.dart' show paymentSettingsProvider;
import 'admin_providers.dart';

final _fmt = DateFormat('d MMM y');

String newInvoiceNumber() {
  final now = DateTime.now();
  final rand = math.Random().nextInt(9000) + 1000;
  return 'MF-INV-${now.year % 100}${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}-$rand';
}

class AdminInvoicesSection extends ConsumerStatefulWidget {
  const AdminInvoicesSection({super.key});

  @override
  ConsumerState<AdminInvoicesSection> createState() =>
      _AdminInvoicesSectionState();
}

class _AdminInvoicesSectionState
    extends ConsumerState<AdminInvoicesSection> {
  String _kind = 'all'; // all | invoice | receipt
  String _status = 'all'; // all | unpaid | paid

  Future<void> _exportList(List<InvoiceDoc> list, {required bool csv}) {
    const headers = [
      'Number', 'Kind', 'Customer', 'Phone', 'Dept', 'Total PKR',
      'Status', 'Created', 'Paid' //
    ];
    final rows = [
      for (final d in list)
        [
          d.number, d.kind, d.customerName, d.phone, d.dept,
          '${d.totalPkr}', d.status,
          d.createdAt == null ? '' : _fmt.format(d.createdAt!),
          d.paidAt == null ? '' : _fmt.format(d.paidAt!),
        ]
    ];
    return csv
        ? exportCsv('mavensfly-invoices.csv', headers, rows)
        : exportPdf('Invoices & Receipts', headers, rows);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final invoicesAsync = ref.watch(invoicesProvider);
    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: invoicesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Cannot load: $e')),
        data: (all) {
          var docs = all;
          // Department scoping (accounts/super see everything).
          if (me != null &&
              me.department != Department.superAdmin &&
              me.department != Department.accounts) {
            docs = docs
                .where((d) => d.dept == me.department.id)
                .toList(growable: false);
          }
          if (_kind != 'all') {
            docs =
                docs.where((d) => d.kind == _kind).toList(growable: false);
          }
          if (_status != 'all') {
            docs = docs
                .where((d) => d.status == _status)
                .toList(growable: false);
          }
          final unpaidTotal = all
              .where((d) => d.kind == 'invoice' && d.status == 'unpaid')
              .fold(0, (s, d) => s + d.totalPkr);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('Invoices & Receipts', style: AppType.h2()),
                const SizedBox(width: AppSpace.md),
                Chip(
                    label: Text(
                        'Outstanding: ${formatPkr(unpaidTotal)}')),
                const Spacer(),
                IconButton(
                  tooltip: 'Export CSV (Excel)',
                  onPressed: () => _exportList(docs, csv: true),
                  icon: const Icon(Icons.grid_on_outlined, size: 20),
                ),
                IconButton(
                  tooltip: 'Export / print PDF',
                  onPressed: () => _exportList(docs, csv: false),
                  icon: const Icon(Icons.picture_as_pdf_outlined,
                      size: 20),
                ),
                const SizedBox(width: AppSpace.sm),
                FilledButton.icon(
                  onPressed: () => showInvoiceEditor(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('New Invoice'),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                _seg('All', 'all', _kind, (v) => setState(() => _kind = v)),
                _seg('Invoices', 'invoice', _kind,
                    (v) => setState(() => _kind = v)),
                _seg('Receipts', 'receipt', _kind,
                    (v) => setState(() => _kind = v)),
                const SizedBox(width: AppSpace.lg),
                _seg('Any status', 'all', _status,
                    (v) => setState(() => _status = v)),
                _seg('Unpaid', 'unpaid', _status,
                    (v) => setState(() => _status = v)),
                _seg('Paid', 'paid', _status,
                    (v) => setState(() => _status = v)),
              ]),
              const SizedBox(height: AppSpace.md),
              Expanded(
                child: docs.isEmpty
                    ? Center(
                        child: Text(
                            'No documents yet — create your first '
                            'invoice.',
                            style: AppType.body()))
                    : ListView.separated(
                        itemCount: docs.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpace.sm),
                        itemBuilder: (context, i) =>
                            _InvoiceTile(doc: docs[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _seg(String label, String value, String group,
      void Function(String) onTap) {
    final selected = value == group;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        selectedColor: AppColors.gold100,
        onSelected: (_) => onTap(value),
      ),
    );
  }
}

class _InvoiceTile extends ConsumerWidget {
  const _InvoiceTile({required this.doc});
  final InvoiceDoc doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepoProvider);
    final me = ref.watch(staffSelfProvider).value;
    final bank = ref.watch(paymentSettingsProvider).value;
    final docs = ref.watch(docSettingsProvider).value;
    final isReceipt = doc.kind == 'receipt';
    final color = isReceipt
        ? AppColors.success
        : doc.status == 'paid'
            ? AppColors.success
            : AppColors.gold600;
    return Card(
      child: ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: .1),
            border: Border.all(color: color),
          ),
          child: Icon(
              isReceipt
                  ? Icons.receipt_outlined
                  : Icons.request_quote_outlined,
              size: 19,
              color: color),
        ),
        title: Row(children: [
          Text(doc.number,
              style: AppType.h3().copyWith(fontSize: 14.5)),
          const SizedBox(width: 8),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: color.withValues(alpha: .45)),
            ),
            child: Text(
                isReceipt ? 'RECEIPT' : doc.status.toUpperCase(),
                style: AppType.eyebrow(color: color)
                    .copyWith(fontSize: 8.5, letterSpacing: 1)),
          ),
        ]),
        subtitle: Text(
            '${doc.customerName} · ${doc.phone} · '
            '${Department.byId(doc.dept).label} · '
            '${_fmt.format(doc.createdAt ?? DateTime.now())}',
            style: AppType.bodySmall()),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(formatPkr(doc.totalPkr),
                style: AppType.price().copyWith(fontSize: 16)),
            const SizedBox(width: AppSpace.sm),
            IconButton(
              tooltip: 'Print / PDF',
              icon: const Icon(Icons.print_outlined, size: 18),
              onPressed: () => printInvoicePdf(doc,
                  bankDetails: bank, docSettings: docs),
            ),
            if (!isReceipt && doc.status == 'unpaid')
              IconButton(
                tooltip: 'Mark paid → issue receipt',
                icon: const Icon(Icons.task_alt,
                    size: 18, color: AppColors.success),
                onPressed: () async {
                  final method = await _askMethod(context);
                  if (method == null) return;
                  final receipt =
                      await repo.markInvoicePaid(doc, method);
                  await printInvoicePdf(receipt,
                      bankDetails: bank, docSettings: docs);
                },
              ),
            if (!isReceipt)
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () =>
                    showInvoiceEditor(context, ref, existing: doc),
              ),
            if (me?.department == Department.superAdmin)
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline,
                    size: 18, color: AppColors.error),
                onPressed: () => repo.deleteInvoice(doc.id),
              ),
          ],
        ),
      ),
    );
  }

  Future<String?> _askMethod(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Payment received via'),
        children: [
          for (final m in [
            'Bank Transfer',
            'Cash',
            'JazzCash',
            'EasyPaisa',
            'Card'
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, m),
              child: Text(m),
            ),
        ],
      ),
    );
  }
}

/// Invoice editor — also used by the Leads screen (prefilled).
Future<void> showInvoiceEditor(BuildContext context, WidgetRef ref,
    {InvoiceDoc? existing,
    String? prefillName,
    String? prefillPhone,
    String? prefillDept,
    String? prefillItem}) {
  final me = ref.read(staffSelfProvider).value;
  final name =
      TextEditingController(text: existing?.customerName ?? prefillName);
  final phone =
      TextEditingController(text: existing?.phone ?? prefillPhone);
  final notes = TextEditingController(text: existing?.notes);
  var dept = existing?.dept ??
      prefillDept ??
      (me != null && me.department != Department.superAdmin
          ? me.department.id
          : 'umrah');
  final items = <(TextEditingController, TextEditingController,
      TextEditingController)>[];

  void addItem({String? title, int? qty, int? unit}) {
    items.add((
      TextEditingController(text: title),
      TextEditingController(text: '${qty ?? 1}'),
      TextEditingController(text: unit == null ? '' : '$unit'),
    ));
  }

  if (existing != null && existing.items.isNotEmpty) {
    for (final i in existing.items) {
      addItem(title: i.title, qty: i.qty, unit: i.unitPkr);
    }
  } else {
    addItem(title: prefillItem);
  }

  return showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text(existing == null
            ? 'New Invoice'
            : 'Edit ${existing.number}'),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Expanded(
                    child: TextField(
                        controller: name,
                        decoration: const InputDecoration(
                            labelText: 'Customer name')),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: TextField(
                        controller: phone,
                        decoration: const InputDecoration(
                            labelText: 'Phone / WhatsApp')),
                  ),
                ]),
                const SizedBox(height: AppSpace.md),
                DropdownButtonFormField<String>(
                  initialValue: dept,
                  decoration:
                      const InputDecoration(labelText: 'Department'),
                  items: [
                    for (final d in Department.values)
                      if (d != Department.superAdmin)
                        DropdownMenuItem(
                            value: d.id, child: Text(d.label)),
                  ],
                  onChanged: (v) => dept = v ?? dept,
                ),
                const SizedBox(height: AppSpace.lg),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('LINE ITEMS',
                      style:
                          AppType.eyebrow(color: AppColors.gold600)),
                ),
                const SizedBox(height: AppSpace.sm),
                for (final (i, row) in items.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.sm),
                    child: Row(children: [
                      Expanded(
                        flex: 4,
                        child: TextField(
                            controller: row.$1,
                            decoration: InputDecoration(
                                labelText: 'Item ${i + 1}',
                                isDense: true)),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 62,
                        child: TextField(
                            controller: row.$2,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Qty', isDense: true)),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 120,
                        child: TextField(
                            controller: row.$3,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Unit PKR', isDense: true)),
                      ),
                      IconButton(
                        onPressed: items.length == 1
                            ? null
                            : () => setLocal(() => items.removeAt(i)),
                        icon: const Icon(Icons.close, size: 16),
                      ),
                    ]),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setLocal(addItem),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add line'),
                  ),
                ),
                TextField(
                    controller: notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText: 'Notes (shown on the PDF)')),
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
              final parsedItems = [
                for (final row in items)
                  if (row.$1.text.trim().isNotEmpty)
                    InvoiceItem(
                      title: row.$1.text.trim(),
                      qty: int.tryParse(row.$2.text) ?? 1,
                      unitPkr: int.tryParse(row.$3.text) ?? 0,
                    ),
              ];
              if (name.text.trim().isEmpty || parsedItems.isEmpty) {
                return;
              }
              final doc = InvoiceDoc(
                number: existing?.number ?? newInvoiceNumber(),
                customerName: name.text.trim(),
                phone: phone.text.trim(),
                dept: dept,
                items: parsedItems,
                status: existing?.status ?? 'unpaid',
                notes: notes.text.trim(),
                createdBy: me?.email ?? '',
                createdAt: existing?.createdAt,
                paidAt: existing?.paidAt,
                paymentMethod: existing?.paymentMethod,
              );
              await ref
                  .read(adminRepoProvider)
                  .saveInvoice(doc, existingId: existing?.id);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save invoice'),
          ),
        ],
      ),
    ),
  );
}
