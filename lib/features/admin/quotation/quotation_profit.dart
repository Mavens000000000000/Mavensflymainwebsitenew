/// What each confirmed quotation earned: invoiced against the vendor
/// bills Accounts posted. The server sends this to the CEO and to
/// Accounts with costing, and refuses everyone else.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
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
  String? _error;
  String _show = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ref.read(quotationLinkApiProvider).profit();
      _rows = r.rows;
      _total = r.total;
      _error = null;
    } on QuotationLinkFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The figures could not be loaded. Try again.';
    }
    if (mounted) setState(() {});
  }

  Widget _figure(String label, String value, {Color? colour}) => SizedBox(
    width: isPhoneWidth(context) ? 150 : 170,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
        Text(
          value,
          style: AppType.body(
            color: colour ?? cc.textPrimary,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  Widget _row(QuotationProfitRow r) {
    final p = r.profit;
    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${r.number}  ·  ${r.customer}',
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
    final figures = Wrap(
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
          'Profit ${moneyPkr(p.profitPkr)}  (${p.marginLabel})',
          style: AppType.bodySmall(
            color: p.profitPkr < 0 ? cc.error : cc.success,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        StatusPill(p.state, quotationBadgeColor(p.state)),
      ],
    );
    return InkWell(
      key: ValueKey('quotation-profit-${r.number}'),
      onTap: () async {
        await showQuotationDetail(context, r.number);
        if (mounted) await _load();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        child: Row(
          children: [
            Expanded(
              child: isPhoneWidth(context)
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        who,
                        const SizedBox(height: AppSpace.xs),
                        figures,
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(flex: 3, child: who),
                        Expanded(flex: 5, child: figures),
                      ],
                    ),
            ),
            Icon(Icons.chevron_right, color: cc.textTertiary),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _rows ?? const <QuotationProfitRow>[];
    final rows = [
      for (final r in all)
        if (_show.isEmpty || r.profit.state == _show) r,
    ];
    return quotationDialogShell(
      context,
      maxHeight: 820,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Quotation profit', style: AppType.h2Page()),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _load,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            'Confirmed quotations: what was invoiced against the vendor '
            'bills Accounts has posted.',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
          const SizedBox(height: AppSpace.sm),
          if (_rows != null && all.isNotEmpty) ...[
            Wrap(
              key: const ValueKey('quotation-profit-total'),
              spacing: AppSpace.md,
              runSpacing: AppSpace.sm,
              children: [
                _figure('Invoiced', moneyPkr(_total.invoicedPkr)),
                _figure('Vendor cost posted', moneyPkr(_total.postedCostPkr)),
                _figure(
                  'Profit',
                  moneyPkr(_total.profitPkr),
                  colour: _total.profitPkr < 0 ? cc.error : cc.success,
                ),
                _figure('Margin', _total.marginLabel),
                _figure(
                  'Cost not posted yet',
                  moneyPkr(_total.waitingCostPkr),
                  colour: _total.waitingCostPkr > 0 ? cc.warning : null,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.xs,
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
          ],
          if (_error != null)
            Text(_error!, style: AppType.body(color: cc.error))
          else if (_rows == null)
            const LinearProgressIndicator(minHeight: 2)
          else if (rows.isEmpty)
            Text(
              all.isEmpty
                  ? 'No quotation is confirmed yet.'
                  : 'No quotation matches this filter.',
              style: AppType.body(color: cc.textSecondary),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: cc.line),
                itemBuilder: (_, i) => _row(rows[i]),
              ),
            ),
        ],
      ),
    );
  }
}
