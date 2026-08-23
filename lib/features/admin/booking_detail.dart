/// One booking, in full — and the only place `fields` is ever touched.
///
/// Every other reader in this module works from the COMMON component
/// fields (kind, status, supplier reference, start, end, pax,
/// deadlines). That is what lets a new service ship as a registry entry
/// without touching the board, the alert engine or the reports. This
/// screen is the deliberate exception: it renders whatever the spec
/// declares, so a new service gets its own form for free too.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/doc_numbers.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_invoices.dart' show showInvoiceEditor;
import 'admin_providers.dart';
import 'booking_costing.dart';
import 'booking_documents_panel.dart';
import 'booking_providers.dart';
import '../../data/admin_api.dart';
import 'booking_repo.dart';
import 'voucher_action.dart';
import 'widgets/admin_ui.dart';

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
    final b = async.value;
    if (b == null) {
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
                  : const Center(child: CircularProgressIndicator()),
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
    final showCosts = canSeeBookingCosts(me);
    final money = ref.watch(bookingMoneyProvider(b));
    final now = DateTime.now().toUtc();
    final repo = BookingRepo(FirebaseFirestore.instance, me?.email ?? '');

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.md, AppSpace.md, 0),
      title: _header(context, b, now),
      content: SizedBox(
        width: dialogWidth(context, 760),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _alerts(b, now),
              _money(context, ref, b, money, canManage, showCosts),
              if (showCosts) ...[
                const SizedBox(height: AppSpace.md),
                BookingCostingPanel(booking: b, canManage: canManage),
              ],
              const SizedBox(height: AppSpace.md),
              _components(context, ref, repo, b, canManage, showCosts),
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
            child: const Text('Cancel booking',
                style: TextStyle(color: AppColors.error)),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }

  Widget _header(BuildContext context, ConfirmedBooking b, DateTime now) {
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
            style: AppType.bodySmall(color: AppColors.textTertiary)),
        StatusPill(b.stage.label, _stageColour(b.stage)),
        if (b.isTravelReady)
          const StatusPill('READY TO TRAVEL', AppColors.success),
        if (days != null)
          StatusPill(
              days < 0
                  ? 'travelled'
                  : days == 0
                      ? 'TRAVELS TODAY'
                      : '$days days',
              days <= 2 && days >= 0 ? AppColors.error : AppColors.ink500),
      ]),
    ]);
  }

  /// What is wrong, at the top, before anything else.
  Widget _alerts(ConfirmedBooking b, DateTime now) {
    final lines = <(String, Color)>[];
    for (final t in b.overdueTasks(now)) {
      lines.add(('Overdue: ${t.title}', AppColors.error));
    }
    for (final c in b.components) {
      for (final d in c.deadlines) {
        final tier = d.tierAt(now);
        if (tier != AlertTier.critical && tier != AlertTier.high) continue;
        lines.add((
          '${d.kind.label} ${d.isPast(now) ? "PASSED" : "due"} '
              '${_when(d.at)} ${d.tzLabel}',
          tier == AlertTier.critical ? AppColors.error : AppColors.gold700,
        ));
      }
    }
    for (final c in b.unprovenConfirmations) {
      lines.add((
        '${bookingSpecFor(c.kind).label} is marked confirmed with no '
            'supplier reference — there is nothing to prove the booking '
            'exists.',
        AppColors.error,
      ));
    }
    if (b.cancellation.refundOutstanding) {
      lines.add((
        'Refund of PKR ${b.cancellation.refundDuePkr} is owed and has '
            'not been paid.',
        AppColors.error,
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
            Text('MONEY', style: AppType.eyebrow(color: AppColors.gold600)),
            const SizedBox(width: 6),
            const InfoHint(
                'These figures are read from the invoice and the ledger. '
                'The Booking CRM posts nothing of its own — a second '
                'posting path for one sale would double the revenue.'),
          ]),
          const SizedBox(height: AppSpace.sm),
          if (!m.hasInvoice)
            Row(children: [
              Expanded(
                child: Text(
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
                        AppType.bodySmall(color: AppColors.textSecondary)),
              ),
              if (canManage &&
                  (b.invoiceNumber.isEmpty ||
                      m.invoiceStatus == 'cancelled'))
                TextButton(
                  onPressed: () => showInvoiceEditor(
                    context,
                    ref,
                    prefillName: b.customerName,
                    prefillPhone: b.phone,
                    prefillDept: b.dept,
                    prefillItem: b.components
                        .map((c) => bookingSpecFor(c.kind).label)
                        .join(', '),
                  ),
                  child: const Text('Raise invoice'),
                ),
            ]),
          const SizedBox(height: AppSpace.sm),
          // Cost and margin are behind `accounts.costing`. The desk
          // sells; it does not need to know what we paid, and a margin
          // on a shared screen is one screenshot from the customer.
          // Selling, received and outstanding are never hidden — a desk
          // that cannot see what it sold something for cannot work.
          Wrap(spacing: AppSpace.lg, runSpacing: AppSpace.sm, children: [
            _fig('Selling', m.hasInvoice ? m.invoicedPkr : m.sellPkr),
            if (showCosts) _fig('Cost', m.costPkr),
            if (showCosts)
              _fig('Margin', m.marginPkr,
                  caption: '${(m.marginPct * 100).round()}%'),
            if (m.hasInvoice) _fig('Received', m.receivedPkr),
            if (m.hasInvoice)
              _fig('Outstanding', m.outstandingPkr,
                  colour: m.outstandingPkr > 0
                      ? AppColors.error
                      : AppColors.success),
          ]),
        ]),
      ),
    );
  }

  Widget _fig(String label, int pkr, {String? caption, Color? colour}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(),
            style: AppType.eyebrow(color: AppColors.textTertiary)
                .copyWith(fontSize: 9)),
        Text('PKR $pkr',
            style: AppType.h3(color: colour ?? AppColors.ink800)
                .copyWith(fontSize: 15)),
        if (caption != null)
          Text(caption,
              style: AppType.bodySmall(color: AppColors.textTertiary)
                  .copyWith(fontSize: 10)),
      ]);

  Widget _components(BuildContext context, WidgetRef ref, BookingRepo repo,
      ConfirmedBooking b, bool canManage, bool showCosts) {
    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(children: [
            Text('SERVICES',
                style: AppType.eyebrow(color: AppColors.gold600)),
            const Spacer(),
            if (canManage)
              TextButton.icon(
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Add service'),
                onPressed: () => _editComponent(context, repo, b, null),
              ),
          ]),
          if (b.components.isEmpty)
            Text(
                'Nothing recorded yet. Add the flight, hotel or visa that '
                'was actually booked — the checklist and the deadlines '
                'come with it.',
                style: AppType.bodySmall(color: AppColors.textSecondary)),
          for (final c in b.components)
            _ComponentTile(
              component: c,
              voucher: b.voucherFor(c.id),
              onTap: canManage
                  ? () => _editComponent(context, repo, b, c,
                      showCosts: showCosts)
                  : null,
              // The traveller needs one document per service, so the
              // button is here and not on the header: the Makkah hotel
              // must never be handed the Madinah voucher.
              onVoucher: canManage || b.voucherFor(c.id) != null
                  ? () => issueAndOpenVoucher(
                        context,
                        subject: '${b.number} · ${bookingSpecFor(c.kind).label}',
                        issue: () => issueBookingVoucher(b.number, c.id),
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
    final done = [for (final t in b.tasks) if (!t.isOpen) t];
    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Row(children: [
            Text('WORK', style: AppType.eyebrow(color: AppColors.gold600)),
            const SizedBox(width: 6),
            const InfoHint(
                'Readiness waits on the BLOCKING items only. A booking at '
                '92% with an unissued ticket is not 92% fine, so the '
                'percentage is decoration and the blockers are the '
                'answer.'),
            const Spacer(),
            Text('${(b.completion * 100).round()}% · ${b.blockers.length} '
                'blocking',
                style: AppType.bodySmall(color: AppColors.textTertiary)),
          ]),
          const SizedBox(height: AppSpace.sm),
          if (b.tasks.isEmpty)
            Text('Add a service and its checklist appears here.',
                style: AppType.bodySmall(color: AppColors.textSecondary)),
          for (final t in [...open, ...done])
            _TaskTile(
              task: t,
              now: now,
              onSet: canManage
                  ? (state, reason) =>
                      repo.setTask(b, t.code, state, waivedReason: reason)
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
                style: AppType.eyebrow(color: AppColors.gold600)),
            const SizedBox(height: AppSpace.sm),
            DetailRow('Name', b.customerName),
            DetailRow('Phone', b.phone),
            DetailRow('Email', b.email),
            DetailRow('Department', Department.byId(b.dept).label),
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
            if (b.notes.isNotEmpty) DetailRow('Notes', b.notes),
          ]),
        ),
      );

  Widget _timeline(ConfirmedBooking b) => _Timeline(number: b.number);

  Future<void> _editComponent(BuildContext context, BookingRepo repo,
      ConfirmedBooking b, BookingComponent? existing,
      {bool showCosts = false}) async {
    final saved = await showDialog<BookingComponent>(
      context: context,
      builder: (_) => _ComponentEditor(
        existing: existing,
        nextId: 'c${b.components.length + 1}',
        showCosts: showCosts,
      ),
    );
    if (saved == null) return;
    if (existing == null) {
      await repo.addComponent(b, saved);
    } else {
      await repo.updateComponent(b, saved);
    }
  }

  Future<void> _cancel(
      BuildContext context, BookingRepo repo, ConfirmedBooking b) async {
    final reason = TextEditingController();
    final penalty = TextEditingController(text: '0');
    final refund = TextEditingController(text: '0');
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this booking?'),
        content: SizedBox(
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
            TextField(
                controller: penalty,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Supplier penalty (PKR)', isDense: true)),
            TextField(
                controller: refund,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Refund owed to the customer (PKR)',
                    helperText: 'Zero is a real answer. Leaving it blank '
                        'is how a refund goes unpaid.',
                    helperMaxLines: 2,
                    isDense: true)),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep it')),
          FilledButton(
              style:
                  FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancel booking')),
        ],
      ),
    );
    if (go != true) return;
    await repo.cancel(
      b,
      reason: reason.text.trim(),
      penaltyPkr: int.tryParse(penalty.text.trim()) ?? 0,
      refundDuePkr: int.tryParse(refund.text.trim()) ?? 0,
    );
  }
}

