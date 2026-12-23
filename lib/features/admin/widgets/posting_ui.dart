/// Shared anatomy of the Accounts posting screens: guided steps, figure
/// tiles, work panels and the dense ledger table.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

const kTabular = [FontFeature.tabularFigures()];

TextStyle moneyStyle(
        {Color? color, double size = 13.5, FontWeight weight = FontWeight.w600}) =>
    AppType.body(color: color ?? cc.textPrimary).copyWith(
        fontSize: size, fontWeight: weight, height: 1.25, fontFeatures: kTabular);

class GuidedStep {
  const GuidedStep(this.title, this.caption);
  final String title, caption;
}

/// Numbered steps joined by a line; steps before [current] read as done.
class GuidedSteps extends StatelessWidget {
  const GuidedSteps({super.key, required this.steps, required this.current});
  final List<GuidedStep> steps;
  final int current;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final compact = box.maxWidth < 760;
        Widget dot(int i) {
          final done = i < current, active = i == current;
          return Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done
                  ? cc.success
                  : active
                      ? cc.ink800
                      : cc.surface,
              border: Border.all(
                  color: done
                      ? cc.success
                      : active
                          ? cc.ink800
                          : cc.line,
                  width: 1.5),
            ),
            child: done
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text('${i + 1}',
                    style: AppType.bodySmall(
                            color: active ? cc.onAccent : cc.textTertiary)
                        .copyWith(fontWeight: FontWeight.w700)),
          );
        }

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e1,
          ),
          child: Row(children: [
            for (final (i, s) in steps.indexed) ...[
              if (i > 0)
                Expanded(
                  child: Container(
                    height: 2,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: i <= current ? cc.ink800 : cc.line,
                  ),
                ),
              dot(i),
              if (!compact || i == current) ...[
                const SizedBox(width: 10),
                Flexible(
                  flex: 3,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall(
                                    color: i <= current
                                        ? cc.textPrimary
                                        : cc.textTertiary)
                                .copyWith(fontWeight: FontWeight.w700)),
                        Text(s.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall(color: cc.textTertiary)
                                .copyWith(fontSize: 11.5)),
                      ]),
                ),
              ],
            ],
          ]),
        );
      });
}

class KpiTile {
  const KpiTile(this.label, this.value, this.sub, this.icon, {this.color, this.id});
  final String label, value, sub;
  final IconData icon;
  final Color? color;
  final String? id;
}

/// Headline figures: four across on a desk, two on a tablet, one on a phone.
class KpiStrip extends StatelessWidget {
  const KpiStrip({super.key, required this.tiles});
  final List<KpiTile> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth >= 880
            ? tiles.length
            : box.maxWidth >= 560
                ? 2
                : 1;
        const gap = 12.0;
        final w = (box.maxWidth - (cols - 1) * gap) / cols;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final t in tiles)
            Container(
              key: t.id == null ? null : ValueKey(t.id),
              width: w,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: cc.line),
                boxShadow: AppShadows.e1,
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: (t.color ?? cc.ink800).withValues(alpha: .09),
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                  ),
                  child: Icon(t.icon, size: 18, color: t.color ?? cc.ink800),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.label.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.eyebrow(color: cc.textTertiary)
                                .copyWith(fontSize: 10.5)),
                        const SizedBox(height: 6),
                        // Drawn smaller where it is too long, never cut.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(t.value,
                              maxLines: 1,
                              style: moneyStyle(
                                  size: 22, weight: FontWeight.w700)),
                        ),
                        const SizedBox(height: 4),
                        Text(t.sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall(color: cc.textSecondary)
                                .copyWith(fontSize: 11.5)),
                      ]),
                ),
              ]),
            ),
        ]);
      });
}

/// A titled white panel: header, hairline, body.
class WorkPanel extends StatelessWidget {
  const WorkPanel(
      {super.key,
      required this.title,
      this.subtitle,
      this.trailing,
      required this.child,
      this.bodyPadding = const EdgeInsets.all(16)});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets bodyPadding;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.line),
          boxShadow: AppShadows.e1,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 8,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title,
                              style: AppType.h3().copyWith(fontSize: 15.5)),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(subtitle!,
                                style:
                                    AppType.bodySmall(color: cc.textSecondary)
                                        .copyWith(fontSize: 12)),
                          ],
                        ]),
                  ),
                  ?trailing,
                ]),
          ),
          Divider(height: 1, thickness: 1, color: cc.line),
          Padding(padding: bodyPadding, child: child),
        ]),
      );
}

/// One column of a ledger table: a fixed width, or a share of what is left.
class LedgerCol {
  const LedgerCol(this.label, {this.width, this.flex = 1, this.right = false});
  final String label;
  final double? width;
  final int flex;
  final bool right;

