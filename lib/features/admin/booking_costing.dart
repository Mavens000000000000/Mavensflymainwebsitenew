/// What a booking cost us — the owner's panel, and nobody else's.
///
/// ── WHY THIS IS A PANEL AND NOT A SYSTEM ───────────────────────────────
///
/// The brief asked for a privileged costing section. It did NOT ask for a
/// second accounting system, and this project has already been bitten by
/// one: `autoPost` dedupes on `(refNo, voucher)`, so two references for a
/// single sale do not collide — they double the revenue.
///
/// So nothing here posts. This panel RECORDS what we paid; the invoice
/// remains the only thing that reaches the ledger, and the selling figure
/// still comes from it whenever one exists. Costing changes the margin
/// the owner reads. It cannot change the books.
///
/// ── WHERE THE NUMBERS LIVE ─────────────────────────────────────────────
///
///   per service leg   `BookingComponent.costPkr` — already stored,
///                     already mirrored to the sheet, previously typed by
///                     whoever could open the component editor.
///   everything else   `ConfirmedBooking.otherCosts`, a list of the
///                     finance module's own [CostLine]. A courier, a bank
///                     charge, the correction when a supplier's final
///                     invoice disagreed with the quote.
///
/// `bookingFiles` — the accounts-only file costing — is deliberately NOT
/// involved. It has its own collection, its own ledger import and its own
/// dedupe, and joining the two across collections for one number would be
/// a relationship to keep in step for ever.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';
import 'booking_providers.dart';
import 'booking_repo.dart';
import 'widgets/admin_ui.dart';

/// Cost, margin and the cost editor. Drawn only when the caller has
/// already checked [canSeeBookingCosts] — the check is not repeated here
/// so there is exactly one place it can be got wrong.
class BookingCostingPanel extends ConsumerWidget {
  const BookingCostingPanel(
      {super.key, required this.booking, required this.canManage});

  final ConfirmedBooking booking;

