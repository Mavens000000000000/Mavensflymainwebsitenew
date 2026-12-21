import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/format.dart';
import '../../../data/finance_providers.dart';
import '../../../data/invoice_costs.dart'
    show costStatementDetails, linkedInvoiceOf;
import '../../../data/models/cms_models.dart' show Department, InvoiceDoc;
import '../../../data/models/finance_models.dart';
import '../admin_finance.dart'
    show
        editVoucherEntry,
        printVoucherEntry,
        showVoucherDetail,
        voidVoucherEntry;
import '../admin_providers.dart'
    show finPermsProvider, invoicesProvider, staffSelfProvider;
import '../invoice_costs_dialog.dart'
    show canAllocateCosts, showInvoiceCosts;

/// One recent posting, grouped: a compound journal's legs are one
/// entry, a vendor bill is one entry, whatever was posted last.
typedef RecentEntry = ({
  FinTxn first,
  String label,
  String ref,
  String detail,
  num totalPkr,
  DateTime when,
  int legs,
});

/// The last [limit] postings of any kind — vendor bill, expense,
/// JV, receipt, sale — newest first (owner, 22 Dec). Voided rows
/// stay out; legs sharing a reference are one entry.
List<RecentEntry> recentEntries(List<FinTxn> txns,
    {Map<String, String> accountNames = const {},
    Map<String, String> partyNames = const {},
    int limit = 10}) {
  final groups = <String, List<FinTxn>>{};
  for (final t in txns) {
    if (t.voided) continue;
    final key = t.refNo.isNotEmpty
        ? '${t.voucher.name}|${t.refNo}'
        : '${t.voucher.name}|${t.id}';
    groups.putIfAbsent(key, () => []).add(t);
  }
  DateTime whenOf(FinTxn t) => t.createdAt ?? t.date;
  final out = <RecentEntry>[];
  for (final legs in groups.values) {
    legs.sort((a, b) => whenOf(b).compareTo(whenOf(a)));
    final first = legs.first;
    // A journal's legs each post against Journal Clearing, so the
    // voucher total is the debit side away from clearing — half
    // the legs' sum when clearing is not named here.
    num total;
    if (first.voucher == VoucherType.journal && legs.length > 1) {
      final clearing = {
        for (final e in accountNames.entries)
          if (e.value == 'Journal Clearing') e.key,
      };
      total = clearing.isEmpty
          ? legs.fold<num>(0, (s, t) => s + t.amountPkr) / 2
          : legs
              .where((t) => !clearing.contains(t.debitAccountId))
              .fold<num>(0, (s, t) => s + t.amountPkr);
    } else {
      total = legs.fold<num>(0, (s, t) => s + t.amountPkr);
    }
    final party = first.partyId == null ? '' : (partyNames[first.partyId] ?? '');
    out.add((
      first: first,
      label: first.voucher.label,
      ref: first.refNo,
      detail: [
        if (party.isNotEmpty) party,
        if (first.description.trim().isNotEmpty) first.description.trim(),
      ].join(' — '),
      totalPkr: total,
      when: whenOf(first),
      legs: legs.length,
    ));
  }
  out.sort((a, b) => b.when.compareTo(a.when));
  return out.take(limit).toList();
}

/// Posting Center: the recent 10 entries, click opens the whole
/// entry with its edit door (role rules inside the popup).
class RecentEntriesCard extends ConsumerWidget {
  const RecentEntriesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
    final accounts = {
      for (final a in ref.watch(finAccountsProvider).value ??
          const <FinAccount>[])
        a.id: a.name,
    };
    final parties = {
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        p.id: p.name,
    };
    final recent = recentEntries(txns,
        accountNames: accounts, partyNames: parties);
    // Same actions as inside the entry popup, on the row itself
    // (owner, 22 Dec): view, edit, print, void — and Costs on a
    // vendor bill. Role rules identical to the popup.
    final perms = ref.watch(finPermsProvider);
    final me = ref.watch(staffSelfProvider).value;
    final canEdit = canEditStatementEntries(
      isCeo: me?.department == Department.superAdmin,
      worksAccounts: me?.worksAccounts ?? false,
      staffRole: me?.role ?? '',
      finance: perms,
    );
    final docs = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final d = DateFormat('d MMM, h:mm a');
    return Container(
      key: const ValueKey('posting-recent-entries'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.history, size: 18, color: cc.ink800),
          const SizedBox(width: 8),
          Text('Recent 10 entries',
              style: AppType.body().copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('whatever was posted last — click to open — view, edit, print, void on the row',
                style: AppType.bodySmall(color: cc.textTertiary)),
          ),
        ]),
        const SizedBox(height: AppSpace.sm),
        if (recent.isEmpty)
          Text('Nothing posted yet.',
              style: AppType.bodySmall(color: cc.textSecondary))
        else
          for (final (i, e) in recent.indexed)
            InkWell(
              key: ValueKey('posting-recent-$i'),
              onTap: () => showVoucherDetail(context, e.first),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  SizedBox(
                    width: 130,
                    child: Text(e.label,
                        style: AppType.bodySmall(color: cc.ink800)
                            .copyWith(fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    child: Text(
                      // A vendor bill reads clean here too: bill,
                      // invoice, passengers, per-pax costing — not
                      // the raw posted description.
                      costStatementDetails(e.first, docs).isNotEmpty
                          ? costStatementDetails(e.first, docs)
                              .join(' · ')
                          : [
                              if (e.ref.isNotEmpty) e.ref,
                              if (e.detail.isNotEmpty) e.detail,
                            ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(d.format(e.when),
                      style: AppType.bodySmall(color: cc.textTertiary)),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 130,
                    child: Text(
                        'PKR ${MoneyFormat().format(e.totalPkr)}',
                        textAlign: TextAlign.right,
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    key: ValueKey('posting-recent-view-$i'),
                    tooltip: 'View entry',
                    iconSize: 17,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.visibility_outlined, color: cc.ink600),
                    onPressed: () => showVoucherDetail(context, e.first),
                  ),
                  if (canEdit)
                    IconButton(
                      key: ValueKey('posting-recent-edit-$i'),
                      tooltip: 'Edit entry',
                      iconSize: 17,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.edit_outlined, color: cc.ink600),
                      onPressed: () =>
                          editVoucherEntry(context, ref, e.first),
                    ),
                  if (linkedInvoiceOf(e.first, docs) case final doc?
                      when canAllocateCosts(me))
                    IconButton(
                      key: ValueKey('posting-recent-costs-$i'),
                      tooltip: 'Costs and vendors',
                      iconSize: 17,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.price_change_outlined,
                          color: cc.ink600),
                      onPressed: () => showInvoiceCosts(context, doc),
                    ),
                  if (perms.can('export'))
                    IconButton(
                      key: ValueKey('posting-recent-print-$i'),
                      tooltip: 'Print voucher',
                      iconSize: 17,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.print_outlined, color: cc.ink600),
                      onPressed: () =>
                          printVoucherEntry(context, ref, e.first),
                    ),
                  if (canEdit || perms.can('void'))
                    IconButton(
                      key: ValueKey('posting-recent-void-$i'),
                      tooltip: 'Void entry (kept for audit)',
                      iconSize: 17,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.block_outlined, color: cc.error),
                      onPressed: () =>
                          voidVoucherEntry(context, ref, e.first),
                    ),
                ]),
              ),
            ),
      ]),
    );
  }
}
