/// Invoices whose services still have no vendor cost: what is sold but
/// not yet costed, so the profit on it is not known.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';
import 'invoice_costs_dialog.dart';
import 'widgets/admin_ui.dart';

typedef UncostedRow = ({
  InvoiceDoc invoice,
  int done,
  int of,

  /// The lines with no cost against them.
  List<InvoiceItem> missing,
  num missingSalePkr,
});

/// Every live invoice with at least one service that has no vendor
/// cost standing against it, the largest uncosted sale first.
List<UncostedRow> uncostedInvoices(
    List<InvoiceDoc> invoices, List<FinTxn> txns) {
  final bills = standingCostBills(txns);
  final out = <UncostedRow>[];
  for (final d in invoices) {
    if (d.kind != 'invoice' || d.status == 'cancelled' || d.items.isEmpty) {
      continue;
    }
    final costed = <int>{
      for (final b in bills[d.number] ?? const <FinTxn>[])
        if (costLineIndexOf(b.description) case final int i) i,
    };
    final missing = [
      for (var i = 0; i < d.items.length; i++)
        if (!costed.contains(i)) d.items[i],
    ];
    if (missing.isEmpty) continue;
    out.add((
      invoice: d,
      done: d.items.length - missing.length,
      of: d.items.length,
      missing: missing,
      missingSalePkr: missing.fold(0, (s, i) => s + i.totalPkr),
    ));
  }
  return out..sort((a, b) => b.missingSalePkr.compareTo(a.missingSalePkr));
}

Future<void> showUncostedReport(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const UncostedReportDialog());

class UncostedReportDialog extends ConsumerWidget {
  const UncostedReportDialog({super.key});

  static String _date(DateTime? d) =>
      d == null ? '' : d.toIso8601String().substring(0, 10);

  /// How long a sale has waited for its cost: " (6 days ago)".
  static String _age(DateTime? d) {
    if (d == null) return '';
    final days = DateTime.now().difference(d).inDays;
    return days <= 0 ? ' (today)' : ' ($days day${days == 1 ? '' : 's'} ago)';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(invoicesProvider).value;
    final txns = ref.watch(finTxnsProvider).value;
    final rows = invoices == null || txns == null
        ? null
        : uncostedInvoices(invoices, txns);
    final total = (rows ?? const <UncostedRow>[])
        .fold<num>(0, (s, r) => s + r.missingSalePkr);
    const headers = [
      'Invoice', 'Customer', 'Raised', 'Services costed', //
      'Services with no cost', 'Sale not costed (PKR)',
    ];
    List<List<String>> table() => [
          for (final r in rows ?? const <UncostedRow>[])
            [
              r.invoice.number,
              r.invoice.customerName,
              _date(r.invoice.createdAt),
              '${r.done} of ${r.of}',
              r.missing.map((i) => i.title).join('; '),
              '${r.missingSalePkr}',
            ],
        ];
    final phone = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: phone ? const EdgeInsets.all(AppSpace.sm) : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Services with no vendor cost', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
              rows == null
                  ? 'Loading…'
                  : rows.isEmpty
                      ? 'Every service on every invoice has a vendor cost.'
                      : '${rows.length} invoice${rows.length == 1 ? '' : 's'}, '
                          '${moneyPkr(total)} of sales with no cost '
                          'against them. Profit on these is not known.',
              key: const ValueKey('uncosted-summary'),
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 820),
        child: rows == null
            ? const SizedBox(
                height: 80, child: Center(child: CircularProgressIndicator()))
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final r in rows)
                    Container(
                      key: ValueKey('uncosted-${r.invoice.number}'),
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(AppSpace.smd),
                      decoration: BoxDecoration(
                        color: cc.surface,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: cc.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: AppSpace.sm,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text(
                                  '${r.invoice.number}  ·  '
                                  '${r.invoice.customerName}',
                                  style: AppType.body(color: cc.textPrimary)
                                      .copyWith(fontWeight: FontWeight.w700)),
                              Row(mainAxisSize: MainAxisSize.min, children: [
                                Text('${r.done} of ${r.of} costed',
                                    style: AppType.bodySmall(
                                            color: cc.warning)
                                        .copyWith(
                                            fontWeight: FontWeight.w700)),
                                const SizedBox(width: AppSpace.sm),
                                OutlinedButton(
                                  key: ValueKey(
                                      'uncosted-open-${r.invoice.number}'),
                                  onPressed: () =>
                                      showInvoiceCosts(context, r.invoice),
                                  child: const Text('Enter costs'),
                                ),
                              ]),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                              [
                                if (_date(r.invoice.createdAt).isNotEmpty)
                                  'Raised ${_date(r.invoice.createdAt)}'
                                      '${_age(r.invoice.createdAt)}',
                                '${moneyPkr(r.missingSalePkr)} not costed',
                              ].join('  ·  '),
                              style:
                                  AppType.bodySmall(color: cc.textSecondary)),
                          for (final i in r.missing)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                  '• ${i.title}  (${moneyPkr(i.totalPkr)})',
                                  style: AppType.bodySmall(
                                      color: cc.textPrimary)),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        if (rows != null && rows.isNotEmpty) ...[
          TextButton.icon(
            key: const ValueKey('uncosted-excel'),
            onPressed: () => exportSheet(
                'mavensfly-services-not-costed.csv', headers, table()),
            icon: const Icon(Icons.grid_on_outlined, size: 16),
            label: const Text('Excel'),
          ),
          TextButton.icon(
            key: const ValueKey('uncosted-pdf'),
            onPressed: () => runPdfGuarded(() => exportPdf(
                'Services with no vendor cost', headers, table())),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('PDF'),
          ),
        ],
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