  /// `bookings.update`. Seeing the costs and being allowed to change them
  /// are different questions, and an owner reviewing on somebody else's
  /// login should see the figures without being able to edit them.
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = booking;
    final money = ref.watch(bookingMoneyProvider(b));
    // The selling figure the margin is measured against is the INVOICE
    // when there is one — the document the customer was actually sent,
    // and the number the ledger agrees with. The components' total is
    // the working estimate before that, and is labelled as one.
    final sell = money.hasInvoice ? money.invoicedPkr : b.sellPkr;
    final cost = b.costPkr;
    final profit = sell - cost;
    final pct = sell == 0 ? 0 : (profit / sell * 100).round();

    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('COSTING & PROFIT',
                    style: AppType.eyebrow(color: cc.gold600)),
                const SizedBox(width: 6),
                const InfoHint(
                    'Only staff with "View & manage costing" see this '
                    'panel at all. Nothing here posts to the ledger — the '
                    'invoice does that. These figures decide the margin '
                    'the owner reads, not the books.'),
                const Spacer(),
                if (canManage)
                  TextButton.icon(
                    icon: const Icon(Icons.add, size: 15),
                    label: const Text('Add a cost'),
                    onPressed: () => _addCost(context, ref, b),
                  ),
              ]),
              const SizedBox(height: AppSpace.sm),

              // ── What each leg cost ──────────────────────────────────
              if (b.components.isNotEmpty) ...[
                Text('PER SERVICE',
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 9)),
                for (final c in b.components)
                  _line(
                    bookingSpecFor(c.kind).label,
                    c.supplierName.isEmpty ? '—' : c.supplierName,
                    c.costPkr,
                  ),
                const SizedBox(height: AppSpace.sm),
              ],

              // ── Everything that belongs to no leg ───────────────────
              Row(children: [
                Text('OTHER COSTS',
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 9)),
                const SizedBox(width: 6),
                const InfoHint(
                    'A courier, a bank charge, an internal expense, or a '
                    'correction when a supplier\'s final invoice did not '
                    'match the quote.'),
              ]),
              if (b.otherCosts.isEmpty)
                Text('None recorded.',
                    style: AppType.bodySmall(color: cc.textTertiary))
              else
                for (var i = 0; i < b.otherCosts.length; i++)
                  _line(
                    b.otherCosts[i].description.isEmpty
                        ? 'Cost'
                        : b.otherCosts[i].description,
                    b.otherCosts[i].vendor.isEmpty
                        ? '—'
                        : b.otherCosts[i].vendor,
                    b.otherCosts[i].amountPkr,
                    onRemove: canManage
                        ? () => _removeCost(context, ref, b, i)
                        : null,
                  ),

              const Divider(height: AppSpace.lg),
              Wrap(spacing: AppSpace.lg, runSpacing: AppSpace.sm, children: [
                _fig('Selling', sell,
                    caption: money.hasInvoice
                        ? 'from invoice ${b.invoiceNumber}'
                        : 'estimate — no invoice yet'),
                _fig('Total cost', cost),
                _fig('Gross profit', profit,
                    caption: '$pct%',
                    colour: profit < 0 ? cc.error : cc.success),
              ]),
              if (profit < 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                      'This booking is being sold below what it cost. '
                      'That is either a mistake in the figures or a loss '
                      'somebody decided to take — worth knowing which.',
                      style: AppType.bodySmall(color: cc.error)),
                ),
            ]),
      ),
    );
  }

  Widget _line(String what, String who, int pkr, {VoidCallback? onRemove}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
            child: Text('$what · $who',
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
          Text('PKR $pkr', style: AppType.bodySmall()),
          if (onRemove != null)
            IconButton(
              icon: const Icon(Icons.close, size: 14),
              visualDensity: VisualDensity.compact,
              tooltip: 'Remove this cost',
              onPressed: onRemove,
            ),
        ]),
      );

  Widget _fig(String label, int pkr, {String? caption, Color? colour}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(),
            style: AppType.eyebrow(color: cc.textTertiary)
                .copyWith(fontSize: 9)),
        Text('PKR $pkr',
            style: AppType.h3(color: colour ?? cc.ink800)
                .copyWith(fontSize: 15)),
        if (caption != null)
          Text(caption,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 10)),
      ]);

  Future<void> _addCost(
      BuildContext context, WidgetRef ref, ConfirmedBooking b) async {
    final line = await showDialog<CostLine>(
      context: context,
      builder: (_) => const _CostLineDialog(),
    );
    if (line == null || !context.mounted) return;
    await _write(context, ref, b, [...b.otherCosts, line]);
  }

  /// Asks first (G09-P2): the X used to remove the line at once, with no
  /// way back but typing it again. The question names the line and its
  /// amount as the panel shows them; "Keep cost" has the focus, so Enter
  /// keeps the line. The write itself is unchanged.
  Future<void> _removeCost(BuildContext context, WidgetRef ref,
      ConfirmedBooking b, int index) async {
    final line = b.otherCosts[index];
    final what = line.description.isEmpty ? 'Cost' : line.description;
    final who = line.vendor.isEmpty ? '—' : line.vendor;
    final ok = await confirmDialog(context,
        title: line.description.isEmpty
            ? 'Remove this cost?'
            : 'Remove the cost "${line.description}"?',
        message: '$what · $who, PKR ${line.amountPkr}, comes off this '
            "booking's costs, and the total cost and the gross profit "
            'change by that amount. To put it back, add the cost again.',
        confirmLabel: 'Remove cost',
        cancelLabel: 'Keep cost',
        focusCancel: true);
    if (!ok || !context.mounted) return;
    final next = [...b.otherCosts]..removeAt(index);
    await _write(context, ref, b, next, success: 'Cost removed.');
  }

  /// [success] is said once the write lands (removal only: adding a cost
  /// stays as it was).
  Future<void> _write(BuildContext context, WidgetRef ref,
      ConfirmedBooking b, List<CostLine> lines,
      {String? success}) async {
    final hook = debugCostingSave;
    if (hook != null) {
      await runGuarded(context, () => hook(b.copyWith(otherCosts: lines)),
          success: success);
      return;
    }
    final me = ref.read(staffSelfProvider).value;
    final repo = BookingRepo(FirebaseFirestore.instance, me?.email ?? '');
    await runGuarded(
        context, () => repo.save(b.copyWith(otherCosts: lines)),
        success: success);
  }
}

/// The test seam for the costing panel (batch S2): when set, the panel's
/// writes go here instead of to the live database.
@visibleForTesting
Future<void> Function(ConfirmedBooking next)? debugCostingSave;

class _CostLineDialog extends StatefulWidget {
  const _CostLineDialog();
  @override
  State<_CostLineDialog> createState() => _CostLineDialogState();
}

class _CostLineDialogState extends State<_CostLineDialog> {
  final _what = TextEditingController();
  final _who = TextEditingController();
  final _amount = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    for (final c in [_what, _who, _amount]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add a cost'),
        content: SizedBox(
          width: dialogWidth(context, 400),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: _what,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'What was it for *',
                    hintText: 'Courier, bank charge, supplier correction',
                    isDense: true)),
            TextField(
                controller: _who,
                decoration: const InputDecoration(
                    labelText: 'Paid to', isDense: true)),
            TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Amount (PKR) *',
                    helperText: 'A negative amount records a refund or a '
                        'correction downwards.',
                    helperMaxLines: 2,
                    isDense: true)),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              Text(_error, style: AppType.bodySmall(color: cc.error)),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Add')),
        ],
      );

  void _save() {
    final amount = int.tryParse(_amount.text.trim());
    if (_what.text.trim().isEmpty || amount == null) {
      setState(() => _error =
          'A cost needs a description and a whole number of rupees. '
          'An unnamed figure in a margin is a figure nobody can check.');
      return;
    }
    Navigator.pop(
        context,
        CostLine(
          description: _what.text.trim(),
          vendor: _who.text.trim(),
          amountPkr: amount,
        ));
  }
}