Color _stageColour(BookingStage s) => switch (s) {
      BookingStage.cancelled => AppColors.error,
      BookingStage.onHold => AppColors.textTertiary,
      BookingStage.completed || BookingStage.ready => AppColors.success,
      BookingStage.travelling => AppColors.ink500,
      _ => AppColors.gold700,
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
      {required this.component, this.onTap, this.onVoucher, this.voucher});
  final BookingComponent component;
  final VoidCallback? onTap;
  final VoidCallback? onVoucher;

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
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      title: Row(children: [
        Flexible(
            child: Text(spec.label,
                style: AppType.h3().copyWith(fontSize: 13.5))),
        const SizedBox(width: 6),
        StatusPill(
            c.status.label,
            c.isConfirmed
                ? AppColors.success
                : c.confirmationUnproven
                    ? AppColors.error
                    : AppColors.gold700),
      ]),
      subtitle: Text(
        [
          if (summary.isNotEmpty) summary,
          if (c.supplierRef.isNotEmpty) '${spec.refLabel}: ${c.supplierRef}',
          if (c.supplierName.isNotEmpty) c.supplierName,
          if (c.startAt != null)
            '${spec.startLabel} ${_when(c.startAt!)} ${c.tzLabel}',
          if (c.endAt != null)
            '${spec.endLabel} ${_when(c.endAt!)}',
        ].join(' · '),
        style: AppType.bodySmall().copyWith(fontSize: 11.5),
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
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
        if (onTap != null) const Icon(Icons.edit_outlined, size: 15),
      ]),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.now, this.onSet});
  final BookingTask task;
  final DateTime now;
  final void Function(TaskState state, String reason)? onSet;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final overdue = t.isOverdue(now);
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
                ? AppColors.textTertiary
                : null,
          )),
      subtitle: Text(
        [
          if (t.blocking) 'blocks travel',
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
                color: overdue ? AppColors.error : AppColors.textTertiary)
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

  Future<String?> _askReason(BuildContext context) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Why is this not required?'),
        content: SizedBox(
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
        ),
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
          Text('HISTORY', style: AppType.eyebrow(color: AppColors.gold600)),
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

/// Add or edit one service, rendered entirely from its spec.
class _ComponentEditor extends StatefulWidget {
  const _ComponentEditor(
      {this.existing, required this.nextId, this.showCosts = false});
  final BookingComponent? existing;
  final String nextId;

  /// Behind `accounts.costing`. When false the cost input is not drawn
  /// and the stored figure is carried through untouched — hidden is not
  /// the same as zeroed, and a desk editing a room type must not wipe
  /// the cost the owner typed.
  final bool showCosts;

  @override
  State<_ComponentEditor> createState() => _ComponentEditorState();
}

class _ComponentEditorState extends State<_ComponentEditor> {
  late String _kind = widget.existing?.kind ?? 'flight';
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
  late DateTime? _start = widget.existing?.startAt;
  late DateTime? _end = widget.existing?.endAt;
  late final Map<String, TextEditingController> _fields = {};
  late final Map<String, String> _choices = {};
  late List<BookingDeadline> _deadlines =
      [...?widget.existing?.deadlines];

  @override
  void initState() {
    super.initState();
    _hydrate();
  }

  void _hydrate() {
    for (final f in bookingSpecFor(_kind).fields) {
      final v = '${widget.existing?.fields[f.key] ?? ''}';
      if (f.kind == BookingFieldKind.choice) {
        _choices[f.key] = v.isEmpty ? f.choices.first : v;
      } else {
        _fields.putIfAbsent(f.key, () => TextEditingController(text: v));
      }
    }
  }

  @override
  void dispose() {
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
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
            TextField(
                controller: _supplier,
                decoration: const InputDecoration(
                    labelText: 'Supplier', isDense: true)),
            _dateRow(spec.startLabel, _start,
                (d) => setState(() => _start = d)),
            if (spec.wantsEnd)
              _dateRow(spec.endLabel, _end, (d) => setState(() => _end = d)),
            Row(children: [
              Expanded(
                  child: TextField(
                      controller: _pax,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Travellers', isDense: true))),
              if (widget.showCosts) ...[
                const SizedBox(width: AppSpace.sm),
                Expanded(
                    child: TextField(
                        controller: _cost,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Cost (PKR)', isDense: true))),
              ],
              const SizedBox(width: AppSpace.sm),
              Expanded(
                  child: TextField(
                      controller: _sell,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Selling (PKR)', isDense: true))),
            ]),
            const SizedBox(height: AppSpace.sm),
            for (final f in spec.fields) _field(f),
            const SizedBox(height: AppSpace.md),
            _deadlineEditor(),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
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
          for (final c in f.choices)
            DropdownMenuItem(value: c, child: Text(c)),
        ],
        onChanged: (v) => setState(() => _choices[f.key] = v ?? ''),
      );
    }
    return TextField(
      controller: _fields[f.key],
      maxLines: f.kind == BookingFieldKind.longText ? 3 : 1,
      keyboardType: f.kind == BookingFieldKind.integer
          ? TextInputType.number
          : f.kind == BookingFieldKind.phone
              ? TextInputType.phone
              : TextInputType.text,
      decoration: InputDecoration(
        labelText: f.label,
        helperText: f.hint.isEmpty ? null : f.hint,
        helperMaxLines: 3,
        isDense: true,
      ),
    );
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
        Text('DEADLINES', style: AppType.eyebrow(color: AppColors.gold600)),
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
            style: AppType.bodySmall(color: AppColors.textSecondary)),
      for (final d in _deadlines)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text('${d.kind.label} — ${_when(d.at)} ${d.tzLabel}',
              style: AppType.bodySmall()),
          trailing: IconButton(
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
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Add a deadline'),
          content: SizedBox(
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
              const SizedBox(height: AppSpace.md),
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
                    BookingDeadline(
                      kind: kind,
                      at: DateTime(d.year, d.month, d.day, t?.hour ?? 23,
                              t?.minute ?? 59)
                          .toUtc(),
                      tzLabel: tz,
                    ),
                  );
                },
                child: const Text('Pick the moment'),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _deadlines = [..._deadlines, picked]);
  }

  void _save() {
    final c = BookingComponent(
      id: widget.existing?.id ?? widget.nextId,
      kind: _kind,
      status: _status,
      supplierName: _supplier.text.trim(),
      supplierRef: _ref.text.trim(),
      startAt: _start,
      endAt: _end,
      pax: int.tryParse(_pax.text.trim()) ?? 0,
      costPkr: int.tryParse(_cost.text.trim()) ?? 0,
      sellPkr: int.tryParse(_sell.text.trim()) ?? 0,
      deadlines: _deadlines,
      fields: {
        for (final e in _fields.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
        ..._choices,
      },
      confirmedAt: _status == ComponentStatus.confirmed
          ? (widget.existing?.confirmedAt ?? DateTime.now().toUtc())
          : null,
    );
    Navigator.pop(context, c);
  }
}

/// + ADD BOOKING — a confirmed booking with no lead behind it.
///
/// Walk-ins, phone bookings, and anything sold before it was ever a
/// lead. Deliberately short: name, phone, department, and the service.
/// Everything else — the checklist, the deadlines, the fields — comes
/// from the service spec the moment the first component is added, and
/// asking for it up front would be a form nobody finishes.
Future<void> showNewBooking(BuildContext context, WidgetRef ref) async {
  final me = ref.read(staffSelfProvider).value;
  if (!staffCan(me, 'bookings.update')) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        backgroundColor: AppColors.error,
        content: Text('Creating a booking needs the "bookings.update" '
            'permission.')));
    return;
  }
  final created = await showDialog<ConfirmedBooking>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _NewBookingDialog(me: me),
  );
  if (created == null || !context.mounted) return;
  await showBookingDetail(context, created.number);
}

