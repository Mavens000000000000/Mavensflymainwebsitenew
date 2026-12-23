/// Invoices another department raised that have not reached the ledger.
///
/// A selling department can save an invoice but cannot post vouchers.
/// This is where Accounts sees every invoice with no sale voucher and
/// posts each one through `saveInvoice`, whose vouchers are
/// deduplicated by reference.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

/// Who the database lets post to the ledger: Accounts and the CEO.
bool canPostLedger(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.worksAccounts ||
        me.department == Department.superAdmin);

/// The invoice keeps the person who raised it, whoever saves it later.
String invoiceOwner(InvoiceDoc? existing, StaffMember? me) =>
    (existing?.createdBy ?? '').trim().isNotEmpty
        ? existing!.createdBy
        : me?.email ?? '';

/// Invoices with no sale voucher in the ledger, newest first.
///
/// Read from the ledger itself, not from a flag on the invoice: a desk
/// that may create invoices but not edit them cannot stamp its own
/// invoice as unposted, so a flag misses exactly those. A voided sale
/// voucher still counts as posted: voiding it was somebody's decision.
List<InvoiceDoc> pendingInvoices(List<InvoiceDoc> invoices, List<FinTxn> txns) {
  final posted = {
    for (final t in txns)
      if (t.voucher == VoucherType.sale && t.refNo.isNotEmpty) t.refNo,
  };
  return [
    for (final i in invoices)
      if (i.kind == 'invoice' &&
          i.status != 'cancelled' &&
          i.revenuePkr > 0 &&
          !posted.contains(i.number))
        i,
  ]..sort((a, b) => (b.createdAt ?? DateTime(2000))
      .compareTo(a.createdAt ?? DateTime(2000)));
}

/// Why a statement may be empty: what of [party]'s is not in its
/// account yet. Empty words when nothing is waiting.
/// The invoices in [pending] that are [party]'s: by its account, or
/// by name when the invoice carries no account.
List<InvoiceDoc> waitingFor(Party party, List<InvoiceDoc> pending) {
  final name = party.name.trim().toLowerCase();
  return [
    for (final i in pending)
      if (i.agentId == party.id ||
          (i.agentId.isEmpty &&
              name.isNotEmpty &&
              (i.customerName.trim().toLowerCase() == name ||
                  i.agencyName.trim().toLowerCase() == name)))
        i,
  ];
}

String waitingHint(Party party, List<InvoiceDoc> pending, List<FinTxn> txns) {
  final invoices = waitingFor(party, pending);
  final unapproved = waitingApprovalText(party, txns);
  final total = invoices.fold<num>(0, (s, i) => s + i.revenuePkr);
  return [
    if (invoices.isNotEmpty)
      '${invoices.length} invoice${invoices.length == 1 ? ' is' : 's are'} '
          'waiting to be posted (PKR ${MoneyFormat().format(total)}): '
          '${invoices.take(3).map((i) => i.number).join(', ')}'
          '${invoices.length > 3 ? ' and ${invoices.length - 3} more' : ''}. '
          'Post ${invoices.length == 1 ? 'it' : 'them'} with the button '
          'above.',
    if (unapproved.isNotEmpty) unapproved,
  ].join(' ');
}

/// What of [party]'s entries waits for approval, and where the Approve button
/// is; '' when nothing waits. Such an entry is in no balance and no statement.
String waitingApprovalText(Party party, Iterable<FinTxn> txns) {
  final waits = [
    for (final t in txns)
      if (t.partyId == party.id && !t.voided && !t.approved) t.amountPkr,
  ];
  return switch (waits.length) {
    0 => '',
    1 => '1 entry of ${moneyPkr(waits.single)} waits for approval and is not '
        'counted yet. Approve it under Vouchers.',
    final n => '$n entries wait for approval and are not counted yet. Approve '
        'them under Vouchers.',
  };
}

