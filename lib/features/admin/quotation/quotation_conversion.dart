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

/// QA-15: the one conversion figure of this report, everywhere on it:
/// quotations confirmed out of quotations made, in whole percent (the
/// server's quotation-link.js conversionPct counts the same way).
int conversionPercent(int confirmed, int made) =>
    made <= 0 ? 0 : (confirmed * 100 / made).round();

class QuotationConversionView extends ConsumerStatefulWidget {
  const QuotationConversionView({super.key, this.from = '', this.to = ''});
  final String from;
  final String to;

  @override
  ConsumerState<QuotationConversionView> createState() => _ConvState();
}

class _ConvState extends ConsumerState<QuotationConversionView> {
  List<QuotationPerfRow>? _rows;
  QuotationConversionSplit _split = const QuotationConversionSplit();
  bool _everyone = false;
  String? _error;
  late String _from = widget.from;
  late String _to = widget.to;
  String _period = '';
  String _by = '';
  String _type = '';
  String _client = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  static String _d(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  void _preset(String id) {
    final n = DateTime.now();
    final (f, t) = switch (id) {
      'month' => (DateTime(n.year, n.month), DateTime(n.year, n.month + 1, 0)),
      'last' => (DateTime(n.year, n.month - 1), DateTime(n.year, n.month, 0)),
      'year' => (DateTime(n.year), DateTime(n.year, 12, 31)),
      _ => (null, null),
    };
    _period = id;
    _from = f == null ? '' : _d(f);
    _to = t == null ? '' : _d(t);
    _load();
  }

  Future<void> _pick(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(from ? _from : _to) ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
    );
    if (d == null) return;
    _period = 'custom';
    from ? _from = _d(d) : _to = _d(d);
    await _load();
  }

