import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/format.dart';
import '../../../data/finance_providers.dart';
import '../../../data/invoice_costs.dart'
    show linkedInvoiceOf, staffCostDetails;
import '../../../data/models/cms_models.dart'
    show Department, InvoiceDoc, StaffMember;
import '../../../data/models/finance_models.dart';
import '../../../data/payment_rows.dart';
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
import '../payment_entry.dart';
import 'payment_tags.dart';

/// One recent posting, grouped: a compound journal's legs are one
/// entry, a vendor bill is one entry, a payment is one entry however
/// many invoices it was shared over, whatever was posted last.
typedef RecentEntry = ({
  FinTxn first,
  String label,
  String ref,
  String detail,
  num totalPkr,
  DateTime when,
  int legs,

  /// Every part of this posting as one line of a list
  /// (lib/data/payment_rows.dart).
  LedgerRow row,
});

/// The last [limit] postings of any kind — vendor bill, expense,
/// JV, receipt, sale — newest first (owner, 22 Dec). Voided rows
/// stay out; legs sharing a reference are one entry.
///
/// A payment that was shared over three invoices is ONE of the ten, with
/// all of its money: it was posted once, on one receipt (owner, 23 Dec:
/// "15,252 and 73,868 and 110,880 is one payment of 200,000").
///
/// [papers] are the receipts the screen holds ([paymentNumbersOnPaper]).
List<RecentEntry> recentEntries(List<FinTxn> txns,
    {Map<String, String> accountNames = const {},
    Map<String, String> partyNames = const {},
    Iterable<InvoiceDoc> papers = const [],
    int limit = 10}) {
  final groups = <String, List<FinTxn>>{};
  final payments = <LedgerRow>[];
  final live = [
    for (final t in txns)
      if (!t.voided) t,
  ];
  for (final row in ledgerRows(live,
      byParty: false, onPaper: paymentNumbersOnPaper(papers))) {
    if (row.isShared) {
      payments.add(row);
      continue;
    }
    final t = row.first;
    final key = t.refNo.isNotEmpty
        ? '${t.voucher.name}|${t.refNo}'
        : '${t.voucher.name}|${t.id}';
    groups.putIfAbsent(key, () => []).add(t);
  }
  DateTime whenOf(FinTxn t) => t.createdAt ?? t.date;
  final out = <RecentEntry>[];
  for (final row in payments) {
    out.add((
      first: row.first,
      label: row.first.voucher.label,
      ref: row.number,
      detail: paymentWords(row),
      totalPkr: row.amountPkr,
      when: row.txns.map(whenOf).reduce((a, b) => a.isAfter(b) ? a : b),
      legs: row.txns.length,
      row: row,
    ));
  }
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
      row: LedgerRow(legs),
    ));
  }
  out.sort((a, b) => b.when.compareTo(a.when));
  return out.take(limit).toList();
}

/// Posting Center: the recent 10 entries, click opens the whole
/// entry with its edit door (role rules inside the popup). A payment
/// over several invoices is one of the ten: its invoices stand on it as
/// tags, a tag opens the invoice, the row opens the payment with a line
/// and a door for each of them.
///
/// The card stands in the page of Bookings & payments, which scrolls,
/// so it is open on every laptop (owner, 23 Dec: does everybody of
/// Accounts see the recent entries? On a laptop it stood closed). On a
/// phone it would push the work itself off the screen: there its
/// heading says what was posted last, and a tap opens it. The open list
/// scrolls inside a bounded height.
class RecentEntriesCard extends ConsumerStatefulWidget {
  const RecentEntriesCard({super.key});

  @override
  ConsumerState<RecentEntriesCard> createState() => _RecentEntriesCardState();
}

class _RecentEntriesCardState extends ConsumerState<RecentEntriesCard> {
  /// Null until the first build: open on a laptop, closed on a phone,
  /// then whatever the person last chose.
  bool? _open;

