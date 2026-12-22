/// The question the invoice editor asks when an invoice goes to another
/// account and money was already received on it (invoice_money_move.dart):
/// the amount, both names, and two answers that say what will happen.
/// Nothing is written while it is open, and going back leaves everything
/// typed in the form.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/invoice_money_move.dart';
import '../../data/models/cms_models.dart';
import 'widgets/admin_ui.dart' show dayOf;
import 'widgets/posting_ui.dart' show moneyStyle;

/// The answer, or null when the clerk goes back to the invoice.
Future<InvoiceMoneyAnswer?> askInvoiceMoney(
        BuildContext context, InvoiceMoney money, InvoiceDoc doc) =>
    showDialog<InvoiceMoneyAnswer>(
        context: context,
        builder: (_) => InvoiceMoneyQuestion(money: money, doc: doc));

class InvoiceMoneyQuestion extends StatelessWidget {
  const InvoiceMoneyQuestion(
      {super.key, required this.money, required this.doc});
  final InvoiceMoney money;

  /// The invoice as it will be saved: what the new account owes is counted
  /// from it.
  final InvoiceDoc doc;

  @override
  Widget build(BuildContext context) {
    final words = AppType.bodySmall(color: cc.textSecondary);
    return Dialog(
      // 16 px from the edges: on a normal phone (390 x 664, text 1.0)
      // the whole question, its two receipts, both answers and Back
      // then stand in sight without scrolling.
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: money.title,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: cc.gold100,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                    child:
                        Icon(Icons.help_outline, size: 17, color: cc.gold600),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(money.title,
                        style: Theme.of(context).dialogTheme.titleTextStyle ??
                            AppType.h3()),
                  ),
                ]),
              ),
              // The question, the receipts, both answers with their
              // explanations and the way back are ONE scroll view. As a
              // fixed block under a scrolling question, the answers took
              // the whole of a phone with larger text and the question
              // got nothing, and with a long agency name "Back to the
              // invoice" could not be reached (release 23 review, minor 3).
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(money.lead, style: AppType.body()),
                      const SizedBox(height: AppSpace.sm),
                      _Received(money: money),
                      for (final n in money.notes) ...[
                        const SizedBox(height: AppSpace.sm),
                        Text(n, style: words),
                      ],
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const ValueKey('invoice-money-move'),
                        autofocus: money.mayMove,
                        style: FilledButton.styleFrom(
                            backgroundColor: cc.ink800,
                            foregroundColor: cc.onAccent),
                        onPressed: money.mayMove
                            ? () => Navigator.pop(
                                context, InvoiceMoneyAnswer.move)
                            : null,
                        child:
                            Text(money.moveLabel, textAlign: TextAlign.center),
                      ),
                      const SizedBox(height: AppSpace.xs2),
                      Text(money.moveWords(doc), style: words),
                      const SizedBox(height: AppSpace.sm),
                      OutlinedButton(
                        key: const ValueKey('invoice-money-leave'),
                        onPressed: money.cannotLeave.isEmpty
                            ? () => Navigator.pop(
                                context, InvoiceMoneyAnswer.leave)
                            : null,
                        child: Text(money.leaveLabel,
                            textAlign: TextAlign.center),
                      ),
                      const SizedBox(height: AppSpace.xs2),
                      Text(money.leaveWords(doc), style: words),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const ValueKey('invoice-money-back'),
                          style: TextButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              visualDensity: VisualDensity.compact),
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Back to the invoice'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What was received: one line for each receipt, the amounts on the right.
class _Received extends StatelessWidget {
  const _Received({required this.money});
  final InvoiceMoney money;

  @override
  Widget build(BuildContext context) {
    Widget line(String number, String about, num amountPkr) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(number,
                      style: AppType.bodySmall(color: cc.textPrimary)
                          .copyWith(fontWeight: FontWeight.w600)),
                  Text(about,
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Text(moneyPkr(amountPkr), style: moneyStyle()),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: cc.mist.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(money.heading,
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontSize: 12)),
        ),
        for (final r in money.receipts)
          line(
              r.advance ? 'Advance taken with the invoice' : r.number,
              [
                dayOf(r.date),
                if (r.method.isNotEmpty) r.method,
                if (r.waiting) 'waits for approval',
              ].join(' · '),
              r.amountPkr),
        for (final a in money.allocated)
          line(a.number, 'Put on it with Excess Amount', a.amountPkr),
      ]),
    );
  }
}