  Future<void> _load() async {
    setState(() => _rows = null);
    try {
      final r = await ref.read(quotationLinkApiProvider).performance(
          from: _from, to: _to, by: _by, type: _type, client: _client);
      _rows = r.rows;
      _split = QuotationConversionSplit.last;
      _everyone = r.everyone;
      _error = null;
    } on QuotationLinkFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The figures could not be loaded. Try again.';
    }
    if (mounted) setState(() {});
  }

  Text _head(String h) => Text(h,
      style: AppType.bodySmall(color: cc.textSecondary)
          .copyWith(fontWeight: FontWeight.w600));

  Widget _dropdown(String key, String value, String all, List<String> items,
          ValueChanged<String> onChanged) =>
      SizedBox(
        width: 190,
        child: DropdownButtonFormField<String>(
          key: ValueKey(key),
          initialValue: items.contains(value) ? value : '',
          isExpanded: true,
          isDense: true,
          decoration: const InputDecoration(
              border: OutlineInputBorder(), isDense: true),
          items: [
            DropdownMenuItem(value: '', child: Text(all)),
            for (final e in items)
              DropdownMenuItem(
                  value: e, child: Text(e, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) {
            onChanged(v ?? '');
            _load();
          },
        ),
      );

  Widget _filters() => Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final p in const [
            ('', 'All dates'),
            ('month', 'This month'),
            ('last', 'Last month'),
            ('year', 'This year'),
          ])
            ChoiceChip(
              key: ValueKey('conv-period-${p.$1}'),
              label: Text(p.$2),
              selected: _period == p.$1 &&
                  (p.$1.isNotEmpty || (_from.isEmpty && _to.isEmpty)),
              onSelected: (_) => _preset(p.$1),
            ),
          OutlinedButton.icon(
            key: const ValueKey('conv-from'),
            onPressed: () => _pick(true),
            icon: const Icon(Icons.event_outlined, size: 16),
            label: Text(_from.isEmpty ? 'From date' : 'From $_from'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('conv-to'),
            onPressed: () => _pick(false),
            icon: const Icon(Icons.event_outlined, size: 16),
            label: Text(_to.isEmpty ? 'To date' : 'To $_to'),
          ),
          if (_everyone)
            _dropdown('conv-employee', _by, 'All employees', _split.people,
                (v) => _by = v),
          _dropdown('conv-service', _type, 'All services', _split.types,
              (v) => _type = v),
          _dropdown('conv-client', _client, 'B2B and B2C',
              const ['B2B', 'B2C'], (v) => _client = v),
        ],
      );

  Widget _table(String key, List<String> headers, List<List<String>> rows) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          key: ValueKey(key),
          headingRowHeight: 36,
          dataRowMinHeight: 40,
          dataRowMaxHeight: 48,
          columns: [
            for (final (i, h) in headers.indexed)
              DataColumn(label: _head(h), numeric: i > 0),
          ],
          rows: [
            for (final r in rows)
              DataRow(cells: [
                for (final c in r)
                  DataCell(Text(c,
                      style: AppType.bodySmall(color: cc.textPrimary))),
              ]),
          ],
        ),
      );

  Widget _section(String title, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpace.md),
          Text(title,
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          DecoratedBox(
            decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: cc.line)),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ],
      );

  List<List<String>> _splitRows(List<ConversionSplitRow> list) => [
        for (final r in list)
          [
            r.name,
            '${r.quotations}',
            '${r.confirmed}',
            '${r.conversionPct}%',
            moneyPkr(r.confirmedPkr),
          ],
      ];

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    const splitHeads = [
      'Quotations', 'Confirmed', 'Conversion', 'Confirmed sales', //
    ];
    final confirmed = (rows ?? const <QuotationPerfRow>[])
        .fold<int>(0, (a, r) => a + r.confirmed);
    final made = (rows ?? const <QuotationPerfRow>[])
        .fold<int>(0, (a, r) => a + r.quotations);
    final sales = (rows ?? const <QuotationPerfRow>[])
        .fold<num>(0, (a, r) => a + r.confirmedPkr);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: Text('Quotation conversion and confirmed sales',
                  style: AppType.h2Page())),
          IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.close)),
        ]),
        Text(
            '${_everyone ? 'Every employee' : 'Your quotations'}  ·  '
            'By the date of the quotation. Confirmed sales is the value of '
            'the quotations confirmed.',
            style: AppType.bodySmall(color: cc.textSecondary)),
        const SizedBox(height: AppSpace.md),
        _filters(),
        const SizedBox(height: AppSpace.sm),
        if (_error != null)
          Text(_error!, style: AppType.body(color: cc.error))
        else if (rows == null)
          const LinearProgressIndicator(minHeight: 2)
        else if (rows.isEmpty)
          Text('No quotations match these filters.',
              style: AppType.body(color: cc.textSecondary))
        else
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      '$made quotations  ·  $confirmed confirmed '
                      '(${conversionPercent(confirmed, made)}%)'
                      '  ·  Confirmed sales ${moneyPkr(sales)}',
                      key: const ValueKey('conv-summary'),
                      style: AppType.body(color: cc.textPrimary)
                          .copyWith(fontWeight: FontWeight.w700)),
                  _section(
                      'By employee',
                      _table('quotation-conversion-table', const [
                        'Employee', 'Quotations', 'Shared', 'Confirmed',
                        'Rejected, cancelled or expired', 'Invoiced',
                        'Conversion', 'Quoted', 'Confirmed sales',
                        'Invoiced value', 'Collected', //
                      ], [
                        for (final r in rows)
                          [
                            r.name,
                            '${r.quotations}',
                            '${r.sent}',
                            '${r.confirmed}',
                            '${r.lost}',
                            '${r.invoiced}',
                            // QA-15: the same whole percent as the
                            // summary and the tables below.
                            '${r.conversionPct.round()}%',
                            moneyPkr(r.quotedPkr),
                            moneyPkr(r.confirmedPkr),
                            moneyPkr(r.invoicedPkr),
                            moneyPkr(r.collectedPkr),
                          ],
                      ])),
                  _section(
                      'By service',
                      _table('conv-by-service', const ['Service', ...splitHeads],
                          _splitRows(_split.byService))),
                  _section(
                      'B2B and B2C',
                      _table('conv-by-client', const ['Client', ...splitHeads],
                          _splitRows(_split.byClient))),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
