/// One booking, in full — and the only place `fields` is ever touched.
///
/// Every other reader in this module works from the COMMON component
/// fields (kind, status, supplier reference, start, end, pax,
/// deadlines). That is what lets a new service ship as a registry entry
/// without touching the board, the alert engine or the reports. This
/// screen is the deliberate exception: it renders whatever the spec
/// declares, so a new service gets its own form for free too.
library;

import 'widgets/profit_gate.dart';
import '../../data/pricing_basis.dart';
import 'invoice_costs_dialog.dart' show canAllocateCosts;
import '../../data/invoice_costs.dart' show ledgerCostByInvoice;
import '../../data/models/finance_models.dart'
    show FinTxn, canEditStatementEntries;
import '../../data/finance_providers.dart' show finTxnsProvider;
import 'ops/ops_desk_status.dart';
import 'widgets/fx_convert.dart';
import 'widgets/vendor_field.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';

import '../../core/utils/export/invoice_pdf.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/format.dart' show money;
import '../../data/finance_providers.dart' show docSettingsProvider;
import '../../data/repositories.dart' show paymentSettingsProvider;
import 'admin_invoices.dart' show receivePaymentOn;
import 'fx_payment_dialog.dart';
import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import '../../data/booking_costs.dart';
import '../../data/quotation_link.dart' show syncHotelConfirmation;
import 'booking_cost_providers.dart';
import 'booking_costing.dart';
import 'booking_documents_panel.dart';
import 'booking_providers.dart';
import '../../data/admin_api.dart';
import 'booking_repo.dart';
import '../../data/models/pilgrims.dart';
import 'pilgrims_panel.dart';
import 'ticket_changes_panel.dart';
import 'traveller_invoice.dart';
import 'traveller_register.dart';
import 'traveller_lists.dart';
import 'booking_service_form.dart'
    show fieldsWithoutBox, pickedClockShown, serviceDatesToStore;
import 'umrah_voucher_action.dart';
import 'voucher_action.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

Future<void> showBookingDetail(BuildContext context, String number) =>
    showDialog<void>(
      context: context,
      // NOT barrier-dismissible: this page holds edit dialogs and a
      // stray click on the dim background used to lose the operator's
      // place mid-task on every other editor in this console.
      barrierDismissible: false,
      builder: (_) => BookingDetailDialog(number: number),
    );

