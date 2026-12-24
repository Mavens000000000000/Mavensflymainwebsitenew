/// The CEO's company-wide figures, at the top of the dashboard: what
/// was sold and collected this month, what customers owe and what is
/// owed to vendors, the money in hand, sales by department, and the
/// controls waiting for a decision. Every figure is read from the
/// invoices and the ledger; nothing is stored for this panel.
library;

import '../uncosted_report.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/format.dart';
import '../../../data/finance_providers.dart';
import '../../../data/invoice_costs.dart';
import '../../../data/models/cms_models.dart';
import '../../../data/models/finance_models.dart';
import '../../../data/payment_rows.dart';
import '../admin_finance.dart' show showVoucherDetail;
import '../admin_providers.dart';
import '../payment_entry.dart' show showPaymentEntry, tagsOfPayment;
import '../widgets/admin_ui.dart' show AsyncSection;
import 'accounts_queue.dart' show NewestPapersNote;

/// A margin below this, on the sale before tax, is a weak deal.
const kWeakMarginPercent = 5;

/// The figures, apart from the widget so they can be checked.
class CeoFigures {
  /// [linked]: the invoice lines costed by a vendor bill linked on the
  /// booking ([linkedInvoiceLinesProvider]), as Service Costing reads.
  CeoFigures({
    required List<InvoiceDoc> invoices,
    required List<FinTxn> txns,
    required List<FinAccount> accounts,
    required DateTime now,
    Map<String, Set<int>> linked = const {},
    List<Party>? parties,
  }) {
    bool thisMonth(DateTime? d) =>
        d != null && d.year == now.year && d.month == now.month;
    bool today(DateTime? d) => thisMonth(d) && d!.day == now.day;
    final costs = ledgerCostByInvoice(txns);
    final bills = standingCostBills(txns);
    // The same invoices as Service Costing's "Missing costs" tab, which
    // this figure opens: any line with no cost counts, a cost waiting
    // for approval counts as entered, and an invoice with no lines is
    // not counted.
    uncostedSales = uncostedInvoices(invoices, txns, linked).length;
    for (final i in invoices) {
      if (i.kind != 'invoice' || i.status == 'cancelled') continue;
      receivablePkr += i.balancePkr > 0 ? i.balancePkr : 0;
      if (i.balancePkr > 0) unpaidInvoices++;
      if (!thisMonth(i.createdAt)) continue;
      salesMonthPkr += i.totalPkr;
      if (today(i.createdAt)) salesTodayPkr += i.totalPkr;
      final dept = i.dept.isEmpty ? 'other' : i.dept;
      byDept[dept] = (byDept[dept] ?? 0) + i.totalPkr;
      costMonthPkr += costs[i.number] ?? 0;
      final p = invoiceProfit(i, costs, bills);
      if (p != null && (p.pkr < 0 || p.percent < kWeakMarginPercent)) {
        weakDeals.add((invoice: i, pkr: p.pkr, percent: p.percent,
            partial: p.partial));
      }
    }
    weakDeals.sort((a, b) => a.pkr.compareTo(b.pkr));
    final cash = {for (final a in accounts) if (a.isCash) a.id};
    // One voucher waits once, however many rows it has, and so does one
    // payment, however many invoices it went on: the Vouchers list, which
    // this figure opens, has one line of it.
    final waiting = <String>{};
    for (final t in txns) {
      if (t.voided) continue;
      if (!t.approved &&
          waiting.add([paymentNumberOf(t), t.refNo, t.id]
              .firstWhere((n) => n.isNotEmpty))) {
        awaitingApproval++;
      }
      if (t.approved &&
          t.voucher == VoucherType.receipt &&
          cash.contains(t.debitAccountId) &&
          thisMonth(t.date)) {
        collectedMonthPkr += t.amountPkr;
      }
    }
    for (final a in accounts) {
      if (a.isCash && a.enabled) cashPkr += accountLedgerBalance(a, txns);
      if (isPayableControl(a.id)) {
        // A liability's ledger balance is negative when we owe.
        payablePkr += -accountLedgerBalance(a, txns);
      }
    }
    if (parties != null) {
      // The Finance dashboard's own sum: every account's balance with its
      // opening and the money on account, not only the newest papers.
      num owed(bool receivable) => parties
          .where((p) => p.enabled && p.isReceivable == receivable)
          .fold<num>(0, (s, p) => s + partyBalance(p, txns));
      receivablePkr = owed(true);
      payablePkr = owed(false);
    }
  }

