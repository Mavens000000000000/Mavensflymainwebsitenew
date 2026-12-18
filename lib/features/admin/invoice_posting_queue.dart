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
String waitingHint(Party party, List<InvoiceDoc> pending, List<FinTxn> txns) {
  final name = party.name.trim().toLowerCase();
  final invoices = [
    for (final i in pending)
      if (i.agentId == party.id ||
          (i.agentId.isEmpty &&
              name.isNotEmpty &&
              (i.customerName.trim().toLowerCase() == name ||
                  i.agencyName.trim().toLowerCase() == name)))
        i,
  ];
  final unapproved = txns
      .where((t) => t.partyId == party.id && !t.voided && !t.approved)
      .length;
  final total = invoices.fold<num>(0, (s, i) => s + i.revenuePkr);
  return [
    if (invoices.isNotEmpty)
      '${invoices.length} invoice${invoices.length == 1 ? ' is' : 's are'} '
          'waiting to be posted (PKR ${MoneyFormat().format(total)}): '
          '${invoices.take(3).map((i) => i.number).join(', ')}'
          '${invoices.length > 3 ? ' and ${invoices.length - 3} more' : ''}. '
          'Post ${invoices.length == 1 ? 'it' : 'them'} from Invoices, '
          'under Waiting for Accounts.',
    if (unapproved > 0)
      '$unapproved posted entr${unapproved == 1 ? 'y is' : 'ies are'} '
          'waiting for approval in Posting Center.',
  ].join(' ');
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
        (doc) =>
            ref.read(adminRepoProvider).saveInvoice(doc, existingId: doc.id));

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
      messenger.showSnackBar(SnackBar(
          backgroundColor: r.ledgerPosted ? cc.success : cc.error,
          content: Text(r.ledgerPosted
              ? 'Invoice ${d.number} posted to the ledger.'
              : 'Invoice ${d.number} was NOT posted. ${r.reason}')));
    } catch (_) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: Text('Invoice ${d.number} was NOT posted. Check your '
              'connection and try again.')));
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
