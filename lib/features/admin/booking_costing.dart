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
///                     already stored in this system, previously typed by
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

import 'widgets/profit_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/invoice_costs.dart';
import '../../data/finance_providers.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import 'invoice_costs_dialog.dart';
import '../../data/models/finance_models.dart';
import '../../data/booking_costs.dart';
import 'booking_cost_link.dart';
import 'booking_cost_providers.dart';
import 'booking_providers.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/fx_convert.dart';
import 'widgets/vendor_field.dart' show vendorServiceOf;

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
    // and the number the ledger agrees with — less the tax on it, which
    // is the government's and never profit. The components' total is
    // the working estimate before that, and is labelled as one.
    final sell = money.hasInvoice ? money.revenuePkr : b.sellPkr;
    final invoice = !money.hasInvoice
        ? null
        : (ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[])
            .where((i) => i.number == b.invoiceNumber && i.kind == 'invoice')
            .firstOrNull;
    final me = ref.watch(staffSelfProvider).value;
    final canPost = invoice != null && canAllocateCosts(me);
    if (canPost) {
      // Accounts reads the ledger live: when a cost bill of this
      // invoice is posted, approved, voided or reversed, the booking's
      // costs are read again, so the figures below follow at once.
      ref.listen(costBillsOfInvoiceProvider(invoice.number), (was, now) {
        if (was != null && was != now) ref.invalidate(bookingCostsProvider);
      });
    }
    final links =
        ref.watch(bookingCostsProvider).value?[b.number]?.links ?? const {};
    // ONE cost figure, the same for every login that may see costs and
    // the same as the reports: for each service, the vendor bills
    // posted for it once there are any, else its estimate; plus the
    // costs that belong to no service. The server lays the bills over
    // the estimates service by service (booking-costs.js withPosted).
    final cost = b.costPkr;
    final postedPkr = [
          for (final c in b.components)
            if (links[c.id]?.posted == true) c.costPkr,
        ].fold<num>(0, (a, v) => a + v) +
        [
          for (final l in b.otherCosts)
            if (isPostedBillLine(l)) l.amountPkr,
        ].fold<num>(0, (a, v) => a + v);
    final profit = sell - cost;
    final pct = sell == 0 ? 0 : (profit / sell * 100).round();

    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.sm,
                  runSpacing: 4,
                  children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                Text(ref.watch(profitVisibleProvider) ? 'COSTING & PROFIT' : 'COSTING',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                const SizedBox(width: 6),
                // Costing has its own status: it is not the supplier's
                // confirmation, which the booking tracks separately.
                Container(
                  key: const ValueKey('booking-cost-status'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: cc.mist,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cc.line)),
                  child: Text(
                      postedPkr > 0 && postedPkr >= cost
                          ? 'Cost posted to vendor'
                          : postedPkr > 0
                              ? 'Cost part posted'
                              : cost > 0
                                  ? 'Cost entered · not yet posted'
                                  : 'Cost pending',
                      style: AppType.bodySmall(
                          color: postedPkr > 0
                              ? cc.success
                              : cost > 0
                                  ? cc.textPrimary
                                  : cc.warning)),
                ),
                const SizedBox(width: 6),
                const InfoHint(
                    'Only staff with "View & manage costing" see this '
                    'panel at all. Nothing here posts to the ledger — the '
                    'invoice does that. These figures decide the margin '
                    'the owner reads, not the books.'),
                ]),
                if (canPost)
                  TextButton.icon(
                    key: const ValueKey('booking-post-cost'),
                    icon: const Icon(Icons.storefront_outlined, size: 15),
                    label: const Text('Costs and vendors'),
                    onPressed: () => showInvoiceCosts(context, invoice),
                  )
                else if (canManage &&
                    canCost(ref.watch(staffSelfProvider).value, 'add'))
                  TextButton.icon(
                    icon: const Icon(Icons.add, size: 15),
                    label: const Text('Add an estimate'),
                    onPressed: () => _addCost(context, ref, b),
                  ),
              ]),
              const SizedBox(height: AppSpace.sm),

              // ── What each leg cost ──────────────────────────────────
              if (b.components.isNotEmpty) ...[
                Text('PER SERVICE',
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 10)),
                for (final c in b.components) ...[
                  _line(
                    '${c.fields['title'] ?? ''}'.trim().isEmpty
                        ? bookingSpecFor(c.kind).label
                        : '${c.fields['title']}',
                    [
                      if (links[c.id] case final l?)
                        '${l.vendorName.isEmpty ? 'Vendor' : l.vendorName} · '
                            'bill ${l.refNo} · '
                            '${l.posted ? 'posted' : 'linked'}'
                      else
                      c.supplierName.isEmpty
                          ? (postedPkr > 0 ? 'no cost posted' : '—')
                          : c.supplierName,
                      if ('${c.fields['costCurrency'] ?? ''}'.isNotEmpty)
                        '${c.fields['costCurrency']} ${c.fields['costFx']} '
                            'at ${c.fields['costRate']}',
                    ].join(' · '),
                    c.costPkr,
                  ),
                  // Vendor and cost for this service: choose one of the
                  // vendor's existing bills, or enter a new cost.
                  if (c.status != ComponentStatus.cancelled &&
                      links[c.id]?.posted != true &&
                      canCost(me, c.costPkr > 0 ? 'edit' : 'add'))
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        key: ValueKey('booking-cost-vendor-${c.id}'),
                        icon: const Icon(Icons.storefront_outlined, size: 14),
                        label: Text(c.costPkr > 0
                            ? 'Change vendor and cost'
                            : 'Add vendor and cost'),
                        onPressed: () => showBookingCostLink(context, b, c),
                      ),
                    ),
                  // The estimate becomes the vendor's bill in one step:
                  // the vendor, the amount, the currency and the rate
                  // arrive filled, and Accounts checks and posts. Once
                  // the service has a bill the button goes: a second
                  // press would post the same cost twice.
                  if (canPost &&
                      c.costPkr > 0 &&
                      !links.containsKey(c.id) &&
                      c.supplierId.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        key: ValueKey('booking-cost-to-vendor-${c.id}'),
                        icon: const Icon(Icons.north_east, size: 14),
                        label: Text('Post to ${c.supplierName}'),
                        onPressed: () => showInvoiceCosts(context, invoice,
                            prefill: vendorBillPrefill(b, c),
                            // The invoice line of this service: the
                            // bill is that line's cost, counted once.
                            line: invoiceLineOfService(invoice, b, c)),
                      ),
                    ),
                ],
                const SizedBox(height: AppSpace.sm),
              ],

              // ── Everything that belongs to no leg ───────────────────
              Row(children: [
                Text('OTHER COSTS',
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 10)),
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
                    // A bill posted on the invoice is in the vendor
                    // ledger: it is reversed there, not removed here.
                    onRemove: canManage &&
                            !isPostedBillLine(b.otherCosts[i]) &&
                            canCost(
                                ref.watch(staffSelfProvider).value, 'edit')
                        ? () => _removeCost(context, ref, b, i)
                        : null,
                  ),
              // A bill posted from this booking that could not be told
              // to be whose: its service's estimate is counted as well
              // until it is posted again on its line.
              if (b.otherCosts.any(isUnmatchedBillLine))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                      'A bill marked "not matched to a service" was posted '
                      'from this booking without saying which service it '
                      'paid for, so it is counted on top of that '
                      'service\'s estimate. To put it right, open Costs '
                      'and vendors on invoice ${b.invoiceNumber}, remove '
                      'the bill and post it again on its service.',
                      key: const ValueKey('booking-cost-unmatched'),
                      style: AppType.bodySmall(color: cc.warning)),
                ),

              const Divider(height: AppSpace.lg),
              Wrap(spacing: AppSpace.lg, runSpacing: AppSpace.sm, children: [
                // From an invoice it is the sale without its tax: the
                // booking's Money section shows the invoice total with
                // the tax as "Selling", so this one is named apart.
                _fig(money.hasInvoice ? 'Sale without tax' : 'Selling', sell,
                    key: const ValueKey('booking-costing-selling'),
                    caption: money.hasInvoice
                        ? money.taxPkr > 0
                            ? 'from invoice ${b.invoiceNumber}, less its '
                                'tax of ${rs(money.taxPkr)}'
                            : 'from invoice ${b.invoiceNumber}'
                        : 'estimate — no invoice yet'),
                _fig('Total cost', cost,
                    key: const ValueKey('booking-costing-cost'),
                    caption: postedPkr > 0 && postedPkr >= cost
                        ? 'posted to vendors on ${b.invoiceNumber}'
                        : postedPkr > 0
                            ? 'part posted to vendors on '
                                '${b.invoiceNumber}, the rest estimated'
                            : money.hasInvoice
                                ? 'estimate — no cost posted yet'
                                : 'estimate'),
                if (ref.watch(profitVisibleProvider))
                  _fig('Gross profit', profit,
                      key: const ValueKey('booking-costing-profit'),
                      caption: '$pct%',
                      colour: profit < 0 ? cc.error : cc.success),
              ]),
              if (profit < 0 && ref.watch(profitVisibleProvider))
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

  Widget _line(String what, String who, num pkr, {VoidCallback? onRemove}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
            child: Text('$what · $who',
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
          Text(rs(pkr),
              softWrap: false,
              style: AppType.bodySmall().copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()])),
          if (onRemove != null)
            IconButton(
              icon: const Icon(Icons.close, size: 14),
              visualDensity: VisualDensity.compact,
              tooltip: 'Remove this cost',
              onPressed: onRemove,
            ),
        ]),
      );

  Widget _fig(String label, num pkr,
          {String? caption, Color? colour, Key? key}) =>
      Column(key: key, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(),
            style: AppType.eyebrow(color: cc.textTertiary)
                .copyWith(fontSize: 10)),
        Text(rs(pkr),
            softWrap: false,
            style: AppType.price(color: colour ?? cc.ink800)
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
    await runGuarded(context, () async {
      await ref.read(bookingCostsApiProvider).addOther(b.number, line);
      ref.invalidate(bookingCostsProvider);
    });
  }

  Future<void> _removeCost(BuildContext context, WidgetRef ref,
      ConfirmedBooking b, int index) async {
    // Removing a cost restates the margin the owner reads — one
    // stray tap on a 14px icon must not do that silently. Every
    // other destructive action in the console confirms first.
    final line = b.otherCosts[index];
    final ok = await confirmDialog(context,
        title: 'Remove this cost?',
        message: 'Remove "${line.description.isEmpty ? 'Cost' : line.description}" '
            '(${rs(line.amountPkr)}) from this booking? The margin '
            'will be restated without it.',
        confirmLabel: 'Remove');
    if (!ok || !context.mounted) return;
    await runGuarded(context, () async {
      await ref.read(bookingCostsApiProvider).removeOther(b.number, line);
      ref.invalidate(bookingCostsProvider);
    });
  }
}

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
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 400),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text('COST DETAILS',
                  style: AppType.eyebrow(color: cc.textTertiary)),
            ),
            const SizedBox(height: AppSpace.sm),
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
            FxConvert(
                what: 'Cost',
                pkr: _amount,
                onTypedOver: () => setState(() => _fx = null),
                onChanged: (p) => setState(() => _fx = p)),
            MoneyField(
              label: 'Amount (PKR) *',
              controller: _amount,
              hintText: 'e.g. 45,000',
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
                'A refund from a vendor is not a minus cost here. Accounts '
                'records it in Posting Center as a debit note on the '
                'vendor\'s account: it lowers what is owed to the vendor '
                'and the cost in the books.',
                key: const ValueKey('booking-cost-refund-note'),
                style: AppType.bodySmall(color: cc.textSecondary)),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.sm, vertical: 8),
                decoration: BoxDecoration(
                  color: cc.error.withValues(alpha: .08),
                  border:
                      Border.all(color: cc.error.withValues(alpha: .45)),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(children: [
                  Icon(Icons.error_outline, size: 16, color: cc.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_error,
                        style: AppType.bodySmall(color: cc.error)
                            .copyWith(fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
            ],
          ]),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Add')),
        ],
      );

  FxPrice? _fx;

  void _save() {
    // H-17: the one money parser — commas are fine ("45,000"), two
    // decimal places are kept, and garbage is refused with its reason.
    // A minus amount is refused too: the server keeps no negative cost,
    // and a vendor's refund is a debit note in Posting Center.
    final parsed = parseMoneyInput(_amount.text);
    final amount = parsed.value;
    if (_what.text.trim().isEmpty || amount == null) {
      setState(() => _error = parsed.error ??
          'A cost needs a description and an amount. '
          'An unnamed figure in a margin is a figure nobody can check.');
      return;
    }
    if (amount <= 0) {
      setState(() => _error = 'Write the cost, an amount above 0.');
      return;
    }
    // The SAR or USD figure is named only while it gives the rupees.
    final fx = _fx != null &&
            fxGivesPkr(amount, num.tryParse(_fx!.amount.replaceAll(',', '')) ?? 0,
                num.tryParse(_fx!.rate) ?? 0)
        ? _fx
        : null;
    Navigator.pop(
        context,
        CostLine(
          description: fx == null
              ? _what.text.trim()
              : '${_what.text.trim()} (${fx.currency} ${fx.amount} at '
                  '${fx.rate})',
          vendor: _who.text.trim(),
          amountPkr: amount,
        ));
  }
}