class BookingDetailDialog extends ConsumerWidget {
  const BookingDetailDialog({super.key, required this.number});
  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(bookingProvider(number));
    final stored = async.value;
    if (stored == null) {
      // Loading, denied and GONE are three answers, and only two of
      // them were being told apart. A booking that no longer exists
      // resolves to a value of null with no error, which rendered a
      // spinner that could never stop — reachable from a notification
      // about a booking somebody has since removed.
      final missing = async.hasValue && !async.hasError;
      return AlertDialog(
        content: SizedBox(
          width: dialogWidth(context, 720),
          child: async.hasError
              ? Text('That booking could not be loaded. '
                  '${async.error}')
              : missing
                  ? Text('$number is not there any more. It was deleted, '
                      'or the reference that brought you here is stale.',
                      style: AppType.bodySmall())
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const LinearProgressIndicator(),
                        const SizedBox(height: AppSpace.md),
                        for (var i = 0; i < 3; i++)
                          Padding(
                            padding: const EdgeInsets.only(
                                bottom: AppSpace.sm),
                            child: Container(
                              height: 56,
                              decoration: BoxDecoration(
                                color: cc.mist,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                              ),
                            ),
                          ),
                        Text('Loading booking…',
                            style: AppType.bodySmall(
                                color: cc.textTertiary)),
                      ],
                    ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      );
    }
    final me = ref.watch(staffSelfProvider).value;
    final canManage = staffCan(me, 'bookings.update');
    // Reverting a cancellation is the CEO's and the Accounts
    // Manager's alone (owner, 25 Dec 2026) — the same seat
    // definition statement entry editing already uses, so the two
    // can never drift apart. The server re-checks it.
    final canRevert = me != null &&
        canEditStatementEntries(
          isCeo: me.department == Department.superAdmin,
          worksAccounts: me.worksAccounts,
          staffRole: me.role,
          finance: ref.watch(finPermsProvider),
        );
    // A linked invoice cancelled separately in accounts is not
    // revived by reverting the booking; the dialog says so.
    final linkedInvoice = (ref.watch(invoicesProvider).value ??
            const <InvoiceDoc>[])
        .where(
            (i) => i.number == stored.invoiceNumber && i.kind == 'invoice')
        .firstOrNull;
    final showCosts = canSeeBookingCosts(me);
    // The costs come from the server, for the logins that may see them.
    final b = showCosts ? watchCostedBooking(ref, stored) : stored;
    final money = ref.watch(bookingMoneyProvider(b));
    final now = DateTime.now().toUtc();
    final repo = BookingRepo(FirebaseFirestore.instance, me?.email ?? '',
        me?.department.id ?? '');

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.md, AppSpace.md, 0),
      title: _header(context, b, now, repo, canManage),
      content: SizedBox(
        width: dialogWidth(context, 760),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _alerts(context, b, now, repo, canManage),
              _money(context, ref, b, money, canManage, showCosts),
              if (showCosts) ...[
                const SizedBox(height: AppSpace.md),
                BookingCostingPanel(booking: b, canManage: canManage),
              ],
              const SizedBox(height: AppSpace.md),
              _components(context, ref, repo, b, canManage, showCosts),
              const SizedBox(height: AppSpace.md),
              PilgrimsPanel(
                booking: b,
                canManage: canManage,
                now: now,
                // Billing by name saves through the invoice editor, so
                // it takes an invoice permission as well.
                onBill: canManage &&
                        b.stage != BookingStage.cancelled &&
                        (staffCan(me, 'invoices.create') ||
                            staffCan(me, 'invoices.edit'))
                    ? () => billTravellers(context, ref, b)
                    : null,
              ),
              if (bookingHasTickets(b)) ...[
                const SizedBox(height: AppSpace.md),
                TicketChangesPanel(booking: b, canManage: canManage),
              ],
              const SizedBox(height: AppSpace.md),
              _tasks(context, repo, b, now, canManage),
              const SizedBox(height: AppSpace.md),
              BookingDocumentsPanel(booking: b, canManage: canManage),
              const SizedBox(height: AppSpace.md),
              _customer(b),
              const SizedBox(height: AppSpace.md),
              _timeline(b),
            ],
          ),
        ),
      ),
      actions: [
        // Cancelling is not an edit. It ends a customer's arrangement
        // and decides what they are owed back, so it takes the
        // permission the catalogue has always had and nothing has ever
        // checked — in the console AND in the rules.
        if (staffCan(me, 'bookings.cancel') &&
            b.stage != BookingStage.cancelled)
          TextButton(
            onPressed: () => _cancel(context, repo, b),
            child: Text('Cancel booking',
                style: TextStyle(color: cc.error)),
          ),
        // The way back from a cancellation made by mistake (owner,
        // 25 Dec 2026): the CEO and the Accounts Manager alone, and
        // nobody else sees the button.
        if (canRevert && b.stage == BookingStage.cancelled)
          FilledButton.icon(
            key: const ValueKey('booking-revert-cancellation'),
            icon: const Icon(Icons.undo, size: 16),
            label: const Text('Revert cancellation'),
            onPressed: () => _revert(context, ref, b,
                invoiceCancelled: linkedInvoice?.status == 'cancelled'),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }

  Widget _header(BuildContext context, ConfirmedBooking b, DateTime now,
      BookingRepo repo, bool canManage) {
    final days = b.daysToTravel(now);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Text(b.customerName.isEmpty ? b.number : b.customerName,
              style: AppType.h2().copyWith(fontSize: 19)),
        ),
        // Copyable because it is read down a phone.
        IconButton(
          tooltip: 'Copy booking number',
          icon: const Icon(Icons.copy, size: 16),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: b.number));
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Booking number copied.')));
          },
        ),
      ]),
      const SizedBox(height: 4),
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment:
          WrapCrossAlignment.center, children: [
        Text(b.number,
            style: AppType.bodySmall(color: cc.textTertiary)),
        StatusPill(b.stage.label, _stageColour(b.stage)),
        // The one control that moves a booking along its commercial
        // stage (audit M11: BookingRepo.setStage existed with no UI
        // caller, so nothing could advance Confirmed › Processing ›
        // Ready for travel). Stage is a stored fact, not derived —
        // rollUp() recomputes only the cached travel/deadline dates —
        // so this picker writes it through the existing repo method,
        // on the same bookings.update right as every other edit here.
        // Cancelled is deliberately NOT in the list: cancelling takes
        // bookings.cancel and records reason/penalty/refund through
        // repo.cancel, and a cancelled booking gets no picker at all.
        // The way back is the Revert cancellation button below —
        // CEO and Accounts Manager alone, reason recorded, the
        // cancellation kept in history (owner, 25 Dec 2026).
        if (canManage && b.stage != BookingStage.cancelled)
          PopupMenuButton<BookingStage>(
            tooltip: 'Change status',
            icon: const Icon(Icons.swap_horiz, size: 16),
            itemBuilder: (_) => [
              for (final s in BookingStage.values)
                if (s != BookingStage.cancelled)
                  PopupMenuItem(
                    value: s,
                    enabled: s != b.stage,
                    child: Text(s == b.stage ? '${s.label} (current)' : s.label),
                  ),
            ],
            onSelected: (s) async {
              await runGuarded(
                context,
                () => repo.setStage(b, s),
                success: 'Status › ${s.label}',
              );
            },
          ),
        if (b.isTravelReady)
          StatusPill('READY TO TRAVEL', cc.success),
        if (days != null)
          StatusPill(
              days < 0
                  ? 'travelled'
                  : days == 0
                      ? 'TRAVELS TODAY'
                      : days == 1
                          ? 'TRAVELS TOMORROW'
                          : '$days days',
              days <= 2 && days >= 0 ? cc.error : cc.ink500),
      ]),
    ]);
  }

  /// What is wrong, at the top, before anything else.
  Widget _alerts(BuildContext context, ConfirmedBooking b, DateTime now,
      BookingRepo repo, bool canManage) {
    final lines = <(String, Color)>[];
    for (final t in b.overdueTasks(now)) {
      lines.add(('Overdue: ${t.title}', cc.error));
    }
    for (final c in b.components) {
      for (final d in c.deadlines) {
        final tier = d.tierAt(now);
        if (tier != AlertTier.critical && tier != AlertTier.high) continue;
        lines.add((
          '${d.kind.label} ${d.isPast(now) ? "PASSED" : "due"} '
              '${_when(d.shown)} ${d.tzLabel}',
          tier == AlertTier.critical ? cc.error : cc.gold700,
        ));
      }
    }
    for (final c in b.unprovenConfirmations) {
      lines.add((
        '${bookingSpecFor(c.kind).label} is marked confirmed with no '
            'supplier reference — there is nothing to prove the booking '
            'exists.',
        cc.error,
      ));
    }
    if (b.cancellation.refundOutstanding) {
      lines.add((
        'Refund of ${rs(b.cancellation.refundDuePkr)} is owed and has '
            'not been paid.',
        cc.error,
      ));
    }
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (text, colour) in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Icon(Icons.error_outline, size: 15, color: colour),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(text,
                        style: AppType.bodySmall(color: colour))),
              ]),
            ),
          // The chase has an end: the one control that writes
          // refundPaidAt. Without it the banner above was permanent.
          if (b.cancellation.refundOutstanding && canManage)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.price_check, size: 16),
                label: const Text('Mark refund paid'),
                onPressed: () async {
                  final ok = await confirmDialog(context,
                      title: 'Refund handed back?',
                      message: '${rs(b.cancellation.refundDuePkr)} has '
                          'been returned to the customer. The refund '
                          'stops being chased here and on the register; '
                          'the money itself is posted against the '
                          'invoice, not by this button.',
                      confirmLabel: 'Mark paid',
                      destructive: false);
                  if (!ok || !context.mounted) return;
                  await runGuarded(context, () => repo.markRefundPaid(b),
                      success: 'Refund marked paid.');
                },
              ),
            ),
        ],
      ),
    );
  }

  /// The financial panel — every figure derived, none of it posted.
  Widget _money(BuildContext context, WidgetRef ref, ConfirmedBooking b,
      BookingMoney m, bool canManage, bool showCosts) {
    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(children: [
            Text('MONEY', style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(width: 6),
            const InfoHint(
                'These figures are read from the invoice and the ledger. '
                'The Booking CRM posts nothing of its own — a second '
                'posting path for one sale would double the revenue.'),
          ]),
          const SizedBox(height: AppSpace.sm),
          if (!m.hasInvoice)
            _SentenceAndButton(
              sentence: Text(
                    b.invoiceNumber.isEmpty
                        ? 'No invoice raised yet. The figures below are '
                            'the operator\'s estimate from the services.'
                        : m.invoiceStatus == 'cancelled'
                            ? 'Invoice ${b.invoiceNumber} was CANCELLED. '
                                'Nothing is owed on it — the figures '
                                'below are the estimate from the '
                                'services again. Raise a new invoice if '
                                'this booking still stands.'
                            : 'Invoice ${b.invoiceNumber} is not in the '
                                'loaded window — open Invoices to see it.',
                    style:
                        AppType.bodySmall(color: cc.textSecondary)),
              button: !(canManage &&
                      (b.invoiceNumber.isEmpty ||
                          m.invoiceStatus == 'cancelled'))
                  ? null
                  : FilledButton.icon(
                  key: const ValueKey('booking-raise-invoice'),
                  icon: const Icon(Icons.receipt_long_outlined, size: 16),
                  onPressed: () => raiseBookingInvoice(
                    context,
                    ProviderScope.containerOf(context),
                    b,
                    // The booking must know its invoice, or it goes on
                    // saying "No invoice raised yet" and can be
                    // invoiced a second time.
                    onSaved: (saved) =>
                        linkInvoiceToBooking(context, ref, b, saved.number),
                  ),
                  label: Text(b.isB2b
                      ? 'Raise agent invoice'
                      : 'Raise customer invoice'),
                ),
            ),
          if (m.hasInvoice) _invoiceAndPayments(context, ref, b),
          const SizedBox(height: AppSpace.sm),
          // Cost and margin are behind `accounts.costing`. The desk
          // sells; it does not need to know what we paid, and a margin
          // on a shared screen is one screenshot from the customer.
          // Selling, received and outstanding are never hidden — a desk
          // that cannot see what it sold something for cannot work.
          Wrap(spacing: AppSpace.lg, runSpacing: AppSpace.sm, children: [
            _fig('Selling', m.hasInvoice ? m.invoicedPkr : m.sellPkr,
                caption: m.hasInvoice ? null : _soldIn(b)),
            // One cost figure on the whole screen: once costs are
            // posted to vendors on the invoice, that is the cost.
            if (showCosts) _fig('Cost', _cost(ref, b, m)),
            if (showCosts && ref.watch(profitVisibleProvider))
              _fig('Margin', _sold(m) - _cost(ref, b, m),
                  caption: _sold(m) == 0
                      ? '0%'
                      : '${((_sold(m) - _cost(ref, b, m)) / _sold(m) * 100).round()}%'),
            if (m.hasInvoice) _fig('Received', m.receivedPkr),
            if (m.hasInvoice)
              _fig('Outstanding', m.outstandingPkr,
                  colour: m.outstandingPkr > 0
                      ? cc.error
                      : cc.success),
          ]),
        ]),
      ),
    );
  }

  /// The booking's invoice, every payment received on it, and the way
  /// to take the next one. All of it is the invoice's own: the receipt
  /// is posted by the one receipt path Invoices & Receipts uses.
  Widget _invoiceAndPayments(
      BuildContext context, WidgetRef ref, ConfirmedBooking b) {
    final all = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final inv = all
        .where((i) => i.number == b.invoiceNumber && i.kind == 'invoice')
        .firstOrNull;
    if (inv == null) return const SizedBox.shrink();
    final receipts = [
      for (final r in all)
        if (r.kind == 'receipt' &&
            r.relatedNumber == inv.number &&
            r.status != 'cancelled')
          r,
    ]..sort((a, c) => (a.paidAt ?? a.createdAt ?? DateTime(0))
        .compareTo(c.paidAt ?? c.createdAt ?? DateTime(0)));
    final me = ref.watch(staffSelfProvider).value;
    final mayReceive = me != null &&
        (me.worksAccounts || me.department == Department.superAdmin);
    final open = inv.status != 'paid' &&
        inv.status != 'cancelled' &&
        inv.balancePkr > 0;
    String day(DateTime? d) =>
        d == null ? '' : DateFormat('d MMM yyyy').format(d);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
                'Invoice ${inv.number} · ${inv.status.toUpperCase()}'
                '${inv.isForeign ? ' · ${inv.currency} ${money(inv.totalFx)} at ${inv.fxRate}' : ''}',
                key: const ValueKey('booking-invoice-line'),
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
            TextButton.icon(
              key: const ValueKey('booking-invoice-pdf'),
              icon: const Icon(Icons.visibility_outlined, size: 15),
              label: const Text('View invoice'),
              onPressed: () => runPdfGuarded(
                  () => previewInvoicePdf(inv,
                      bankDetails: ref.read(paymentSettingsProvider).value,
                      docSettings: ref.read(docSettingsProvider).value),
                  label: 'PDF for ${inv.number}'),
            ),
            if (staffCan(me, 'invoices.edit'))
              TextButton.icon(
                key: const ValueKey('booking-invoice-refresh'),
                icon: const Icon(Icons.sync_outlined, size: 15),
                label: const Text('Refresh details from booking'),
                onPressed: () => refreshInvoiceFromBooking(context, b, inv),
              ),
            if (mayReceive && open)
              FilledButton.icon(
                key: const ValueKey('booking-receive-payment'),
                icon: const Icon(Icons.payments_outlined, size: 16),
                label: const Text('Receive payment'),
                onPressed: () => inv.isForeign
                    ? showForeignPayment(context, inv)
                    : receivePaymentOn(context, ref, inv),
              ),
          ]),
      if (receipts.isEmpty)
        Text('No payment received yet.',
            style: AppType.bodySmall(color: cc.textSecondary))
      else
        for (final r in receipts)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
                [
                  day(r.paidAt ?? r.createdAt),
                  r.number,
                  if (r.isForeign)
                    '${r.currency} ${money(r.totalFx)} at ${r.fxRate} = ${rs(r.totalPkr)}'
                  else
                    rs(r.totalPkr),
                  if ((r.paymentMethod ?? '').isNotEmpty) r.paymentMethod!,
                  if (r.payerName.isNotEmpty) 'from ${r.payerName}',
                ].join('  ·  '),
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
    ]);
  }

  /// "SAR 1,000 at 77" when every service was sold in one foreign
  /// currency at one rate; null otherwise.
  String? _soldIn(ConfirmedBooking b) {
    final live = [
      for (final c in b.components)
        if (c.status != ComponentStatus.cancelled) c,
    ];
    final cur = {for (final c in live) '${c.fields['sellCurrency'] ?? ''}'};
    final rate = {for (final c in live) '${c.fields['sellRate'] ?? ''}'};
    if (cur.length != 1 || cur.first.isEmpty || rate.length != 1) return null;
    final total = live.fold<num>(
        0, (t, c) => t + (num.tryParse('${c.fields['sellFx']}') ?? 0));
    return '${cur.first} ${money(total)} at ${rate.first}';
  }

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

  Widget _components(BuildContext context, WidgetRef ref, BookingRepo repo,
      ConfirmedBooking b, bool canManage, bool showCosts) {
    // Passing a red status is the CEO's and the Admin Manager's call;
    // the server refuses anyone else.
    final me = ref.watch(staffSelfProvider).value;
    final canPass = me != null &&
        b.stage != BookingStage.cancelled &&
        (me.department == Department.superAdmin ||
            me.role == StaffRole.systemAdmin.id);
    final redServices = [...b.unconfirmed, ...b.unprovenConfirmations];
    final redTasks = b.overdueTasks(DateTime.now().toUtc());
    final redCount = redServices.length + redTasks.length;
    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
            Text('SERVICES',
                style: AppType.eyebrow(color: cc.textTertiary)),
            // Three text buttons in a Row cannot shrink: at 390 they
            // ran 59 px past the panel. A Wrap takes a second line.
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (canPass && redCount > 0)
              TextButton.icon(
                key: const ValueKey('status-pass-all'),
                style: TextButton.styleFrom(foregroundColor: cc.success),
                icon: const Icon(Icons.verified_outlined, size: 15),
                label: Text('Pass all $redCount red'),
                onPressed: () => passStatuses(context, b,
                    components: [for (final c in redServices) c.id],
                    tasks: [
                      for (final t in redTasks) '${t.code}|${t.componentId}',
                    ],
                    what: '$redCount red status'
                        '${redCount == 1 ? '' : 'es'}'),
              ),
            // One voucher for the whole trip: pilgrims, hotels,
            // transport and flights. Price-free.
            if (b.components.isNotEmpty)
              TextButton.icon(
                key: const ValueKey('booking-umrah-voucher'),
                icon: const Icon(Icons.mosque_outlined, size: 15),
                label: const Text('Umrah voucher'),
                onPressed: () => showUmrahVoucher(context, b,
                    canSave: canManage,
                    // The hotel, transport and flights of the voucher
                    // are services of the booking: added here, once.
                    onAdd: !canManage
                        ? null
                        : (kind) =>
                            _editComponent(context, repo, b, null,
                                kind: kind, ref: ref)),
              ),
            if (canManage)
              TextButton.icon(
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Add service'),
                onPressed: () =>
                    _editComponent(context, repo, b, null, ref: ref),
              ),
            ]),
          ]),
          if (b.components.isEmpty)
            Text(
                'Nothing recorded yet. Add the flight, hotel or visa that '
                'was actually booked — the checklist and the deadlines '
                'come with it.',
                style: AppType.bodySmall(color: cc.textSecondary)),
          for (final c in b.components)
            _ComponentTile(
              component: c,
              voucher: b.voucherFor(c.id),
              deskStatus: opsDeskStatus(b, c),
              passLabel: b.statusPassLabel(c.id),
              onPass: !canPass
                  ? null
                  : b.statusPassed(c.id)
                      ? () => passStatuses(context, b,
                          components: [c.id],
                          what: bookingSpecFor(c.kind).label,
                          pass: false)
                      : (c.status.isOpen || c.confirmationUnproven)
                          ? () => passStatuses(context, b,
                              components: [c.id],
                              what: '${bookingSpecFor(c.kind).label} '
                                  '(${c.status.label})')
                          : null,
              onTap: canManage
                  ? () => _editComponent(context, repo, b, c,
                      showCosts: showCosts, ref: ref)
                  : null,
              // The traveller needs one document per service, so the
              // button is here and not on the header: the Makkah hotel
              // must never be handed the Madinah voucher.
              onImportTravellers: canManage &&
                      b.stage != BookingStage.cancelled &&
                      c.status != ComponentStatus.cancelled
                  ? () => importFromTravellerList(context, ref, b,
                      component: c)
                  : null,
              onUmrahVoucher: () => showUmrahVoucher(context, b,
                  only: c, canSave: canManage),
              onVoucher: canManage || b.voucherFor(c.id) != null
                  ? () => issueAndOpenVoucher(
                        context,
                        subject: '${b.number} · ${bookingSpecFor(c.kind).label}',
                        issue: () => issueBookingVoucher(b.number, c.id),
                      )
                  : null,
              // Only an issued voucher can be emailed; this never
              // issues one.
              onEmailVoucher: b.voucherFor(c.id) != null
                  ? () => emailIssuedVoucher(
                        context,
                        subject: '${b.number} · ${bookingSpecFor(c.kind).label}',
                        link: () => issueBookingVoucher(b.number, c.id),
                        to: b.email,
                        customerName: b.customerName,
                      )
                  : null,
            ),
        ]),
      ),
    );
  }

  Widget _tasks(BuildContext context, BookingRepo repo, ConfirmedBooking b,
      DateTime now, bool canManage) {
    final open = b.openTasks;
    // Work of a cancelled service, or of a booking on hold, is asked of
    // nobody, but it stays on the list.
    final quiet = [
      for (final t in b.tasks) if (t.isOpen && !b.stillAsked(t)) t,
    ];
    final done = [for (final t in b.tasks) if (!t.isOpen) t];
    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(children: [
            Text('WORK', style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(width: 6),
            const InfoHint(
                'Readiness waits on the BLOCKING items only. A booking at '
                '92% with an unissued ticket is not 92% fine, so the '
                'percentage is decoration and the blockers are the '
                'answer.'),
            const Spacer(),
            Text('${(b.completion * 100).round()}% · ${b.blockers.length} '
                'blocking',
                style: AppType.bodySmall(color: cc.textTertiary)),
          ]),
          const SizedBox(height: AppSpace.sm),
          if (b.tasks.isEmpty)
            Text('Add a service and its checklist appears here.',
                style: AppType.bodySmall(color: cc.textSecondary)),
          for (final t in [...open, ...quiet, ...done])
            _TaskTile(
              task: t,
              now: now,
              asked: !quiet.contains(t),
              // Awaited through runGuarded: the setTask future used
              // to be discarded by the tile, so a failed tick
              // vanished without a word (audit H-16).
              onSet: canManage
                  ? (state, reason) async {
                      await runGuarded(
                          context,
                          () => repo.setTask(b, t.code, state,
                              waivedReason: reason));
                    }
                  : null,
            ),
        ]),
      ),
    );
  }

  Widget _customer(ConfirmedBooking b) => AdminPanel(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text('CUSTOMER & LINKS',
                style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(height: AppSpace.sm),
            DetailRow('Name', b.customerName),
            DetailRow('Phone', b.phone),
            DetailRow('Email', b.email),
            DetailRow('Category', serviceCategoryLabel(b.dept)),
            // When the entry was made, and by whom — stored on every
            // booking and shown nowhere until the owner asked why the
            // entry date did not show (24 Dec 2026).
            DetailRow('Entry date', dayOf(b.entryAt)),
            if (b.createdBy.isNotEmpty)
              DetailRow('Entered by', b.createdBy),
            DetailRow('Assigned to', b.assignedTo),
            // The lead this came from. `leadId` and `leadCollection`
            // were both written on every converted booking and read by
            // nothing — so the one link back to where the customer
            // started was stored and never shown.
            if (b.leadId.isNotEmpty)
              DetailRow(
                  b.leadCollection == 'bookings'
                      ? 'From website booking'
                      : 'From lead',
                  b.leadId),
            if (b.requestRef.isNotEmpty) DetailRow('Request', b.requestRef),
            if (b.quotationNumber.isNotEmpty)
              DetailRow('Quotation', b.quotationNumber),
            if (b.invoiceNumber.isNotEmpty)
              DetailRow('Invoice', b.invoiceNumber),
            DetailRow('Sold to',
                b.isB2b ? 'Travel agent (B2B)' : 'Direct customer (B2C)'),
            if (b.notes.isNotEmpty) DetailRow('Notes', b.notes),
          ]),
        ),
      );

  Widget _timeline(ConfirmedBooking b) => _Timeline(number: b.number);

  Future<void> _editComponent(BuildContext context, BookingRepo repo,
      ConfirmedBooking b, BookingComponent? existing,
      {bool showCosts = false, WidgetRef? ref, String kind = 'flight'}) async {
    // The write runs INSIDE the dialog (via onSave) and the dialog
    // closes only when it lands. Before, the dialog popped first
    // and this write ran unguarded — a failure left the operator
    // looking at a closed dialog and an unchanged booking, with no
    // message anywhere.
    // A new service takes a cost from whoever may add one. A service
    // already there shows its cost only to a login that may see it, and
    // lets it be typed by one that may add (none yet) or edit.
    final me = ref?.read(staffSelfProvider).value;
    // One costing mechanism: a service whose costing is already
    // posted to the vendor (from the invoice, Booking CRM or
    // posting) is not costed again here — it is edited on the
    // invoice, and every surface then shows the same figure.
    final alreadyPosted = existing != null &&
        ref
                ?.read(bookingCostsProvider)
                .value?[b.number]
                ?.links[existing.id]
                ?.posted ==
            true;
    showCosts = existing == null
        ? canCost(me, 'add')
        : showCosts &&
            !alreadyPosted &&
            canCost(me, existing.costPkr > 0 ? 'edit' : 'add');
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ComponentEditor(
        existing: existing,
        initialKind: kind,
        b2b: b.partyType == 'b2b',
        nextId: 'c${b.components.length + 1}',
        showCosts: showCosts,
        flightNumbers: flightNumberChoices(b),
        onSave: (saved) async {
          // The cost goes to the server's costing record, never onto
          // the booking the desks read: in rupees, and as typed in
          // SAR or USD with the rate used.
          Future<void> keepCost([String? id]) async {
            if (!showCosts || ref == null) return;
            final f = saved.fields;
            final fx = '${f['costCurrency'] ?? ''}'.isEmpty
                ? null
                : (
                    currency: '${f['costCurrency']}',
                    amount: '${f['costFx']}',
                    rate: '${f['costRate']}',
                  );
            final was = existing?.fields ?? const <String, dynamic>{};
            if (existing != null &&
                saved.costPkr == existing.costPkr &&
                '${was['costFx'] ?? ''}' == '${f['costFx'] ?? ''}' &&
                '${was['costRate'] ?? ''}' == '${f['costRate'] ?? ''}') {
              return;
            }
            if (existing == null && saved.costPkr <= 0) return;
            await ref
                .read(bookingCostsApiProvider)
                .setComponentCost(b.number, id ?? saved.id, saved.costPkr,
                    fx: fx);
            ref.invalidate(bookingCostsProvider);
          }

          if (existing == null) {
            // The cost follows the id the booking gave the service,
            // which is not always the one the form guessed.
            final after = await repo.addComponent(b, saved);
            final had = {for (final c in b.components) c.id};
            final added = after.components
                .where((c) => !had.contains(c.id))
                .lastOrNull;
            await keepCost(added?.id ?? saved.id);
            return;
          }
          await keepCost();
          await repo.updateComponent(b, saved);
          if (saved.supplierRef != existing.supplierRef) {
            await syncHotelConfirmation(b.number);
          }
        },
      ),
    );
  }

  Future<void> _cancel(
      BuildContext context, BookingRepo repo, ConfirmedBooking b) async {
    final reason = TextEditingController();
    final penalty = TextEditingController(text: '0');
    final refund = TextEditingController(text: '0');
    // Parsed inside the dialog, before it closes: a comma-typed
    // "25,000" used to reach `int.tryParse ?? 0` after the pop and
    // the refund obligation silently became Rs 0.
    num penaltyPkr = 0;
    num refundDuePkr = 0;
    String? error;
    final go = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Cancel this booking?'),
          content: SingleChildScrollView(child: SizedBox(
            width: dialogWidth(context, 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'The booking stops being chased and drops off every board '
                  '— except the refund list, which is the point of asking '
                  'these two numbers.',
                  style: AppType.bodySmall()),
              const SizedBox(height: AppSpace.md),
              TextField(
                  controller: reason,
                  decoration: const InputDecoration(
                      labelText: 'Reason', isDense: true)),
              const SizedBox(height: AppSpace.sm),
              MoneyField(
                label: 'Supplier penalty (PKR)',
                controller: penalty,
                hintText: 'e.g. 25,000',
              ),
              const SizedBox(height: AppSpace.sm),
              MoneyField(
                label: 'Refund owed to the customer (PKR)',
                controller: refund,
                hintText: 'e.g. 25,000',
              ),
              Text(
                  'Zero is a real answer. Leaving it blank '
                  'is how a refund goes unpaid.',
                  style: AppType.bodySmall(color: cc.textTertiary)),
              if (error != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: AppSpace.sm),
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.sm, vertical: 8),
                  decoration: BoxDecoration(
                    color: cc.error.withValues(alpha: .08),
                    border: Border.all(
                        color: cc.error.withValues(alpha: .45)),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(children: [
                    Icon(Icons.error_outline, size: 16, color: cc.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(error!,
                          style: AppType.bodySmall(color: cc.error)
                              .copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
            ]),
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep it')),
            FilledButton(
                style:
                    FilledButton.styleFrom(backgroundColor: cc.error),
                onPressed: () {
                  // A cancellation with no reason is a refund
                  // decision nobody can reconstruct later — the
                  // same rule the task waiver already follows.
                  if (reason.text.trim().isEmpty) {
                    setLocal(() => error =
                        'Say why this booking is being cancelled. '
                        'It is recorded against your name.');
                    return;
                  }
                  final p = parseMoneyInput(penalty.text);
                  if (!p.isValid) {
                    setLocal(() =>
                        error = 'Supplier penalty: ${p.error}');
                    return;
                  }
                  final r = parseMoneyInput(refund.text);
                  if (!r.isValid) {
                    setLocal(() => error =
                        'Refund owed to the customer: ${r.error}');
                    return;
                  }
                  penaltyPkr = p.value ?? 0;
                  refundDuePkr = r.value ?? 0;
                  Navigator.pop(context, true);
                },
                child: const Text('Cancel booking')),
          ],
        ),
      ),
    );
    // N-12 (close-out): read the reason before disposing.
    final reasonText = reason.text.trim();
    reason.dispose();
    penalty.dispose();
    refund.dispose();
    if (go != true || !context.mounted) return;
    // Guarded: a failed write now says so instead of dying as an
    // unhandled async error after the dialog closed.
    await runGuarded(
      context,
      () => repo.cancel(
        b,
        reason: reasonText,
        penaltyPkr: penaltyPkr,
        refundDuePkr: refundDuePkr,
      ),
      success: 'Booking ${b.number} cancelled.',
    );
  }

  Future<void> _revert(BuildContext context, WidgetRef ref,
      ConfirmedBooking b,
      {required bool invoiceCancelled}) async {
    final reason = await showRevertCancellationDialog(context, b,
        invoiceCancelled: invoiceCancelled);
    if (reason == null || !context.mounted) return;
    final revert = ref.read(bookingRevertProvider);
    await runGuarded(
      context,
      () async {
        await revert(b.number, reason: reason);
      },
      success: 'Cancellation reverted. Booking ${b.number} is live again.',
    );
  }
}

