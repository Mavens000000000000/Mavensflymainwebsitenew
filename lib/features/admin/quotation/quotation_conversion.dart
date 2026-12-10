/// Quotations and what became of them, per person: how many were made,
/// sent, confirmed and invoiced, and the money quoted, invoiced and
/// collected. Counted by the server from the quotations and invoices
/// themselves; a salesperson is shown their own line only.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/format.dart';
import '../../../data/quotation_link.dart';

Future<void> showQuotationConversion(BuildContext context,
        {String from = '', String to = ''}) =>
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpace.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 760),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: QuotationConversionView(from: from, to: to),
          ),
        ),
      ),
    );

class QuotationConversionView extends ConsumerStatefulWidget {
  const QuotationConversionView({super.key, this.from = '', this.to = ''});
  final String from;
  final String to;

  @override
  ConsumerState<QuotationConversionView> createState() => _ConvState();
}

class _ConvState extends ConsumerState<QuotationConversionView> {
  List<QuotationPerfRow>? _rows;
  bool _everyone = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ref
          .read(quotationLinkApiProvider)
          .performance(from: widget.from, to: widget.to);
      _rows = r.rows;
      _everyone = r.everyone;
      _error = null;
    } on QuotationLinkFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The figures could not be loaded. Try again.';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    const headers = [
      'Employee', 'Quotations', 'Sent', 'Confirmed', 'Cancelled or expired',
      'Invoiced', 'Conversion', 'Quoted', 'Invoiced value', 'Collected', //
    ];
    Text head(String h) => Text(h,
        style: AppType.bodySmall(color: cc.textSecondary)
            .copyWith(fontWeight: FontWeight.w600));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: Text('Quotation conversion', style: AppType.h2Page())),
          IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.close)),
        ]),
        Text(
            [
              _everyone ? 'Every employee' : 'Your quotations',
              if (widget.from.isNotEmpty || widget.to.isNotEmpty)
                '${widget.from.isEmpty ? 'start' : widget.from} to '
                    '${widget.to.isEmpty ? 'today' : widget.to}'
              else
                'all dates',
              'A quotation is converted when it has an invoice that is not '
                  'cancelled.',
            ].join('  ·  '),
            style: AppType.bodySmall(color: cc.textSecondary)),
        const SizedBox(height: AppSpace.md),
        if (_error != null)
          Text(_error!, style: AppType.body(color: cc.error))
        else if (rows == null)
          const LinearProgressIndicator(minHeight: 2)
        else if (rows.isEmpty)
          Text('No quotations in this period.',
              style: AppType.body(color: cc.textSecondary))
        else
          Expanded(
            child: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  key: const ValueKey('quotation-conversion-table'),
                  headingRowHeight: 36,
                  dataRowMinHeight: 40,
                  dataRowMaxHeight: 48,
                  columns: [
                    for (final (i, h) in headers.indexed)
                      DataColumn(label: head(h), numeric: i > 0),
                  ],
                  rows: [
                    for (final r in rows)
                      DataRow(cells: [
                        for (final c in [
                          r.name,
                          '${r.quotations}',
                          '${r.sent}',
                          '${r.confirmed}',
                          '${r.lost}',
                          '${r.invoiced}',
                          '${r.conversionPct}%',
                          moneyPkr(r.quotedPkr),
                          moneyPkr(r.invoicedPkr),
                          moneyPkr(r.collectedPkr),
                        ])
                          DataCell(Text(c,
                              style: AppType.bodySmall(
                                  color: cc.textPrimary))),
                      ]),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
