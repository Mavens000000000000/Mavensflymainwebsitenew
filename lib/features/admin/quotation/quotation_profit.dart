/// What each confirmed quotation earned: invoiced against the vendor
/// bills Accounts posted. The server sends this to the CEO and to
/// Accounts with costing, and refuses everyone else.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/app_messenger.dart';
import '../../../core/utils/export/board_summary_pdf.dart';
import '../../../core/utils/export/exporter.dart';
import '../../../core/utils/format.dart';
import '../../../data/models/cms_models.dart';
import '../../../data/models/permissions.dart' show staffCan;
import '../../../data/quotation_link.dart';
import '../widgets/admin_ui.dart';
import 'quotation_detail.dart';

/// The logins the server answers: the CEO, and Accounts with costing.
bool canSeeQuotationProfit(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin ||
        (me.department == Department.accounts &&
            staffCan(me, 'accounts.costing')));

/// The profit list as a table for Excel and PDF: one line a quotation,
/// then the total.
({List<String> headers, List<List<String>> rows}) profitExportTable(
  List<QuotationProfitRow> rows,
  QuotationProfit total,
) => (
  headers: const [
    'Quotation', 'Date', 'Customer', 'Salesperson', 'Invoice', //
    'Invoiced', 'Vendor cost posted', 'Profit', 'Margin %',
    'Cost not posted', 'Collected', 'State',
  ],
  rows: [
    for (final r in rows)
      [
        r.number, r.date, r.customer, r.preparedBy, r.invoiceNumber, //
        '${r.profit.invoicedPkr}', '${r.profit.postedCostPkr}',
        '${r.profit.profitPkr}', r.profit.marginPct?.toString() ?? '',
        '${r.profit.waitingCostPkr}', '${r.profit.collectedPkr}',
        r.profit.state,
      ],
    [
      'TOTAL', '', '', '', '', '${total.invoicedPkr}', //
      '${total.postedCostPkr}', '${total.profitPkr}',
      total.marginPct?.toString() ?? '', '${total.waitingCostPkr}',
      '${total.collectedPkr}', '',
    ],
  ],
);

/// The board's page from one month's profit rows: who sold most, and
/// which invoices are still owed.
({
  List<({String name, int deals, int invoicedPkr, int profitPkr})> people,
  List<({String invoice, String customer, String by, int duePkr})> unpaid,
  int unpaidPkr,
}) boardSummary(List<QuotationProfitRow> rows) {
  final by = <String, ({String name, int deals, int invoicedPkr, int profitPkr})>{};
  for (final r in rows) {
    final name = r.preparedBy.isEmpty ? 'Not recorded' : r.preparedBy;
    final p = by[name] ?? (name: name, deals: 0, invoicedPkr: 0, profitPkr: 0);
    by[name] = (
      name: name,
      deals: p.deals + 1,
      invoicedPkr: p.invoicedPkr + r.profit.invoicedPkr,
      profitPkr: p.profitPkr + r.profit.profitPkr,
    );
  }
  final people = by.values.toList()
    ..sort((a, b) => b.profitPkr.compareTo(a.profitPkr));
  final unpaid = [
    for (final r in rows)
      if (r.invoiceNumber.isNotEmpty &&
          r.profit.invoicedPkr > r.profit.collectedPkr)
        (
          invoice: r.invoiceNumber,
          customer: r.customer,
          by: r.preparedBy,
          duePkr: r.profit.invoicedPkr - r.profit.collectedPkr,
        ),
  ]..sort((a, b) => b.duePkr.compareTo(a.duePkr));
  return (
    people: people,
    unpaid: unpaid,
    unpaidPkr: unpaid.fold<int>(0, (s, u) => s + u.duePkr),
  );
}