/// The revert confirmation (owner, 25 Dec 2026), in English like the
/// rest of the system: who cancelled it, when, why, the penalty and
/// the refund; what reverting does and does not do; the two warnings
/// that matter — a refund already paid back does not return, and an
/// invoice cancelled separately in accounts is not restored. The
/// reason is required and recorded against the operator's name.
/// Answers the reason, or null when the operator backs out.
Future<String?> showRevertCancellationDialog(
    BuildContext context, ConfirmedBooking b,
    {required bool invoiceCancelled}) async {
  final c = b.cancellation;
  // The stage it returns to, by the same pure change the tests
  // assert; the server applies it to the fresh document.
  final restored = switch (withRevertCancellation(b, allowed: true)) {
    FreshNext(:final next) => next.stage,
    FreshRefused() => BookingStage.confirmed,
  };
  final refundPaid = c.refundDuePkr > 0 && c.refundPaidAt != null;
  final reason = TextEditingController();
  String? error;
  final go = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('Revert this cancellation?'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: dialogWidth(context, 440),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    [
                      'Cancelled'
                          '${c.by.isEmpty ? '' : ' by ${c.by}'}'
                          '${c.at == null ? '' : ' on ${DateFormat('d MMM yyyy').format(c.at!.toLocal())}'}'
                          '${c.reason.isEmpty ? '' : ' — ${c.reason}'}.',
                      if (c.penaltyPkr > 0)
                        'Supplier penalty ${rs(c.penaltyPkr)}.',
                      if (c.refundDuePkr > 0)
                        'Refund due ${rs(c.refundDuePkr)}'
                            '${refundPaid ? ', already paid back' : ''}.',
                    ].join(' '),
                    style: AppType.bodySmall(),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'The booking returns to ${restored.label}. Its '
                    'alerts and tasks go live again and the refund '
                    'chase stops. The invoice and the ledger are not '
                    'changed — cancelling never touched them, and '
                    'neither does reverting. The cancellation stays '
                    'in the booking history.',
                    style: AppType.bodySmall(),
                  ),
                  if (refundPaid) ...[
                    const SizedBox(height: AppSpace.sm),
                    _revertWarning(
                        'The refund of ${rs(c.refundDuePkr)} was '
                        'already paid back. Reverting does not bring '
                        'that money back — accounts must collect it '
                        'again.'),
                  ],
                  if (invoiceCancelled) ...[
                    const SizedBox(height: AppSpace.sm),
                    _revertWarning(
                        'Invoice ${b.invoiceNumber} is cancelled in '
                        'accounts. Reverting this booking does not '
                        'restore it.'),
                  ],
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    key: const ValueKey('revert-reason'),
                    controller: reason,
                    decoration: const InputDecoration(
                        labelText: 'Reason for reverting', isDense: true),
                  ),
                  if (error != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: AppSpace.sm),
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm, vertical: 8),
                      decoration: BoxDecoration(
                        color: cc.error.withValues(alpha: .08),
                        border: Border.all(
                            color: cc.error.withValues(alpha: .45)),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Row(children: [
                        Icon(Icons.error_outline,
                            size: 16, color: cc.error),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(error!,
                              style: AppType.bodySmall(color: cc.error)
                                  .copyWith(fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep it cancelled')),
          FilledButton.icon(
            key: const ValueKey('revert-confirm'),
            icon: const Icon(Icons.undo, size: 16),
            label: const Text('Revert cancellation'),
            onPressed: () {
              if (reason.text.trim().isEmpty) {
                setLocal(() => error =
                    'Say why this cancellation is being reverted. '
                    'It is recorded against your name.');
                return;
              }
              Navigator.pop(context, true);
            },
          ),
        ],
      ),
    ),
  );
  final reasonText = reason.text.trim();
  // After the exit animation: disposing now leaves the closing
  // dialog building a TextField on a dead controller.
  Future<void>.delayed(const Duration(milliseconds: 400), reason.dispose);
  return go == true ? reasonText : null;
}