/// The bills of [invoice] in the vendor ledger, as one text that
/// changes whenever one of them is posted, approved, voided or
/// reversed.
final costBillsOfInvoiceProvider =
    Provider.family<String, String>((ref, invoice) {
  final prefix = '$invoice-COST-';
  return [
    for (final t in ref.watch(finTxnsProvider).value ?? const <FinTxn>[])
      if (t.refNo.startsWith(prefix))
        '${t.refNo}|${t.approved}|${t.voided}|${t.amountPkr}|${t.partyId}',
  ].join(',');
});

/// The server's line for a bill posted on the invoice that belongs to
/// no service of the booking (functions/booking-costs.js withPosted).
/// It is a bill in the vendor ledger, not a cost typed here.
bool isPostedBillLine(CostLine l) =>
    l.description.startsWith('Posted to vendor · ');

/// A posted bill the server could not place on a service: it was posted
/// from the booking without a line, and more than one service could be
/// its (functions/booking-costs.js placeUntagged).
bool isUnmatchedBillLine(CostLine l) =>
    isPostedBillLine(l) &&
    l.description.endsWith(' · not matched to a service');

/// The vendor bill a booking service's estimate becomes, filled from
/// the service: its supplier, its service, and its cost in SAR or USD
/// at the rate it was entered at while that still gives the rupees the
/// booking shows, else the rupees.
CostPrefill vendorBillPrefill(ConfirmedBooking b, BookingComponent c) {
  final currency = '${c.fields['costCurrency'] ?? ''}';
  final amount = num.tryParse('${c.fields['costFx'] ?? ''}'.replaceAll(',', '')) ?? 0;
  final rate = double.tryParse('${c.fields['costRate'] ?? ''}') ?? 0;
  final fx = currency.isNotEmpty &&
      currency != 'PKR' &&
      fxGivesPkr(c.costPkr, amount, rate);
  return (
    vendorId: c.supplierId,
    service: vendorServiceOf(c.kind),
    currency: fx ? currency : 'PKR',
    amount: fx ? amount : c.costPkr,
    rate: fx ? rate : 0,
    note: 'Booking ${b.number}'
        '${c.supplierRef.isEmpty ? '' : ' · ${c.supplierRef}'}',
    lineTitle: bookingSpecFor(c.kind).label,
  );
}
