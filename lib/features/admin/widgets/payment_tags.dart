import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/payment_rows.dart';

export '../../../data/payment_rows.dart' show paymentTagText;

/// The invoices one payment went on, each as a small tag with its number and
/// how much of the payment it took: `MF-INV-… · 15,250`, and `On account ·
/// 73,870` for what is left on the account (owner, 23 Dec 2026). A press
/// opens the invoice.
class PaymentTags extends StatelessWidget {
  const PaymentTags(
    this.tags, {
    super.key,
    this.onOpen,
    this.onMore,
    this.most = 0,
  });

  final List<PaymentTag> tags;

  /// Opens the invoice of a tag; without it the tags only say.
  final void Function(String invoiceNumber)? onOpen;

  /// Shows the invoices behind `+ 4 more`. Without it a press on it is one on
  /// the line, which opens the payment: only a line that does something else
  /// needs it.
  final VoidCallback? onMore;

  /// How many are drawn before `+ 4 more`, where a row must stay low; 0 for
  /// all of them. One more than that is drawn too: `+ 1 more` takes the room of
  /// the tag it hides.
  final int most;

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) return const SizedBox.shrink();
    final shown = most > 0 && tags.length > most + 1
        ? tags.take(most).toList()
        : tags;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final t in shown) _tag(t),
        if (shown.length < tags.length)
          Tooltip(
            message: [
              for (final t in tags.skip(shown.length)) paymentTagText(t),
            ].join('\n'),
            child: _pressed(
              'payment-tags-more',
              onMore,
              _box(
                Text(
                  '+ ${tags.length - shown.length} more',
                  style: AppType.bodySmall(
                    color: cc.textSecondary,
                  ).copyWith(fontSize: 12),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _tag(PaymentTag t) {
    final open = t.number.isEmpty ? null : onOpen;
    final box = _box(
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            t.number.isEmpty
                ? Icons.account_balance_wallet_outlined
                : Icons.receipt_long_outlined,
            size: 12,
            color: cc.textSecondary,
          ),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              paymentTagText(t),
              // Where it is narrow the amount goes under the number: neither
              // is ever cut off.
              style: AppType.bodySmall(color: cc.textPrimary).copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
    if (open == null) return box;
    return Tooltip(
      message: 'Open ${t.number}',
      child: _pressed('payment-tag-${t.number}', () => open(t.number), box),
    );
  }

  Widget _pressed(String id, VoidCallback? onTap, Widget box) => onTap == null
      ? box
      : InkWell(
          key: ValueKey(id),
          borderRadius: BorderRadius.circular(AppRadius.xs),
          onTap: onTap,
          child: box,
        );

  Widget _box(Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: cc.mist.withValues(alpha: .6),
      borderRadius: BorderRadius.circular(AppRadius.xs),
      border: Border.all(color: cc.line),
    ),
    child: child,
  );
}
