/// The selling desk's own month on the dashboard: quotations made,
/// sent and confirmed, the conversion, and what was invoiced and
/// collected. The CEO and a manager see the whole team's figures.
///
/// Under it, the way into Sales performance: "My sales performance" for
/// every sale agent (owner, 19 Dec 2026: the report belongs in the sale
/// agent's own console), and "Sales performance" for the CEO, a system
/// admin and the head of Sales.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/format.dart';
import '../../../data/models/cms_models.dart';
import '../../../data/quotation_link.dart';
import '../../../data/sale_agent.dart';
import '../admin_providers.dart';
import '../quotation/quotation_conversion.dart';
import '../sales_performance.dart';

/// The buttons into Sales performance that [me] may press: their own
/// figures for a sale agent, the whole team's for the CEO, a system
/// admin and the head of Sales. Nothing for anyone else.
class SalesPerformanceLinks extends ConsumerWidget {
  const SalesPerformanceLinks({super.key, this.me});

  /// The login; read from the console when not given.
  final StaffMember? me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final who = me ?? ref.watch(staffSelfProvider).value;
    final own = canSeeOwnSalesPerformance(who);
    final team = canSeeTeamSalesPerformance(who);
    if (!own && !team) return const SizedBox.shrink();
    return Wrap(
      key: const ValueKey('sales-performance-links'),
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [
        if (own)
          OutlinedButton.icon(
            key: const ValueKey('dashboard-my-sales-performance'),
            onPressed: () => showSalesPerformance(context, onlyMe: true),
            icon: const Icon(Icons.leaderboard_outlined, size: 16),
            label: const Text('My sales performance'),
          ),
        if (team)
          OutlinedButton.icon(
            key: const ValueKey('dashboard-sales-performance'),
            onPressed: () => showSalesPerformance(context),
            icon: const Icon(Icons.groups_outlined, size: 16),
            label: const Text('Sales performance'),
          ),
      ],
    );
  }
}

class SalesMonth extends ConsumerStatefulWidget {
  const SalesMonth({super.key, required this.now});
  final DateTime now;

  @override
  ConsumerState<SalesMonth> createState() => _State();
}

class _State extends ConsumerState<SalesMonth> {
  List<QuotationPerfRow>? _rows;
  bool _everyone = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _d(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    final n = widget.now;
    try {
      final r = await ref
          .read(quotationLinkApiProvider)
          .performance(from: _d(DateTime(n.year, n.month)));
      if (!mounted) return;
      setState(() {
        _rows = r.rows;
        _everyone = r.everyone;
      });
    } catch (_) {
      // The dashboard stays as it was: this strip is extra.
    }
  }

  Widget _fact(String label, String value) => Container(
        constraints: const BoxConstraints(minWidth: 132),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.smd, vertical: AppSpace.sm),
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: cc.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
            const SizedBox(height: 2),
            Text(value,
                style: AppType.body(color: cc.textPrimary)
                    .copyWith(fontSize: 18, fontWeight: FontWeight.w700)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    // The quotation figures are extra and may not load; the way into
    // the sale agent's own Sales performance is always there.
    if (rows == null) return const SalesPerformanceLinks();
    num sum(num Function(QuotationPerfRow) f) =>
        rows.fold<num>(0, (s, r) => s + f(r));
    final made = sum((r) => r.quotations);
    final confirmed = sum((r) => r.confirmed);
    final pct = made == 0 ? 0 : (confirmed * 100 / made).round();
    return Column(
      key: const ValueKey('sales-month'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: Text(
                _everyone
                    ? 'QUOTATIONS THIS MONTH  ·  WHOLE TEAM'
                    : 'MY QUOTATIONS THIS MONTH',
                style: AppType.eyebrow(color: cc.textTertiary)),
          ),
          TextButton(
            key: const ValueKey('sales-month-open'),
            onPressed: () => showQuotationConversion(context),
            child: Text(_everyone ? 'By salesperson' : 'Details'),
          ),
        ]),
        const SizedBox(height: AppSpace.xs),
        Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
          _fact('Quotations made', '$made'),
          _fact('Sent', '${sum((r) => r.sent)}'),
          _fact('Confirmed', '$confirmed'),
          _fact('Conversion', '$pct%'),
          _fact('Invoiced', moneyPkr(sum((r) => r.invoicedPkr))),
          _fact('Collected', moneyPkr(sum((r) => r.collectedPkr))),
        ]),
        const SizedBox(height: AppSpace.sm),
        const SalesPerformanceLinks(),
      ],
    );
  }
}