/// The periods on offer; null bounds mean "no limit".
({String from, String to}) profitPeriod(String id, DateTime now) {
  String d(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';
  return switch (id) {
    'month' => (
      from: d(DateTime(now.year, now.month, 1)),
      to: d(DateTime(now.year, now.month + 1, 0)),
    ),
    'last' => (
      from: d(DateTime(now.year, now.month - 1, 1)),
      to: d(DateTime(now.year, now.month, 0)),
    ),
    'year' => (from: '${now.year}-01-01', to: '${now.year}-12-31'),
    _ => (from: '', to: ''),
  };
}

Future<void> showQuotationProfit(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const QuotationProfitDialog(),
);

class QuotationProfitDialog extends ConsumerStatefulWidget {
  const QuotationProfitDialog({super.key});

  @override
  ConsumerState<QuotationProfitDialog> createState() => _ProfitState();
}

class _ProfitState extends ConsumerState<QuotationProfitDialog> {
  List<QuotationProfitRow>? _rows;
  QuotationProfit _total = const QuotationProfit();
  List<String> _people = const [];
  String? _error;
  bool _busy = false;
  String _show = '';
  String _period = 'all';
  String _from = '';
  String _to = '';
  String _by = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(quotationLinkApiProvider)
          .profit(from: _from, to: _to, by: _by);
      _rows = r.rows;
      _total = r.total;
      _people = r.people;
      _error = null;
    } on QuotationLinkFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The figures could not be loaded. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pick(String id) async {
    if (id == 'custom') {
      final now = DateTime.now();
      final r = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(now.year + 2),
      );
      if (r == null) return;
      String d(DateTime t) => t.toIso8601String().substring(0, 10);
      _from = d(r.start);
      _to = d(r.end);
    } else {
      final p = profitPeriod(id, DateTime.now());
      _from = p.from;
      _to = p.to;
    }
    _period = id;
    await _load();
  }

  String get _scope => [
    if (_from.isEmpty && _to.isEmpty) 'All dates' else '$_from to $_to',
    _by.isEmpty ? 'everyone' : _by,
  ].join(', ');

  Future<void> _export({required bool pdf}) async {
    final all = _rows ?? const <QuotationProfitRow>[];
    final t = profitExportTable(all, _total);
    if (pdf) {
      await runPdfGuarded(
        () => exportPdf(
          'Quotation profit',
          t.headers,
          t.rows,
          note:
              '$_scope. Invoiced ${moneyPkr(_total.invoicedPkr)}, vendor '
              'cost posted ${moneyPkr(_total.postedCostPkr)}, profit '
              '${moneyPkr(_total.profitPkr)} (${_total.marginLabel}).',
        ),
      );
    } else {
      await exportSheet(
        'mavensfly-quotation-profit.xlsx',
        t.headers,
        t.rows,
        sheetName: 'Quotation profit',
        title: 'Quotation profit: $_scope',
      );
    }
  }

  /// One page for the board: the month on screen when it is last
  /// month, this month otherwise, for every salesperson.
  /// Invoices made before the quotation link was stored: find them,
  /// say how many, and link them only after a yes.
  Future<void> _linkOlder() async {
    const api = HttpQuotationLinkApi();
    try {
      final look = await api.linkOlderInvoices();
      if (!mounted) return;
      if (look.found == 0) {
        showRootSnack(look.skipped == 0
            ? 'Every invoice made from a quotation is already linked.'
            : 'Nothing to link. ${look.skipped} older invoice(s) were left '
                'alone: their quotation is missing or already has an invoice.');
        return;
      }
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Link older invoices'),
          content: Text(
              '${look.found} older invoice(s) say in their note which '
              'quotation they were made from, but are not linked to it. '
              'Linking them makes profit and progress count them. '
              'Nothing else on the invoice changes.'
              '${look.skipped > 0 ? '\n\n${look.skipped} will be left alone: their quotation is missing or already has an invoice.' : ''}'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel')),
            FilledButton(
                key: const ValueKey('profit-link-older-yes'),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Link them')),
          ],
        ),
      );
      if (yes != true) return;
      final done = await api.linkOlderInvoices(apply: true);
      showRootSnack('${done.linked} invoice(s) linked to their quotations.');
      if (mounted) await _load();
    } on QuotationLinkFailure catch (e) {
      showRootSnack(e.message, error: true);
    } catch (_) {
      showRootSnack('That did not work. Try again.', error: true);
    }
  }

  Future<void> _board() async {
    final now = DateTime.now();
    final last = _period == 'last';
    final p = profitPeriod(last ? 'last' : 'month', now);
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June', 'July', //
      'August', 'September', 'October', 'November', 'December',
    ];
    final m = DateTime(now.year, now.month - (last ? 1 : 0));
    final api = ref.read(quotationLinkApiProvider);
    await runPdfGuarded(() async {
      final r = await api.profit(from: p.from, to: p.to);
      final s = boardSummary(r.rows);
      final t = r.total;
      await exportBoardSummaryPdf(
        month: '${months[m.month - 1]} ${m.year}',
        figures: [
          ('Invoiced', moneyPkr(t.invoicedPkr)),
          ('Vendor cost posted', moneyPkr(t.postedCostPkr)),
          ('Profit', moneyPkr(t.profitPkr)),
          ('Margin', t.marginLabel),
          ('Confirmed quotations', '${r.rows.length}'),
          ('Collected', moneyPkr(t.collectedPkr)),
          ('Unpaid', moneyPkr(s.unpaidPkr)),
          ('Cost not posted yet', moneyPkr(t.waitingCostPkr)),
        ],
        people: [
          for (final x in s.people.take(5))
            [x.name, '${x.deals}', moneyPkr(x.invoicedPkr), moneyPkr(x.profitPkr)],
        ],
        unpaid: [
          for (final u in s.unpaid.take(10))
            [u.invoice, u.customer, u.by, moneyPkr(u.duePkr)],
        ],
        unpaidMore: s.unpaid.length > 10
            ? '${s.unpaid.length - 10} more unpaid, '
                  '${moneyPkr(s.unpaid.skip(10).fold<int>(0, (a, u) => a + u.duePkr))} in all.'
            : '',
      );
    });
  }

  Widget _num(String v, {Color? colour, bool bold = false}) => Text(
    v,
    softWrap: false,
    textAlign: TextAlign.right,
    style: AppType.bodySmall(color: colour ?? cc.textPrimary).copyWith(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  Widget _who(QuotationProfitRow r) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${r.number}  ·  ${r.customer}',
        maxLines: isPhoneWidth(context) ? null : 1,
        overflow: isPhoneWidth(context) ? null : TextOverflow.ellipsis,
        style: AppType.body(
          color: cc.textPrimary,
        ).copyWith(fontWeight: FontWeight.w700),
      ),
      Text(
        [
          r.date,
          'By ${r.preparedBy}',
          if (r.invoiceNumber.isNotEmpty) 'Invoice ${r.invoiceNumber}',
        ].join('  ·  '),
        style: AppType.bodySmall(color: cc.textSecondary),
      ),
    ],
  );

  Widget _columns(List<Widget> cells) => Row(
    children: [
      Expanded(flex: 6, child: cells[0]),
      Expanded(flex: 3, child: cells[1]),
      Expanded(flex: 3, child: cells[2]),
      Expanded(flex: 3, child: cells[3]),
      const SizedBox(width: AppSpace.md),
      SizedBox(width: 118, child: cells[4]),
      SizedBox(width: 132, child: cells[5]),
      const SizedBox(width: 24),
    ],
  );

  Widget _row(QuotationProfitRow r) {
    final p = r.profit;
    final tone = p.profitPkr < 0 ? cc.error : cc.success;
    final pill = StatusPill(p.state, quotationBadgeColor(p.state));
    final phone = isPhoneWidth(context);
    return InkWell(
      key: ValueKey('quotation-profit-${r.number}'),
      onTap: () async {
        await showQuotationDetail(context, r.number);
        if (mounted) await _load();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpace.sm,
          horizontal: AppSpace.smd,
        ),
        child: phone
            ? Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _who(r),
                        const SizedBox(height: AppSpace.xs),
                        Wrap(
                          spacing: AppSpace.md,
                          runSpacing: AppSpace.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Invoiced ${moneyPkr(p.invoicedPkr)}',
                              style: AppType.bodySmall(color: cc.textSecondary),
                            ),
                            Text(
                              'Cost ${moneyPkr(p.postedCostPkr)}',
                              style: AppType.bodySmall(color: cc.textSecondary),
                            ),
                            Text(
                              'Profit ${moneyPkr(p.profitPkr)}  '
                              '(${p.marginLabel})',
                              style: AppType.bodySmall(
                                color: tone,
                              ).copyWith(fontWeight: FontWeight.w700),
                            ),
                            pill,
                          ],
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: cc.textTertiary),
                ],
              )
            : Stack(
                alignment: Alignment.centerRight,
                children: [
                  _columns([
                    _who(r),
                    _num(moneyPkr(p.invoicedPkr)),
                    _num(moneyPkr(p.postedCostPkr)),
                    _num(moneyPkr(p.profitPkr), colour: tone, bold: true),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: SizedBox(
                            width: 44,
                            height: 6,
                            child: LinearProgressIndicator(
                              value: ((p.marginPct ?? 0) / 100).clamp(0.0, 1.0),
                              backgroundColor: cc.mist,
                              color: tone,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        SizedBox(width: 50, child: _num(p.marginLabel)),
                      ],
                    ),
                    Align(alignment: Alignment.centerRight, child: pill),
                  ]),
                  Icon(Icons.chevron_right, size: 18, color: cc.textTertiary),
                ],
              ),
      ),
    );
  }

  Widget _filters() => Wrap(
    spacing: AppSpace.sm,
    runSpacing: AppSpace.sm,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final f in const [
        ('all', 'All time'),
        ('month', 'This month'),
        ('last', 'Last month'),
        ('year', 'This year'),
        ('custom', 'Date range'),
      ])
        ChoiceChip(
          key: ValueKey('profit-period-${f.$1}'),
          label: Text(
            f.$1 == 'custom' && _period == 'custom' ? '$_from to $_to' : f.$2,
          ),
          selected: _period == f.$1,
          onSelected: (_) => _pick(f.$1),
        ),
      SizedBox(
        width: 220,
        child: DropdownButtonFormField<String>(
          key: const ValueKey('profit-salesperson'),
          initialValue: _people.contains(_by) ? _by : '',
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Salesperson',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('Everyone')),
            for (final p in _people) DropdownMenuItem(value: p, child: Text(p)),
          ],
          onChanged: (v) {
            _by = v ?? '';
            _load();
          },
        ),
      ),
    ],
  );

  List<Widget> _body(
    List<QuotationProfitRow> all,
    List<QuotationProfitRow> rows,
    bool phone,
    double tile,
  ) => [
    const SizedBox(height: AppSpace.sm),
    _filters(),
    const SizedBox(height: AppSpace.smd),
    Wrap(
      key: const ValueKey('quotation-profit-total'),
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [
        QuotationStat(
          'Invoiced',
          moneyPkr(_total.invoicedPkr),
          width: tile,
          big: true,
        ),
        QuotationStat(
          'Vendor cost posted',
          moneyPkr(_total.postedCostPkr),
          width: tile,
          big: true,
        ),
        QuotationStat(
          'Profit',
          moneyPkr(_total.profitPkr),
          colour: _total.profitPkr < 0 ? cc.error : cc.success,
          width: tile,
          big: true,
        ),
        QuotationStat('Margin', _total.marginLabel, width: tile, big: true),
        QuotationStat(
          'Cost not posted yet',
          moneyPkr(_total.waitingCostPkr),
          colour: _total.waitingCostPkr > 0 ? cc.warning : null,
          width: tile,
          big: true,
        ),
      ],
    ),
    if (phone)
      Padding(
        padding: const EdgeInsets.only(top: AppSpace.sm),
        child: OutlinedButton.icon(
          key: const ValueKey('profit-board-summary'),
          onPressed: _busy ? null : _board,
          icon: const Icon(Icons.summarize_outlined, size: 16),
          label: const Text('Board summary'),
        ),
      ),
    if (phone && all.isNotEmpty)
      Padding(
        padding: const EdgeInsets.only(top: AppSpace.sm),
        child: Wrap(
          spacing: AppSpace.sm,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('profit-export-excel'),
              onPressed: () => _export(pdf: false),
              icon: const Icon(Icons.grid_on_outlined, size: 16),
              label: const Text('Excel'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('profit-export-pdf'),
              onPressed: () => _export(pdf: true),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
              label: const Text('PDF'),
            ),
          ],
        ),
      ),
    const SizedBox(height: AppSpace.smd),
    Wrap(
      spacing: AppSpace.xs,
      runSpacing: AppSpace.xs,
      children: [
        for (final f in const [
          ('', 'All'),
          ('Profit', 'Profit'),
          ('Loss', 'Loss'),
          ('Costs waiting', 'Costs waiting'),
          ('No cost posted', 'No cost posted'),
          ('Not invoiced', 'Not invoiced'),
        ])
          ChoiceChip(
            label: Text(f.$2),
            selected: _show == f.$1,
            onSelected: (_) => setState(() => _show = f.$1),
          ),
      ],
    ),
    const SizedBox(height: AppSpace.sm),
    if (rows.isEmpty)
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: cc.paper,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: cc.line),
        ),
        child: Text(
          all.isEmpty
              ? (_from.isEmpty && _to.isEmpty && _by.isEmpty
                    ? 'No quotation is confirmed yet.'
                    : 'No confirmed quotation in this period.')
              : 'No quotation matches this filter.',
          style: AppType.body(color: cc.textSecondary),
        ),
      )
    else if (phone)
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: cc.line),
        ),
        child: Column(
          children: [
            for (final (i, r) in rows.indexed) ...[
              if (i > 0) Divider(height: 1, color: cc.line),
              _row(r),
            ],
          ],
        ),
      )
    else
      Expanded(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line),
          ),
          child: Column(
            children: [
              if (!phone)
                Container(
                  color: cc.paper,
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpace.sm,
                    horizontal: AppSpace.smd,
                  ),
                  child: _columns([
                    for (final (i, h) in const [
                      'Quotation', 'Invoiced', 'Vendor cost', //
                      'Profit', 'Margin', 'State',
                    ].indexed)
                      Text(
                        h.toUpperCase(),
                        textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                        style: AppType.eyebrow(color: cc.textSecondary),
                      ),
                  ]),
                ),
              Expanded(
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: cc.line),
                  itemBuilder: (_, i) => _row(rows[i]),
                ),
              ),
            ],
          ),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final all = _rows ?? const <QuotationProfitRow>[];
    final rows = [
      for (final r in all)
        if (_show.isEmpty || r.profit.state == _show) r,
    ];
    final phone = isPhoneWidth(context);
    final tile = phone ? 156.0 : 172.0;
    return quotationDialogShell(
      context,
      maxHeight: 860,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          QuotationDialogHeader(
            icon: Icons.trending_up,
            title: 'Quotation profit',
            subtitle:
                'Confirmed quotations: what was invoiced against the vendor '
                'bills Accounts has posted.',
            trailing: [
              if (!phone) ...[
                OutlinedButton.icon(
                  key: const ValueKey('profit-board-summary'),
                  onPressed: _busy ? null : _board,
                  icon: const Icon(Icons.summarize_outlined, size: 16),
                  label: const Text('Board summary'),
                ),
                const SizedBox(width: AppSpace.sm),
              ],
              if (!phone && all.isNotEmpty) ...[
                OutlinedButton.icon(
                  key: const ValueKey('profit-export-excel'),
                  onPressed: () => _export(pdf: false),
                  icon: const Icon(Icons.grid_on_outlined, size: 16),
                  label: const Text('Excel'),
                ),
                const SizedBox(width: AppSpace.sm),
                OutlinedButton.icon(
                  key: const ValueKey('profit-export-pdf'),
                  onPressed: () => _export(pdf: true),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                  label: const Text('PDF'),
                ),
              ],
              IconButton(
                key: const ValueKey('profit-link-older'),
                tooltip: 'Link older invoices to their quotations',
                onPressed: _busy ? null : _linkOlder,
                icon: const Icon(Icons.link_outlined),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _busy ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(_error!, style: AppType.body(color: cc.error)),
            )
          else if (_rows != null && phone)
            Expanded(child: ListView(children: _body(all, rows, phone, tile)))
          else if (_rows != null)
            ..._body(all, rows, phone, tile)
          else
            const Expanded(child: SizedBox.shrink()),
        ],
      ),
    );
  }
}