Widget _revertWarning(String text) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm, vertical: 8),
      decoration: BoxDecoration(
        color: cc.error.withValues(alpha: .08),
        border: Border.all(color: cc.error.withValues(alpha: .45)),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.warning_amber_outlined, size: 16, color: cc.error),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: AppType.bodySmall(color: cc.error)
                  .copyWith(fontWeight: FontWeight.w700)),
        ),
      ]),
    );

Color _stageColour(BookingStage s) => switch (s) {
      BookingStage.cancelled => cc.error,
      BookingStage.onHold => cc.textTertiary,
      BookingStage.completed || BookingStage.ready => cc.success,
      BookingStage.travelling => cc.ink500,
      _ => cc.gold700,
    };

String _when(DateTime utc) {
  final l = utc.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/'
      '${l.month.toString().padLeft(2, '0')} '
      '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}

class _ComponentTile extends StatelessWidget {
  const _ComponentTile(
      {required this.component,
      this.onTap,
      this.onVoucher,
      this.onUmrahVoucher,
      this.onEmailVoucher,
      this.onImportTravellers,
      this.deskStatus = '',
      this.passLabel = '',
      this.onPass,
      this.voucher});

  /// "Passed by …" when the CEO or Admin Manager passed this status.
  final String passLabel;

  /// Passes the red status, or takes the pass back when already passed.
  final VoidCallback? onPass;

  /// What the check-in or transport desk marked ('' when nothing).
  final String deskStatus;
  final BookingComponent component;
  final VoidCallback? onImportTravellers;
  final VoidCallback? onTap;
  final VoidCallback? onVoucher;
  final VoidCallback? onUmrahVoucher;
  final VoidCallback? onEmailVoucher;

  /// The voucher already issued for this service, if there is one.
  final ({String number, String issuedAt})? voucher;

  @override
  Widget build(BuildContext context) {
    final c = component;
    final spec = bookingSpecFor(c.kind);
    final summary = [
      for (final f in spec.summaryFields)
        if ((c.fields[f.key] ?? '').toString().trim().isNotEmpty)
          '${c.fields[f.key]}',
    ].join(' · ');
    // The hour as it was picked, which is the hour the voucher prints,
    // on whatever device this row is read.
    final at = pickedClockShown(c.kind, c.fields, c.startAt, c.endAt);
    final names = namesFromTravellersText([c.fields['travellers']]);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final actions = <Widget>[
        if (onPass != null)
          TextButton(
            key: ValueKey('status-pass-${c.id}'),
            style: TextButton.styleFrom(
                foregroundColor:
                    passLabel.isEmpty ? cc.success : cc.textSecondary),
            onPressed: onPass,
            child: Text(passLabel.isEmpty ? 'Pass' : 'Undo pass',
                style: const TextStyle(fontSize: 11.5)),
          ),
        if (onVoucher != null)
          TextButton.icon(
            onPressed: onVoucher,
            icon: Icon(
                voucher == null ? Icons.post_add : Icons.open_in_new,
                size: 14),
            label: Text(
                voucher == null ? 'Voucher' : voucher!.number,
                style: const TextStyle(fontSize: 11)),
          ),
        if (onUmrahVoucher != null)
          IconButton(
            key: ValueKey('umrah-voucher-${component.id}'),
            tooltip: 'Umrah voucher for this service',
            visualDensity: VisualDensity.compact,
            onPressed: onUmrahVoucher,
            icon: const Icon(Icons.mosque_outlined, size: 16),
          ),
        if (onEmailVoucher != null)
          IconButton(
            tooltip: 'Send voucher by email',
            visualDensity: VisualDensity.compact,
            onPressed: onEmailVoucher,
            icon: const Icon(Icons.outgoing_mail, size: 16),
          ),
        if (onTap != null)
          const Tooltip(
              message: 'Edit this service',
              child: Icon(Icons.edit_outlined, size: 15)),
    ];
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      // The name and its pills in a Row ran past a phone (20–24 px on
      // every line at 390); a Wrap takes a second line.
      title: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
        Text(componentServiceLabel(c),
            style: AppType.h3().copyWith(fontSize: 13.5)),
        StatusPill(
            key: ValueKey('service-status-${c.id}'),
            passLabel.isNotEmpty && !c.isConfirmed
                ? '${c.status.label} · PASSED'
                : c.status.label,
            c.isConfirmed || passLabel.isNotEmpty
                ? cc.success
                : c.confirmationUnproven
                    ? cc.error
                    : cc.gold700),
        if (deskStatus.isNotEmpty)
          StatusPill(
              key: ValueKey('service-desk-status-${c.id}'),
              c.kind == 'hotel'
                  ? 'Check-in desk: $deskStatus'
                  : 'Transport desk: $deskStatus',
              cc.info),
      ]),
      subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
        [
          if (summary.isNotEmpty)
            summary
          // A service made from an invoice line carries the line.
          else if ('${c.fields['title'] ?? ''}'.trim().isNotEmpty)
            '${c.fields['title']}',
          if (c.supplierRef.isNotEmpty) '${spec.refLabel}: ${c.supplierRef}',
          if (c.supplierName.isNotEmpty) c.supplierName,
          // A transfer's hour is the clock at the pick-up place (Jeddah,
          // Makkah), never Pakistan time. "PKT" beside it invited the
          // desk to convert an hour that must be passed on as it is.
          if (at.start != null)
            '${spec.startLabel} ${_when(at.start!)} '
                '${c.kind == 'transport' ? 'local time' : c.tzLabel}',
          if (at.end != null)
            '${spec.endLabel} ${_when(at.end!)}',
        ].join(' · '),
        style: AppType.bodySmall().copyWith(fontSize: 11.5),
            ),
            if (passLabel.isNotEmpty)
              Text(passLabel,
                  style: AppType.bodySmall(color: cc.success)
                      .copyWith(fontSize: 11.5)),
            if (names.isNotEmpty)
              Text('Travellers: ${names.join(', ')}',
                  style: AppType.bodySmall(color: cc.textSecondary)
                      .copyWith(fontSize: 11.5)),
            if (onImportTravellers != null)
              TextButton.icon(
                key: ValueKey('service-import-travellers-${c.id}'),
                style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                icon: const Icon(Icons.group_add_outlined, size: 14),
                label: const Text('Import from traveller list',
                    style: TextStyle(fontSize: 11.5)),
                onPressed: onImportTravellers,
              ),
            if (narrow && actions.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                    spacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions),
              ),
          ]),
      // On a phone the trailing buttons took the width and the name
      // was left one letter to a line; there they go under the words.
      trailing: narrow
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: actions),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile(
      {required this.task, required this.now, this.asked = true, this.onSet});
  final BookingTask task;
  final DateTime now;

  /// False for the work of a cancelled service: listed, never red.
  final bool asked;
  final void Function(TaskState state, String reason)? onSet;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final overdue = asked && t.isOverdue(now);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Checkbox(
        value: t.state == TaskState.done,
        onChanged: onSet == null
            ? null
            : (v) => onSet!(
                v == true ? TaskState.done : TaskState.pending, ''),
      ),
      title: Text(t.title,
          style: AppType.body().copyWith(
            fontSize: 13,
            decoration: t.state == TaskState.done
                ? TextDecoration.lineThrough
                : null,
            color: t.state == TaskState.waived
                ? cc.textTertiary
                : null,
          )),
      subtitle: Text(
        [
          if (t.blocking && asked) 'blocks travel',
          if (!asked) 'not needed now',
          if (t.dueAt != null)
            'due ${_when(t.dueAt!)}${t.dueOverridden ? " (set by hand)" : ""}',
          if (overdue) 'OVERDUE',
          if (t.state == TaskState.waived && t.waivedReason.isNotEmpty)
            'not required — ${t.waivedReason}',
          // `doneAt` and `doneBy` are written by every tick and were
          // shown nowhere, so "who signed this off, and when" — the
          // only question anyone asks about a completed task — had no
          // answer in the console that recorded it.
          if (t.state == TaskState.done && t.doneAt != null)
            'done ${_when(t.doneAt!)}'
                '${t.doneBy.isNotEmpty ? " by ${t.doneBy}" : ""}',
          if (t.state == TaskState.done &&
              t.doneAt == null &&
              t.doneBy.isNotEmpty)
            'done by ${t.doneBy}',
          if (t.state == TaskState.blocked) 'blocked',
          if (t.owner.isNotEmpty) t.owner,
        ].join(' · '),
        style: AppType.bodySmall(
                color: overdue ? cc.error : cc.textTertiary)
            .copyWith(fontSize: 10.5),
      ),
      trailing: onSet == null
          ? null
          : PopupMenuButton<TaskState>(
              tooltip: 'Change state',
              icon: const Icon(Icons.more_horiz, size: 16),
              itemBuilder: (_) => [
                for (final s in TaskState.values)
                  PopupMenuItem(value: s, child: Text(s.label)),
              ],
              onSelected: (s) async {
                var reason = '';
                if (s == TaskState.waived) {
                  // A waiver with no reason is a tick pretending to be a
                  // decision, and the difference is what a dispute turns
                  // on. So it is asked for, and the state does not
                  // change without it.
                  reason = await _askReason(context) ?? '';
                  if (reason.trim().isEmpty) return;
                }
                onSet!(s, reason);
              },
            ),
    );
  }

  Future<String?> _askReason(BuildContext context) async {
    final c = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Why is this not required?'),
          content: SingleChildScrollView(child: SizedBox(
            width: dialogWidth(context, 380),
            child: TextField(
              controller: c,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Reason',
                helperText: 'Recorded against your name. Without one this '
                    'is indistinguishable from having done the work.',
                helperMaxLines: 2,
              ),
            ),
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, c.text.trim()),
                child: const Text('Mark not required')),
          ],
        ),
      );
    } finally {
      c.dispose();
    }
  }
}