  Widget wrap(Widget child) {
    final aligned = Align(
        alignment: right ? Alignment.centerRight : Alignment.centerLeft,
        child: child);
    return width != null
        ? SizedBox(width: width, child: aligned)
        : Expanded(flex: flex, child: aligned);
  }
}

class LedgerHeader extends StatelessWidget {
  const LedgerHeader(this.cols, {super.key});
  final List<LedgerCol> cols;

  @override
  Widget build(BuildContext context) => Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
            color: cc.mist.withValues(alpha: .6),
            border: Border(bottom: BorderSide(color: cc.line))),
        child: Row(children: [
          for (final (i, c) in cols.indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            c.wrap(Text(c.label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.eyebrow(color: cc.textSecondary)
                    .copyWith(fontSize: 10.5, letterSpacing: .8))),
          ],
        ]),
      );
}

/// A table row: hairline under it, a soft fill under the cursor.
class LedgerRow extends StatefulWidget {
  const LedgerRow(
      {super.key,
      required this.cols,
      required this.cells,
      this.onTap,
      this.faded = false,
      this.minHeight = 46,
      this.focusNode,
      this.autofocus = false,
      this.below});
  final List<LedgerCol> cols;
  final List<Widget> cells;

  /// A line of its own under the cells, from the second column to the end of
  /// the row: what no column has the width for.
  final Widget? below;
  final VoidCallback? onTap;
  final bool faded;
  final double minHeight;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<LedgerRow> createState() => _LedgerRowState();
}

class _LedgerRowState extends State<LedgerRow> {
  bool _hover = false;

  Widget _cells() => Row(children: [
        for (final (i, c) in widget.cols.indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          c.wrap(widget.cells[i]),
        ],
      ]);

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Material(
          color: _hover ? cc.mist.withValues(alpha: .45) : Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            focusColor: cc.gold100,
            child: Opacity(
              opacity: widget.faded ? .55 : 1,
              child: Container(
                constraints: BoxConstraints(minHeight: widget.minHeight),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: cc.line))),
                child: widget.below == null
                    ? _cells()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _cells(),
                          Padding(
                            padding: EdgeInsets.only(
                                left: (widget.cols.first.width ?? 0) + 12,
                                top: 5,
                                bottom: 2),
                            child: widget.below,
                          ),
                        ]),
              ),
            ),
          ),
        ),
      );
}

/// A line of a list on a phone, where there are no columns: what stands in
/// [LedgerRow.below] on a laptop stands under it, and a press beside that is a
/// press on the line. (A press shows on the white of the list, which hides it
/// without a Material.)
class LineWithBelow extends StatelessWidget {
  const LineWithBelow(
      {super.key,
      required this.line,
      this.below,
      this.onTap,
      this.indent = 16});
  final Widget line;
  final Widget? below;
  final VoidCallback? onTap;

  /// Where the words of [line] begin.
  final double indent;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: below == null
            ? line
            : InkWell(
                onTap: onTap,
                excludeFromSemantics: true,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      line,
                      Padding(
                          padding: EdgeInsets.fromLTRB(indent, 0, 16, 10),
                          child: below),
                    ]),
              ),
      );
}

/// A small tinted label: a voucher type, a service.
class TypeTag extends StatelessWidget {
  const TypeTag(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(text.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.eyebrow(color: color)
                .copyWith(fontSize: 10, letterSpacing: .6)),
      );
}

/// How long something has waited: calm under two days, amber to five, red after.
class AgeChip extends StatelessWidget {
  const AgeChip(this.since, {super.key});
  final DateTime? since;

  @override
  Widget build(BuildContext context) {
    if (since == null) return const SizedBox.shrink();
    final age = DateTime.now().difference(since!);
    final days = age.inDays;
    final color = days >= 5
        ? cc.error
        : days >= 2
            ? cc.warning
            : cc.success;
    final text = days >= 1
        ? '$days ${days == 1 ? 'day' : 'days'}'
        : age.inHours >= 1
            ? '${age.inHours} h'
            : 'Today';
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(text,
          style: AppType.bodySmall(color: color)
              .copyWith(fontWeight: FontWeight.w600, fontSize: 12)),
    ]);
  }
}

/// The figures a table adds up to, pinned under it.
class TotalsBar extends StatelessWidget {
  const TotalsBar({super.key, required this.items, this.lead});
  final List<(String, String, Color?)> items;
  final String? lead;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: cc.surface,
          border: Border(top: BorderSide(color: cc.lineStrong, width: 1.2)),
        ),
        child: Wrap(
            spacing: 28,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (lead != null)
                Text(lead!,
                    style: AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontWeight: FontWeight.w600)),
              for (final (label, value, color) in items)
                Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label,
                          style: AppType.eyebrow(color: cc.textTertiary)
                              .copyWith(fontSize: 9.5, letterSpacing: 1)),
                      Text(value,
                          style: moneyStyle(
                              color: color, size: 14, weight: FontWeight.w700)),
                    ]),
            ]),
      );
}