  num salesTodayPkr = 0, salesMonthPkr = 0, costMonthPkr = 0;
  num collectedMonthPkr = 0, receivablePkr = 0, payablePkr = 0, cashPkr = 0;
  int unpaidInvoices = 0, awaitingApproval = 0;

  /// Invoices with a service that has no vendor cost: the count on
  /// Service Costing's "Missing costs" tab.
  int uncostedSales = 0;
  final byDept = <String, num>{};

  /// This month's invoices with a posted cost that lost money or made
  /// under [kWeakMarginPercent], worst first.
  final weakDeals =
      <({InvoiceDoc invoice, num pkr, double percent, bool partial})>[];

  num get profitMonthPkr => salesMonthPkr - costMonthPkr;
}

class CeoOverview extends ConsumerWidget {
  const CeoOverview({super.key, this.onOpenSection});
  final void Function(String label)? onOpenSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(invoicesProvider).value;
    final txns = ref.watch(finTxnsProvider).value;
    final accounts = ref.watch(finAccountsProvider).value;
    // One failed read left the thin bar below for ever.
    final failed = <AsyncValue<Object>>[
      ref.watch(invoicesProvider),
      ref.watch(finTxnsProvider),
      ref.watch(finAccountsProvider),
    ].where((read) => read.hasError && !read.hasValue).firstOrNull;
    if (failed != null) {
      return AsyncSection<Object>(
        value: AsyncError(
            failed.error!, failed.stackTrace ?? StackTrace.empty),
        what: 'the company figures',
        onRetry: () {
          ref.invalidate(invoicesProvider);
          ref.invalidate(finTxnsProvider);
          ref.invalidate(finAccountsProvider);
        },
        builder: (_) => const SizedBox.shrink(),
      );
    }
    if (invoices == null || txns == null || accounts == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpace.md),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }
    final f = CeoFigures(
        invoices: invoices,
        txns: txns,
        accounts: accounts,
        now: DateTime.now(),
        parties: ref.watch(partiesProvider).value,
        linked: ref.watch(linkedInvoiceLinesProvider));

    // One line in a box of that line's height, made smaller where the
    // tile is too narrow, as StatCard does: "PKR 12,345,6…" is a wrong
    // figure on a phone, and a label on two lines made its tile taller
    // than the one beside it.
    Widget whole(String text, TextStyle style) => SizedBox(
          height: MediaQuery.textScalerOf(context)
              .scale(style.fontSize! * style.height!),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(text, softWrap: false, style: style),
          ),
        );

    Widget tile(String label, num pkr,
            {String note = '', Color? color, String open = ''}) =>
        InkWell(
          key: ValueKey('ceo-$label'),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: open.isEmpty || onOpenSection == null
              ? null
              : () => onOpenSection!(open),
          // The tile is as tall as its three lines (96 at the default
          // text size). A fixed 96 was 2 px short of the note line in
          // Inter, so every tile with a note wore overflow stripes.
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 96),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: cc.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                whole(
                    label.toUpperCase(),
                    AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 10.5, height: 1.3)),
                const SizedBox(height: 6),
                whole(
                    moneyPkr(pkr),
                    AppType.h3(color: color).copyWith(
                        fontSize: 19,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                // Always drawn, blank when there is nothing to say, so
                // the tiles of one row stay level.
                const SizedBox(height: 2),
                whole(
                    note.isEmpty ? ' ' : note,
                    AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontSize: 11.5)),
              ],
            ),
          ),
        );

    Widget control(IconData icon, String text, int count, String open) =>
        InkWell(
          key: ValueKey('ceo-control-$open-$text'),
          borderRadius: BorderRadius.circular(99),
          onTap: onOpenSection == null ? null : () => onOpenSection!(open),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: count > 0
                  ? cc.warning.withValues(alpha: .10)
                  : cc.success.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: count > 0 ? cc.warning : cc.success),
              const SizedBox(width: 8),
              Text('$count  $text',
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w600)),
            ]),
          ),
        );

    // One payment is one line however many invoices it went on (owner, 23 Dec
    // 2026): his Rs 200,000 stood here as three receipts and took three of
    // the six lines.
    final recent = ledgerRows(
        [
          for (final t in txns)
            if (!t.voided) t
        ]..sort((a, b) => b.date.compareTo(a.date)),
        byParty: false);
    final byNumber = {
      for (final d in invoices)
        if (d.kind == 'invoice') d.number: d,
    };
    // Which invoices, in a few words; the line opens the payment with each
    // of them in it.
    String went(LedgerRow row) => paymentTagsInShort(
        tagsOfPayment(row, byNumber),
        what: row.first.voucher == VoucherType.payment ? 'bill' : 'invoice');
    Widget panel(String title, List<Widget> rows) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: AppSpace.md),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: AppType.eyebrow(color: cc.textTertiary)
                      .copyWith(fontSize: 10.5)),
              const SizedBox(height: 10),
              ...rows,
            ],
          ),
        );
    final depts = f.byDept.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = depts.isEmpty ? 1 : depts.first.value;
    return Container(
      key: const ValueKey('ceo-overview'),
      margin: const EdgeInsets.only(top: AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('COMPANY OVERVIEW',
              style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
          LayoutBuilder(builder: (context, box) {
            final n = box.maxWidth >= 1100 ? 6 : box.maxWidth >= 640 ? 3 : 2;
            final w = (box.maxWidth - (n - 1) * AppSpace.sm) / n;
            return Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            for (final t in [
            tile('Sales this month', f.salesMonthPkr,
                note: 'Today ${moneyPkr(f.salesTodayPkr)}',
                open: 'Invoices & Receipts'),
            tile('Profit this month', f.profitMonthPkr,
                note: 'After ${moneyPkr(f.costMonthPkr)} posted cost',
                color: f.profitMonthPkr < 0 ? cc.error : null,
                open: 'Reports & Statements'),
            tile('Collected this month', f.collectedMonthPkr,
                open: 'Bank & Cash'),
            tile('Customers owe us', f.receivablePkr,
                note: '${f.unpaidInvoices} unpaid invoices',
                color: cc.warning,
                open: 'Statements'),
            tile('We owe vendors', f.payablePkr, open: 'Statements'),
            tile('Cash and bank', f.cashPkr,
                color: f.cashPkr < 0 ? cc.error : null, open: 'Bank & Cash'),
            ]) SizedBox(width: w, child: t),
          ]);
          }),
          const NewestPapersNote('Sales, profit, unpaid invoices and missing '
              'costs are counted'),
          const SizedBox(height: AppSpace.md),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            control(Icons.verified_outlined, 'entries awaiting approval',
                f.awaitingApproval, 'Vouchers'),
            control(Icons.storefront_outlined, 'invoices with a missing cost',
                f.uncostedSales, 'Service Costing'),
            control(Icons.receipt_long_outlined, 'unpaid invoices',
                f.unpaidInvoices, 'Invoices & Receipts'),
            // Every uncosted sale in the console, by account.
            OutlinedButton.icon(
              key: const ValueKey('ceo-costing-report'),
              onPressed: () => showCostingReport(context),
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: const Text('Costing report'),
            ),
          ]),
          Container(
            key: const ValueKey('ceo-weak-deals'),
            child: panel('LOSS AND LOW-MARGIN INVOICES, THIS MONTH', [
              if (f.weakDeals.isEmpty)
                Text(
                    'No costed invoice this month is at a loss or under '
                    '$kWeakMarginPercent% margin.',
                    style: AppType.bodySmall(color: cc.textSecondary))
              else ...[
                for (final d in f.weakDeals.take(8))
                  InkWell(
                    key: ValueKey('ceo-weak-${d.invoice.number}'),
                    onTap: onOpenSection == null
                        ? null
                        : () => onOpenSection!('Invoices & Receipts'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                              color: d.pkr < 0 ? cc.error : cc.warning,
                              shape: BoxShape.circle),
                        ),
                        Expanded(
                          flex: 5,
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(d.invoice.number,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodySmall(
                                            color: cc.textPrimary)
                                        .copyWith(
                                            fontWeight: FontWeight.w600)),
                                Text(
                                    [
                                      d.invoice.agencyName.trim().isNotEmpty
                                          ? d.invoice.agencyName.trim()
                                          : d.invoice.customerName,
                                      if (d.invoice.createdBy.isNotEmpty)
                                        'dealt by ${d.invoice.createdBy}',
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodySmall(
                                            color: cc.textTertiary)
                                        .copyWith(fontSize: 11.5)),
                              ]),
                        ),
                        Expanded(
                          flex: 4,
                          child: Text(
                              'Sale ${moneyPkr(d.invoice.revenuePkr)} · cost '
                              '${moneyPkr(d.invoice.revenuePkr - d.pkr)}'
                              '${d.partial ? ' (incomplete)' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: AppType.bodySmall(
                                  color: cc.textSecondary)),
                        ),
                        SizedBox(
                          width: 170,
                          child: Text(
                              '${moneyPkr(d.pkr)}  '
                              '${d.percent.toStringAsFixed(1)}%',
                              textAlign: TextAlign.end,
                              style: AppType.bodySmall(
                                      color:
                                          d.pkr < 0 ? cc.error : cc.warning)
                                  .copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ])),
                        ),
                      ]),
                    ),
                  ),
                if (f.weakDeals.length > 8)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                        'and ${f.weakDeals.length - 8} more. Sort the '
                        'Profit column in Invoices to see them all.',
                        style: AppType.bodySmall(color: cc.textTertiary)),
                  ),
              ],
            ]),
          ),
          if (depts.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: cc.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SALES BY DEPARTMENT, THIS MONTH',
                      style: AppType.eyebrow(color: cc.textTertiary)
                          .copyWith(fontSize: 10.5)),
                  const SizedBox(height: 10),
                  for (final d in depts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        SizedBox(
                          width: 130,
                          child: Text(
                              Department.values
                                      .where((x) => x.id == d.key)
                                      .firstOrNull
                                      ?.label ??
                                  'Other',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall()),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                                value: d.value / top,
                                minHeight: 8,
                                backgroundColor: cc.mist,
                                color: cc.ink900),
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(moneyPkr(d.value),
                              textAlign: TextAlign.end,
                              style: AppType.bodySmall().copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ])),
                        ),
                      ]),
                    ),
                ],
              ),
            ),
          ],
          if (recent.isNotEmpty)
            panel('LATEST TRANSACTIONS', [
              for (final row in recent.take(6))
                if (row.first case final t)
                  InkWell(
                    key: ValueKey('ceo-txn-${t.id}'),
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    onTap: () {
                      if (!showPaymentEntry(context, ref, row)) {
                        showVoucherDetail(context, t);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                                width: 62,
                                child: Text('${t.date.day}/${t.date.month}',
                                    style: AppType.bodySmall(
                                        color: cc.textSecondary))),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(
                                      row.isShared
                                          ? paymentWords(row)
                                          : t.description.isEmpty
                                              ? t.voucher.name
                                              : t.description,
                                      maxLines: row.isShared ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.bodySmall(
                                          color: cc.textPrimary)),
                                  if (row.isShared)
                                    Text(went(row),
                                        style: AppType.bodySmall(
                                            color: cc.textSecondary)),
                                ])),
                            const SizedBox(width: 8),
                            if (!t.approved)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text('awaiting approval',
                                    style: AppType.bodySmall(color: cc.warning)
                                        .copyWith(fontSize: 11.5)),
                              ),
                            Text(moneyPkr(row.amountPkr),
                                style: AppType.bodySmall().copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ])),
                          ]),
                    ),
                  ),
            ]),
          panel('REPORTS AND CONTROL', [
            Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
              for (final (label, open) in const [
                ('All reports', 'Reports'),
                ('Financial statements', 'Reports & Statements'),
                ('Sales and leads', 'CRM Insights'),
                ('Bookings', 'Booking CRM'),
                ('Staff and permissions', 'User Management'),
                ('Activity log', 'System Logs'),
              ])
                OutlinedButton(
                    key: ValueKey('ceo-open-$open'),
                    onPressed: onOpenSection == null
                        ? null
                        : () => onOpenSection!(open),
                    child: Text(label)),
            ]),
          ]),
        ],
      ),
    );
  }
}