/// The audit trail, newest first.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.number});
  final String number;

  @override
  Widget build(BuildContext context) {
    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Text('HISTORY', style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('confirmedBookings')
                .doc(number)
                .collection('timeline')
                .orderBy('at', descending: true)
                .limit(40)
                .snapshots(),
            builder: (context, snap) {
              // An errored stream never gets data — without this
              // branch a denied read spun "Loading…" for ever.
              if (snap.hasError) {
                return Text(
                    'The history could not be loaded. ${snap.error}',
                    style: AppType.bodySmall(color: cc.error));
              }
              if (!snap.hasData) {
                return Text('Loading…', style: AppType.bodySmall());
              }
              if (snap.data!.docs.isEmpty) {
                return Text('Nothing yet.', style: AppType.bodySmall());
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final d in snap.data!.docs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        [
                          _stamp(d.data()['at'] as String? ?? ''),
                          d.data()['what'] as String? ?? '',
                          if ((d.data()['detail'] as String? ?? '')
                              .isNotEmpty)
                            d.data()['detail'] as String,
                          if ((d.data()['by'] as String? ?? '').isNotEmpty)
                            '— ${d.data()['by']}',
                        ].join(' · '),
                        style: AppType.bodySmall().copyWith(fontSize: 11),
                      ),
                    ),
                ],
              );
            },
          ),
        ]),
      ),
    );
  }

  String _stamp(String iso) {
    final t = DateTime.tryParse(iso);
    return t == null ? '' : _when(t);
  }
}

