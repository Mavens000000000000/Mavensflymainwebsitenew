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
import '../../data/cost_places.dart';
import '../../data/invoice_costs.dart';
import '../../data/invoice_service_lines.dart'
    show costUnitsOnInvoiceLine;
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
    // and the number the ledger agrees with. The components' total is
    // the working estimate before that, and is labelled as one.
    final sell = money.hasInvoice ? money.invoicedPkr : b.sellPkr;
    // ONE cost figure: once the invoice has a cost posted to a vendor,
    // that ledger figure is the cost. The lines below are then the
    // working estimate it replaced, not a second cost.
    final invoice = !money.hasInvoice
        ? null
        : (ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[])
            .where((i) => i.number == b.invoiceNumber && i.kind == 'invoice')
            .firstOrNull;
    final canPost =
        invoice != null && canAllocateCosts(ref.watch(staffSelfProvider).value);
    // The posted costing is READ here whoever is looking (the panel
    // itself is already permission-gated): hiding it from staff who
    // cannot post is what made Booking CRM ask for a cost the
    // invoice already had. canPost gates only the posting button.
    final posted = invoice == null
        ? 0
        : ledgerCostByInvoice(
                ref.watch(finTxnsProvider).value ?? const <FinTxn>[])[
            invoice.number] ??
            0;
    final cost = posted > 0 ? posted : b.costPkr;
    // The costs posted on the invoice, by the invoice line they are
    // for. A booking made from an invoice has one service per line
    // (`inv1`, `inv2`…), so each service shows its own posted cost and
    // vendor: the same ledger entries, read, never copied.
    final postedByLine = <int, List<InvoiceCostLine>>{};
    final unplaced = <InvoiceCostLine>[];
    if (posted > 0 && invoice != null) {
      final costs = invoiceCostLines(invoice.number,
          ref.watch(finTxnsProvider).value ?? const <FinTxn>[]);
      final places = CostPlaces.ofLines(_lineTitles(b), costs, dept: b.dept);
      for (final l in costs) {
        if (!l.counts) continue;
        final i = places.linesOf(l.bill.refNo).firstOrNull;
        if (i != null && b.components.any((c) => c.id == 'inv${i + 1}')) {
          (postedByLine[i] ??= []).add(l);
        } else {
          unplaced.add(l);
        }
      }
    }
    final vendorName = {
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        p.id: p.name,
    };
    List<InvoiceCostLine> postedOf(BookingComponent c) {
      final m = RegExp(r'^inv(\d+)$').firstMatch(c.id);
      if (m != null) {
        return postedByLine[int.parse(m.group(1)!) - 1] ?? const [];
      }
      // A booking made before its invoice: the component has no line
      // number, so its service's costing on the invoice is its
      // costing — shown here, never asked for again.
      if (invoice == null) return const [];
      final service = vendorServiceOf(c.kind);
      final costService = switch (service) {
        'flight' => 'ticketing',
        'hotel' => 'hotels',
        'visa' => 'visas',
        _ => service,
      };
      return [
        for (final l in invoiceCostLines(invoice.number,
            ref.watch(finTxnsProvider).value ?? const <FinTxn>[]))
          if (l.counts && costServiceOf(l.bill) == costService) l,
      ];
    }

    final me = ref.watch(staffSelfProvider).value;
    final links =
        ref.watch(bookingCostsProvider).value?[b.number]?.links ?? const {};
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
                // A Wrap, not a Row: the eyebrow, the status pill and
                // the hint overflowed a 390px panel by 40px.
                Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                Text(ref.watch(profitVisibleProvider) ? 'COSTING & PROFIT' : 'COSTING',
                    style: AppType.eyebrow(color: cc.textTertiary)),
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
                      posted > 0 && posted >= b.costPkr
                          ? 'Cost posted to vendor'
                          : posted > 0
                              ? 'Cost part posted'
                              : b.costPkr > 0
                                  ? 'Cost entered · not yet posted'
                                  : 'Cost pending',
                      style: AppType.bodySmall(
                          color: posted > 0
                              ? cc.success
                              : b.costPkr > 0
                                  ? cc.textPrimary
                                  : cc.warning)),
                ),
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
                  if (postedOf(c).isNotEmpty)
                    _line(
                      '${c.fields['title'] ?? ''}'.trim().isEmpty
                          ? bookingSpecFor(c.kind).label
                          : '${c.fields['title']}',
                      'Costing added · ${{
                        for (final l in postedOf(c))
                          LineCosting(
                                  l.bill,
                                  vendorName[l.bill.partyId] ?? 'Vendor',
                                  switch (invoice == null
                                      ? null
                                      : costLinesOf(l.bill, invoice)
                                          .firstOrNull) {
                                    final int i => costUnitsOnInvoiceLine(
                                        invoice!.items[i]),
                                    _ => 0,
                                  })
                              .summary,
                      }.join('  ·  ')}',
                      postedOf(c)
                          .fold<num>(0, (s, l) => s + l.bill.amountPkr),
                    )
                  else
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
                          ? (posted > 0 ? 'no cost posted' : '—')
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
                      postedOf(c).isEmpty &&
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
                  // arrive filled, and Accounts checks and posts.
                  if (canPost &&
                      c.costPkr > 0 &&
                      !links.containsKey(c.id) &&
                      c.supplierId.isNotEmpty &&
                      posted < b.costPkr)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        key: ValueKey('booking-cost-to-vendor-${c.id}'),
                        icon: const Icon(Icons.north_east, size: 14),
                        label: Text('Post to ${c.supplierName}'),
                        onPressed: () {
                          final fx =
                              '${c.fields['costCurrency'] ?? ''}'.isNotEmpty;
                          showInvoiceCosts(context, invoice, prefill: (
                            vendorId: c.supplierId,
                            service: vendorServiceOf(c.kind),
                            currency:
                                fx ? '${c.fields['costCurrency']}' : 'PKR',
                            amount: fx
                                ? num.tryParse('${c.fields['costFx']}') ?? 0
                                : c.costPkr,
                            rate: fx
                                ? double.tryParse('${c.fields['costRate']}') ??
                                    0
                                : 0,
                            note: 'Booking ${b.number}'
                                '${c.supplierRef.isEmpty ? '' : ' · ${c.supplierRef}'}',
                            lineTitle: bookingSpecFor(c.kind).label,
                          ));
                        },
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
              for (final l in unplaced)
                _line(
                    'Posted on the invoice',
                    vendorName[l.bill.partyId] ?? 'Vendor',
                    l.bill.amountPkr),
              if (b.otherCosts.isEmpty && unplaced.isEmpty)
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
                    onRemove: canManage &&
                            canCost(
                                ref.watch(staffSelfProvider).value, 'edit')
                        ? () => _removeCost(context, ref, b, i)
                        : null,
                  ),

              const Divider(height: AppSpace.lg),
              Wrap(spacing: AppSpace.lg, runSpacing: AppSpace.sm, children: [
                _fig('Selling', sell,
                    caption: money.hasInvoice
                        ? 'from invoice ${b.invoiceNumber}'
                        : 'estimate — no invoice yet'),
                _fig('Total cost', cost,
                    caption: posted > 0
                        ? 'posted to vendors on ${b.invoiceNumber}'
                        : money.hasInvoice
                            ? 'estimate — no cost posted yet'
                            : 'estimate'),
                if (ref.watch(profitVisibleProvider))
                  _fig('Gross profit', profit,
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

  /// The services of a booking made from its invoice in the place of the
  /// invoice's lines, `inv1`, `inv2`…, each with the title its line had. The
  /// server reads them the same way (servicesByLine in booking-costs.js).
  static List<String> _lineTitles(ConfirmedBooking b) {
    final byLine = <int, String>{};
    for (final c in b.components) {
      final n = RegExp(r'^inv(\d+)$').firstMatch(c.id)?[1];
      if (n == null || n == '0') continue;
      final title = '${c.fields['title'] ?? ''}'.trim();
      byLine[int.parse(n)] = title.isEmpty ? c.kind : title;
    }
    final last = byLine.keys.fold(0, (a, n) => n > a ? n : a);
    return [for (var n = 1; n <= last; n++) byLine[n] ?? ''];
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

  Widget _fig(String label, num pkr, {String? caption, Color? colour}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                onChanged: (p) => setState(() => _fx = p)),
            MoneyField(
              label: 'Amount (PKR) *',
              controller: _amount,
              allowNegative: true,
              hintText: 'e.g. 45,000 — negative records a refund',
            ),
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
    // H-17: the one money parser — commas are fine ("45,000"), a
    // decimal or garbage is refused with its reason, and a negative
    // amount stays legal for refunds/corrections (see helper text).
    // The old bare int.tryParse refused every comma-grouped amount.
    final parsed = parseMoneyInput(_amount.text, allowNegative: true);
    final amount = parsed.value;
    if (_what.text.trim().isEmpty || amount == null) {
      setState(() => _error = parsed.error ??
          'A cost needs a description and an amount. '
          'An unnamed figure in a margin is a figure nobody can check.');
      return;
    }
    Navigator.pop(
        context,
        CostLine(
          description: _fx == null
              ? _what.text.trim()
              : '${_what.text.trim()} (${_fx!.currency} ${_fx!.amount} at '
                  '${_fx!.rate})',
          vendor: _who.text.trim(),
          amountPkr: amount,
        ));
  }
}