class _NewBookingDialog extends ConsumerStatefulWidget {
  const _NewBookingDialog({this.me});
  final StaffMember? me;
  @override
  ConsumerState<_NewBookingDialog> createState() =>
      _NewBookingDialogState();
}

class _NewBookingDialogState extends ConsumerState<_NewBookingDialog> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _notes = TextEditingController();
  late String _dept =
      (widget.me?.department ?? Department.sales).id;
  String _kind = 'flight';
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New confirmed booking'),
      content: SizedBox(
        width: dialogWidth(context, 460),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
                'For a booking that never was a lead — a walk-in or a '
                'phone sale. If it came from a lead, convert it there '
                'instead: that carries the request reference across and '
                'keeps one customer as one customer.',
                style: AppType.bodySmall(color: AppColors.textSecondary)),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'Customer name *', isDense: true)),
            TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    labelText: 'WhatsApp number *', isDense: true)),
            TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'Email', isDense: true)),
            DropdownButtonFormField<String>(
              initialValue: _dept,
              decoration: const InputDecoration(
                  labelText: 'Department that works it', isDense: true),
              items: [
                for (final d in Department.values)
                  if (d != Department.superAdmin)
                    DropdownMenuItem(value: d.id, child: Text(d.label)),
              ],
              onChanged: (v) => setState(() => _dept = v ?? _dept),
            ),
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(
                  labelText: 'Service booked',
                  helperText: 'Decides the fields, the checklist and the '
                      'deadlines. More services can be added after.',
                  helperMaxLines: 2,
                  isDense: true),
              items: [
                for (final e in kBookingSpecs.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value.label)),
              ],
              onChanged: (v) => setState(() => _kind = v ?? 'other'),
            ),
            TextField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Notes', isDense: true)),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              Text(_error, style: AppType.bodySmall(color: AppColors.error)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Creating…' : 'Create booking'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      setState(() => _error =
          'A booking needs a name and a number — it is how the desk '
          'reaches the customer, and how the same person is recognised '
          'next time.');
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final me = widget.me;
      final repo =
          BookingRepo(FirebaseFirestore.instance, me?.email ?? '');
      final now = DateTime.now().toUtc();
      final draft = ConfirmedBooking(
        number: newBookingNumber(on: now),
        customerName: _name.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        dept: _dept,
        assignedTo: me?.email ?? '',
        notes: _notes.text.trim(),
        components: [BookingComponent(id: 'c1', kind: _kind)],
        confirmedAt: now,
        createdAt: now,
      );
      final result = await repo.create(draft);
      if (!mounted) return;
      Navigator.pop(context, result.booking);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        // Named, never swallowed. The dialog stays open so the typed
        // details are not thrown away on a failed write.
        _error = 'Could not create the booking, and nothing was saved. $e';
      });
    }
  }
}