/// The flight numbers already on [b]'s air-ticket lines, which a
/// transfer's "Copy flight number" offers (design 5.11.4): the outbound
/// and the return number of every flight and group-ticket line, in
/// line order, trimmed, each value once (the first is kept). Pure, so a
/// test reaches it without the editor.
List<({String label, String value})> flightNumberChoices(ConfirmedBooking b) {
  final out = <({String label, String value})>[];
  for (final c in b.components) {
    if (c.kind != 'flight' && c.kind != 'groupTicket') continue;
    final line = '${bookingSpecFor(c.kind).label} ${c.id}';
    for (final (key, way) in const [
      ('flightNo', 'outbound'),
      ('returnFlightNo', 'return'),
    ]) {
      final value = '${c.fields[key] ?? ''}'.trim();
      if (value.isEmpty || out.any((o) => o.value == value)) continue;
      out.add((label: '$value · $way · $line', value: value));
    }
  }
  return out;
}

/// Add or edit one service, rendered entirely from its spec.
class _ComponentEditor extends StatefulWidget {
  const _ComponentEditor(
      {this.existing,
      required this.nextId,
      this.showCosts = false,
      this.flightNumbers = const [],
      this.initialKind = 'flight',
      this.b2b = false,
      required this.onSave});

  /// An agent's booking: the rate picker opens on the B2B rate.
  final bool b2b;

  /// The service a new line opens on.
  final String initialKind;
  final BookingComponent? existing;
  final String nextId;

  /// The booking's flight numbers ([flightNumberChoices]). A transfer's
  /// Flight number field offers them through "Copy flight number"; the
  /// copy is a one-off value that does not follow later changes to the
  /// flight.
  final List<({String label, String value})> flightNumbers;

  /// The write, run before the dialog closes. Throwing keeps the
  /// dialog open with the reason shown — a closed dialog must mean
  /// the save landed.
  final Future<void> Function(BookingComponent) onSave;

  /// Behind `accounts.costing`. When false the cost input is not drawn
  /// and the stored figure is carried through untouched — hidden is not
  /// the same as zeroed, and a desk editing a room type must not wipe
  /// the cost the owner typed.
  final bool showCosts;

  @override
  State<_ComponentEditor> createState() => _ComponentEditorState();
}

class _ComponentEditorState extends State<_ComponentEditor> {
  late String _kind = widget.existing?.kind ?? widget.initialKind;
  late String _supplierId = widget.existing?.supplierId ?? '';
  String _sellProblem = '';
  String _costProblem = '';
  int _fxEpoch = 0;

  /// How each price was worked out (basis, rate, quantities), as saved.
  Map<String, String> _basisOf(String p) => {
        for (final e
            in (widget.existing?.fields ?? const <String, dynamic>{}).entries)
          if (e.key.startsWith('${p}Basis_'))
            e.key.substring(p.length + 6): '${e.value}',
      };
  late Map<String, String> _sellBasis = _basisOf('sell');
  late Map<String, String> _costBasis = _basisOf('cost');
  Map<String, int> get _counts => pricingCounts(
      start: _start,
      end: _end,
      fields: {for (final e in _fields.entries) e.key: e.value.text},
      pax: int.tryParse(_pax.text.trim()) ?? 0);
  FxPrice? _fxOf(String k) {
    final f = widget.existing?.fields ?? const {};
    final c = '${f['${k}Currency'] ?? ''}';
    return c.isEmpty
        ? null
        : (currency: c, amount: '${f['${k}Fx'] ?? ''}', rate: '${f['${k}Rate'] ?? ''}');
  }

  late FxPrice? _sellFx = _fxOf('sell');
  late FxPrice? _costFx = _fxOf('cost');
  late ComponentStatus _status =
      widget.existing?.status ?? ComponentStatus.requested;
  late final _ref =
      TextEditingController(text: widget.existing?.supplierRef ?? '');
  late final _supplier =
      TextEditingController(text: widget.existing?.supplierName ?? '');
  late final _cost = TextEditingController(
      text: '${widget.existing?.costPkr ?? 0}');
  late final _sell = TextEditingController(
      text: '${widget.existing?.sellPkr ?? 0}');
  late final _pax =
      TextEditingController(text: '${widget.existing?.pax ?? 0}');
  // What the two date rows open on. For a transfer or a group ticket
  // saved from another time zone that is the hour picked there, not
  // the same moment on this device's clock.
  late final _opened = pickedClockShown(
      widget.existing?.kind ?? '',
      widget.existing?.fields ?? const {},
      widget.existing?.startAt,
      widget.existing?.endAt);
  late DateTime? _start = _opened.start;
  late DateTime? _end = _opened.end;
  late final Map<String, TextEditingController> _fields = {};
  late final Map<String, String> _choices = {};
  late List<BookingDeadline> _deadlines =
      [...?widget.existing?.deadlines];
  String _error = '';
  bool _saving = false;
  final _scroll = ScrollController();