  @override
  Widget build(BuildContext context) {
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
    final docs = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final recent = recentEntries(txns,
        accountNames: accounts, partyNames: parties, papers: docs);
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
    final d = DateFormat('d MMM, h:mm a');
    final size = MediaQuery.sizeOf(context);
    final open = _open ??= size.width >= 900 && size.height >= 600;
    final invoices = {
      for (final x in docs)
        if (x.kind == 'invoice') x.number: x,
    };
    final last = recent.isEmpty ? null : recent.first;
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
        InkWell(
          key: const ValueKey('posting-recent-toggle'),
          onTap: () => setState(() => _open = !open),
          child: Row(children: [
            Icon(Icons.history, size: 18, color: cc.ink800),
            const SizedBox(width: 8),
            Text('Recent 10 entries',
                style: AppType.body().copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  open || last == null
                      ? 'whatever was posted last — click to open — '
                          'view, edit, print, void on the row'
                      : 'last: ${last.label} ${last.ref} · '
                          '${d.format(last.when)}',
                  key: const ValueKey('posting-recent-hint'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ),
            Icon(open ? Icons.expand_less : Icons.expand_more,
                size: 20, color: cc.ink600),
          ]),
        ),
        if (open) ...[
          const SizedBox(height: AppSpace.sm),
          if (recent.isEmpty)
            Text('Nothing posted yet.',
                style: AppType.bodySmall(color: cc.textSecondary))
          else
            LayoutBuilder(builder: (context, box) {
              final narrow = box.maxWidth < 760;
              return ConstrainedBox(
                constraints: BoxConstraints(maxHeight: narrow ? 420 : 264),
                child: SingleChildScrollView(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (i, e) in recent.indexed)
                          _row(context, i, e, docs, invoices, d,
                              narrow: narrow,
                              canEdit: canEdit,
                              perms: perms,
                              me: me),
                      ]),
                ),
              );
            }),
        ],
      ]),
    );
  }

  Widget _row(BuildContext context, int i, RecentEntry e,
      List<InvoiceDoc> docs, Map<String, InvoiceDoc> invoices, DateFormat d,
      {required bool narrow,
      required bool canEdit,
      required FinanceUser perms,
      required StaffMember? me}) {
    // One payment in several parts: it opens, is printed and is corrected as
    // the payment it is, never as whichever part stands first.
    final payment = e.row.isShared && e.row.payment.isNotEmpty;
    void open() => payment
        ? showPaymentEntry(context, ref, e.row)
        : showVoucherDetail(context, e.first);
    final costs =
        staffCostDetails(e.first, docs, ref.watch(costLinesProvider));
    final label = Text(e.label,
        style: AppType.bodySmall(color: cc.ink800)
            .copyWith(fontWeight: FontWeight.w700));
    final amount = Text('PKR ${MoneyFormat().format(e.totalPkr)}',
        textAlign: TextAlign.right,
        style: AppType.bodySmall(color: cc.textPrimary)
            .copyWith(fontWeight: FontWeight.w700));
    final when = Text(d.format(e.when),
        style: AppType.bodySmall(color: cc.textTertiary));
    final words = Text(
      // A vendor bill reads clean here too: bill, invoice,
      // passengers, per-pax costing — not the raw posted
      // description.
      costs.isNotEmpty
          ? costs.join(' · ')
          : [
              if (e.ref.isNotEmpty) e.ref,
              if (e.detail.isNotEmpty) e.detail,
            ].join(' · '),
      maxLines: narrow ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: AppType.bodySmall(),
    );
    final paid = tagsOfPayment(e.row, invoices);
    final tags = paid.isEmpty
        ? null
        : PaymentTags(paid,
            key: ValueKey('posting-recent-tags-$i'),
            most: 4,
            onOpen: (number) => openPaidNumber(context, ref, number));
    final buttons = Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        key: ValueKey('posting-recent-view-$i'),
        tooltip: payment ? 'View payment' : 'View entry',
        iconSize: 17,
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.visibility_outlined, color: cc.ink600),
        onPressed: open,
      ),
      if (canEdit)
        IconButton(
          key: ValueKey('posting-recent-edit-$i'),
          // Each invoice has its own share of a payment: Edit asks which one
          // is wrong, never takes the first.
          tooltip: payment ? 'Edit payment' : 'Edit entry',
          iconSize: 17,
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.edit_outlined, color: cc.ink600),
          onPressed: () => payment
              ? editPaymentEntry(context, ref, e.row)
              : editVoucherEntry(context, ref, e.first),
        ),
      if (!payment)
        if (linkedInvoiceOf(e.first, docs) case final doc?
            when canAllocateCosts(me))
          IconButton(
            key: ValueKey('posting-recent-costs-$i'),
            tooltip: 'Costs and vendors',
            iconSize: 17,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.price_change_outlined, color: cc.ink600),
            onPressed: () => showInvoiceCosts(context, doc),
          ),
      if (perms.can('export'))
        IconButton(
          key: ValueKey('posting-recent-print-$i'),
          tooltip: payment && e.first.voucher == VoucherType.receipt
              ? 'Print receipt'
              : 'Print voucher',
          iconSize: 17,
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.print_outlined, color: cc.ink600),
          onPressed: () => payment
              ? printPaymentEntry(ref, e.row)
              : printVoucherEntry(context, ref, e.first),
        ),
      if (canEdit || perms.can('void'))
        IconButton(
          key: ValueKey('posting-recent-void-$i'),
          // All of the entry: every line of a journal, every part of a
          // payment (Release 3).
          tooltip: payment
              ? 'Void the whole payment (kept for audit)'
              : 'Void entry (kept for audit)',
          iconSize: 17,
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.block_outlined, color: cc.error),
          onPressed: () => voidVoucherEntry(context, ref, e.first),
        ),
    ]);
    return InkWell(
      key: ValueKey('posting-recent-$i'),
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                    Row(children: [
                      Expanded(child: label),
                      const SizedBox(width: 10),
                      amount,
                    ]),
                    const SizedBox(height: 2),
                    words,
                    if (tags != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 4), child: tags),
                    Row(children: [Expanded(child: when), buttons]),
                  ])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  SizedBox(width: 130, child: label),
                  Expanded(child: words),
                  const SizedBox(width: 10),
                  when,
                  const SizedBox(width: 14),
                  SizedBox(width: 130, child: amount),
                  const SizedBox(width: 6),
                  buttons,
                ]),
                // Across the whole row: three invoices stand on one line.
                if (tags != null)
                  Padding(
                      padding: const EdgeInsets.only(left: 130, bottom: 2),
                      child: tags),
              ]),
      ),
    );
  }
}
