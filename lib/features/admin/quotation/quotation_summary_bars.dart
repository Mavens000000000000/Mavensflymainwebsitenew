/// The Summary of a quotation on the console's screens: every figure in a
/// bar of its own, in the company's blue, white and bold, its name at the
/// left and the amount at the right, all of one size; the rate once under
/// them. The same figures in the same words as the customer's paper
/// (document/quotation_summary.dart decides which there are).
///
/// The editor, the record of a quotation and the card of the list show it.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import 'document/document_wiring.dart';
import 'document/quotation_summary.dart';
import 'quotation_adapter.dart';

/// The Summary of [d]. [netPkr] is the total as the server stored it; left
/// out, it is worked out from the lines.
QuotationSummary summaryOfDraft(QuotationDraft d, {num? netPkr}) =>
    QuotationSummary.ofLines(
      header: d.header,
      hotels: d.hotels,
      visas: d.visas,
      transport: d.transport,
      services: d.services,
      netPkr:
          (netPkr ??
                  liveQuotationPricing(
                    hotels: d.hotels,
                    visas: d.visas,
                    transport: d.transport,
                    services: d.services,
                    roe: d.roe,
                    discountType: d.discountType,
                    discountValue: d.discountValue,
                  ).netTotalPkr)
              .toDouble(),
      roe: d.roe,
      theme: d.theme,
    );

class QuotationSummaryBars extends StatelessWidget {
  const QuotationSummaryBars(
    this.summary, {
    this.columns = 1,
    this.totalOnly = false,
    this.toggle,
    super.key,
  });

  final QuotationSummary summary;

  /// 1: one bar under the other. 2: two by two, where there is the width.
  final int columns;

  /// Only the total: the foot of a small phone while the form needs room.
  final bool totalOnly;

  /// Shows the other figures, or hides them again; null when there is
  /// nothing to choose.
  final VoidCallback? toggle;

  static final _style = AppType.price(
    color: Colors.white,
  ).copyWith(fontSize: 15, height: 1.3, letterSpacing: -0.2);

  @override
  Widget build(BuildContext context) {
    final figures = [
      for (final f in summary.figures.keys)
        if (!totalOnly || f == SummaryFigure.total) f,
    ];
    final notes = totalOnly ? const <String>[] : _notes();
    final fold = toggle == null
        ? null
        : Icon(
            totalOnly ? Icons.expand_less : Icons.expand_more,
            size: 20,
            color: totalOnly ? Colors.white : cc.textSecondary,
          );
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < figures.length; i += columns) ...[
          if (i > 0) const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: i + c < figures.length
                      ? _bar(figures[i + c], totalOnly ? fold : null)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
        if (notes.isNotEmpty || (fold != null && !totalOnly))
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final n in notes)
                        Text(
                          n,
                          style: AppType.bodySmall(
                            color: cc.textSecondary,
                          ).copyWith(fontWeight: FontWeight.w600, height: 1.35),
                        ),
                    ],
                  ),
                ),
                if (fold != null && !totalOnly) fold,
              ],
            ),
          ),
      ],
    );
    if (toggle == null) return body;
    return Semantics(
      button: true,
      label: totalOnly ? 'Show every figure' : 'Show only the total',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: toggle,
        child: body,
      ),
    );
  }

  /// One figure: its name, and its amount that is never cut or wrapped.
  Widget _bar(SummaryFigure f, Widget? mark) => Container(
    key: ValueKey('summary-${f.name}'),
    constraints: const BoxConstraints(minHeight: 34),
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpace.smd,
      vertical: AppSpace.xs2,
    ),
    decoration: BoxDecoration(
      // The logo's navy, flat, as on the paper and on the page behind Copy
      // link. By night that navy would sink into the dark surface (1.1:1),
      // so there the logo's lighter blue takes its place; white on it
      // measures 9.9:1.
      color: cc.dark ? AppColors.ink500 : AppColors.ink800,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      border: Border.all(color: AppColors.lineOnDark),
    ),
    child: LayoutBuilder(
      builder: (_, room) => Row(
        children: [
          if (mark != null) ...[mark, const SizedBox(width: AppSpace.xs2)],
          Expanded(
            // "(5 travellers)" and "in SAR" are not torn apart where the
            // line ends.
            child: Text(
              summary
                  .label(f)
                  .replaceFirstMapped(
                    RegExp(r'\((\d+) '),
                    (m) => '(${m[1]}\u00a0',
                  )
                  .replaceFirst(RegExp(r' in SAR$'), ' in\u00a0SAR'),
              style: _style,
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room.maxWidth * .72),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(summary.amount(f), softWrap: false, style: _style),
            ),
          ),
        ],
      ),
    ),
  );

  /// What stands under the bars: the rate, and why a figure is not there.
  List<String> _notes() {
    final s = summary;
    final total = s.figures[SummaryFigure.total]!;
    final rate = sarRateText(s.roe);
    return [
      if (s.rate != null)
        'Exchange rate: $rate'
      else if (s.roe > 0)
        // The desk may still want to know what it is in riyals. A price in
        // rupees never becomes a SAR amount (QA-02), so: in words.
        total > 0
            ? 'Priced in rupees only: SAR '
                  '${QuotationSummary.whole(total / s.roe)} at $rate.'
            : 'Exchange rate: $rate',
      if (s.byAge && total > 0) 'Priced by age: no single price per person.',
    ];
  }
}

/// The Summary of a SAVED quotation: its total at once, the rest as soon as
/// its lines are read. A record without its lines, or one this login may
/// not read, keeps the total alone.
class SavedQuotationSummary extends StatefulWidget {
  const SavedQuotationSummary({
    required this.adapter,
    required this.number,
    required this.netTotalPkr,
    this.columns = 1,
    super.key,
  });

  final QuotationAdapter adapter;
  final String number;

  /// The total the server stored: what the bars are worked out from.
  final num netTotalPkr;
  final int columns;

  @override
  State<SavedQuotationSummary> createState() => _SavedQuotationSummaryState();
}

class _SavedQuotationSummaryState extends State<SavedQuotationSummary>
    with AutomaticKeepAliveClientMixin {
  QuotationDraft? _draft;

  /// Read once, not again each time the list is scrolled past it.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final saved = await widget.adapter.getQuotation(widget.number);
      if (mounted) setState(() => _draft = saved?.draft);
    } catch (_) {
      // The total stands; nothing is claimed about the rest.
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final d = _draft;
    return QuotationSummaryBars(
      d == null
          ? QuotationSummary.of(
              netPkr: widget.netTotalPkr.toDouble(),
              roe: 0,
              sharedBy: 0,
            )
          : summaryOfDraft(d, netPkr: widget.netTotalPkr),
      columns: widget.columns,
    );
  }
}