  void _showError(String message) {
    setState(() => _error = message);
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut);
    }
  }

  @override
  void initState() {
    super.initState();
    _hydrate();
  }

  void _hydrate() {
    for (final f in bookingSpecFor(_kind).fields) {
      final v = '${widget.existing?.fields[f.key] ?? ''}';
      if (f.kind == BookingFieldKind.choice) {
        // Only a value the spec still offers — a stored choice the
        // spec has since dropped would sit outside the dropdown's
        // items and Flutter asserts on it (same guard as
        // BookingFieldInputs).
        // Nothing stored stays nothing: the first choice was written as
        // an answer nobody gave.
        _choices[f.key] = f.choices.contains(v) ? v : '';
      } else {
        _fields.putIfAbsent(f.key, () => TextEditingController(text: v));
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final c in [..._fields.values, _ref, _supplier, _cost, _sell, _pax]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = bookingSpecFor(_kind);
    return AlertDialog(
      title: Text(widget.existing == null
          ? 'Add a service'
          : 'Edit ${spec.label.toLowerCase()}'),
      content: SizedBox(
        width: dialogWidth(context, 520),
        child: SingleChildScrollView(
          controller: _scroll,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_error.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: AppSpace.sm),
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
            Align(
              alignment: Alignment.centerLeft,
              child: Text('SERVICE & SUPPLIER',
                  style: AppType.eyebrow(color: cc.textTertiary)),
            ),
            const SizedBox(height: AppSpace.sm),
            if (widget.existing == null)
              DropdownButtonFormField<String>(
                initialValue: _kind,
                decoration: const InputDecoration(
                    labelText: 'Service', isDense: true),
                items: [
                  for (final e in kBookingSpecs.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value.label)),
                ],
                onChanged: (v) => setState(() {
                  _kind = v ?? 'other';
                  _fields.clear();
                  _choices.clear();
                  _hydrate();
                }),
              ),
            DropdownButtonFormField<ComponentStatus>(
              initialValue: _status,
              decoration: const InputDecoration(
                  labelText: 'Status with the supplier',
                  helperText: 'Confirmed needs a reference below — a tick '
                      'with nothing behind it is not a booking.',
                  helperMaxLines: 2,
                  isDense: true),
              items: [
                for (final s in ComponentStatus.values)
                  DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (v) =>
                  setState(() => _status = v ?? ComponentStatus.draft),
            ),
            TextField(
                controller: _ref,
                decoration: InputDecoration(
                    labelText: spec.refLabel, isDense: true)),
            VendorField(
                controller: _supplier,
                service: _kind,
                onPicked: (id) => _supplierId = id),
            _dateRow(spec.startLabel, _start,
                (d) => setState(() => _start = d)),
            if (spec.wantsEnd)
              _dateRow(spec.endLabel, _end, (d) => setState(() => _end = d)),
            // Priced in SAR or USD: typed in it, converted at the
            // day's rate, both kept on the service.
            if (widget.showCosts)
              FxConvert(
                  what: 'Cost',
                  onProblem: (p) => _costProblem = p,
                  pkr: _cost,
                  initial: _costFx,
                  kind: _kind,
                  rateCost: true,
                  counts: _counts,
                  initialBasis: _costBasis,
                  onBasis: (b) => _costBasis = b,
                  onChanged: (p) => setState(() {
                        _costFx = p;
                        _fxEpoch++;
                      })),
            FxConvert(
                what: 'Selling',
                onProblem: (p) => _sellProblem = p,
                pkr: _sell,
                initial: _sellFx,
                kind: _kind,
                rateB2b: widget.b2b,
                // A hotel rate names the hotel: the form takes it.
                onRatePicked: (r) => setState(() {
                      for (final (to, from) in const [
                        ('hotelName', 'name'),
                        ('city', 'city'),
                        ('roomType', 'roomType'),
                        ('mealPlan', 'mealPlan'),
                      ]) {
                        final v = '${r.row[from] ?? ''}'.trim();
                        if (r.tab == 'hotel' &&
                            v.isNotEmpty &&
                            _fields.containsKey(to)) {
                          _fields[to]!.text = v;
                        }
                      }
                    }),
                counts: _counts,
                initialBasis: _sellBasis,
                onBasis: (b) => _sellBasis = b,
                onChanged: (p) => setState(() {
                      _sellFx = p;
                      _fxEpoch++;
                    })),
            const SizedBox(height: 6),
            AdaptiveRow(spacing: AppSpace.sm, children: [
              Expanded(
                  child: TextField(
                      controller: _pax,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Travellers',
                          helperText: 'How many people travel on this service',
                          isDense: true))),
              if (widget.showCosts)
                Expanded(
                    key: ValueKey('cost-$_fxEpoch'),
                    // The shared money field: "150,000" parses as
                    // 150000 with a live preview. The old plain field
                    // fed `int.tryParse ?? 0` — a comma-typed cost
                    // saved as Rs 0 and the dialog closed over it.
                    child: MoneyField(
                        label: 'Cost (PKR)',
                        controller: _cost,
                        hintText: 'e.g. 150,000')),
              Expanded(
                  key: ValueKey('sell-$_fxEpoch'),
                  child: MoneyField(
                      label: 'Selling (PKR)',
                      controller: _sell,
                      hintText: 'e.g. 175,000')),
            ]),
            const SizedBox(height: AppSpace.md),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('SERVICE DETAILS',
                  style: AppType.eyebrow(color: cc.textTertiary)),
            ),
            const SizedBox(height: AppSpace.sm),
            for (final f in spec.fields) _field(f),
            const SizedBox(height: AppSpace.md),
            _deadlineEditor(),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save')),
      ],
    );
  }

  Widget _field(BookingField f) {
    if (f.kind == BookingFieldKind.choice) {
      return DropdownButtonFormField<String>(
        initialValue: _choices[f.key],
        decoration: InputDecoration(
            labelText: f.label,
            helperText: f.hint.isEmpty ? null : f.hint,
            helperMaxLines: 3,
            isDense: true),
        items: [
          if ((_choices[f.key] ?? '').isEmpty)
            const DropdownMenuItem(value: '', child: Text('Not chosen')),
          for (final c in f.choices)
            DropdownMenuItem(value: c, child: Text(c)),
        ],
        onChanged: (v) => setState(() => _choices[f.key] = v ?? ''),
      );
    }
    final input = TextField(
      controller: _fields[f.key],
      maxLines: f.kind == BookingFieldKind.longText ? 3 : 1,
      keyboardType: f.kind == BookingFieldKind.integer
          ? TextInputType.number
          : f.kind == BookingFieldKind.phone
              ? TextInputType.phone
              : TextInputType.text,
      // A count is digits only: "2+1" typed into Adults was saved as
      // text and the voucher could only leave the figure off.
      inputFormatters: f.kind == BookingFieldKind.integer
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      decoration: InputDecoration(
        labelText: f.label,
        helperText: f.hint.isEmpty ? null : f.hint,
        helperMaxLines: 3,
        isDense: true,
      ),
    );
    if (f.key == 'travellers') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          input,
          RegisterNamesButton(
              names: _fields[f.key]!,
              onPicked: (picked) => setState(() {
                    void put(String key, String v) {
                      final c = _fields[key];
                      if (c != null && c.text.trim().isEmpty && v.isNotEmpty) {
                        c.text = v;
                      }
                    }

                    put('passportNumber', picked.first.passportNumber);
                    put('passportExpiry', picked.first.passportExpiry);
                    put('nationality', picked.first.nationality);
                  })),
        ],
      );
    }
    // A transfer's flight number, copied from the booking's own air
    // tickets (design 5.11.4).
    if (_kind != 'transport' ||
        f.key != 'flightNo' ||
        widget.flightNumbers.isEmpty) {
      return input;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        input,
        Builder(
          builder: (button) => TextButton.icon(
            icon: const Icon(Icons.content_copy_outlined, size: 15),
            label: const Text('Copy flight number'),
            onPressed: () => _copyFlightNumber(button, _fields[f.key]),
          ),
        ),
      ],
    );
  }

  /// "Copy flight number": one choice fills the field; several open a
  /// menu at the button and the chosen one fills it. The value is
  /// copied once and does not follow later changes to the flight.
  Future<void> _copyFlightNumber(
      BuildContext button, TextEditingController? field) async {
    final choices = widget.flightNumbers;
    if (field == null || choices.isEmpty) return;
    if (choices.length == 1) {
      field.text = choices.single.value;
      return;
    }
    final box = button.findRenderObject()! as RenderBox;
    final overlay = Navigator.of(button).overlay!.context.findRenderObject()!
        as RenderBox;
    final value = await showMenu<String>(
      context: button,
      position: RelativeRect.fromRect(
        Rect.fromPoints(
          box.localToGlobal(Offset.zero, ancestor: overlay),
          box.localToGlobal(box.size.bottomRight(Offset.zero),
              ancestor: overlay),
        ),
        Offset.zero & overlay.size,
      ),
      items: [
        for (final c in choices)
          PopupMenuItem<String>(value: c.value, child: Text(c.label)),
      ],
    );
    if (value == null || !mounted) return;
    field.text = value;
  }

  Widget _dateRow(
      String label, DateTime? value, void Function(DateTime?) onSet) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: AppType.bodySmall()),
      subtitle: Text(value == null ? 'Not set' : _when(value),
          style: AppType.body().copyWith(fontSize: 13)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (value != null)
          IconButton(
              tooltip: 'Clear',
              icon: const Icon(Icons.close, size: 15),
              onPressed: () => onSet(null)),
        IconButton(
          tooltip: 'Pick a date',
          icon: const Icon(Icons.calendar_today_outlined, size: 15),
          onPressed: () async {
            final d = await showDatePicker(
              context: context,
              firstDate: DateTime.now().subtract(const Duration(days: 365)),
              lastDate: DateTime.now().add(const Duration(days: 730)),
              initialDate: value?.toLocal() ?? DateTime.now(),
            );
            // `mounted` on the State, not on the shadowed dialog
            // context: this closure lives inside a StatefulBuilder, and
            // the analyzer cannot relate the two. Getting it wrong here
            // means a time picker opened on a disposed tree.
            if (d == null || !mounted) return;
            final t = await showTimePicker(
              context: context,
              initialTime: TimeOfDay.fromDateTime(value?.toLocal() ??
                  DateTime.now()),
            );
            onSet(DateTime(d.year, d.month, d.day, t?.hour ?? 0,
                    t?.minute ?? 0)
                .toUtc());
          },
        ),
      ]),
    );
  }

  /// Deadlines, typed. Never a note.
  ///
  /// "TTL Friday" in a free-text box is unqueryable, therefore
  /// unalertable, therefore invisible — which is the same as not having
  /// recorded it at all.
  Widget _deadlineEditor() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('DEADLINES', style: AppType.eyebrow(color: cc.textTertiary)),
        const SizedBox(width: 6),
        const InfoHint(
            'Stored as a moment, so the system can chase it. A hotel\'s '
            'free-cancellation deadline is quoted in the destination\'s '
            'clock — Makkah is two hours behind Lahore.'),
        const Spacer(),
        TextButton.icon(
          icon: const Icon(Icons.add, size: 15),
          label: const Text('Add'),
          onPressed: _addDeadline,
        ),
      ]),
      if (_deadlines.isEmpty)
        Text('None recorded.',
            style: AppType.bodySmall(color: cc.textSecondary)),
      for (final d in _deadlines)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text('${d.kind.label} — ${_when(d.shown)} ${d.tzLabel}',
              style: AppType.bodySmall()),
          trailing: IconButton(
            tooltip: 'Remove deadline',
            icon: const Icon(Icons.delete_outline, size: 15),
            onPressed: () => setState(() => _deadlines.remove(d)),
          ),
        ),
    ]);
  }

  Future<void> _addDeadline() async {
    var kind = DeadlineKind.ticketing;
    var tz = 'PKT';
    final picked = await showDialog<BookingDeadline>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Add a deadline'),
          content: SingleChildScrollView(child: SizedBox(
            width: dialogWidth(context, 380),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<DeadlineKind>(
                initialValue: kind,
                decoration: const InputDecoration(
                    labelText: 'What kind', isDense: true),
                items: [
                  for (final k in DeadlineKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
                ],
                onChanged: (v) =>
                    setLocal(() => kind = v ?? DeadlineKind.other),
              ),
              DropdownButtonFormField<String>(
                initialValue: tz,
                decoration: const InputDecoration(
                    labelText: 'Quoted in',
                    helperText: 'Whose clock the supplier gave it in.',
                    isDense: true),
                items: const [
                  DropdownMenuItem(value: 'PKT', child: Text('Pakistan')),
                  DropdownMenuItem(
                      value: 'KSA', child: Text('Saudi Arabia')),
                  DropdownMenuItem(value: 'UTC', child: Text('UTC')),
                ],
                onChanged: (v) => setLocal(() => tz = v ?? 'PKT'),
              ),
            ]),
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  firstDate: DateTime.now()
                      .subtract(const Duration(days: 30)),
                  lastDate:
                      DateTime.now().add(const Duration(days: 730)),
                  initialDate: DateTime.now(),
                );
                if (d == null || !context.mounted) return;
                final t = await showTimePicker(
                    context: context, initialTime: TimeOfDay.now());
                if (!context.mounted) return;
                Navigator.pop(
                  context,
                  // On the clock the supplier quoted, not this computer's.
                  BookingDeadline.quotedAt(
                    DateTime(d.year, d.month, d.day, t?.hour ?? 23,
                        t?.minute ?? 59),
                    kind: kind,
                    tzLabel: tz,
                  ),
                );
              },
              child: const Text('Pick the moment'),
            ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _deadlines = [..._deadlines, picked]);
  }

  Future<void> _save() async {
    // The one money parser for all three numbers. Empty still means
    // "none recorded" (0), as before — but an amount that cannot be
    // read now stops the save with the reason on screen instead of
    // storing Rs 0 under a dialog that closed as if it worked.
    final paxP = parseMoneyInput(_pax.text);
    if (!paxP.isValid) {
      _showError('Travellers: ${paxP.error}');
      return;
    }
    final costP = parseMoneyInput(_cost.text);
    if (!costP.isValid) {
      _showError('Cost (PKR): ${costP.error}');
      return;
    }
    final sellP = parseMoneyInput(_sell.text);
    if (!sellP.isValid) {
      _showError('Selling (PKR): ${sellP.error}');
      return;
    }
    // A foreign amount with no ROE has no rupee figure to save.
    final fxProblem = _sellProblem.isNotEmpty
        ? _sellProblem
        : (widget.showCosts ? _costProblem : '');
    if (fxProblem.isNotEmpty) {
      _showError(fxProblem);
      return;
    }
    // An end before its start is a negative stay nobody can chase —
    // the nights figure, the calendar and the travel roll-up all
    // read these two dates. Refuse it here, where it was typed.
    if (_start != null && _end != null && _end!.isBefore(_start!)) {
      final s = bookingSpecFor(_kind);
      _showError('${s.endLabel} is before ${s.startLabel}. '
          'Fix the dates — nothing was saved.');
      return;
    }
    // Required spec fields, the same rule the quick-add dialog
    // enforces: a component saved without its identifying fields
    // is a hole nobody can chase.
    final spec = bookingSpecFor(_kind);
    final missing = [
      for (final f in spec.fields)
        if (f.required &&
            (f.kind == BookingFieldKind.choice
                ? (_choices[f.key] ?? '').trim().isEmpty
                : (_fields[f.key]?.text ?? '').trim().isEmpty))
          f.label,
    ];
    if (missing.isNotEmpty) {
      _showError('${spec.label} still needs: ${missing.join(', ')}.');
      return;
    }
    // Dates left exactly as they opened keep what is already stored,
    // instants and clock text; once either is changed, both are saved
    // as this desk sees them. The rule is serviceDatesToStore's, where
    // a test can reach it.
    final existing = widget.existing;
    final dates = serviceDatesToStore(
      kind: _kind,
      typed: {
        for (final e in _fields.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
        for (final e in _choices.entries)
          if (e.value.trim().isNotEmpty) e.key: e.value,
      },
      stored: existing == null
          ? null
          : (
              startAt: existing.startAt,
              endAt: existing.endAt,
              fields: existing.fields,
            ),
      opened: _opened,
      start: _start,
      end: _end,
    );
    final c = BookingComponent(
      id: widget.existing?.id ?? widget.nextId,
      kind: _kind,
      status: _status,
      supplierId: _supplierId,
      supplierName: _supplier.text.trim(),
      supplierRef: _ref.text.trim(),
      startAt: dates.startAt,
      endAt: dates.endAt,
      pax: paxP.whole ?? 0,
      costPkr: costP.value ?? 0,
      sellPkr: sellP.value ?? 0,
      deadlines: _deadlines,
      fields: {
        ...fieldsWithoutBox(_kind, widget.existing?.fields ?? const {}),
        ...dates.fields,
        for (final e in _sellBasis.entries) 'sellBasis_${e.key}': e.value,
        for (final e in _costBasis.entries) 'costBasis_${e.key}': e.value,
        if (_sellFx != null) ...{
          'sellCurrency': _sellFx!.currency,
          'sellFx': _sellFx!.amount,
          'sellRate': _sellFx!.rate,
        },
        if (_costFx != null) ...{
          'costCurrency': _costFx!.currency,
          'costFx': _costFx!.amount,
          'costRate': _costFx!.rate,
        },
      },
      confirmedAt: _status == ComponentStatus.confirmed
          ? (widget.existing?.confirmedAt ?? DateTime.now().toUtc())
          : null,
    );
    // The write lands before the dialog closes. On failure the
    // dialog stays open, input intact, reason on screen.
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      await widget.onSave(c);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showError('Not saved — nothing was written. $e');
      return;
    }
    if (mounted) Navigator.pop(context);
  }
}