/// Empty for everyone but Accounts and the CEO, and until both the
/// invoices and the ledger have loaded.
final pendingLedgerInvoicesProvider = Provider<List<InvoiceDoc>>((ref) {
  if (!canPostLedger(ref.watch(staffSelfProvider).value)) return const [];
  final invoices = ref.watch(invoicesProvider).value;
  final txns = ref.watch(finTxnsProvider).value;
  if (invoices == null || txns == null) return const [];
  return pendingInvoices(invoices, txns);
});

/// Posts one invoice's vouchers. Swapped in tests.
final invoicePosterProvider =
    Provider<Future<InvoiceSaveResult> Function(InvoiceDoc doc)>((ref) =>
        (doc) => ref.read(adminRepoProvider).saveInvoice(doc,
            existingId: doc.id, paidWhenOpened: doc.paidPkr));

class InvoicePostingQueue extends ConsumerStatefulWidget {
  const InvoicePostingQueue({super.key});

  @override
  ConsumerState<InvoicePostingQueue> createState() => _QueueState();
}

class _QueueState extends ConsumerState<InvoicePostingQueue> {
  final _posting = <String>{};

  Future<void> _post(InvoiceDoc d) async {
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmDialog(context,
        title: 'Post this invoice to the ledger?',
        message: 'Invoice ${d.number} for ${d.customerName}, total '
            '${moneyPkr(d.totalPkr)}'
            '${d.paidPkr > 0 ? ', advance received ${moneyPkr(d.paidPkr)}' : ''}'
            '. Its sale'
            '${d.taxPkr > 0 ? ', tax' : ''}'
            '${d.paidPkr > 0 ? ' and advance' : ''} '
            'will be posted once. Posting it again changes nothing.',
        confirmLabel: 'Post to ledger',
        destructive: false);
    if (!sure || !mounted) return;
    setState(() => _posting.add(d.id));
    try {
      final r = await ref.read(invoicePosterProvider)(d);
      // Posted with something said about its advance is still posted, but
      // the note must be read.
      // The bar comes through the messenger of the screen that holds this
      // queue: a window that holds it has its own, in front of the list.
      final note = r.ledgerPosted && r.reason.isNotEmpty;
      final said = r.ledgerPosted
          ? 'Invoice ${d.number} posted to the ledger.'
              '${note ? ' ${r.reason}' : ''}'
          : 'Invoice ${d.number} was NOT posted. ${r.reason}';
      messenger.showSnackBar(r.ledgerPosted && !note
          ? successBar(said)
          : failureBar(said, duration: const Duration(seconds: 10)));
    } catch (e) {
      messenger.showSnackBar(failureBar(
          'Invoice ${d.number} was NOT posted. '
          '${e is StateError ? e.message : 'Check your connection and try '
              'again.'}',
          duration: failureTime(e)));
    }
    if (mounted) setState(() => _posting.remove(d.id));
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(pendingLedgerInvoicesProvider);
    if (list.isEmpty) return const SizedBox.shrink();
    final total = list.fold<num>(0, (s, d) => s + d.totalPkr);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.smd),
      child: AdminPanel(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('WAITING FOR ACCOUNTS (${list.length})',
                  key: const ValueKey('posting-queue-title'),
                  style: AppType.eyebrow(color: cc.warning)),
              const SizedBox(height: 2),
              Text(
                  '${list.length} invoice${list.length == 1 ? '' : 's'} '
                  '${moneyPkr(total)} in all, '
                  '${list.length == 1 ? 'is' : 'are'} saved but not in '
                  'the ledger. Until posted, they are missing from '
                  'receivables, statements and profit.',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: AppSpace.sm),
              for (final d in list.take(10))
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                          '${d.number} · ${d.customerName} · '
                          '${moneyPkr(d.totalPkr)} · raised by '
                          '${d.createdBy.isEmpty ? 'unknown' : d.createdBy}'
                          ' (${Department.byId(d.dept).label})',
                          style: AppType.bodySmall(color: cc.textPrimary)),
                      OutlinedButton(
                        key: ValueKey('posting-queue-post-${d.id}'),
                        style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact),
                        onPressed: _posting.contains(d.id)
                            ? null
                            : () => _post(d),
                        child: Text(_posting.contains(d.id)
                            ? 'Posting…'
                            : 'Post to ledger'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// On a statement: [party]'s invoices that are not in the ledger yet,
/// each with Post now, and one button for all. Nothing when none wait
/// or the reader cannot post.
class PartyWaitingInvoices extends ConsumerStatefulWidget {
  const PartyWaitingInvoices({super.key, required this.party});
  final Party party;

  @override
  ConsumerState<PartyWaitingInvoices> createState() => _WaitingState();
}

class _WaitingState extends ConsumerState<PartyWaitingInvoices> {
  bool _busy = false;

  Future<void> _post(List<InvoiceDoc> docs) async {
    final messenger = ScaffoldMessenger.of(context);
    final total = docs.fold<num>(0, (s, d) => s + d.totalPkr);
    final sure = await confirmDialog(context,
        title: docs.length == 1
            ? 'Post this invoice to the ledger?'
            : 'Post ${docs.length} invoices to the ledger?',
        message: '${docs.map((d) => d.number).join(', ')} for '
            '${widget.party.name}, ${moneyPkr(total)} in all. Each is '
            'posted once; posting it again changes nothing.',
        confirmLabel: 'Post now',
        destructive: false);
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    final failed = <String>[];
    final notes = <String>[];
    for (final d in docs) {
      try {
        final r = await ref.read(invoicePosterProvider)(d);
        if (!r.ledgerPosted) {
          failed.add('${d.number}: ${r.reason}');
        } else if (r.reason.isNotEmpty) {
          notes.add('${d.number}: ${r.reason}');
        }
      } catch (e) {
        failed.add('${d.number}: '
            '${e is StateError ? e.message : 'check your connection'}');
      }
    }
    final said = [
      failed.isEmpty
          ? '${docs.length} invoice${docs.length == 1 ? '' : 's'} posted '
              'to ${widget.party.name}\'s account.'
          : 'NOT posted: ${failed.join('; ')}',
      ...notes,
    ].join(' ');
    if (failed.isNotEmpty) {
      // This list sits on the full-screen statement too, where a bar at
      // the bottom of the page could not be seen: the refusal comes where
      // the person is looking.
      await showFailure(mounted ? context : null, said, messenger: messenger);
    } else {
      messenger.showSnackBar(notes.isEmpty
          ? successBar(said)
          : failureBar(said, duration: const Duration(seconds: 10)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final list =
        waitingFor(widget.party, ref.watch(pendingLedgerInvoicesProvider));
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: AdminPanel(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                        '${list.length} invoice${list.length == 1 ? '' : 's'} '
                        'not in this statement yet: saved, but not posted.',
                        key: const ValueKey('statement-waiting-title'),
                        style: AppType.body(color: cc.warning)),
                    if (list.length > 1)
                      FilledButton(
                          key: const ValueKey('statement-waiting-post-all'),
                          onPressed: _busy ? null : () => _post(list),
                          child: Text(_busy
                              ? 'Posting…'
                              : 'Post all ${list.length} now')),
                  ]),
              const SizedBox(height: AppSpace.xs),
              for (final d in list.take(8))
                Wrap(
                    spacing: AppSpace.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${d.number} · ${moneyPkr(d.totalPkr)}',
                          style: AppType.bodySmall(color: cc.textPrimary)),
                      TextButton(
                          key: ValueKey('statement-waiting-post-${d.number}'),
                          onPressed: _busy ? null : () => _post([d]),
                          child: const Text('Post now')),
                    ]),
              if (list.length > 8)
                Text('and ${list.length - 8} more.',
                    style: AppType.bodySmall(color: cc.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}