/// What the booking sold for: the invoice once there is one.
num _sold(BookingMoney m) => m.hasInvoice ? m.invoicedPkr : m.sellPkr;

/// The booking's cost: what is posted to vendors on its invoice once
/// anything is, else the estimate on its services.
num _cost(WidgetRef ref, ConfirmedBooking b, BookingMoney m) {
  if (!m.hasInvoice ||
      !canAllocateCosts(ref.watch(staffSelfProvider).value)) {
    return m.costPkr;
  }
  final posted = ledgerCostByInvoice(
          ref.watch(finTxnsProvider).value ?? const <FinTxn>[])[
      b.invoiceNumber] ??
      0;
  return posted > 0 ? posted : m.costPkr;
}

/// A sentence with a button after it; on a phone the button goes under
/// the sentence. Side by side at 390 the MONEY panel's "No invoice
/// raised yet…" was laid out one letter to a line beside "Raise
/// customer invoice", and at 360 the Row overflowed.
class _SentenceAndButton extends StatelessWidget {
  const _SentenceAndButton({required this.sentence, this.button});
  final Widget sentence;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final b = button;
    if (b == null) return sentence;
    if (MediaQuery.sizeOf(context).width >= 560) {
      return Row(children: [
        Expanded(child: sentence),
        const SizedBox(width: AppSpace.sm),
        b,
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      sentence,
      const SizedBox(height: AppSpace.sm),
      Align(alignment: Alignment.centerRight, child: b),
    ]);
  }
}
