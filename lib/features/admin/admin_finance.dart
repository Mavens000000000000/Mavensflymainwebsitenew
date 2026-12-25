import '../../core/debug/mobile_before.dart';
import 'uncosted_report.dart';
import 'widgets/profit_gate.dart';
import 'widgets/search_picker.dart';
import 'dashboard/accounts_queue.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart' show showRootSnack;
import '../../core/utils/export/csv_import.dart';
import '../../core/utils/format.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../data/invoice_service_lines.dart'
    show
        costUnitsOnInvoiceLine,
        isLegacyPerPersonTransport,
        isTransportLine;
import '../../data/invoice_costs.dart'
    show
        costEntryWords,
        costLineIndexOf,
        costLineIndexesOf,
        enteredCostWorking,
        kCostServices,
        linkedInvoiceOf,
        perPersonCostWords,
        perVehicleCostWords,
        saysOurPrice,
        settledCostBill,
        settledCostBillRef,
        staffCostDetails,
        withoutOurRate;
import '../../data/cost_steps.dart' show costBillRef;
import '../../data/doc_numbers.dart';
import '../../data/document_vault.dart';
import 'documents/document_widgets.dart';
import '../../data/finance_providers.dart';
import '../../data/fx_api.dart';
import '../../data/import_dedupe.dart';
import '../../data/invoice_payment.dart' show partOfPaymentText;
import '../../data/models/booking.dart';
import '../../data/admin_api.dart' show syncPartyAccounts;
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart' show StaffRole;
import '../../data/models/finance_models.dart';
// `LedgerRow` is the table's row in posting_ui.dart too.
import '../../data/payment_rows.dart' as pay;
import 'admin_invoices.dart' show invoiceCategoryLabel, showInvoiceEditor;
import 'excess_allocation_dialog.dart' show refuseIfApplied;
import 'receipt_edit_dialog.dart' show showReceiptEditor;
import 'admin_providers.dart';
import 'combined_receipt_dialog.dart' show otherParts, voidPartNote;
import 'vendor_payment_dialog.dart' show showVendorBill;
import 'vendor_spend_report.dart';
import 'invoice_posting_queue.dart' show canPostLedger;
import 'admin_journal.dart' show JournalEntryScreen;
import 'finance_statement.dart';
import 'payment_entry.dart'
    show openPaidNumber, showPaymentEntry, tagsOfPayment;
import 'service_entry_dialog.dart' show showReceivePayment;
import '../../data/service_posting.dart' show kVendorLocations;
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/entry_shell.dart';
import 'widgets/file_viewer.dart' show noPicture;
import 'widgets/console_components.dart';
import 'widgets/console_hero.dart';
import '../../core/utils/export/report_pdf.dart';
import '../../core/utils/export/voucher_pdf.dart' show printVoucherPdf;
import 'widgets/account_picker.dart';
import 'widgets/payment_tags.dart';
import 'widgets/pdf_menu_button.dart';
import 'widgets/print_columns.dart';
import 'widgets/posting_ui.dart';
import 'widgets/voucher_pdf_button.dart';
import 'cost_register.dart';
import 'invoice_costs_dialog.dart' show canAllocateCosts, showInvoiceCosts;

/// Accounts department: full travel-agency accounting — chart of
/// accounts, double-entry vouchers, customer/vendor ledgers with aging,
/// file costing and live reports (trial balance, P&L, cash book).

final _n = MoneyFormat();
// The shared one (widgets/admin_ui.dart). Kept as a local alias so the
// hundred-odd call sites in this file stay as they are while there is
// only ONE definition of what a rupee looks like in this product.
const _rs = rs;
final _dFmt = DateFormat('d MMM yy');
String _d(DateTime? d) => d == null ? '—' : _dFmt.format(d);

const _depts = ['umrah', 'tours', 'visas', 'ticketing', 'hotels', 'transport'];

/// The invoices of [docs] by their numbers.
Map<String, InvoiceDoc> _invoicesByNumber(Iterable<InvoiceDoc> docs) => {
      for (final d in docs)
        if (d.kind == 'invoice') d.number: d,
    };

/// One line of a plain list of our books as its rows of [cells]: a payment is
/// one line however many invoices it went on (owner, 23 Dec 2026). In the cell
/// of its [words] its number stands over them and the invoices under them, each
/// on a line of its own, so that no number is broken in two. A dozen invoices
/// to a row and the rest in rows below it: a row of the printed sheet has to
/// fit a page.
List<List<String>> _bookRows(pay.LedgerRow row, List<String> cells,
    {required int words, required Map<String, InvoiceDoc> byNumber}) {
  const most = 12;
  final tags = tagsOfPayment(row, byNumber);
  // The words of a receipt on one invoice name it.
  final said = [
    if (row.isShared || tags.length > 1)
      for (final t in tags) pay.paymentTagText(t),
  ];
  return [
    for (var i = 0; i == 0 || i < said.length; i += most)
      [
        for (final (c, cell) in cells.indexed)
          c == words
              ? [
                  if (i == 0 && row.isShared) row.number,
                  if (i == 0) cell,
                  ...said.skip(i).take(most),
                ].join('\n')
              : i == 0
                  ? cell
                  : '',
      ],
  ];
}

/// Finance dashboard — first screen of the accounting module. Seeds the
/// default travel chart of accounts on first run.
class FinanceDashboardScreen extends ConsumerStatefulWidget {
  const FinanceDashboardScreen({super.key});

  @override
  ConsumerState<FinanceDashboardScreen> createState() =>
      _FinanceDashboardScreenState();
}

class _FinanceDashboardScreenState
    extends ConsumerState<FinanceDashboardScreen> {
  bool _seedTried = false;

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(finAccountsProvider);
    if (!_seedTried && accounts.hasValue && accounts.value!.isEmpty) {
      _seedTried = true;
      // Guarded: a seed failure here was an unhandled async error
      // on dashboard open. The voucher save re-seeds inside its
      // own try, so failing quietly here loses nothing.
      Future.microtask(() async {
        try {
          await seedDefaultAccounts();
        } catch (_) {/* re-seeded at first voucher save */}
      });
    }
    return const _OverviewTab();
  }
}

/// Voucher register. [only] pins the screen to one voucher type — used
/// by the Journal Entries / Payments / Receipts sidebar sections.
class VouchersScreen extends StatelessWidget {
  const VouchersScreen({super.key, this.only});

  final VoucherType? only;

  @override
  Widget build(BuildContext context) => _VouchersTab(only: only);
}

/// The company manager keeps the agent, customer and vendor accounts
/// but does not see the ledger: no balances, statements or openings.
bool isPartyBookOnly(StaffMember? m) =>
    m != null &&
    m.role == StaffRole.systemAdmin.id &&
    !m.worksAccounts &&
    m.department != Department.superAdmin;

/// Master records screen for one party type: customer | agent | vendor.
class FinPartiesScreen extends StatelessWidget {
  const FinPartiesScreen({super.key, required this.type});

  final String type;

  @override
  Widget build(BuildContext context) => _PartiesTab(fixedType: type);
}

class FileCostingScreen extends StatelessWidget {
  const FileCostingScreen({super.key});

  @override
  Widget build(BuildContext context) => const _FilesTab();
}

class ChartOfAccountsScreen extends StatelessWidget {
  const ChartOfAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) => const _AccountsTab();
}

class FinanceReportsScreen extends StatelessWidget {
  const FinanceReportsScreen({super.key});

  @override
  Widget build(BuildContext context) => const _ReportsTab();
}

/// Bank & cash accounts: balances at a glance, tap for the full ledger,
/// quick transfer between accounts.
class BankCashScreen extends ConsumerWidget {
  const BankCashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perms = ref.watch(finPermsProvider);
    final accounts = ref.watch(finAccountsProvider).value ?? const [];
    // Loading/denied must not render "Total Rs 0" over real balances.
    final txnsAsync = ref.watch(finTxnsProvider);
    if (!txnsAsync.hasValue) {
      return AsyncSection<List<FinTxn>>(
          value: txnsAsync,
          what: 'bank & cash',
          onRetry: () => ref.invalidate(finTxnsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final txns = txnsAsync.value!;
    final cashAccounts =
        accounts.where((a) => a.isCash && a.enabled).toList();
    final total = cashAccounts.fold(
        0, (num s, a) => s + accountDisplayBalance(a, txns));
    final now = DateTime.now();
    final cashIds = {for (final a in cashAccounts) a.id};
    final nameById = {for (final a in accounts) a.id: a.name};
    // This month's movement, per account and across all of them. A
    // transfer between two own accounts is neither money in nor out.
    final monthIn = <String, num>{}, monthOut = <String, num>{};
    num allIn = 0, allOut = 0;
    for (final t in txns) {
      if (t.voided || t.date.year != now.year || t.date.month != now.month) {
        continue;
      }
      final dr = cashIds.contains(t.debitAccountId);
      final cr = cashIds.contains(t.creditAccountId);
      if (dr) {
        monthIn[t.debitAccountId] =
            (monthIn[t.debitAccountId] ?? 0) + t.amountPkr;
      }
      if (cr) {
        monthOut[t.creditAccountId] =
            (monthOut[t.creditAccountId] ?? 0) + t.amountPkr;
      }
      if (dr && !cr) allIn += t.amountPkr;
      if (cr && !dr) allOut += t.amountPkr;
    }
    final recent = [
      for (final t in txns)
        if (!t.voided &&
            (cashIds.contains(t.debitAccountId) ||
                cashIds.contains(t.creditAccountId)))
          t,
    ]..sort((a, b) => b.date.compareTo(a.date));
    // One payment is one line however many invoices it went on: the bank's
    // own paper has one deposit of it (owner, 23 Dec 2026).
    String till(String id) => cashIds.contains(id) ? id : '';
    final movements = pay.ledgerRows(recent,
        byParty: false,
        side: (t) => '${till(t.debitAccountId)}|${till(t.creditAccountId)}');
    final byNumber = _invoicesByNumber(
        ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[]);
    // The window a line opens reads from here whose entry it is.
    ref.watch(partiesProvider);

    Widget heroButton(String key, IconData icon, String label,
            VoidCallback onTap, {bool solid = false}) =>
        solid
            ? FilledButton.icon(
                key: ValueKey(key),
                onPressed: onTap,
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.ink800),
                icon: Icon(icon, size: 17),
                label: Text(label))
            : OutlinedButton.icon(
                key: ValueKey(key),
                onPressed: onTap,
                style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.heroTileLine)),
                icon: Icon(icon, size: 17),
                label: Text(label));

    Widget heroFigure(String label, String value, IconData icon) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: AppColors.heroAccent),
              const SizedBox(width: 6),
              Text('$label  ',
                  style: AppType.bodySmall(color: AppColors.textOnDarkFaint)
                      .copyWith(fontSize: 12)),
              Text(value,
                  style: moneyStyle(
                      color: Colors.white, size: 13, weight: FontWeight.w700)),
            ]);

    final hero = Container(
      key: const ValueKey('bank-cash-header'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.lg), // density: generous
      decoration: BoxDecoration(
        gradient: AppColors.inkGradient,
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: AppShadows.e2,
      ),
      child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.lg,
          runSpacing: AppSpace.md,
          children: [
            Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('TOTAL IN CASH AND BANK',
                      style: AppType.eyebrow(color: AppColors.textOnDarkFaint)
                          .copyWith(fontSize: 10.5)),
                  const SizedBox(height: 6),
                  Text('Total ${_rs(total)}',
                      key: const ValueKey('bank-total'),
                      style: moneyStyle(
                          color: Colors.white,
                          size: 30,
                          weight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 20, runSpacing: 6, children: [
                    heroFigure('In this month', _rs(allIn), Icons.south_west),
                    heroFigure(
                        'Out this month', _rs(allOut), Icons.north_east),
                    heroFigure(
                        'Accounts', '${cashAccounts.length}',
                        Icons.account_balance_outlined),
                  ]),
                ]),
            if (perms.can('post'))
              Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                heroButton('bank-receive', Icons.south_west, 'Receive money',
                    () => showReceivePayment(context),
                    solid: true),
                heroButton(
                    'bank-pay',
                    Icons.north_east,
                    'Pay out',
                    () => showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) =>
                            const _VoucherDialog(type: VoucherType.payment))),
                heroButton(
                    'bank-transfer',
                    Icons.swap_horiz,
                    'Transfer',
                    () => showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) =>
                            const _VoucherDialog(type: VoucherType.transfer))),
              ]),
          ]),
    );

    Widget accountCard(FinAccount a, double width) {
      final bal = accountDisplayBalance(a, txns);
      final moneyIn = monthIn[a.id] ?? 0, moneyOut = monthOut[a.id] ?? 0;
      final share = total > 0 && bal > 0 ? (bal / total).clamp(0.0, 1.0) : 0.0;
      final isBank = !(a.id == kCashId ||
          a.name.toLowerCase().contains('cash'));
      return SizedBox(
        width: width,
        child: Material(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            key: ValueKey('bank-account-${a.id}'),
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => showDialog<void>(
                context: context, builder: (_) => _LedgerDialog(account: a)),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: cc.line),
                boxShadow: AppShadows.e1,
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: AppColors.inkGradient,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Icon(
                            isBank
                                ? Icons.account_balance_outlined
                                : Icons.payments_outlined,
                            color: cc.gold300,
                            size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      AppType.h3().copyWith(fontSize: 15)),
                              Text(isBank ? 'Bank account' : 'Cash in hand',
                                  style: AppType.bodySmall(
                                          color: cc.textTertiary)
                                      .copyWith(fontSize: 11.5)),
                            ]),
                      ),
                      Icon(Icons.chevron_right,
                          size: 18, color: cc.textTertiary),
                    ]),
                    const SizedBox(height: 16),
                    Text(_rs(bal),
                        style: moneyStyle(
                            color: bal >= 0 ? cc.textPrimary : cc.error,
                            size: 22,
                            weight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: LinearProgressIndicator(
                        value: share,
                        minHeight: 4,
                        backgroundColor: cc.mist,
                        color: cc.gold600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                        total > 0
                            ? '${(share * 100).round()}% of all cash and bank'
                            : 'Tap for the full ledger',
                        style: AppType.bodySmall(color: cc.textTertiary)
                            .copyWith(fontSize: 11)),
                    const SizedBox(height: 12),
                    Container(
                      key: ValueKey('bank-month-${a.id}'),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: cc.mist.withValues(alpha: .6),
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                      child: Row(children: [
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('IN THIS MONTH',
                                    style: AppType.eyebrow(
                                            color: cc.textTertiary)
                                        .copyWith(fontSize: 9.5)),
                                Text(_rs(moneyIn),
                                    style: moneyStyle(
                                        color: cc.success, size: 13)),
                              ]),
                        ),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('OUT THIS MONTH',
                                    style: AppType.eyebrow(
                                            color: cc.textTertiary)
                                        .copyWith(fontSize: 9.5)),
                                Text(_rs(moneyOut),
                                    style: moneyStyle(
                                        color: cc.error, size: 13)),
                              ]),
                        ),
                      ]),
                    ),
                  ]),
            ),
          ),
        ),
      );
    }

    const moveCols = [
      LedgerCol('Date', width: 88),
      LedgerCol('Voucher #', width: 184),
      LedgerCol('Narration', flex: 6),
      LedgerCol('Account', flex: 4),
      LedgerCol('Money in', width: 120, right: true),
      LedgerCol('Money out', width: 120, right: true),
    ];

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        const SectionToolbar(
          title: 'Bank & Cash Accounts',
          subtitle: 'Add more bank or cash accounts from Chart of '
              'Accounts (mark them "Cash or bank account").',
        ),
        const SizedBox(height: AppSpace.md),
        hero,
        const SizedBox(height: AppSpace.md),
        if (cashAccounts.isEmpty)
          const SizedBox(
            height: 320,
            child: EmptyState.noneExist(
              icon: Icons.account_balance_outlined,
              title: 'No cash or bank accounts yet',
              message: 'Mark an account as "Cash or bank '
                  'account" in Chart of Accounts and its '
                  'balance will appear here.',
            ),
          )
        else ...[
          LayoutBuilder(builder: (context, box) {
            final cols = box.maxWidth >= 1100
                ? 3
                : box.maxWidth >= 700
                    ? 2
                    : 1;
            final w = (box.maxWidth - (cols - 1) * AppSpace.md) / cols;
            return Wrap(
                spacing: AppSpace.md,
                runSpacing: AppSpace.md,
                children: [for (final a in cashAccounts) accountCard(a, w)]);
          }),
          const SizedBox(height: AppSpace.lg),
          WorkPanel(
            key: const ValueKey('bank-recent'),
            title: 'Recent movements',
            subtitle: 'The latest money in and out across every cash '
                'and bank account.',
            bodyPadding: EdgeInsets.zero,
            child: recent.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Text('No money has moved yet.',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                  )
                : LayoutBuilder(builder: (context, box) {
                    final table = box.maxWidth >= 820;
                    return Column(children: [
                      if (table) const LedgerHeader(moveCols),
                      for (final (i, row) in movements.take(15).indexed)
                        () {
                          final t = row.first;
                          final amount = row.amountPkr;
                          final tags = tagsOfPayment(row, byNumber);
                          final below = tags.isEmpty
                              ? null
                              : PaymentTags(tags,
                                  most: 3,
                                  onOpen: (number) =>
                                      openPaidNumber(context, ref, number));
                          void open() {
                            if (!showPaymentEntry(context, ref, row)) {
                              showVoucherDetail(context, t);
                            }
                          }

                          final dr = cashIds.contains(t.debitAccountId);
                          final cr = cashIds.contains(t.creditAccountId);
                          final account = dr && cr
                              ? '${nameById[t.creditAccountId]} to '
                                  '${nameById[t.debitAccountId]}'
                              : nameById[
                                      dr ? t.debitAccountId : t.creditAccountId] ??
                                  '';
                          final narration = row.isShared
                              ? pay.paymentWords(row)
                              : t.description.isEmpty
                                  ? t.voucher.label
                                  : t.description;
                          if (!table) {
                            return LineWithBelow(
                              key: ValueKey('bank-move-$i'),
                              onTap: open,
                              below: below,
                              line: ListTile(
                              dense: true,
                              onTap: open,
                              title: Text(narration,
                                  maxLines: row.isShared ? 2 : 1,
                                  overflow: TextOverflow.ellipsis),
                              subtitle: Text('${_d(t.date)} · $account',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              trailing: Text(
                                  dr && cr
                                      ? _rs(amount)
                                      : dr
                                          ? '+ ${_rs(amount)}'
                                          : '− ${_rs(amount)}',
                                  style: moneyStyle(
                                      color: dr && cr
                                          ? null
                                          : dr
                                              ? cc.success
                                              : cc.error,
                                      size: 13)),
                            ));
                          }
                          Text small(String v, {Color? c, int lines = 1}) =>
                              Text(v,
                              maxLines: lines,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall(
                                      color: c ?? cc.textSecondary)
                                  .copyWith(fontSize: 12.5));
                          return LedgerRow(
                              key: ValueKey('bank-move-$i'),
                              cols: moveCols,
                              onTap: open,
                              below: below,
                              cells: [
                            small(_d(t.date), c: cc.textPrimary),
                            Text(row.number,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: moneyStyle(
                                    color: cc.textSecondary,
                                    size: 12,
                                    weight: FontWeight.w500)),
                            small(narration,
                                c: cc.textPrimary,
                                lines: row.isShared ? 2 : 1),
                            small(account),
                            Text(dr ? _n.format(amount) : '',
                                style: moneyStyle(color: cc.success)),
                            Text(cr ? _n.format(amount) : '',
                                style: moneyStyle(color: cc.error)),
                          ]);
                        }(),
                    ]);
                  }),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Overview
// ---------------------------------------------------------------------------

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(finAccountsProvider).value ?? const [];
    // The ledger stream is the dashboard: while it loads (or if this
    // account cannot read it) every card would render as zero books —
    // indistinguishable from an empty business. Say "loading" and
    // "no access" in words instead.
    final txnsAsync = ref.watch(finTxnsProvider);
    if (!txnsAsync.hasValue) {
      return AsyncSection<List<FinTxn>>(
          value: txnsAsync,
          what: 'the finance dashboard',
          onRetry: () => ref.invalidate(finTxnsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final txns = txnsAsync.value!;
    final parties = ref.watch(partiesProvider).value ?? const [];
    final files = ref.watch(bookingFilesProvider).value ?? const [];

    final cashAccounts =
        accounts.where((a) => a.isCash && a.enabled).toList();
    final cashTotal = cashAccounts.fold(
        0, (num acc, a) => acc + accountDisplayBalance(a, txns));
    final receivable = parties
        .where((p) => p.isReceivable && p.enabled)
        .fold<num>(0, (acc, p) => acc + partyBalance(p, txns));
    final payable = parties
        .where((p) => !p.isReceivable && p.enabled)
        .fold<num>(0, (acc, p) => acc + partyBalance(p, txns));

    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final pnl = profitAndLoss(accounts, txns, monthStart, now);
    final openFiles = files.where((f) => f.status == 'open').toList();
    final fileProfit = files.fold<num>(0, (acc, f) => acc + f.profit);
    final salesEntries = pnl.income.entries
        .where((e) => e.key.group == 'Sales')
        .toList();
    final salesTotal =
        salesEntries.fold<num>(0, (acc, e) => acc + e.value);

    // Slivers, not one scroll column: band + cards in one sliver,
    // the two panels in the next at NATURAL content height — the
    // page ends after the panels instead of stretching them to
    // the viewport (which left ~60% empty white inside each panel
    // when the month's data was thin).
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.lg, AppSpace.lg, AppSpace.lg, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          // The two figures the owner opens this screen for — cash
          // in hand and the month's profit — on the console's one
          // brand surface, the shared navy band (ConsoleHero), with
          // the same glass panes the Sales dashboard uses. Same folds
          // as before; display only. The band's colours are fixed
          // (not cc), so it stays navy in both brightnesses.
          LayoutBuilder(builder: (context, constraints) {
            // Side by side only where a pane holds a nine-digit figure
            // at close to full size. From 768 px the two panes had 149
            // px each and a real balance printed at 20 px, smaller
            // than the 24 px tiles under the band; stacked, it prints
            // at the full 30.
            final wide = constraints.maxWidth >= 960;
            final head = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const HeroChip(
                  icon: Icons.account_balance_outlined,
                  label: 'Accounts & Finance',
                ),
                const SizedBox(height: AppSpace.md),
                Text('Finance overview',
                    style: AppType.h1(color: AppColors.textOnDark)
                        .copyWith(fontSize: 30, letterSpacing: -0.8)),
                const SizedBox(height: AppSpace.sm),
                // The day the figures stand at. (Cash and bank is a
                // balance, not a month's movement; each figure's own
                // caption says what it covers.)
                Text('As of ${DateFormat('d MMM yyyy').format(now)}',
                    style: AppType.bodySmall(
                        color: AppColors.textOnDarkMuted)),
              ],
            );
            final cashCaption = cashAccounts.length == 1
                ? '1 account'
                : '${cashAccounts.length} accounts';
            // On a phone the band is the header and nothing more; the
            // two headline figures follow it as full-width white tiles,
            // where a nine-digit balance still prints at full size.
            // (Inside the band, two panes side by side shrank a real
            // balance to half the size of the tiles underneath.)
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConsoleHero(
                    padding: const EdgeInsets.all(AppSpace.md + 4),
                    child: head,
                  ),
                  const SizedBox(height: AppSpace.smd),
                  StatCard(
                      label: 'Cash & bank',
                      caption: cashCaption,
                      value: _rs(cashTotal),
                      icon: Icons.account_balance_wallet_outlined,
                      color: cc.ink800),
                  if (ref.watch(profitVisibleProvider)) ...[
                    const SizedBox(height: AppSpace.smd),
                    StatCard(
                        label: 'Net profit',
                        caption: 'this month',
                        value: _rs(pnl.netProfit),
                        icon: Icons.savings_outlined,
                        color: pnl.netProfit >= 0 ? cc.success : cc.error),
                  ],
                ],
              );
            }
            final figures = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: HeroStat(
                      label: 'Cash & bank',
                      value: _rs(cashTotal),
                      caption: cashCaption),
                ),
                if (ref.watch(profitVisibleProvider)) ...[
                  const SizedBox(width: AppSpace.smd),
                  Expanded(
                    child: HeroStat(
                        label: 'Net profit',
                        value: _rs(pnl.netProfit),
                        caption: 'This month'),
                  ),
                ],
              ],
            );
            return ConsoleHero(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 5, child: head),
                        const SizedBox(width: AppSpace.xl),
                        Expanded(flex: 6, child: figures),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        head,
                        const SizedBox(height: AppSpace.lg),
                        figures,
                      ],
                    ),
            );
          }),
          // What is waiting for Accounts, one press away.
          if (canPostLedger(ref.watch(staffSelfProvider).value)) ...[
            const SizedBox(height: AppSpace.md),
            const AccountsQueue(),
          ],
          const SizedBox(height: AppSpace.xl),
          // The remaining figures as the shared StatCard strip
          // (the private _Kpi is deleted). StatCard still carries
          // its own fixed 190px width, so each tile is wrapped in a
          // parent-computed SizedBox — the dashboard's pattern —
          // which also keeps working when the shell unifies the
          // tile to parent width.
          LayoutBuilder(builder: (context, constraints) {
            final w = constraints.maxWidth;
            final cards = <Widget>[
              // Short labels + captions: the tile label is one line
              // with ellipsis, and "RECEIVABLE (CUSTOMERS OWE…"
              // truncated mid-word. The qualifier rides as the
              // caption instead.
              StatCard(
                  label: 'Receivable',
                  caption: 'customers owe us',
                  value: _rs(receivable),
                  icon: Icons.call_received,
                  color: cc.success),
              StatCard(
                  label: 'Payable',
                  caption: 'we owe vendors',
                  value: _rs(payable),
                  icon: Icons.call_made,
                  color: cc.error),
              // Every tile carries a caption, so they are one
              // height and no label is cut short on a phone
              // ("INCOME · TH…").
              StatCard(
                  label: 'Income',
                  caption: 'this month',
                  value: _rs(pnl.totalIncome),
                  icon: Icons.trending_up,
                  color: cc.success),
              // Cost of Sales (what vendors charge for what we
              // sold) and Operating Expenses (running the office)
              // stand apart: one merged "Expenses" tile read as
              // office spending alone.
              StatCard(
                  label: 'Cost of sales',
                  caption: 'this month',
                  value: _rs(pnl.totalCostOfSales),
                  icon: Icons.trending_down,
                  color: cc.error),
              StatCard(
                  label: 'Operating expenses',
                  caption: 'this month',
                  value: _rs(pnl.totalOperatingExpenses),
                  icon: Icons.trending_down,
                  color: cc.error),
              StatCard(
                  label: 'Open files',
                  caption: 'not closed yet',
                  value: '${openFiles.length}',
                  icon: Icons.folder_open_outlined,
                  color: cc.ink800),
              if (ref.watch(profitVisibleProvider)) StatCard(
                  label: 'File margin',
                  caption: 'profit on all files',
                  value: _rs(fileProfit),
                  icon: Icons.pie_chart_outline,
                  // Sign-coloured like Receivable/Payable beside
                  // it — a static ice tint said nothing about a
                  // negative margin.
                  color: fileProfit >= 0 ? cc.success : cc.error),
            ];
            final columns =
                w >= 1180 ? cards.length : w >= 640 ? 3 : 2;
            final width =
                ((w - (columns - 1) * AppSpace.md) / columns)
                    .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.md,
              children: [
                for (final c in cards) SizedBox(width: width, child: c),
              ],
            );
          }),
          const SizedBox(height: AppSpace.xl),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
            // Stacks below the shared narrow breakpoint (640) via
            // AdaptiveRow — the old Row never stacked, squeezing both
            // panels to ~175px on a phone (§2.5). Top-aligned at
            // natural height: each panel is as tall as its rows.
            child: AdaptiveRow(
              spacing: AppSpace.md,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _PanelCard(
                    title: 'Cash & bank balances',
                    child: Column(children: [
                      for (final a in cashAccounts)
                        _row(a.name,
                            _rs(accountDisplayBalance(a, txns))),
                      if (cashAccounts.isEmpty)
                        Text('Setting up your chart of accounts…',
                            style: AppType.bodySmall())
                      else ...[
                        const Divider(height: AppSpace.md),
                        _row('Total', _rs(cashTotal)),
                      ],
                    ]),
                  ),
                ),
                Expanded(
                  child: _PanelCard(
                    title: 'Sales by department · this month',
                    child: Column(children: [
                      for (final e in salesEntries)
                        _row(e.key.name, _rs(e.value)),
                      if (salesEntries.isEmpty)
                        Text('No sales vouchers this month yet.',
                            style: AppType.bodySmall())
                      else ...[
                        const Divider(height: AppSpace.md),
                        _row('Total', _rs(salesTotal)),
                      ],
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The name wraps and the figure keeps its width: a long
            // bank account name pushed its balance off a 360 px phone.
            Expanded(child: Text(label, style: AppType.bodySmall())),
            const SizedBox(width: AppSpace.sm),
            Text(value,
                style: AppType.h3().copyWith(fontSize: 14,
                    fontFeatures: const [
                      FontFeature.tabularFigures()
                    ])),
          ],
        ),
      );
}

// The private _Kpi tile (fixed 250px, AppShadows.rest) is deleted:
// the overview now composes the shared StatCard (see _OverviewTab),
// so finance, dashboard and the desk share one tile grammar (§2.5).

class _PanelCard extends StatelessWidget {
  const _PanelCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        // e1, not the marketing `rest` shadow: a resting panel sits
        // ON the page; the raised tier (e2) belongs to the band and
        // sticky bars (slice-09 S-1).
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sentence case at reading weight, like the dashboard's
          // panels: a panel title is a name, not a shout.
          Text(title,
              style: AppType.h3(color: cc.textPrimary)
                  .copyWith(fontSize: 15, letterSpacing: -0.1)),
          const SizedBox(height: AppSpace.smd),
          Container(height: 1, color: cc.line.withValues(alpha: .6)),
          const SizedBox(height: AppSpace.smd),
          child,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Vouchers
// ---------------------------------------------------------------------------

class _VouchersTab extends ConsumerStatefulWidget {
  const _VouchersTab({this.only});

  /// Pins the register to one voucher type (Journal / Payment / Receipt
  /// sidebar sections). Null = full register with a type filter.
  final VoucherType? only;

  @override
  ConsumerState<_VouchersTab> createState() => _VouchersTabState();
}

class _VouchersTabState extends ConsumerState<_VouchersTab> {
  /// The vouchers this login may make by hand: every type but a sale, or
  /// the journal alone for one that writes journals only.
  List<VoucherType> _creatable(FinanceUser perms) => [
        for (final t in widget.only == null
            ? VoucherType.values
            : [
                // Vendor bill and vendor payment are one door now
                // (owner, 26 Dec): the payment tab creates through
                // the same Vendor bill popup.
                if (widget.only == VoucherType.payment)
                  VoucherType.bill
                else
                  widget.only!,
              ])
          if (t != VoucherType.sale &&
              t != VoucherType.payment &&
              (perms.can('post') ||
                  (t == VoucherType.journal && perms.can('journal'))))
            t,
      ];

  VoucherType? _filter;
  String _search = '';
  DateTimeRange? _range;

  /// Owner, 26 Dec: choose a vendor and only that vendor's bills
  /// stand below; choose an agent and only that agent's invoices
  /// (and entries) stand below — no bill number needed.
  String? _agentId;
  String? _vendorId;

  @override
  void initState() {
    super.initState();
    _filter = widget.only;
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    final creatable = _creatable(perms);
    final txnsAsync = ref.watch(finTxnsProvider);
    if (!txnsAsync.hasValue) {
      return AsyncSection<List<FinTxn>>(
          value: txnsAsync,
          what: 'the voucher register',
          onRetry: () => ref.invalidate(finTxnsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final txns = txnsAsync.value!;
    final accounts = ref.watch(finAccountsProvider).value ?? const [];
    final parties = ref.watch(partiesProvider).value ?? const [];
    final byId = {for (final a in accounts) a.id: a};
    final partyById = {for (final p in parties) p.id: p};
    var shown = _filter == null
        ? txns
        : txns.where((t) => t.voucher == _filter).toList();
    if (_range != null) {
      final end = _range!.end.add(const Duration(days: 1));
      shown = shown
          .where((t) =>
              !t.date.isBefore(_range!.start) && t.date.isBefore(end))
          .toList();
    }
    if (_agentId != null) {
      shown = shown.where((t) => t.partyId == _agentId).toList();
    }
    if (_vendorId != null) {
      shown = shown.where((t) => t.partyId == _vendorId).toList();
    }
    if (_search.trim().isNotEmpty) {
      final q = _search.trim().toLowerCase();
      shown = shown
          .where((t) =>
              t.refNo.toLowerCase().contains(q) ||
              t.description.toLowerCase().contains(q) ||
              (partyById[t.partyId]?.name.toLowerCase().contains(q) ??
                  false) ||
              amountMatches(t.amountPkr, q))
          .toList();
    }

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Shared SectionToolbar (premium pass): the register had
          // no header at all — controls floated in one Row that
          // overflowed at 390px. New Voucher stays the one primary;
          // exports ride as icon actions.
          SectionToolbar(
            title: widget.only == null
                ? 'Voucher Register'
                : '${widget.only!.label} Vouchers',
            subtitle: 'Every sale, receipt, bill, payment, expense, '
                'transfer and journal, newest first.',
            count: shown.length,
            actions: [
            // A sale is entered as an invoice (Invoices & Receipts,
            // Posting Center), which posts its own sale voucher: a
            // hand-made "Sale Invoice" voucher duplicated that (owner,
            // 19 Dec). Sale vouchers already made still list here.
            if (creatable.isNotEmpty)
              PopupMenuButton<VoucherType>(
                key: const ValueKey('voucher-new'),
                onSelected: (t) => t == VoucherType.bill
                    ? showVendorBill(context)
                    : showVoucherDialog(context, t),
                itemBuilder: (context) => [
                  for (final t in creatable)
                    PopupMenuItem(
                      value: t,
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            t == VoucherType.bill ? 'Vendor bill' : t.label),
                        subtitle: Text(
                            t == VoucherType.bill
                                ? 'Advance payment, a new service bill, '
                                    'or pay unpaid bills'
                                : t.hint,
                            style: AppType.bodySmall()
                                .copyWith(fontSize: 11)),
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: AppColors.goldGradient,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.add, size: 18, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                        widget.only == null
                            ? 'New Voucher'
                            : 'New ${widget.only!.label}',
                        style: AppType.button().copyWith(
                            fontSize: 13, color: Colors.white)),
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          // Controls wrap instead of overflowing: bordered type
          // filter (FilterDropdown grammar), the shared
          // ToolbarSearch, then date + export icons.
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
            if (widget.only == null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: cc.line),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  color: cc.surface,
                ),
                child: DropdownButton<VoucherType?>(
                  value: _filter,
                  hint: const Text('All types'),
                  underline: const SizedBox(),
                  isDense: true,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text('All types')),
                    for (final t in VoucherType.values)
                      DropdownMenuItem(value: t, child: Text(t.label)),
                  ],
                  onChanged: (t) => setState(() => _filter = t),
                ),
              ),
            ToolbarSearch(
              hint: 'Search ref / party / amount…',
              width: 320,
              onChanged: (v) => setState(() => _search = v),
            ),
            _partyFilterButton(
              context,
              key: const ValueKey('voucher-agent-filter'),
              icon: Icons.storefront_outlined,
              label: _agentId == null
                  ? 'Agent / customer'
                  : partyById[_agentId]?.name ?? 'Agent / customer',
              active: _agentId != null,
              options: [
                for (final p in parties)
                  if (p.type == 'agent' || p.type == 'customer')
                    PickOption(p.id, p.name,
                        subtitle: p.code,
                        tag: p.type == 'agent' ? 'Agent' : 'Customer',
                        search: p.phone),
              ],
              title: 'Choose agent / customer',
              onPicked: (id) => setState(() => _agentId = id),
            ),
            _partyFilterButton(
              context,
              key: const ValueKey('voucher-vendor-filter'),
              icon: Icons.factory_outlined,
              label: _vendorId == null
                  ? 'Vendor'
                  : partyById[_vendorId]?.name ?? 'Vendor',
              active: _vendorId != null,
              options: [
                for (final p in parties)
                  if (p.type == 'vendor')
                    PickOption(p.id, p.name,
                        subtitle: p.code, tag: 'Vendor', search: p.phone),
              ],
              title: 'Choose vendor',
              onPicked: (id) => setState(() => _vendorId = id),
            ),
            if (_agentId != null || _vendorId != null || _range != null)
              TextButton.icon(
                key: const ValueKey('voucher-clear-filters'),
                onPressed: () => setState(() {
                  _agentId = null;
                  _vendorId = null;
                  _range = null;
                }),
                icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                label: const Text('Clear filters'),
              ),
            OutlinedButton.icon(
              key: const ValueKey('voucher-date-range'),
              onPressed: () async {
                final r = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                  initialDateRange: _range,
                );
                if (r != null) setState(() => _range = r);
              },
              icon: const Icon(Icons.date_range, size: 16),
              label: Text(_range == null
                  ? 'Any date'
                  : '${_d(_range!.start)} – ${_d(_range!.end)}'),
            ),
            if (_range != null)
              IconButton(
                tooltip: 'Clear date filter',
                onPressed: () => setState(() => _range = null),
                icon: const Icon(Icons.close, size: 16),
              ),
            if (perms.can('export')) ...[
              IconButton(
                tooltip: 'Export to Excel (.xlsx)',
                onPressed: () =>
                    _export(shown, byId, partyById, csv: true),
                icon: const Icon(Icons.grid_on_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Export / print PDF',
                onPressed: () =>
                    _export(shown, byId, partyById, csv: false),
                icon:
                    const Icon(Icons.picture_as_pdf_outlined, size: 20),
              ),
            ],
          ]),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: shown.isEmpty
                ? (txns.isEmpty
                    ? const EmptyState.noneExist(
                        icon: Icons.receipt_long_outlined,
                        title: 'No vouchers yet',
                        message: 'Use "New Voucher" to record receipts, '
                            'bills, payments and expenses.',
                      )
                    : const EmptyState.noMatch())
                : LayoutBuilder(builder: (context, box) {
                    final table = box.maxWidth >= 900;
                    final compact = box.maxWidth < 1160;
                    num sum(bool Function(FinTxn) test) => shown
                        .where((t) => !t.voided && test(t))
                        .fold<num>(0, (a, t) => a + t.amountPkr);
                    final waitingApproval =
                        shown.where((t) => !t.approved && !t.voided).length;
                    // What the vouchers on screen add up to; voided
                    // ones count for nothing.
                    final totals = TotalsBar(
                      key: const ValueKey('voucher-totals'),
                      lead: '${shown.length} '
                          '${shown.length == 1 ? 'voucher' : 'vouchers'}',
                      items: [
                        (
                          'RECEIVED',
                          _rs(sum((t) => t.voucher == VoucherType.receipt)),
                          cc.success
                        ),
                        (
                          'PAID OUT',
                          _rs(sum((t) => t.voucher == VoucherType.payment)),
                          cc.error
                        ),
                        (
                          'VENDOR BILLS',
                          _rs(sum((t) => t.voucher == VoucherType.bill)),
                          null
                        ),
                        (
                          'AWAITING APPROVAL',
                          '$waitingApproval',
                          waitingApproval == 0 ? cc.success : cc.warning
                        ),
                      ],
                    );
                    Widget row(int i) {
                      final t = shown[i];
                      final party =
                          t.partyId == null ? null : partyById[t.partyId];
                      return _VoucherTile(
                          txn: t,
                          table: table,
                          compact: compact,
                          debit: byId[t.debitAccountId]?.name ?? '?',
                          credit: byId[t.creditAccountId]?.name ?? '?',
                          partyName: party?.name);
                    }

                    if (!table) {
                      return Column(children: [
                        Expanded(
                          child: ListView.separated(
                            itemCount: shown.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, i) => row(i),
                          ),
                        ),
                        totals,
                      ]);
                    }
                    return Container(
                      key: const ValueKey('voucher-table'),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: cc.surface,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: cc.line),
                        boxShadow: AppShadows.e1,
                      ),
                      child: Column(children: [
                        LedgerHeader(
                            compact ? kVoucherColsCompact : kVoucherCols),
                        Expanded(
                          child: ListView.builder(
                            itemCount: shown.length,
                            itemBuilder: (context, i) => row(i),
                          ),
                        ),
                        totals,
                      ]),
                    );
                  }),
          ),
        ],
      ),
    );
  }

  Widget _partyFilterButton(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    required bool active,
    required List<PickOption> options,
    required String title,
    required ValueChanged<String?> onPicked,
  }) =>
      OutlinedButton.icon(
        key: key,
        style: active
            ? OutlinedButton.styleFrom(
                backgroundColor: cc.ink800.withValues(alpha: .08),
                side: BorderSide(color: cc.ink800),
              )
            : null,
        onPressed: () async {
          final picked = await showSearchPicker(
            context,
            title: title,
            options: options,
            noneLabel: 'All',
          );
          if (picked == null) return;
          onPicked(picked.isEmpty ? null : picked);
        },
        icon: Icon(icon, size: 16),
        label: Text(label),
      );

  Future<void> _export(List<FinTxn> txns, Map<String, FinAccount> byId,
      Map<String, Party> partyById,
      {required bool csv}) {
    final headers = [
      'Date', 'Ref', 'Type', 'Party', 'Debit', 'Credit', 'Amount PKR',
      'Dept', 'Description', 'Status' //
    ];
    final rows = [
      for (final t in txns)
        [
          _d(t.date),
          t.refNo,
          t.voucher.label,
          t.partyId == null ? '' : (partyById[t.partyId]?.name ?? ''),
          byId[t.debitAccountId]?.name ?? '',
          byId[t.creditAccountId]?.name ?? '',
          _n.format(t.amountPkr),
          t.dept ?? '',
          t.description,
          t.voided
              ? 'VOID'
              : t.approved
                  ? ''
                  : 'AWAITING APPROVAL',
        ]
    ];
    return csv
        ? exportSheet('mavensfly-vouchers.csv', headers, rows)
        : runPdfGuarded(
            () => exportPdf('Voucher Register', headers, rows));
  }
}

/// Shows a voucher's attached document (image preview; other types show
/// the file name).
///
/// New vouchers keep the bytes in finTxns/{id}/blob/main so the finance
/// STREAM stays light (an inline 600KB receipt was re-downloaded on
/// every snapshot of every screen that watches vouchers); legacy
/// vouchers still carry the data inline and render exactly as before.
Future<void> _viewAttachment(BuildContext context, FinTxn txn) async {
  var data = txn.attachmentData ?? '';
  var loadFailed = false;
  if (data.isEmpty && txn.attachmentName.isNotEmpty) {
    try {
      final blob = await FirebaseFirestore.instance
          .doc('finTxns/${txn.id}/blob/main')
          .get();
      data = (blob.data()?['data'] as String?) ?? '';
      if (data.isEmpty) loadFailed = true;
    } catch (_) {
      // Was indistinguishable from "no attachment bytes": the card
      // now says the document could not be loaded.
      loadFailed = true;
    }
  }
  if (!context.mounted) return;
  final isImage = data.startsWith('data:image');
  final isPdf = data.startsWith('data:application/pdf');
  // Decoded BEFORE the dialog builds, guarded: corrupt or legacy
  // data used to throw inside the Dialog builder and crash the
  // build (audit N-10).
  Uint8List? bytes;
  if (isImage || isPdf) {
    try {
      bytes = base64Decode(data.substring(data.indexOf(',') + 1));
    } catch (_) {
      loadFailed = true;
    }
  }
  showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      // Premium chrome (close-out): header with the file name +
      // a visible Close (was tap-outside only). Same Open /
      // Download actions; the image branch keeps its viewer and
      // gains the same header above it.
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.lg, AppSpace.md, AppSpace.sm, AppSpace.sm),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: cc.gold100,
                borderRadius: BorderRadius.circular(AppRadius.xs),
              ),
              child: Icon(
                  isImage
                      ? Icons.image_outlined
                      : Icons.picture_as_pdf_outlined,
                  size: 17,
                  color: cc.gold600),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(txn.attachmentName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3()),
            ),
            IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ]),
        ),
        const Divider(height: 1),
        if (isImage && bytes != null)
          Flexible(
              child: InteractiveViewer(
                  child: Image.memory(bytes,
                      errorBuilder:
                          noPicture(name: txn.attachmentName, bytes: bytes))))
        else
          Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  loadFailed
                      ? 'This attachment could not be loaded. '
                          'Try again, or ask the person who posted '
                          'the voucher to re-attach it.'
                      : 'Attached document',
                  style: AppType.bodySmall()),
              // PDFs (the common case: supplier bills) used to be
              // a dead end here — name only, no way to open them.
              if (isPdf && bytes != null) ...[
                const SizedBox(height: AppSpace.md),
                Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => runPdfGuarded(
                            () => previewPdf(
                                bytes!, txn.attachmentName),
                            label: 'attachment PDF'),
                        icon:
                            const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Open'),
                      ),
                      FilledButton.icon(
                        onPressed: () => runPdfGuarded(
                            () => deliverPdf(
                                bytes!, txn.attachmentName),
                            label: 'attachment PDF'),
                        icon: const Icon(Icons.download_outlined,
                            size: 16),
                        label: const Text('Download'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Close'),
                      ),
                    ]),
              ] else ...[
                const SizedBox(height: AppSpace.md),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            ]),
          ),
      ]),
    ),
  );
}

Color _voucherColor(VoucherType t) => switch (t) {
      VoucherType.sale => cc.success,
      VoucherType.receipt => cc.ink500,
      VoucherType.bill => cc.error,
      VoucherType.payment => cc.gold700,
      VoucherType.expense => cc.error,
      VoucherType.transfer => cc.ink800,
      VoucherType.journal => cc.textTertiary,
    };

// The party's name has the width these columns leave it: 58 px more for
// Voucher # and Type cut "ZZ Makkah Towers Hotel" on a 1280 px laptop and
// gained nothing. A cost reference (`MF-INV-20261218-0001-COST-1`) folds in
// either width, and the type's tag fits itself to its column.
const kVoucherCols = [
  LedgerCol('Date', width: 88),
  LedgerCol('Voucher #', width: 184),
  LedgerCol('Type', width: 132),
  LedgerCol('Party / narration', flex: 6),
  LedgerCol('Debit', flex: 4),
  LedgerCol('Credit', flex: 4),
  LedgerCol('Amount (PKR)', width: 116, right: true),
  LedgerCol('Status', width: 86),
  LedgerCol('', width: 168, right: true),
];

/// The same register on a narrower desk: the two accounts ride under
/// the narration instead of taking a column each.
const kVoucherColsCompact = [
  LedgerCol('Date', width: 84),
  LedgerCol('Voucher #', width: 168),
  LedgerCol('Type', width: 124),
  LedgerCol('Party / narration', flex: 6),
  LedgerCol('Amount (PKR)', width: 108, right: true),
  LedgerCol('Status', width: 86),
  LedgerCol('', width: 128, right: true),
];

class _VoucherTile extends ConsumerWidget {
  const _VoucherTile(
      {required this.txn,
      required this.debit,
      required this.credit,
      this.partyName,
      this.table = false,
      this.compact = false});

  final FinTxn txn;
  final String debit;
  final String credit;
  final String? partyName;

  /// A row of the register table rather than a card.
  final bool table;

  /// Table mode without the debit and credit columns.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = _voucherColor(txn.voucher);
    final phone = !kMobileBefore &&
        !table &&
        MediaQuery.sizeOf(context).width < 600;
    final actions = <Widget>[
          // Owner, 21 Dec: every voucher opens — the (i) button and a
          // click anywhere on the row/card open the full entry popup
          // (debit account, credit account, proper entry, edit, and
          // un-void for a voided entry).
          IconButton(
            key: ValueKey('voucher-info-${txn.id}'),
            iconSize: 17,
            tooltip: 'View voucher details',
            onPressed: () => showVoucherDetail(context, txn),
            icon: Icon(Icons.info_outline, color: cc.ink600),
          ),
          if (!table && !txn.approved && !txn.voided)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: cc.error.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                      color: cc.error.withValues(alpha: .4)),
                ),
                child: Text('PENDING',
                    style: AppType.eyebrow(color: cc.error)
                        .copyWith(fontSize: 10, letterSpacing: 0.6)),
              ),
            ),
          if (txn.attachmentData != null ||
              txn.attachmentName.isNotEmpty)
            IconButton(
              iconSize: 16,
              tooltip: 'View attachment (${txn.attachmentName})',
              onPressed: () => _viewAttachment(context, txn),
              icon: Icon(Icons.attach_file,
                  color: cc.ink500),
            ),
          if (!table && !phone)
            Text(_rs(txn.amountPkr),
              softWrap: false,
              style: AppType.h3().copyWith(
                  fontSize: 15,
                  color: txn.voided
                      ? cc.textTertiary
                      : cc.textPrimary,
                  decoration:
                      txn.voided ? TextDecoration.lineThrough : null,
                  fontFeatures: const [
                    FontFeature.tabularFigures()
                  ])),
          // Per-voucher PDF download (owner request 2026-11-16): one tap
          // per row, file named after the voucher ref. Gated on the
          // `export` permission — the same gate as the whole-register
          // PDF export above. The icon is a neutral download, NOT the
          // red block icon beside it (that is VOID). A voided voucher
          // still downloads, stamped VOID in the PDF.
          if (ref.watch(finPermsProvider).can('export'))
            VoucherPdfDownloadButton(
                txn: txn,
                debit: debit,
                credit: credit,
                partyName: partyName,
                details: voucherDetailLines(
                    txn, ref.watch(invoicesProvider).value ?? const [],
                    txns: ref.watch(finTxnsProvider).value ?? const [])),
          DocumentsIconButton(
              link: DocLink(
                  switch (txn.voucher) {
                    // A refund and a credit / debit note are filed as such.
                    _ when txn.refNo.endsWith('-REFUND') => 'refund',
                    _ when txn.description.startsWith('Credit note ') ||
                          txn.description.startsWith('Debit note ') =>
                      'adjustment',
                    VoucherType.receipt => 'receipt',
                    VoucherType.bill => 'vendorBill',
                    VoucherType.payment => 'payment',
                    _ => 'journal',
                  },
                  txn.refNo,
                  '${txn.refNo} · $partyName'),
              category: switch (txn.voucher) {
                VoucherType.receipt => 'receipt',
                VoucherType.bill => 'supplierInvoice',
                VoucherType.payment => 'paymentProof',
                _ => 'other',
              },
              title: 'Files · ${txn.refNo}',
              partyId: txn.partyId ?? '',
              partyName: partyName ?? ''),
          if (!txn.approved &&
              !txn.voided &&
              ref.watch(finPermsProvider).can('approve'))
            IconButton(
              key: ValueKey('voucher-approve-${txn.id}'),
              iconSize: 18,
              tooltip: 'Approve entry',
              // Confirmed, then awaited through runGuarded: the old
              // fire-and-forget write gave no feedback either way —
              // a denial was invisible and the badge just stayed
              // (audit H-8), and approval is an irreversible post
              // that never asked (M-2). Every line of a journal goes
              // together (22 Dec): this row alone left one leg live
              // and the other pending.
              onPressed: () => _approveVoucherEntry(context, ref, txn),
              icon: Icon(Icons.task_alt, color: cc.success),
            ),
          if (!txn.voided && ref.watch(finPermsProvider).can('void'))
            IconButton(
              key: ValueKey('voucher-void-${txn.id}'),
              iconSize: 16,
              tooltip: 'Void voucher (kept for audit)',
              // The same whole-entry void as the entry window's (22 Dec):
              // the row's own dialog wrote this row alone, half-voiding a
              // journal of two lines.
              onPressed: () => _setVoucherVoided(context, ref, txn, true),
              icon: Icon(Icons.block, color: cc.error),
            ),
    ];
    if (table) {
      final strike = txn.voided ? TextDecoration.lineThrough : null;
      Text cell(String v, {Color? c, int lines = 1}) => Text(v,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall(color: c ?? cc.textSecondary)
              .copyWith(fontSize: 12.5));
      return LedgerRow(
        cols: compact ? kVoucherColsCompact : kVoucherCols,
        faded: txn.voided,
        onTap: () => showVoucherDetail(context, txn),
        cells: [
          cell(_d(txn.date), c: cc.textPrimary),
          // A cost reference (`…-0001-COST-1`) is longer than the
          // column: it folds onto a second line, and with large text a
          // third, instead of ending in an ellipsis.
          Text(txn.refNo,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: moneyStyle(
                  color: cc.textSecondary, size: 12, weight: FontWeight.w500)),
          // Whole at every text size: "CUSTOMER RECEIPT" shrinks to the
          // column, a hair at the normal size.
          FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: TypeTag(txn.voucher.label, color)),
          Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    partyName ??
                        (txn.description.isEmpty ? '—' : txn.description),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body().copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        decoration: strike)),
                if (partyName != null && txn.description.isNotEmpty)
                  cell(txn.description, c: cc.textTertiary),
                if (compact) cell('Dr $debit / Cr $credit', c: cc.textTertiary),
              ]),
          if (!compact) cell(debit, lines: 2),
          if (!compact) cell(credit, lines: 2),
          // One line at every size: "12,345,678.5" with a "0" under it is
          // no amount.
          FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(_n.format(txn.amountPkr),
                  style: moneyStyle(
                          color:
                              txn.voided ? cc.textTertiary : cc.textPrimary,
                          weight: FontWeight.w700)
                      .copyWith(decoration: strike))),
          txn.voided
              ? const StatusChip.cancelled('VOID')
              : txn.approved
                  ? const StatusChip.confirmed('POSTED')
                  : const StatusChip.followUp('PENDING'),
          FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(mainAxisSize: MainAxisSize.min, children: actions)),
        ],
      );
    }
    // On a phone the type, the amount and five icons on one line left
    // the party's name no room at all: the card is stacked instead.
    if (phone) {
      final strike = txn.voided ? TextDecoration.lineThrough : null;
      return Container(
        key: ValueKey('voucher-card-${txn.id}'),
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.line),
          boxShadow: AppShadows.e1,
        ),
        child: InkWell(
          onTap: () => showVoucherDetail(context, txn),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(children: [
                // Flexible beside a Spacer shared the free width in
                // halves, so "CUSTOMER RECEIPT" was cut to "CUSTOMER
                // RECE…" on a phone: the tag has the line, the
                // amount keeps its width.
                Expanded(
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: TypeTag(txn.voucher.label, color))),
                const SizedBox(width: 8),
                Text(_rs(txn.amountPkr),
                    softWrap: false,
                    style: AppType.h3().copyWith(
                        fontSize: 15,
                        color: txn.voided ? cc.textTertiary : cc.textPrimary,
                        decoration: strike,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                [
                  ?partyName,
                  if (txn.description.isNotEmpty) txn.description,
                  if (partyName == null && txn.description.isEmpty)
                    '$debit ‹ $credit',
                ].join(' · '),
                // A narration is read whole on the card, however long.
                style:
                    AppType.h3().copyWith(fontSize: 14, decoration: strike),
              ),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                  '${_d(txn.date)} · ${txn.refNo} · Dr $debit / Cr $credit'
                  '${txn.dept == null ? '' : ' · ${txn.dept}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall().copyWith(fontSize: 11.5)),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions),
            ),
          ],
          ),
        ),
      );
    }
    return Container(
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: ListTile(
        dense: true,
        onTap: () => showVoucherDetail(context, txn),
        leading: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(txn.voucher.label.toUpperCase(),
              style: AppType.eyebrow(color: color)
                  .copyWith(fontSize: 10, letterSpacing: 0.6)),
        ),
        title: Text(
          [
            ?partyName,
            if (txn.description.isNotEmpty) txn.description,
            if (partyName == null && txn.description.isEmpty)
              '$debit ‹ $credit',
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.h3().copyWith(
              fontSize: 14,
              decoration:
                  txn.voided ? TextDecoration.lineThrough : null),
        ),
        subtitle: Text(
            '${_d(txn.date)} · ${txn.refNo} · Dr $debit / Cr $credit'
            '${txn.dept == null ? '' : ' · ${txn.dept}'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall().copyWith(fontSize: 11)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: actions),
      ),
    
                    ),
                  );
  }
}


/// Owner, 21 Dec: click / (i) on any voucher opens the whole entry —
/// debit account, credit account, the proper double entry, every
/// entered detail, Edit, and Un-void when the entry was voided.
Future<void> showVoucherDetail(BuildContext context, FinTxn txn) =>
    showDialog<void>(
      context: context,
      builder: (_) => _VoucherDetailDialog(txn: txn),
    );

/// The same entry actions from any list (Recent 10 entries, owner
/// 22 Dec): edit on its own document where it has one, void with
/// confirm, print the voucher. Role checks stay with the caller
/// showing the buttons, exactly as inside the popup.
///
/// True when the edit ended in a void: a journal of several lines is
/// refused, and that box offers to void it (the caller may then close
/// its own window).
Future<bool> editVoucherEntry(
    BuildContext context, WidgetRef ref, FinTxn txn) {
  final docs = ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
  final doc = linkedInvoiceOf(txn, docs) ??
      docs.where((x) => x.number == txn.refNo).firstOrNull;
  if (doc != null && doc.kind == 'receipt') {
    showReceiptEditor(context, ref, doc);
  } else if (doc != null) {
    showInvoiceEditor(context, ProviderScope.containerOf(context),
        existing: doc, partyType: doc.partyType);
  } else {
    return _editVoucherEntry(context, ref, txn);
  }
  return Future.value(false);
}

/// True when the void landed (the caller may then close its own window).
Future<bool> voidVoucherEntry(
        BuildContext context, WidgetRef ref, FinTxn txn) =>
    _setVoucherVoided(context, ref, txn, true);

void printVoucherEntry(BuildContext context, WidgetRef ref, FinTxn txn) {
  final accounts = {
    for (final a
        in ref.read(finAccountsProvider).value ?? const <FinAccount>[])
      a.id: a.name,
  };
  final parties = {
    for (final p in ref.read(partiesProvider).value ?? const <Party>[])
      p.id: p.name,
  };
  final docs = ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
  final all = ref.read(finTxnsProvider).value ?? const <FinTxn>[];
  runPdfGuarded(
      () => printVoucherPdf(
          txn: txn,
          debitAccount: accounts[txn.debitAccountId] ?? txn.debitAccountId,
          creditAccount:
              accounts[txn.creditAccountId] ?? txn.creditAccountId,
          partyName: parties[txn.partyId] ?? '',
          details: voucherDetailLines(txn, docs, txns: all)),
      label: 'voucher PDF');
}

class _VoucherDetailDialog extends ConsumerWidget {
  const _VoucherDetailDialog({required this.txn});
  final FinTxn txn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Live copy, so void / un-void / edit reflect at once.
    final all = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
    final t = all.where((x) => x.id == txn.id).firstOrNull ?? txn;
    final accounts = {
      for (final a in ref.watch(finAccountsProvider).value ??
          const <FinAccount>[])
        a.id: a,
    };
    final parties = {
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        p.id: p,
    };
    final party = t.partyId == null ? null : parties[t.partyId];
    final docs = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    // A vendor bill's reference is `<invoice>-COST-<n>`, never the
    // invoice number: resolve the linked invoice so Costs and
    // vendors / Edit invoice stand on this popup too (owner, 22 Dec).
    InvoiceDoc? doc = linkedInvoiceOf(t, docs, txns: all);
    if (doc == null) {
      for (final x in docs) {
        if (x.number == t.refNo) {
          doc = x;
          break;
        }
      }
    }
    final perms = ref.watch(finPermsProvider);
    final me = ref.watch(staffSelfProvider).value;
    final canEdit = canEditStatementEntries(
      isCeo: me?.department == Department.superAdmin,
      worksAccounts: me?.worksAccounts ?? false,
      staffRole: me?.role ?? '',
      finance: perms,
    );
    final legs = [
      for (final x in all)
        if (x.refNo == t.refNo && x.refNo.isNotEmpty) x,
    ];
    final multiLeg = t.voucher == VoucherType.journal && legs.length > 1;
    final d = DateFormat('d MMM yyyy');
    String accName(String id) => accounts[id]?.name ?? id;
    final color = _voucherColor(t.voucher);
    // On a phone (22 Dec) the type tag, the status chip and the cross left
    // the title a column 40 px wide, which wrapped letter by letter and
    // left the table no height; the two 130 px amount columns overflowed
    // the window. There the tags go under the title and each line carries
    // its one amount under its account. Up to 560 px, not only on a phone:
    // at 480 the two amount columns left the account 18 px.
    final phone = MediaQuery.sizeOf(context).width < 560;
    final statusChip = t.voided
        ? const StatusChip.cancelled('VOID')
        : t.approved
            ? const StatusChip.confirmed('POSTED')
            : const StatusChip.followUp('PENDING');

    Widget section(String title) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 6),
          child: Text(title,
              style: AppType.eyebrow(color: cc.ink600)
                  .copyWith(fontSize: 11, letterSpacing: 1.1)),
        );

    // Owner, 26 Dec: the popup read messy — facts now stand in an
    // aligned two-column grid, each label over its value, inside one
    // bordered card. Hotel check-in/out, ticket segments, visa
    // client names: every entered fact, proper alignment.
    Widget factGrid(List<(String, String)> facts) {
      final clean = [
        for (final f in facts)
          if (f.$2.trim().isNotEmpty) f,
      ];
      if (clean.isEmpty) return const SizedBox.shrink();
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.line),
        ),
        child: LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth >= 560 ? 2 : 1;
          final w = (box.maxWidth - (cols - 1) * 20) / cols;
          return Wrap(spacing: 20, runSpacing: 12, children: [
            for (final f in clean)
              SizedBox(
                width: w,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f.$1.toUpperCase(),
                          style: AppType.eyebrow(color: cc.textTertiary)
                              .copyWith(fontSize: 10, letterSpacing: .8)),
                      const SizedBox(height: 2),
                      SelectableText(f.$2,
                          style: AppType.bodySmall(
                                  color: cc.textPrimary)
                              .copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35)),
                    ]),
              ),
          ]);
        }),
      );
    }

    // Every entered service fact: the voucher's own details first,
    // then the linked invoice lines' facts (guest, hotel, check-in,
    // check-out, segments, travellers), de-duplicated. Nights are
    // derived from check-in/out when not entered.
    final serviceFacts = <(String, String)>[];
    final seenFacts = <String>{};
    void addFact(String l, String v) {
      final key = '${l.toLowerCase()}|${v.trim().toLowerCase()}';
      if (v.trim().isEmpty || !seenFacts.add(key)) return;
      serviceFacts.add((l, v.trim()));
    }

    for (final f in t.details) {
      addFact(f.l, f.v);
    }
    if (doc != null) {
      // A bill / payment settling one shows that vendor's line(s)
      // only, never the invoice's other services.
      final billRef = settledCostBillRef(t, txns: all);
      var indexes = costLineIndexesOf(
          settledCostBill(t, all)?.description ?? t.description);
      if (indexes.isEmpty && billRef != null) {
        final n = int.tryParse(
            billRef.substring(billRef.lastIndexOf('-COST-') + 6));
        if (n != null && n >= 1) indexes = [n - 1];
      }
      final items = billRef == null
          ? doc.items
          : [
              for (final i in indexes)
                if (i < doc.items.length) doc.items[i],
            ];
      for (final item in items) {
        for (final f in item.details) {
          // Vendor paper facts: our selling rate is not one.
          if (billRef != null && saysOurPrice('${f.label}: ${f.value}')) {
            continue;
          }
          addFact(f.label, withoutOurRate(f.value));
        }
      }
    }
    DateTime? factDate(String needle) {
      for (final f in serviceFacts) {
        if (f.$1.toLowerCase().contains(needle)) {
          final parsed = DateTime.tryParse(f.$2.trim());
          if (parsed != null) return parsed;
        }
      }
      return null;
    }

    final checkIn = factDate('check-in') ?? factDate('check in');
    final checkOut = factDate('check-out') ?? factDate('check out');
    if (checkIn != null &&
        checkOut != null &&
        !serviceFacts.any((f) => f.$1.toLowerCase() == 'nights')) {
      final nights = checkOut.difference(checkIn).inDays;
      if (nights > 0) addFact('Nights', '$nights');
    }

    // The proper double entry: one debit line, one credit line,
    // amounts in their own columns, totals equal.
    Widget entryTable() {
      final amountStyle =
          moneyStyle(color: cc.textPrimary, weight: FontWeight.w700);
      Widget amountCell(String text, {TextStyle? style}) => SizedBox(
            width: 130,
            child: Text(text,
                textAlign: TextAlign.right, style: style ?? amountStyle),
          );
      Widget line(String side, String account, String? sub,
              {required bool debit}) =>
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              Container(
                width: 34,
                padding: const EdgeInsets.symmetric(vertical: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: (debit ? cc.ink800 : cc.success)
                      .withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: Text(side,
                    style: AppType.bodySmall(
                            color: debit ? cc.ink800 : cc.success)
                        .copyWith(
                            fontWeight: FontWeight.w800, fontSize: 11)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account,
                          style: AppType.body().copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: cc.textPrimary)),
                      if (sub != null && sub.isNotEmpty)
                        Text(sub,
                            style: AppType.bodySmall(
                                    color: cc.textSecondary)
                                .copyWith(fontSize: 12)),
                      // One amount per line on a phone, under its account.
                      if (phone)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                              '${debit ? 'Debit' : 'Credit'} PKR '
                              '${_n.format(t.amountPkr)}',
                              style: amountStyle),
                        ),
                    ]),
              ),
              if (!phone) ...[
                amountCell(debit ? _n.format(t.amountPkr) : '—'),
                amountCell(debit ? '—' : _n.format(t.amountPkr)),
              ],
            ]),
          );
      final headStyle =
          AppType.eyebrow(color: cc.textTertiary).copyWith(fontSize: 10.5);
      final totalStyle = moneyStyle(color: cc.ink800, weight: FontWeight.w800);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: cc.mist.withValues(alpha: .5),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: cc.line),
        ),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 2),
            child: Row(children: [
              const SizedBox(width: 44),
              Expanded(child: Text('ACCOUNT', style: headStyle)),
              if (!phone) ...[
                amountCell('DEBIT (PKR)', style: headStyle),
                amountCell('CREDIT (PKR)', style: headStyle),
              ],
            ]),
          ),
          const Divider(height: 1),
          line('Dr', accName(t.debitAccountId),
              party == null ? null : 'Party: ${party.name}',
              debit: true),
          const Divider(height: 1),
          line('Cr', accName(t.creditAccountId),
              party == null ? null : 'Party: ${party.name}',
              debit: false),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              const SizedBox(width: 44),
              Expanded(
                  child: Text('Total — entry balances',
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(fontWeight: FontWeight.w700))),
              if (phone)
                Text('PKR ${_n.format(t.amountPkr)}', style: totalStyle)
              else ...[
                amountCell(_n.format(t.amountPkr), style: totalStyle),
                amountCell(_n.format(t.amountPkr), style: totalStyle),
              ],
            ]),
          ),
        ]),
      );
    }

    // On a phone the reference stands on its own line, so it is never
    // broken mid-token ("MF-IN / V-2026…") beside the voucher type.
    final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (phone) ...[
            Text(t.voucher.label, style: AppType.h2Page()),
            Text(t.refNo,
                key: const ValueKey('voucher-detail-ref'),
                style: AppType.h3().copyWith(fontSize: 15)),
          ] else
            Text('${t.voucher.label} · ${t.refNo}', style: AppType.h2Page()),
          Text(
              '${d.format(t.date)}'
              '${party == null ? '' : '  ·  ${party.name}'}'
              '${canEdit ? '' : '  ·  View only'}',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ]);
    final tags = <Widget>[TypeTag(t.voucher.label, color), statusChip];
    final closeButton = IconButton(
      tooltip: 'Close',
      icon: const Icon(Icons.close),
      onPressed: () => Navigator.pop(context),
    );
    // On a phone the two tags beside the heading squeezed it to a
    // sliver that wrapped letter by letter down the whole screen and
    // pushed the buttons off the bottom: there the tags sit under it.
    return AlertDialog(
      key: const ValueKey('voucher-detail-dialog'),
      // The window takes the phone's width but for 12 px a side.
      insetPadding: phone
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
          : null,
      title: phone
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: heading),
                  closeButton,
                ]),
                const SizedBox(height: 6),
                Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: tags),
              ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: heading),
              tags[0],
              const SizedBox(width: 8),
              tags[1],
              closeButton,
            ]),
      content: SizedBox(
        width: dialogWidth(context, 760),
        child: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (t.voided)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cc.error.withValues(alpha: .07),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                          color: cc.error.withValues(alpha: .35)),
                    ),
                    child: Text(
                        'This entry is VOID — it counts in no balance, '
                        'statement or report. Un-void below brings it '
                        'back exactly as posted.',
                        style: AppType.bodySmall(color: cc.error)
                            .copyWith(fontWeight: FontWeight.w600)),
                  ),
                const SizedBox(height: 4),
                factGrid([
                  ('Amount', _rs(t.amountPkr)),
                  if (t.isForeign)
                    ('In ${t.currency}',
                        '${t.currency} ${_n.format(t.amountFx)} '
                            'at ROE ${t.fxRate}'),
                  if (party != null)
                    (
                      party.type == 'vendor'
                          ? 'Vendor'
                          : party.type == 'agent'
                              ? 'Agent'
                              : 'Customer',
                      '${party.name}'
                          '${party.code.isEmpty ? '' : ' · ${party.code}'}'
                    ),
                  ('Date', d.format(t.date)),
                  (
                    'Status',
                    t.voided
                        ? 'Voided'
                        : t.approved
                            ? 'Posted'
                                '${t.reconciled ? ' · Reconciled' : ''}'
                            : 'Pending approval'
                  ),
                  if (t.serviceLabel.isNotEmpty)
                    ('Service', t.serviceLabel),
                ]),
                if (serviceFacts.isNotEmpty) ...[
                  section('SERVICE DETAILS'),
                  factGrid(serviceFacts),
                ],
                section('THE ENTRY — DEBIT / CREDIT'),
                entryTable(),
                if (t.isForeign)
                  DetailRow('In ${t.currency}',
                      '${t.currency} ${_n.format(t.amountFx)} at '
                      '${t.fxRate} = ${_rs(t.amountPkr)}'),
                if (staffCostDetails(t, docs, txns: all).isNotEmpty) ...[
                  section('VENDOR COST — TO PAY'),
                  for (final line in staffCostDetails(t, docs, txns: all))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(line,
                          style: AppType.bodySmall().copyWith(
                              color: cc.textPrimary,
                              fontWeight: FontWeight.w700)),
                    ),
                ],
                section('DETAILS'),
                factGrid([
                  ('Voucher number', t.refNo),
                  ('Type', t.voucher.label),
                  ('Date', d.format(t.date)),
                  if (party != null)
                    (
                      'Party',
                      '${party.name}'
                          '${party.code.isEmpty ? '' : ' · ${party.code}'}'
                          ' · ${party.type}'
                          '${party.phone.isEmpty ? '' : ' · ${party.phone}'}'
                    ),
                  if (t.serviceLabel.isNotEmpty)
                    ('Service', t.serviceLabel),
                  if (t.dept != null && t.dept!.isNotEmpty)
                    ('Department', serviceCategoryLabel(t.dept)),
                  if (t.billId.isNotEmpty) ('Bill settled', t.billId),
                  if (t.payGroup.isNotEmpty)
                    ('Payment group', t.payGroup),
                  if (t.invoiceAllocations.isNotEmpty)
                    (
                      'Allocated to invoices',
                      [
                        for (final a in t.invoiceAllocations)
                          '${a.invoiceNumber}: ${_rs(a.amountPkr)}',
                      ].join('\n')
                    ),
                  if (t.attachmentName.isNotEmpty)
                    ('Attachment', t.attachmentName),
                  if (t.createdBy.isNotEmpty)
                    ('Entered by', t.createdBy),
                  if (t.createdAt != null)
                    ('Entered on', d.format(t.createdAt!)),
                ]),
                if ((staffCostDetails(t, docs, txns: all).isNotEmpty
                        ? staffCostDetails(t, docs, txns: all).join('\n')
                        : t.description)
                    .trim()
                    .isNotEmpty) ...[
                  section('NARRATION'),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cc.mist.withValues(alpha: .5),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: cc.line),
                    ),
                    child: SelectableText(
                        staffCostDetails(t, docs, txns: all).isNotEmpty
                            ? staffCostDetails(t, docs, txns: all).join('\n')
                            : t.description,
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(fontSize: 13.5, height: 1.45)),
                  ),
                ],
                if (multiLeg) ...[
                  section('ALL LEGS OF THIS VOUCHER'),
                  for (final leg in legs)
                    DetailRow(
                        leg.id == t.id ? 'This leg' : 'Leg',
                        'Dr ${accName(leg.debitAccountId)}  ·  '
                        'Cr ${accName(leg.creditAccountId)}  ·  '
                        '${_rs(leg.amountPkr)}'
                        '${leg.voided ? '  ·  VOID' : ''}'
                        '${leg.description.isEmpty ? '' : '\n${leg.description}'}'),
                ],
                if (doc != null) ...[
                  section(doc.kind == 'receipt'
                      ? 'LINKED RECEIPT'
                      : 'LINKED INVOICE'),
                  if (doc.kind == 'receipt' && !t.voided)
                    ReadFirst(partOfPaymentText(doc, otherParts(ref, doc)),
                        key: const ValueKey('voucher-detail-part-of')),
                  factGrid([
                    ('Number', doc.number),
                    ('Customer / agent', doc.customerName),
                    if (doc.bookingNumber.isNotEmpty)
                      ('Booking', doc.bookingNumber),
                    ('Grand total', _rs(doc.totalPkr)),
                    ('Paid', _rs(doc.paidPkr)),
                    ('Balance', _rs(doc.balancePkr)),
                    ('Status', doc.status),
                  ]),
                  const SizedBox(height: 8),
                  for (final item in doc.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(item.title,
                                  style: AppType.bodySmall(
                                          color: cc.textPrimary)
                                      .copyWith(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          height: 1.35)),
                            ),
                            const SizedBox(width: 16),
                            Text(
                                '${item.qty} × ${_rs(item.unitPkr)} = '
                                '${_rs(item.totalPkr)}',
                                style: moneyStyle(
                                    color: cc.textPrimary,
                                    weight: FontWeight.w700)),
                          ]),
                    ),
                ],
              ]),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (perms.can('export'))
          FilledButton.icon(
            key: const ValueKey('voucher-detail-download'),
            icon: const Icon(Icons.download_outlined, size: 16),
            label: const Text('Print voucher'),
            onPressed: () => runPdfGuarded(
                () => printVoucherPdf(
                    txn: t,
                    debitAccount: accName(t.debitAccountId),
                    creditAccount: accName(t.creditAccountId),
                    partyName: party?.name ?? '',
                    details: voucherDetailLines(t, docs, txns: all)),
                label: 'voucher PDF'),
          ),
        // Owner, 22 Dec: the same current costing layout from a
        // voucher as from the invoice itself.
        // An invoice older than the loaded ones is fetched by the number
        // in the bill's own reference.
        if (!t.voided &&
            (doc == null
                ? _costRef.hasMatch(t.refNo)
                : doc.kind != 'receipt') &&
            canAllocateCosts(ref.watch(staffSelfProvider).value))
          FilledButton.icon(
            key: const ValueKey('voucher-detail-costs'),
            icon: const Icon(Icons.price_change_outlined, size: 16),
            label: const Text('Costs and vendors'),
            onPressed: () => doc == null
                ? _costsOfOlderInvoice(context, t.refNo)
                : showInvoiceCosts(context, doc),
          ),
        if (canEdit && !t.voided && doc != null && doc.kind != 'receipt')
          OutlinedButton.icon(
            key: const ValueKey('voucher-detail-edit'),
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Edit invoice'),
            onPressed: () {
              final container = ProviderScope.containerOf(context);
              Navigator.pop(context);
              showInvoiceEditor(context, container,
                  existing: doc, partyType: doc!.partyType);
            },
          ),
        if (canEdit && !t.voided && doc != null && doc.kind == 'receipt')
          OutlinedButton.icon(
            key: const ValueKey('voucher-detail-edit'),
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Edit receipt'),
            onPressed: () => showReceiptEditor(context, ref, doc!),
          ),
        if (canEdit && !t.voided && doc == null)
          OutlinedButton.icon(
            key: const ValueKey('voucher-detail-edit'),
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Edit entry'),
            onPressed: () => _editVoucherEntry(context, ref, t),
          ),
        if (!t.voided && (canEdit || perms.can('void')))
          _VoidEntryButton(txn: t),
        if (t.voided && canEdit)
          FilledButton.icon(
            key: const ValueKey('voucher-detail-unvoid'),
            icon: const Icon(Icons.restore_outlined, size: 16),
            label: const Text('Un-void entry'),
            onPressed: () => _setVoucherVoided(context, ref, t, false),
          ),
      ],
    );
  }
}

/// The rows an entry stands on. A journal of several lines is one row per
/// line against Journal Clearing, so one row never tells the whole entry:
/// every row of the number comes back, voided ones too (a half-voided
/// journal is still one entry). Any other voucher is its own row: the
/// shares of a vendor payment group write one `payment` row each under the
/// group's number, and each share is its own balanced entry (Dr payable /
/// Cr bank), so one share is still edited or voided alone, as before.
/// Null when a journal's other lines could not be read.
Future<List<FinTxn>?> _entryRows(WidgetRef ref, FinTxn t) =>
    t.voucher == VoucherType.journal
        ? _rowsOfNumber(ref, t)
        : Future.value([t]);

/// Every row a voucher number has in the ledger: from the ledger stream
/// when a screen is watching it, else asked of the database by number (a
/// stream nobody listens to never answers). Null when the database could
/// not be asked.
Future<List<FinTxn>?> _rowsOfNumber(WidgetRef ref, FinTxn t) async {
  if (t.refNo.isEmpty) return [t];
  final known = ref.read(finTxnsProvider).value;
  if (known != null) {
    return [
      for (final x in known)
        if (x.refNo == t.refNo && x.voucher == t.voucher) x,
    ];
  }
  try {
    final got = await FirebaseFirestore.instance
        .collection('finTxns')
        .where('refNo', isEqualTo: t.refNo)
        .where('voucher', isEqualTo: t.voucher.name)
        .get();
    return [for (final d in got.docs) FinTxn.fromMap(d.id, d.data())];
  } catch (_) {
    return null;
  }
}

/// The one-row editor is refused for a journal of several lines (22 Dec):
/// one leg changed in place left the other leg and Journal Clearing out of
/// balance (an agent's balance moved by 5,000 while the bank's did not).
/// The door stays, with the reason and the right way: void every line
/// together, then post the entry again. Release 3 edits a whole entry.
/// [rows] are the journal's rows, or null when they could not be read; a
/// line already voided is counted and named, and the offered void then
/// takes the remaining line(s) only. True when that void landed.
Future<bool> _refuseLegEdit(BuildContext context, WidgetRef ref, FinTxn t,
    List<FinTxn>? rows) async {
  final lines = rows?.length;
  final live = rows?.where((x) => !x.voided).length;
  final gone = lines == null || live == null ? 0 : lines - live;
  final has = lines == null
      ? 'more than one line'
      : '$lines lines${gone > 0 ? ' ($gone already voided)' : ''}';
  final way = gone > 0
      ? 'void its remaining ${live == 1 ? 'line' : 'lines'} too'
      : 'void all its lines together';
  final voidLabel = lines == null
      ? 'Void all its lines'
      : gone > 0
          ? 'Void the remaining ${live == 1 ? 'line' : '$live lines'}'
          : 'Void all $lines lines';
  final wanted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('voucher-edit-refused'),
      title: Text('${t.refNo} is not edited line by line'),
      content: Text(
          'This voucher has $has. A posted journal is voided or '
          'reversed as a whole, never edited line by line (Release 3 '
          'brings whole-entry editing). To change it, $way and post the '
          'entry again.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
        if (!t.voided)
          TextButton.icon(
            key: const ValueKey('voucher-edit-refused-void'),
            icon: Icon(Icons.block_outlined, size: 16, color: cc.error),
            label: Text(voidLabel, style: TextStyle(color: cc.error)),
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
      ],
    ),
  );
  if (wanted != true || !context.mounted) return false;
  return _setVoucherVoided(context, ref, t, true);
}

/// Void / un-void with a clear confirm either way. Un-void is the
/// Void entry in the voucher's window. Off while it works: a second tap
/// on a slow line asked the question twice and could void twice. The key
/// stays the one the tests press.
class _VoidEntryButton extends ConsumerStatefulWidget {
  const _VoidEntryButton({required this.txn});
  final FinTxn txn;

  @override
  ConsumerState<_VoidEntryButton> createState() => _VoidEntryButtonState();
}

class _VoidEntryButtonState extends ConsumerState<_VoidEntryButton> {
  bool _busy = false;

  /// True from the answer to the question until the write comes back:
  /// only then does the button read "Voiding…"; nothing is voiding while
  /// the question stands.
  bool _working = false;

  Future<void> _void() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _setVoucherVoided(context, ref, widget.txn, true, working: () {
        if (mounted) setState(() => _working = true);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _working = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
        key: const ValueKey('voucher-detail-void'),
        icon: Icon(Icons.block_outlined, size: 16, color: cc.error),
        label: Text(_working ? 'Voiding…' : 'Void entry',
            style: TextStyle(color: cc.error)),
        onPressed: _busy ? null : _void,
      );
}

/// CEO / Finance Manager's correction (owner, 21 Dec): the entry
/// comes back exactly as posted and counts everywhere again. An entry
/// of several rows (a journal: one row per line) goes as a whole, in
/// one batch, never one leg (22 Dec): a half-voided journal left 45,000
/// in Journal Clearing and the books out of balance. True when the
/// write landed.
Future<bool> _setVoucherVoided(
    BuildContext context, WidgetRef ref, FinTxn t, bool voided,
    {void Function()? working}) async {
  if (costBillRef(t) != null) {
    return setCostEntryVoided(context, ref, t, voided);
  }
  final rows = await _entryRows(ref, t);
  if (!context.mounted) return false;
  if (rows == null) {
    // Inside the voucher's window the words come on top of it; on the
    // register they are the red bar, readable at night too.
    await showFailure(
        context,
        'Could not read the other lines of ${t.refNo}. A journal is '
        '${voided ? 'voided' : 'un-voided'} as a whole, never one line. Try '
        'again in a moment.');
    return false;
  }
  var targets = [
    for (final x in rows)
      if (x.voided != voided) x,
  ];
  if (targets.isEmpty) targets = [t];
  // Money an invoice shows as paid (Excess Amount) comes off it first.
  if (voided && await refuseIfApplied(context, ref, targets)) return false;
  if (!context.mounted) return false;
  final several = targets.length > 1;
  // A journal carries each line once, against Journal Clearing: its total
  // is one side of the entry, not both.
  final sum = targets.fold<num>(0, (s, x) => s + x.amountPkr);
  final total =
      several && t.voucher == VoucherType.journal ? money2(sum / 2) : sum;
  // One part of a payment: what stands on the others stays.
  final note = voided && t.voucher == VoucherType.receipt
      ? voidPartNote(ref, t.refNo)
      : null;
  final ok = await confirmDialog(context,
      title: voided ? 'Void ${t.refNo}?' : 'Un-void ${t.refNo}?',
      message: (several
              ? 'This voucher has ${targets.length} lines; they are '
                  '${voided ? 'voided' : 'brought back'} together, never '
                  'one leg. '
              : '') +
          (voided
              ? '${_rs(total)} will be excluded from every balance, '
                  'statement and report, but stays visible for the audit '
                  'trail. Entries are voided, never deleted.'
              : '${_rs(total)} will count again in every balance, '
                  'statement and report, exactly as originally posted.'),
      note: note,
      maxWidth: note == null ? double.infinity : 520,
      confirmLabel: voided ? 'Void entry' : 'Un-void entry',
      destructive: voided);
  if (!ok || !context.mounted) return false;
  // Answered: the button that asked may say it is working now.
  working?.call();
  final said = 'Voucher ${t.refNo} ${voided ? 'voided' : 'un-voided'}';
  if (!several) {
    return runGuarded(
        context,
        () => ref.read(adminRepoProvider).saveDoc(
            'finTxns', targets.single.id, {'voided': voided},
            logAs: said),
        success:
            'Voucher ${t.refNo} ${voided ? 'voided' : 'un-voided — live again'}.');
  }
  return runGuarded(
      context,
      () => _writeLinesTogether(ref, targets, {'voided': voided},
          said: said),
      success: 'Voucher ${t.refNo} ${voided ? 'voided' : 'un-voided — live '
          'again'} (${targets.length} lines).');
}

/// ONE batch over every line of an entry: all of them land together, or
/// none does. The change note is best effort, as it is for every other
/// save: the change is in the ledger either way.
Future<void> _writeLinesTogether(
    WidgetRef ref, List<FinTxn> lines, Map<String, Object?> fields,
    {required String said}) async {
  if (fields['voided'] == true) {
    // The check saveDoc makes for one line.
    await ref.read(adminRepoProvider).refuseVoidWhileApplied(lines);
  } else if (fields['voided'] == false) {
    // Bringing the lines of a closed month back is refused the same way,
    // in words, before the database refuses the batch as a missing
    // permission (the check saveDoc makes for one line).
    await ref
        .read(adminRepoProvider)
        .refuseVoidInClosedMonth(lines, voided: false);
  }
  final db = FirebaseFirestore.instance;
  final batch = db.batch();
  for (final x in lines) {
    batch.update(db.collection('finTxns').doc(x.id), fields);
  }
  await batch.commit();
  try {
    await ref.read(adminRepoProvider).logChange(
        action: 'save', summary: '$said (${lines.length} lines)');
  } catch (_) {
    // The change is in the ledger; the note is best effort.
  }
}

/// Approval is what makes an entry count in the books, so every line of
/// a journal is approved together, in one batch (22 Dec): the register's
/// row approved one leg alone, and until the other was found the trial
/// balance was off by the amount. A journal whose other lines cannot be
/// read is not approved by the one row.
Future<void> _approveVoucherEntry(
    BuildContext context, WidgetRef ref, FinTxn t) async {
  if (costBillRef(t) != null) return approveCostEntry(context, ref, t);
  final rows = await _entryRows(ref, t);
  if (!context.mounted) return;
  if (rows == null) {
    await showFailure(
        context,
        'Could not read the other lines of ${t.refNo}. A journal is approved '
        'as a whole, never one line. Try again in a moment.');
    return;
  }
  // A voided line counts nowhere, approved or not: the live lines go.
  var targets = [
    for (final x in rows)
      if (!x.approved && !x.voided) x,
  ];
  if (targets.isEmpty) targets = [t];
  final several = targets.length > 1;
  final sum = targets.fold<num>(0, (s, x) => s + x.amountPkr);
  final total =
      several && t.voucher == VoucherType.journal ? money2(sum / 2) : sum;
  final together = several
      ? 'This voucher has ${targets.length} lines; they are approved '
          'together, never one leg. '
      : '';
  final sure = await confirmDialog(context,
      title: 'Approve voucher ${t.refNo}?',
      message: '$together${t.voucher.label} of ${_rs(total)} will count in '
          'balances and reports.',
      confirmLabel: 'Approve',
      destructive: false);
  if (!sure || !context.mounted) return;
  final said = 'Voucher ${t.refNo} approved';
  if (!several) {
    await runGuarded(
        context,
        () => ref.read(adminRepoProvider).saveDoc(
            'finTxns', targets.single.id, {'approved': true},
            logAs: said),
        success: 'Voucher ${t.refNo} approved.');
    return;
  }
  await runGuarded(
      context,
      () => _writeLinesTogether(ref, targets, {'approved': true}, said: said),
      success: 'Voucher ${t.refNo} approved (${targets.length} lines).');
}

/// CEO / Finance Manager correction of a hand-posted entry: date,
/// narration, amount. A sale/receipt is edited on its document. A
/// journal of several rows is never edited one row at a time (22 Dec):
/// the door refuses with the reason and the right way. True when the
/// entry was voided from there.
Future<bool> _editVoucherEntry(
    BuildContext context, WidgetRef ref, FinTxn t) async {
  final rows = await _entryRows(ref, t);
  if (!context.mounted) return false;
  // Voided lines count: a journal with one leg voided is still an entry
  // of two lines, and the live leg changed in place moved the party's
  // balance while Journal Clearing kept the difference. When the other
  // lines of a journal could not be read, the one-row editor does not
  // open on one of them either.
  if (rows == null || rows.length > 1) {
    return _refuseLegEdit(context, ref, t, rows);
  }
  final narration = TextEditingController(text: t.description);
  final amount = TextEditingController(text: '${t.amountPkr}');
  var date = t.date;
  final scroll = ScrollController();
  String? error;
  var saving = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        // At the top, which a phone's keyboard may have pushed out of sight.
        void say(String why) {
          setState(() {
            saving = false;
            error = why;
          });
          if (scroll.hasClients) scroll.jumpTo(0);
        }

        return AlertDialog(
          title: Text('Edit ${t.refNo}'),
          content: SizedBox(
            width: dialogWidth(context, 460),
            child: SingleChildScrollView(
              controller: scroll,
              // Room for the label of the first field.
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (error != null) ...[
                    Text(error!,
                        style: AppType.bodySmall(color: cc.error)),
                    const SizedBox(height: AppSpace.sm),
                  ],
                  InkWell(
                    key: const ValueKey('voucher-edit-date'),
                    onTap: () async {
                      final picked = await showDatePicker(
                          context: context,
                          initialDate: date,
                          firstDate: DateTime(2015),
                          lastDate:
                              DateTime.now().add(const Duration(days: 1)));
                      if (picked != null) setState(() => date = picked);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                          labelText: 'Date',
                          isDense: true,
                          suffixIcon:
                              Icon(Icons.event_outlined, size: 18)),
                      child: Text(DateFormat('d MMM yyyy').format(date)),
                    ),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  TextField(
                    key: const ValueKey('voucher-edit-narration'),
                    controller: narration,
                    decoration:
                        const InputDecoration(labelText: 'Narration'),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  TextField(
                    key: const ValueKey('voucher-edit-amount'),
                    controller: amount,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Amount (PKR)'),
                  ),
                ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              key: const ValueKey('voucher-edit-save'),
              onPressed: saving
                  ? null
                  : () async {
                      final value = double.tryParse(
                          amount.text.replaceAll(',', '').trim());
                      if (value == null || value <= 0) {
                        return say('Enter an amount above zero.');
                      }
                      setState(() {
                        saving = true;
                        error = null;
                      });
                      // Money an invoice shows as paid stays the money it
                      // was; the date and the narration still save.
                      if (money2(value) != money2(t.amountPkr) &&
                          await refuseIfApplied(context, ref, [t],
                              amount: true)) {
                        if (context.mounted) setState(() => saving = false);
                        return;
                      }
                      try {
                        await ref.read(adminRepoProvider).saveDoc(
                            'finTxns', t.id, {
                          'date': date.toIso8601String(),
                          'description': narration.text.trim(),
                          if (value != t.amountPkr) 'amountPkr': value,
                        }, logAs: 'Voucher ${t.refNo} edited');
                        if (context.mounted) Navigator.pop(context);
                      } catch (e) {
                        if (context.mounted) {
                          // A denial or a lost connection in plain words,
                          // never the database's own text.
                          say(e is StateError
                              ? e.message
                              : 'Could not save: ${failureText(e)}');
                        }
                      }
                    },
              child: Text(saving ? 'Saving…' : 'Save entry'),
            ),
          ],
        );
      },
    ),
  );
  // After the dialog's exit animation, or its fields rebuild against
  // disposed controllers.
  Future<void>.delayed(const Duration(milliseconds: 500), () {
    narration.dispose();
    amount.dispose();
    scroll.dispose();
  });
  return false;
}

/// Opens the posting dialog for [type], optionally preset to a
/// department (ticketing/visa/umrah… postings) and a party type
/// ('customer' B2C / 'agent' B2B receipts & sales).
void showVoucherDialog(BuildContext context, VoucherType type,
    {String? dept, String? partyType, String? partyId}) {
  // Journal is the general entry (owner, 22 Dec): it must open the
  // ONE open journal system — any account (client, agent, vendor,
  // bank, cash, expense) in one search, sub-head linked in the
  // backend. The old two-field dialog here only offered chart
  // sub-heads, so Gill Travel could not be found from Vouchers >
  // New Voucher > Journal even though the journal's own search had it.
  if (type == VoucherType.journal) {
    showDialog<void>(
      context: context,
      // A tap beside the window would throw away every line already
      // typed. The cross closes it.
      barrierDismissible: false,
      builder: (context) => Dialog(
        key: const ValueKey('voucher-journal-dialog'),
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
        child: SizedBox(
          width: 1180,
          height: 860,
          // The screen was written as a page and speaks through the
          // page's messages ("Write a narration first", "Journal failed
          // — nothing was posted"). In a window those appeared behind
          // it, dimmed or covered, so a refused Post looked like
          // nothing had happened. Its own messenger shows them here.
          child: ScaffoldMessenger(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: LayoutBuilder(builder: (context, box) {
                // Until the form puts its summary at the side (1080),
                // its lines reach the right edge and the cross lay over
                // their own buttons ("Remove line" on a tablet), so there
                // it has 48 px of its own: a strip above the form, or, on
                // a phone held sideways, a column beside the lines. There
                // the strip left nothing of the form once the keyboard was
                // open. One shape for all sizes: with two, turning the
                // phone built the form anew and lost every line typed.
                final room = box.maxWidth < 1080 ? 48.0 : 0.0;
                final sideways = box.maxWidth >= 600 && box.maxHeight < 420;
                return Stack(children: [
                  Positioned.fill(
                      top: sideways ? 0 : room,
                      child: JournalEntryScreen(
                          inWindow: true, crossBeside: sideways ? room : 0)),
                  Positioned(
                    top: room > 0 ? 0 : 6,
                    right: room > 0 ? 0 : 6,
                    child: IconButton(
                      key: const ValueKey('voucher-journal-close'),
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      // maybePop: the form may ask first, or wait for a
                      // post that is on its way.
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ),
                ]);
              }),
            ),
          ),
        ),
      ),
    );
    return;
  }
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _VoucherDialog(
        type: type, initialDept: dept, partyType: partyType, partyId: partyId),
  );
}

/// One dialog for all voucher types — shows exactly the fields the
/// selected voucher needs and writes the correct debit/credit pair.
class _VoucherDialog extends ConsumerStatefulWidget {
  const _VoucherDialog(
      {required this.type, this.initialDept, this.partyType, this.partyId});

  /// The account the dialog opens on, when the caller already chose it.
  final String? partyId;
  final VoucherType type;
  final String? initialDept;

  /// Restrict the receivable-party picker: 'customer' (B2C) or 'agent'
  /// (B2B). Null = both.
  final String? partyType;

  @override
  ConsumerState<_VoucherDialog> createState() => _VoucherDialogState();
}

class _VoucherDialogState extends ConsumerState<_VoucherDialog> {
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  // A supplier bill from a Makkah hotel arrives in SAR; a consolidator
  // sometimes invoices in USD. Until now the only number a voucher held
  // was the rupee amount, so the rate used to get there lived in
  // somebody's head and no reconciliation against the supplier's own
  // statement was possible. These two are optional and default to
  // hidden: the overwhelming majority of vouchers are PKR and must not
  // grow two more boxes to fill in.
  final _fxAmount = TextEditingController();
  final _fxRate = TextEditingController();
  final _reference = TextEditingController();
  String _method = 'Cash';
  String _currency = 'PKR';
  DateTime _date = DateTime.now();
  late String? _partyId = widget.partyId;
  late String _dept = widget.initialDept ?? 'umrah';

  /// A vendor payment only: the service it paid for, '' = not said.
  String _paidFor = '';
  String _cashAccountId = kCashId;
  bool _accountPicked = false;
  String? _debitId;
  String? _creditId;
  String? _attachmentData;
  String _attachmentName = '';
  bool _saving = false;
  String? _error;

  /// Minted once per dialog. A retry after a failed attempt used to
  /// mint a fresh reference, so nothing could recognise the voucher
  /// the first attempt had already posted — and the ledger got two.
  String? _refNo;

  // The day's rate for the currency chosen, from Daily ROE Management.
  FxStamp? _fxStamp;
  final _fxReason = TextEditingController();

  /// Which amount box was typed in last: 'pkr' or 'fx'. A rate change
  /// recalculates the OTHER side, so the figure the operator typed
  /// is never the one that moves. Owner: PKR likhein aur rate
  /// likhein to Riyal automatic aa jaye — and the reverse.
  String _fxLastEdited = 'fx';

  /// The operator typed in the rate box themselves: a daily rate
  /// arriving late must not overwrite it.
  bool _fxRateTouched = false;

  /// The server asked for a reason the form had not shown (the daily
  /// rate had not loaded when the form was filled): the reason box
  /// appears and stays.
  bool _fxReasonDemanded = false;

  String get _fxDay => _date.toIso8601String().substring(0, 10);

  /// Fills the rate box with the daily rate of the voucher's date.
  Future<void> _loadFxRate() async {
    final c = _currency;
    final day = _fxDay;
    if (c == 'PKR') {
      setState(() => _fxStamp = null);
      return;
    }
    FxStamp? got;
    try {
      got = await ref.read(fxApiProvider).rate(c, date: day);
    } catch (_) {}
    if (!mounted || c != _currency || day != _fxDay) return;
    setState(() {
      _fxStamp = got;
      if (got != null && !got.missing && !_fxRateTouched) {
        _fxRate.text = got.rate;
      }
      _syncFx();
    });
  }

  bool get _fxRateChanged {
    final s = _fxStamp;
    if (s == null || s.missing) return true;
    return _fxRateValue != s.value;
  }

  /// A reason is owed only when the typed rate truly differs from
  /// the daily one. While the daily rate has not loaded the box is
  /// shown anyway — hiding it was the bug: save refused with "Say
  /// why the rate was changed." and nowhere to say it.
  bool get _fxNeedsReason =>
      _fxReasonDemanded ||
      fxRateNeedsReason(
        rate: _fxRateValue,
        stampLoaded: _fxStamp != null,
        stampMissing: _fxStamp?.missing ?? false,
        stampValue: _fxStamp?.value ?? 0,
      );

  VoucherType get type => widget.type;

  @override
  void dispose() {
    _amount.dispose();
    _desc.dispose();
    _fxAmount.dispose();
    _fxRate.dispose();
    _fxReason.dispose();
    _reference.dispose();
    super.dispose();
  }

  static String _newParty(String kind) => switch (kind) {
        'agent' => 'New travel agent',
        'vendor' => 'New vendor',
        _ => 'New customer',
      };

  /// Adds an account and chooses it. Awaited, and the result SELECTED.
  /// Previously this was fire-and-forget against a void function, so a
  /// customer created here was not the customer the voucher posted against.
  Future<void> _addParty(String kind) async {
    final id = await showPartyDialog(context, ref, null, forceType: kind);
    if (id != null && id.isNotEmpty && mounted) {
      setState(() => _partyId = id);
    }
  }

  bool get _needsCustomer =>
      type == VoucherType.sale || type == VoucherType.receipt;
  bool get _needsVendor =>
      type == VoucherType.bill || type == VoucherType.payment;
  bool get _needsCash =>
      type == VoucherType.receipt ||
      type == VoucherType.payment ||
      type == VoucherType.expense;

  /// The account the money goes through: the one the box shows, which is
  /// the first open one when the chosen account is not among them.
  FinAccount? get _cashAccount {
    final open = [
      for (final a in ref.read(finAccountsProvider).value ??
          const <FinAccount>[])
        if (a.isCash && a.enabled) a,
    ];
    return open.where((a) => a.id == _cashAccountId).firstOrNull ??
        open.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(finAccountsProvider).value ?? const [];
    final parties = ref.watch(partiesProvider).value ?? const [];
    final cashAccounts =
        accounts.where((a) => a.isCash && a.enabled).toList();
    final expenseAccounts = accounts
        .where((a) => a.type == AccountType.expense && a.enabled)
        .toList();
    final partyList = parties
        .where((p) =>
            p.enabled &&
            (p.isReceivable ? _needsCustomer : _needsVendor) &&
            (widget.partyType == null ||
                !p.isReceivable ||
                p.type == widget.partyType))
        .toList();

    // Barrier/back dismiss is blocked while a save is in flight
    // (close-out LOW): Cancel is already disabled during save;
    // PopScope closes the remaining escape (scrim tap / back)
    // so a half-posted voucher can never be abandoned silently.
    return PopScope(
      canPop: !_saving,
      child: EntryDialogShell(
      icon: switch (type) {
        VoucherType.receipt => Icons.payments_outlined,
        VoucherType.payment => Icons.account_balance_wallet_outlined,
        VoucherType.bill => Icons.receipt_long_outlined,
        VoucherType.expense => Icons.request_quote_outlined,
        VoucherType.transfer => Icons.swap_horiz,
        _ => Icons.edit_note_outlined,
      },
      title: 'New ${type.label}',
      subtitle: type.hint,
      maxWidth: 580,
      canClose: !_saving,
      body: Theme(
        data: Theme.of(context).copyWith(
            visualDensity: VisualDensity.standard,
            inputDecorationTheme:
                Theme.of(context).inputDecorationTheme.copyWith(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                    )),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Errors used to go to a snackbar, which renders BEHIND
            // this modal — the operator saw a dialog that simply
            // refused to save. The reason now sits inside the dialog,
            // pinned above the scroll area where it cannot hide.
            if (_error != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: cc.error.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                      color: cc.error.withValues(alpha: .4)),
                ),
                child: Text(_error!,
                    style: AppType.bodySmall(color: cc.error)),
              ),
              const SizedBox(height: AppSpace.sm),
            ],
            Flexible(
              child: SingleChildScrollView(
                child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Sectioned form (premium pass): Details / Amount /
              // Notes eyebrows break the bare stack so the eye
              // finds the money block without reading every label.
              // Display only — fields, parsers and save untouched.
              EntrySection('DETAILS', Icons.assignment_outlined, Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              InkWell(
                key: const ValueKey('voucher-date'),
                borderRadius: BorderRadius.circular(8),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    // A deposit taken now against a departure next month
                    // is routinely dated forward.
                    lastDate: DateTime(DateTime.now().year + 2),
                  );
                  if (d != null) {
                    setState(() => _date = d);
                    _loadFxRate();
                  }
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                      labelText: 'Date *',
                      suffixIcon: Icon(Icons.event_outlined, size: 18)),
                  child: Text(_d(_date), style: AppType.body()),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              if (_needsCustomer || _needsVendor) ...[
                Row(children: [
                  Expanded(
                    // SEARCH, not a scroll.
                    //
                    // This was a DropdownButtonFormField over the whole
                    // `parties` collection: no type-ahead, no filtering,
                    // just every customer in the company in one menu.
                    // And because partyIdFor mints a new party whenever
                    // a phone or name does not match EXACTLY, that menu
                    // is largely machine-made near-duplicates nobody
                    // typed. Hence "strange existing lists".
                    child: Autocomplete<Party>(
                      // Built again once the chosen account is in the list:
                      // its name stood empty while the voucher was for it.
                      key: ValueKey((
                        _partyId,
                        partyList.any((p) => p.id == _partyId),
                      )),
                      initialValue: TextEditingValue(
                          text: partyList
                                  .where((p) => p.id == _partyId)
                                  .map((p) => p.name)
                                  .firstOrNull ??
                              ''),
                      displayStringForOption: (p) => p.name,
                      optionsBuilder: (v) {
                        final q = Party.normaliseName(v.text);
                        if (q.isEmpty) return partyList.take(12);
                        // Match the name the operator can see AND the
                        // phone they may be reading off a message.
                        final digits =
                            v.text.replaceAll(RegExp(r'[^0-9]'), '');
                        return partyList.where((p) {
                          if (p.nameKey.contains(q)) return true;
                          if (Party.normaliseName(p.code).contains(q)) {
                            return true;
                          }
                          return digits.length >= 4 &&
                              p.phoneKey.contains(digits);
                        }).take(30);
                      },
                      onSelected: (p) => setState(() => _partyId = p.id),
                      fieldViewBuilder:
                          (context, ctl, focus, onSubmit) => TextField(
                        controller: ctl,
                        focusNode: focus,
                        decoration: InputDecoration(
                          labelText:
                              _needsCustomer ? 'Customer *' : 'Vendor *',
                          hintText: 'Type a name or phone number',
                          isDense: true,
                          suffixIcon: _partyId == null
                              ? null
                              : IconButton(
                                  tooltip: 'Clear',
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: () {
                                    ctl.clear();
                                    setState(() => _partyId = null);
                                  },
                                ),
                        ),
                        // Typing past a selection clears it, so the
                        // posted voucher can never carry a party the
                        // operator has visibly moved away from.
                        onChanged: (t) {
                          if (_partyId == null) return;
                          final sel = partyList
                              .where((p) => p.id == _partyId)
                              .map((p) => p.name)
                              .firstOrNull;
                          if (sel != null && t != sel) {
                            setState(() => _partyId = null);
                          }
                        },
                      ),
                      optionsViewBuilder: (context, onSelected, options) =>
                          Align(
                        alignment: Alignment.topLeft,
                        child: Material(
                          elevation: 3,
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                                maxHeight: 280, maxWidth: 420),
                            child: ListView(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              children: [
                                for (final p in options)
                                  ListTile(
                                    dense: true,
                                    title: Text(p.name,
                                        style: AppType.bodySmall().copyWith(
                                            color: cc.textPrimary)),
                                    subtitle: p.phone.isEmpty
                                        ? null
                                        : Text(p.phone,
                                            style: AppType.bodySmall()),
                                    onTap: () => onSelected(p),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  IconButton(
                    key: const ValueKey('voucher-party-browse'),
                    tooltip: 'Choose an account',
                    icon: const Icon(Icons.manage_search_outlined),
                    onPressed: () async {
                      final picked = await showSearchPicker(context,
                          title: _needsCustomer ? 'Customer' : 'Vendor',
                          icon: Icons.business_outlined,
                          selected: _partyId ?? '',
                          options: [
                            for (final p in partyList)
                              PickOption(p.id, p.name,
                                  subtitle: [
                                    if (p.code.isNotEmpty) p.code,
                                    if (p.phone.isNotEmpty) p.phone,
                                  ].join(' · '),
                                  tag: Party.labelFor(p.type)),
                          ]);
                      if (picked != null && picked.isNotEmpty) {
                        setState(() => _partyId = picked);
                      }
                    },
                  ),
                  // Money comes from customers and from travel agents: a
                  // window for both asks which one is new.
                  if (_needsCustomer && widget.partyType == null)
                    PopupMenuButton<String>(
                      key: const ValueKey('voucher-party-new'),
                      tooltip: 'New customer or travel agent',
                      icon: const Icon(Icons.person_add_alt_outlined),
                      onSelected: _addParty,
                      itemBuilder: (_) => [
                        for (final kind in const ['customer', 'agent'])
                          PopupMenuItem(
                              value: kind, child: Text(_newParty(kind))),
                      ],
                    )
                  else
                    IconButton(
                      key: const ValueKey('voucher-party-new'),
                      tooltip: _newParty(_needsVendor
                          ? 'vendor'
                          : widget.partyType ?? 'customer'),
                      onPressed: () => _addParty(_needsVendor
                          ? 'vendor'
                          : widget.partyType ?? 'customer'),
                      icon: const Icon(Icons.person_add_alt_outlined),
                    ),
                ]),
                const SizedBox(height: AppSpace.md),
              ],
              if (type == VoucherType.sale ||
                  type == VoucherType.bill) ...[
                DropdownButtonFormField<String>(
                  initialValue: _dept,
                  decoration:
                      const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final d in _depts)
                      DropdownMenuItem(
                          value: d, child: Text(invoiceCategoryLabel(d))),
                  ],
                  onChanged: (v) =>
                      setState(() => _dept = v ?? 'umrah'),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              if (type == VoucherType.payment) ...[
                DropdownButtonFormField<String>(
                  key: const ValueKey('payment-service'),
                  initialValue: _paidFor,
                  decoration: const InputDecoration(
                      labelText: 'Service paid for',
                      helperText: 'Shown per service in the Vendor '
                          'spend report.'),
                  items: [
                    const DropdownMenuItem(
                        value: '', child: Text('Not said')),
                    for (final e in kCostServices.entries)
                      DropdownMenuItem(
                          value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _paidFor = v ?? ''),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              if (type == VoucherType.expense) ...[
                AccountPickerField(
                  key: const ValueKey('voucher-expense-account'),
                  accounts: expenseAccounts,
                  value: _debitId,
                  label: 'Expense account *',
                  hint: 'Search and choose the expense account',
                  onChanged: (v) => setState(() => _debitId = v),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              if (type == VoucherType.transfer) ...[
                AccountPickerField(
                  key: const ValueKey('voucher-from-account'),
                  accounts: cashAccounts,
                  value: _creditId,
                  label: 'From account *',
                  onChanged: (v) => setState(() => _creditId = v),
                ),
                const SizedBox(height: AppSpace.md),
                AccountPickerField(
                  key: const ValueKey('voucher-to-account'),
                  accounts: cashAccounts,
                  value: _debitId,
                  label: 'To account *',
                  onChanged: (v) => setState(() => _debitId = v),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              if (type == VoucherType.journal) ...[
                // Journal Clearing excluded: posting to it directly
                // breaks the nets-to-zero invariant of compound entries.
                AccountPickerField(
                  key: const ValueKey('voucher-debit-account'),
                  accounts: [
                    for (final a in accounts)
                      if (a.enabled && a.name != 'Journal Clearing') a,
                  ],
                  value: _debitId,
                  label: 'Debit account *',
                  onChanged: (v) => setState(() => _debitId = v),
                ),
                const SizedBox(height: AppSpace.md),
                AccountPickerField(
                  key: const ValueKey('voucher-credit-account'),
                  accounts: [
                    for (final a in accounts)
                      if (a.enabled && a.name != 'Journal Clearing') a,
                  ],
                  value: _creditId,
                  label: 'Credit account *',
                  onChanged: (v) => setState(() => _creditId = v),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              ])),
              EntrySection(
                  _needsCash ? 'AMOUNT & PAYMENT' : 'AMOUNT',
                  Icons.payments_outlined, Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              // Deliberately still a plain TextField (NOT MoneyField):
              // _pkrTypedValue rounds decimals where parseMoneyInput
              // rejects them — swapping would change which vouchers
              // post (money-refusal semantics). Only the tabular
              // type is new; the "Will be saved as" preview below
              // already shows the exact figure.
              TextField(
                key: const ValueKey('voucher-amount-pkr'),
                controller: _amount,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {
                  _fxLastEdited = 'pkr';
                  _syncFxFromPkr();
                }),
                style: AppType.bodyDense(color: cc.textPrimary)
                    .copyWith(fontSize: 14, fontFeatures: const [
                  FontFeature.tabularFigures()
                ]),
                decoration: const InputDecoration(
                    labelText: 'Amount (PKR) *', prefixText: 'Rs '),
              ),
              // Rupees post whole, so a typed decimal is rounded —
              // say so BEFORE posting instead of letting the
              // confirm dialog be the first place the rounded
              // figure appears (audit N-3). Same wording as
              // MoneyField's preview.
              if (_pkrTypedValue != null && _pkrTypedValue! > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      'Will be saved as ${_rs(_pkrTypedValue!)}',
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 11.5)),
                ),
              const SizedBox(height: AppSpace.md),
              // The books are kept in rupees and nothing here changes
              // that: the PKR amount above stays the number every
              // report, balance and statement reads. Choosing a
              // currency RECORDS what it was converted from.
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(
                    labelText: 'Currency of this amount',
                    helperText: 'Choose SAR, USD or another currency to '
                        'type the amount in it. The rupee amount is worked '
                        'out at the daily rate.'),
                items: [
                  const DropdownMenuItem(
                      value: 'PKR', child: Text('PKR — Pakistani Rupee')),
                  DropdownMenuItem(value: 'SAR', child: Text('SAR — '
                      'Saudi Riyal')),
                  DropdownMenuItem(value: 'USD', child: Text('USD — '
                      'US Dollar')),
                  DropdownMenuItem(value: 'AED', child: Text('AED — '
                      'UAE Dirham')),
                  // Any other currency switched on in Daily ROE.
                  for (final c in ref.watch(fxCurrenciesProvider).value ??
                      const <FxCurrency>[])
                    if (c.active &&
                        !const ['PKR', 'SAR', 'USD', 'AED'].contains(c.code))
                      DropdownMenuItem(
                          value: c.code,
                          child: Text('${c.code} — ${c.name}')),
                ],
                onChanged: (v) {
                  setState(() {
                    _currency = v ?? 'PKR';
                    _fxRateTouched = false;
                    _fxReasonDemanded = false;
                    _fxStamp = null;
                  });
                  _loadFxRate();
                },
              ),
              if (_currency != 'PKR') ...[
                const SizedBox(height: AppSpace.md),
                // AdaptiveRow: the pair stacks on a phone instead of
                // squeezing two money boxes into ~160px each (§2.20).
                AdaptiveRow(
                  spacing: AppSpace.smd,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('voucher-fx-amount'),
                        controller: _fxAmount,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {
                          _fxLastEdited = 'fx';
                          _syncFxToPkr();
                        }),
                        decoration: InputDecoration(
                            labelText: 'Amount ($_currency) *'),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('voucher-fx-rate'),
                        controller: _fxRate,
                        keyboardType: TextInputType.number,
                        // The daily rate; only a login allowed to may
                        // type a different one.
                        readOnly: _fxStamp != null &&
                            !_fxStamp!.missing &&
                            !_fxStamp!.canOverride,
                        onChanged: (_) => setState(() {
                          _fxRateTouched = true;
                          _syncFx();
                        }),
                        decoration: InputDecoration(
                            labelText: 'Rate (PKR per 1 $_currency) *'),
                      ),
                    ),
                  ],
                ),
                if (_fxStamp == null && _fxRateValue != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'Rate entered for this entry: 1 $_currency = PKR '
                      '${_fxRate.text.trim()}. If a different daily rate '
                      'is on record, say why below.',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ],
                if (_fxNeedsReason) ...[
                  const SizedBox(height: AppSpace.sm),
                  TextField(
                      key: const ValueKey('voucher-fx-reason'),
                      controller: _fxReason,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Reason for a different rate *',
                          helperText: 'Only needed when this rate is not '
                              'the daily rate.',
                          isDense: true)),
                ],
                if (_fxStamp != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      _fxStamp!.missing
                          ? 'There is no $_currency rate for $_fxDay in '
                              'Daily ROE Management.'
                              '${_fxStamp!.canOverride ? ' Type the rate and the reason.' : ' Ask Accounts to add it.'}'
                          : 'Daily rate for $_fxDay: 1 $_currency = PKR '
                              '${_fxStamp!.rate}.'
                              '${_fxStamp!.canOverride ? '' : ' Your login uses the daily rate.'}',
                      key: const ValueKey('voucher-fx-daily'),
                      style: AppType.bodySmall(
                          color: _fxStamp!.missing
                              ? cc.error
                              : cc.textSecondary)),
                ],
                const SizedBox(height: AppSpace.sm),
                Text(
                  _fxNote(),
                  style: AppType.bodySmall(
                      color: _fxAgrees()
                          ? cc.textTertiary
                          : cc.error),
                ),
              ],
              const SizedBox(height: AppSpace.md),
              if (_needsCash) ...[
                LayoutBuilder(builder: (context, box) {
                  final account = CashAccountField(
                    value: _cashAccountId,
                    label: type == VoucherType.receipt
                        ? 'Deposited in *'
                        : 'Paid from *',
                    onChanged: (id) => setState(() {
                      _cashAccountId = id;
                      _accountPicked = true;
                      // The till is cash; a bank is not.
                      _method = id == kCashId
                          ? 'Cash'
                          : _method == 'Cash'
                              ? 'Bank Transfer'
                              : _method;
                    }),
                  );
                  final method = DropdownButtonFormField<String>(
                    key: ValueKey('voucher-method-$_method'),
                    initialValue: _method,
                    isExpanded: true,
                    decoration: InputDecoration(
                        labelText: type == VoucherType.receipt
                            ? 'Received by'
                            : 'Paid by'),
                    items: [
                      for (final m in kPaymentMethods)
                        DropdownMenuItem(value: m, child: Text(m)),
                    ],
                    onChanged: (v) => setState(() {
                      _method = v ?? _method;
                      // Until an account is chosen by hand, cash leaves
                      // the till and everything else the bank.
                      if (!_accountPicked) {
                        _cashAccountId =
                            _method == 'Cash' ? kCashId : kBankId;
                      }
                    }),
                  );
                  return box.maxWidth >= 440
                      ? Row(children: [
                          Expanded(child: account),
                          const SizedBox(width: 14),
                          Expanded(child: method),
                        ])
                      : Column(children: [
                          account,
                          const SizedBox(height: AppSpace.md),
                          method,
                        ]);
                }),
                const SizedBox(height: AppSpace.md),
              ],
              TextField(
                key: const ValueKey('voucher-reference'),
                controller: _reference,
                decoration: InputDecoration(
                    labelText: type == VoucherType.bill
                        ? 'Vendor bill or invoice number'
                        : _needsCash && _method == 'Cheque'
                            ? 'Cheque number'
                            : 'Reference number',
                    hintText: type == VoucherType.bill
                        ? 'The number on the supplier\'s bill'
                        : 'Bank reference, transaction ID or cheque '
                            'number'),
              ),
              ])),
              EntrySection('NOTES & ATTACHMENT', Icons.notes_outlined, Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              TextField(
                controller: _desc,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Description / narration',
                    helperText: 'What the ledger shows for this '
                        'voucher — e.g. passenger name or bill no.'),
              ),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      const typeGroup = XTypeGroup(
                          label: 'Images & PDF',
                          extensions: [
                            'png', 'jpg', 'jpeg', 'webp', 'pdf' //
                          ]);
                      final file =
                          await openFile(acceptedTypeGroups: [typeGroup]);
                      if (file == null) return;
                      final bytes = await file.readAsBytes();
                      if (bytes.length > 600 * 1024) {
                        // In-dialog banner, not a snackbar: a snack
                        // renders BEHIND this modal, so the rejection
                        // was invisible (audit N-16).
                        setState(() =>
                            _error = 'File too large (max 600 KB).');
                        return;
                      }
                      final mime =
                          file.name.toLowerCase().endsWith('.pdf')
                              ? 'application/pdf'
                              : file.name.toLowerCase().endsWith('.png')
                                  ? 'image/png'
                                  : 'image/jpeg';
                      setState(() {
                        _attachmentData =
                            'data:$mime;base64,${base64Encode(bytes)}';
                        _attachmentName = file.name;
                      });
                    },
                    icon: const Icon(Icons.attach_file, size: 16),
                    label: Text(
                        _attachmentData == null
                            ? 'Attach document (optional)'
                            : 'Attached: $_attachmentName',
                        overflow: TextOverflow.ellipsis),
                  ),
                ),
                if (_attachmentData != null)
                  IconButton(
                    tooltip: 'Remove attachment',
                    onPressed: () => setState(() {
                      _attachmentData = null;
                      _attachmentName = '';
                    }),
                    icon: const Icon(Icons.close, size: 16),
                  ),
              ]),
              if (!ref.watch(finPermsProvider).can('approve')) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                    'Your entries post as PENDING until an approver '
                    'confirms them.',
                    style: AppType.bodySmall(color: cc.error)
                        .copyWith(fontSize: 11)),
              ],
              ])),
                ],
              ),
            ),
            ),
            // Sticky amount footer (§2.20, the Invoices pattern):
            // the figure that will post — read by the SAME
            // _pkrTypedValue the save uses, plus the FX agreement
            // line — pinned above the actions, so it stays visible
            // while the operator scrolls the form. Display only.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: AppSpace.smd),
              decoration: BoxDecoration(
                border:
                    Border(top: BorderSide(color: cc.line)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: AppSpace.smd,
                    runSpacing: AppSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('AMOUNT TO POST',
                          style: AppType.eyebrow(
                                  color: cc.textTertiary)
                              .copyWith(
                                  fontSize: 9.5, letterSpacing: 1.4)),
                      Text(
                          _pkrTypedValue == null ||
                                  _pkrTypedValue! <= 0
                              ? '—'
                              : _rs(_pkrTypedValue!),
                          style: AppType.h3().copyWith(
                              fontSize: 17,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                    ],
                  ),
                  if (_currency != 'PKR') ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(_fxNote(),
                        style: AppType.bodySmall(
                                color: _fxAgrees()
                                    ? cc.textTertiary
                                    : cc.error)
                            .copyWith(fontSize: 11.5)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed:
                _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton.icon(
          key: const ValueKey('voucher-save'),
          onPressed: _saving ? null : () => _save(context),
          icon: const Icon(Icons.check, size: 18),
          label: Text(_saving ? 'Saving…' : 'Save entry'),
        ),
      ],
      ),
    );
  }

  /// The PKR box read the way _save reads it: commas stripped,
  /// decimals rounded to whole rupees. ONE reader for the save,
  /// the FX agreement check and the preview — the check used to
  /// parse int-only while the save rounded, so a valid decimal
  /// PKR figure was refused as "do not come to the PKR figure"
  /// (audit M-3).
  num? get _pkrTypedValue {
    final typed = _amount.text.replaceAll(',', '').trim();
    if (typed.isEmpty) return null;
    final asInt = int.tryParse(typed);
    if (asInt != null) return asInt;
    // double.tryParse accepts "Infinity"/"NaN" — .round() on those
    // throws, and this getter runs inside build (the preview), so
    // typing the word crashed the dialog instead of refusing.
    final asDouble = double.tryParse(typed);
    if (asDouble == null || !asDouble.isFinite) return null;
    return money2(asDouble);
  }

  // FX figures go through the shared decimal parser (the Tax
  // screen's pattern) instead of bare tryParse: garbage now reads
  // as unusable and _save names the field, instead of silently
  // stopping the PKR auto-fill (audit N-3). The stored FX amount
  // stays whole units, as the model holds it.
  num? get _fxAmountValue {
    final p = parseDecimalInput(_fxAmount.text);
    return p.isValid && p.value != null ? money2(p.value!) : null;
  }

  double? get _fxRateValue {
    final p = parseDecimalInput(_fxRate.text);
    return p.isValid ? p.value : null;
  }

  /// Fills the PKR box from the foreign amount and the rate.
  ///
  /// Typing a rupee figure by hand that disagrees with the conversion is
  /// exactly what firestore.rules refuses, so the form does the
  /// multiplication rather than leaving a person to be caught by a
  /// permission error they cannot read.
  void _syncFxToPkr() {
    final pkr = fxToPkr(_fxAmountValue, _fxRateValue);
    if (pkr == null) return;
    _amount.text = '$pkr';
  }

  /// Rupees typed + rate typed = the foreign amount, automatic:
  /// PKR 250,000 at 77 fills SAR 3,246.75.
  void _syncFxFromPkr() {
    if (_currency == 'PKR') return;
    final fx = fxFromPkr(_pkrTypedValue, _fxRateValue);
    if (fx == null) return;
    _fxAmount.text = fxAmountText(fx);
  }

  /// A rate change recalculates the side NOT typed last.
  void _syncFx() =>
      _fxLastEdited == 'pkr' ? _syncFxFromPkr() : _syncFxToPkr();

  bool _fxAgrees() {
    if (_currency == 'PKR') return true;
    final fx = _fxAmountValue;
    final rate = _fxRateValue;
    final pkr = _pkrTypedValue;
    if (fx == null || rate == null || pkr == null) return false;
    // Identical to the Firestore rule, or the boundary lies to the
    // accountant — see fxAgreesPkr.
    return fxAgreesPkr(fx: fx, rate: rate, pkr: pkr);
  }

  String _fxNote() {
    final fx = _fxAmountValue;
    final rate = _fxRateValue;
    if (fx == null || rate == null || fx <= 0 || rate <= 0) {
      return 'Enter the invoiced amount and the rate — the PKR figure '
          'above is filled in for you.';
    }
    final implied = money2(fx * rate);
    return _fxAgrees()
        ? '$_currency $fx × $rate = ${_rs(implied)} — posted to the '
            'ledger in rupees.'
        : 'That comes to ${_rs(implied)}, but the PKR box says '
            '${_amount.text}. They must agree.';
  }

  Future<void> _save(BuildContext context) async {
    // Accept what an accountant actually types. `int.tryParse` returned
    // null for "12,500.50" and the dialog answered "Enter a valid
    // amount" — true, but not a clue. Rupees are posted whole, so a
    // decimal is rounded rather than refused — and the preview
    // under the field now shows the rounded figure before posting.
    final typed = _amount.text.replaceAll(',', '').trim();
    final amount = _pkrTypedValue;
    String? error;
    if (amount == null || amount <= 0) {
      error = typed.isEmpty
          ? 'Enter an amount.'
          : 'Enter an amount in rupees — "$typed" is not a number.';
    } else if ((_needsCustomer || _needsVendor) && _partyId == null) {
      error = _needsCustomer
          ? 'Select the customer.'
          : 'Select the vendor.';
    } else if (type == VoucherType.expense && _debitId == null) {
      error = 'Select the expense account.';
    } else if (type == VoucherType.transfer &&
        (_debitId == null || _creditId == null || _debitId == _creditId)) {
      error = 'Pick two different accounts.';
    } else if (type == VoucherType.journal &&
        (_debitId == null || _creditId == null || _debitId == _creditId)) {
      error = 'Pick two different accounts.';
    } else if (_currency != 'PKR' &&
        (_fxAmountValue == null || _fxAmountValue! <= 0)) {
      // Named per field: garbage in an FX box used to surface only
      // as the generic disagreement below (audit N-3).
      error = 'Enter the $_currency amount — digits and one '
          'decimal point only, e.g. 1,250.50.';
    } else if (_currency != 'PKR' &&
        (_fxRateValue == null || _fxRateValue! <= 0)) {
      error = 'Enter the rate (PKR per 1 $_currency) — e.g. 74.5.';
    } else if (_currency != 'PKR' &&
        _fxStamp != null &&
        !_fxStamp!.missing &&
        _fxRateChanged &&
        _fxReason.text.trim().length < 3) {
      // Named here, with the box on screen — never the server's
      // bare "Say why the rate was changed." with nowhere to say it.
      error = 'This rate is not the daily rate '
          '(${_fxStamp!.rate}). Write the reason for the different '
          'rate in the box below the rate.';
    } else if (!_fxAgrees()) {
      // Caught here so the message names the arithmetic. Left to the
      // server it arrives as "permission-denied", which tells an
      // accountant nothing about what to change.
      error = 'The $_currency amount and rate do not come to the PKR '
          'figure. Fix one of the three.';
    }
    if (error != null) {
      // Was a snackbar — rendered behind this modal, so a refused
      // save looked like a dead button. The reason now shows inside
      // the dialog, pinned above the form.
      setState(() => _error = error);
      return;
    }
    // Posting is irreversible — a voucher can only be voided, never
    // un-posted — so the amount is read back before it lands
    // (audit M-2; Void and Delete already confirmed, this never
    // did). P-14 (close-out): the read-back now names the
    // voucher number, the party and the amount — the same
    // read-back grammar as the sibling irreversible posts
    // (journal totals, invoice save). The number is minted
    // BEFORE the confirm so it can be read back; minting once
    // per dialog is unchanged.
    // The form is now valid: an earlier refusal must not sit on screen
    // behind the read-back.
    setState(() {
      _error = null;
      _saving = true;
    });
    // A day in a closed month is named before anything is asked or written:
    // the database refuses the entry, the CEO's too, and that refusal read
    // as a missing right.
    String? closed;
    try {
      await ref
          .read(adminRepoProvider)
          .refuseClosedDay(_date)
          .timeout(const Duration(seconds: 8));
    } on StateError catch (e) {
      closed = e.message;
    } catch (_) {
      // The lock could not be read: the database has the last word.
    }
    if (!context.mounted) return;
    setState(() {
      _error = closed;
      _saving = false;
    });
    if (closed != null) return;
    final refNo = _refNo ??= docNumber('MF-VCH');
    // A foreign amount is posted at the daily rate of its date. A
    // different rate is the server's to allow: it needs the right and
    // a reason, and is kept on record.
    if (_currency != 'PKR' && _fxRateChanged) {
      try {
        await ref.read(fxApiProvider).apply(_currency,
            date: _fxDay,
            rate: _fxRate.text.trim(),
            reason: _fxReason.text.trim(),
            document: refNo);
      } on FxFailure catch (e) {
        if (mounted) {
          setState(() {
            _error = e.message;
            if (e.message.contains('why the rate')) {
              _fxReasonDemanded = true;
            }
          });
        }
        return;
      } catch (_) {
        // No server to ask (offline test bench): the form's own checks
        // stand.
      }
      if (!context.mounted) return;
    }
    final partyName = _partyId == null
        ? null
        : (ref.read(partiesProvider).value ?? const <Party>[])
            .where((p) => p.id == _partyId)
            .map((p) => p.name)
            .firstOrNull;
    // One costing mechanism: a manual vendor bill for a service
    // already costed on its invoice is a duplicate orphan. Warn
    // with the standing bill before posting another.
    final dupBills = type != VoucherType.bill
        ? const <FinTxn>[]
        : [
            for (final t
                in ref.read(finTxnsProvider).value ?? const <FinTxn>[])
              if (t.voucher == VoucherType.bill &&
                  !t.voided &&
                  t.partyId == _partyId &&
                  t.amountPkr == amount)
                t,
          ];
    // By which way and through which account, too: a "Bank Transfer" that
    // left Cash in Hand was read back without a word of it.
    final said = [
      'Voucher $refNo',
      _rs(amount!),
      ?partyName,
      if (_needsCash)
        '$_method, ${type == VoucherType.receipt ? 'into' : 'from'} '
            '${_cashAccount?.name ?? 'the account shown'}',
      _d(_date),
    ].join(' · ');
    final sure = await confirmDialog(context,
        title: 'Post this ${type.label}?',
        message:
            '${dupBills.isEmpty ? '' : 'WARNING: ${partyName ?? 'This vendor'} already has ${dupBills.map((t) => t.refNo).join(', ')} for the same amount — if that is this service\'s costing (entered on the invoice or in Booking CRM), do not post it again here.\n\n'}'
            '$said '
            'will be posted to the ledger. A posted voucher stays in the '
            'books: a mistake is corrected or voided, and that stays on '
            'record.',
        confirmLabel: 'Post voucher',
        destructive: false);
    if (!sure || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // Guarantee the control accounts exist before posting. Was
      // awaited BEFORE this try: a throw here left _saving true and
      // the dialog wedged on "Saving…" with no message and no way
      // out but Cancel.
      await seedDefaultAccounts();
      // The cash dropdown DISPLAYS the first enabled cash account
      // when _cashAccountId is not among them, but the save posted
      // to _cashAccountId regardless — so with the default Cash
      // account disabled, the operator saw one account and the
      // money landed in another (invisible in Bank & Cash, which
      // lists enabled accounts only). Resolve the same account the
      // dropdown shows, and refuse when there is none.
      final cashId = _cashAccount?.id ?? '';
      if (_needsCash && cashId.isEmpty) {
        if (mounted) {
          setState(() => _error =
              'No enabled cash or bank account — enable one in '
              'Chart of Accounts first.');
        }
        return;
      }
      final (debit, credit) = switch (type) {
        VoucherType.sale => (kAccountsReceivableId, salesAccountFor(_dept)),
        VoucherType.receipt => (cashId, kAccountsReceivableId),
        VoucherType.bill => (cosAccountFor(_dept), kAccountsPayableId),
        VoucherType.payment => (kAccountsPayableId, cashId),
        VoucherType.expense => (_debitId!, cashId),
        VoucherType.transfer => (_debitId!, _creditId!),
        VoucherType.journal => (_debitId!, _creditId!),
      };
      final perms = ref.read(finPermsProvider);
      final txn = FinTxn(
        voucher: type,
        date: _date,
        debitAccountId: debit,
        creditAccountId: credit,
        amountPkr: amount,
        partyId: _partyId,
        dept: (type == VoucherType.sale || type == VoucherType.bill)
            ? _dept
            : type == VoucherType.payment && _paidFor.isNotEmpty
                ? _paidFor
                : null,
        description: [
          if (_desc.text.trim().isNotEmpty) _desc.text.trim(),
          if (_needsCash) 'via $_method',
          if (_reference.text.trim().isNotEmpty)
            'Ref: ${_reference.text.trim()}',
        ].join(' · '),
        refNo: refNo,
        currency: _currency,
        fxRate: _currency == 'PKR' ? 1 : (_fxRateValue ?? 1),
        amountFx: _currency == 'PKR' ? 0 : (_fxAmountValue ?? 0),
        createdBy: perms.email,
        approved: perms.can('approve'),
        attachmentData: _attachmentData,
        attachmentName: _attachmentName,
      );
      // The attachment bytes live in a SUBDOCUMENT, not on the voucher:
      // every screen that watches finTxns re-downloads the whole stream
      // on each snapshot, and one inline 600KB receipt image was paid
      // for again and again by screens that never render it. The name
      // stays on the voucher (the paperclip needs it); the bytes are
      // fetched only when someone opens them.
      final map = txn.toMap()..['attachmentData'] = null;
      final db = FirebaseFirestore.instance;
      // A previous attempt may have posted this very voucher and then
      // failed on the attachment or the audit note (or the connection
      // dropped after the commit). The reference is the identity: if
      // it is already in the ledger, this attempt has nothing to
      // post — say so and close, rather than doubling the money.
      //
      // P-03(a) (close-out): an exists-hit is verified, not
      // assumed. The stored voucher's amount + party are compared
      // with this attempt's before "already posted" is declared;
      // a mismatch is a reference collision (or a changed retry)
      // and is shown as a visible warning with the dialog kept
      // open — never a silent "already posted".
      final existing = await db
          .collection('finTxns')
          .where('refNo', isEqualTo: refNo)
          .where('voucher', isEqualTo: type.name)
          .limit(1)
          .get();
      if (existing.docs.isNotEmpty) {
        final stored = existing.docs.first.data();
        final storedAmount =
            (stored['amountPkr'] as num?);
        final storedParty = stored['partyId'] as String?;
        final sameAmount = storedAmount == amount;
        final sameParty = storedParty == _partyId;
        if (sameAmount && sameParty) {
          if (context.mounted) {
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('Voucher $refNo was already posted — '
                    'nothing was posted again.')));
          }
          return;
        }
        if (mounted) {
          setState(() {
            _saving = false;
            _error = 'Voucher $refNo already exists with a '
                'different ${!sameAmount ? 'amount (${_rs(storedAmount ?? 0)} posted, ${_rs(amount)} here)' : 'party'}'
                ' — nothing was posted. Check the voucher '
                'register; do not retry with the same number.';
          });
        }
        return;
      }
      // COMMIT POINT. Once this write lands, the voucher is in the
      // ledger; nothing after it may report total failure. The doc
      // id is derived from (type, refNo) so two operators racing the
      // same voucher converge on ONE document instead of posting
      // twice (audit P-02); the exists-check above still catches
      // vouchers written before deterministic ids.
      final created =
          db.collection('finTxns').doc(autoVoucherDocId(refNo, type));
      await created.set(map);
      // Post-commit: the attachment bytes and the audit note. A
      // failure here must not tell the operator the voucher failed —
      // that message is what made them retry and double-post.
      String? postCommitNote;
      try {
        if (_attachmentData != null) {
          await created.collection('blob').doc('main').set(
              {'data': _attachmentData, 'name': _attachmentName});
        }
        await ref.read(adminRepoProvider).logChange(
            action: 'voucher',
            summary: '${type.label} $refNo — ${_rs(amount)}');
      } catch (_) {
        postCommitNote = 'Voucher $refNo posted. The attachment or '
            'audit note could not be saved — do not post it again; '
            're-attach from the voucher if needed.';
      }
      if (context.mounted) {
        Navigator.pop(context);
        if (postCommitNote != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(postCommitNote)));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            e.toString().contains('permission-denied')
                ? 'Posting this voucher needs finance posting rights.'
                : 'Voucher failed: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// ---------------------------------------------------------------------------
// Customers & Vendors
// ---------------------------------------------------------------------------

class _PartiesTab extends ConsumerStatefulWidget {
  const _PartiesTab({required this.fixedType});

  /// customer | agent | vendor — each has its own sidebar section.
  final String fixedType;

  @override
  ConsumerState<_PartiesTab> createState() => _PartiesTabState();
}

class _PartiesTabState extends ConsumerState<_PartiesTab> {
  String _search = '';

  /// Shows the switched-off accounts instead of the active ones.
  bool _showDisabled = false;

  /// Vendors only: 'all', a cost service id, or 'none' (not marked).
  String _supplies = 'all';

  // One party import at a time: concurrent runs race the seen-set
  // dedupe and double-create parties with their opening balances
  // (audit N-7).
  bool _importingParties = false;

  String get _type => widget.fixedType;

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    final bookOnly = isPartyBookOnly(ref.watch(staffSelfProvider).value);
    final canEdit = bookOnly || perms.can('parties');
    // Owner, 20 Dec: Travel Agents is the account book only — create,
    // edit, disable, delete. No statement opens from here and no
    // money is written on the screen; an agent's statement is read
    // in Statements, like a customer's.
    final accountOnly = _type == 'agent';
    // Loading/denied must not render every party at a zero balance.
    final txnsAsync = bookOnly
        ? const AsyncData(<FinTxn>[])
        : ref.watch(finTxnsProvider);
    if (!txnsAsync.hasValue) {
      return AsyncSection<List<FinTxn>>(
          value: txnsAsync,
          what: 'the party ledgers',
          onRetry: () => ref.invalidate(finTxnsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final txns = txnsAsync.value!;
    final parties = ref.watch(partiesProvider).value ?? const [];
    final disabledCount =
        parties.where((p) => p.type == _type && !p.enabled).length;
    if (disabledCount == 0) _showDisabled = false;
    final isOwner = ref.watch(staffSelfProvider).value?.department ==
        Department.superAdmin;
    var shown = parties
        .where((p) => p.type == _type && p.enabled != _showDisabled)
        .toList(growable: false);
    if (_search.trim().isNotEmpty) {
      final q = _search.trim().toLowerCase();
      shown = shown
          .where((p) =>
              p.name.toLowerCase().contains(q) ||
              p.code.toLowerCase().contains(q) ||
              p.phone.contains(q) ||
              p.email.toLowerCase().contains(q))
          .toList(growable: false);
    }
    if (_type == 'vendor' && _supplies != 'all') {
      shown = shown
          .where((p) => _supplies == 'none'
              ? p.services.isEmpty
              : p.services.contains(_supplies))
          .toList(growable: false);
    }
    final typeLabel = Party.labelFor(_type);
    final subHeadNames = {
      for (final a in ref.watch(finAccountsProvider).value ??
          const <FinAccount>[])
        a.id: a.name,
    };

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Shared SectionToolbar + ToolbarSearch (premium pass):
          // the tab had no header and a hand-rolled search box.
          SectionToolbar(
            title: '${typeLabel}s',
            subtitle: accountOnly
                ? 'Agent accounts only. Statements and balances '
                    'live in Statements.'
                : '',
            count: shown.length,
            actions: [
            if (!accountOnly && perms.can('parties'))
              IconButton(
                tooltip: 'Import from Excel/CSV '
                    '(columns: name, phone, email, address, cnic, note, '
                    'openingPkr)',
                onPressed: _importingParties
                    ? null
                    : () => _importParties(context),
                icon: const Icon(Icons.upload_file_outlined, size: 20),
              ),
            if (!accountOnly && perms.can('export')) ...[
              IconButton(
                tooltip: 'Export to Excel (.xlsx)',
                onPressed: () => _exportParties(csv: true),
                icon: const Icon(Icons.grid_on_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Export / print PDF',
                onPressed: () => _exportParties(csv: false),
                icon:
                    const Icon(Icons.picture_as_pdf_outlined, size: 20),
              ),
            ],
            if (_type == 'vendor' &&
                canPostLedger(ref.watch(staffSelfProvider).value))
              OutlinedButton.icon(
                key: const ValueKey('vendors-spend-report'),
                onPressed: () => showVendorSpend(context),
                icon: const Icon(Icons.bar_chart_outlined, size: 16),
                label: const Text('Vendor spend'),
              ),
            const SizedBox(width: AppSpace.sm),
            if (canEdit)
              FilledButton.icon(
                onPressed: () => showPartyDialog(context, ref, null,
                    forceType: _type),
                icon: const Icon(Icons.add, size: 18),
                label: Text('New $typeLabel'),
              ),
          ]),
          const SizedBox(height: AppSpace.smd),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ToolbarSearch(
                hint: 'Search ${typeLabel.toLowerCase()}s…',
                width: 320,
                onChanged: (v) => setState(() => _search = v),
              ),
              if (_type == 'vendor')
                FilterDropdown<String>(
                  key: const ValueKey('vendor-supplies-filter'),
                  label: 'Supplies',
                  value: _supplies,
                  items: ['all', ...kCostServices.keys, 'none'],
                  display: (v) => switch (v) {
                    'all' => 'Any',
                    'none' => 'Not marked yet',
                    _ => kCostServices[v] ?? v,
                  },
                  onChanged: (v) => setState(() => _supplies = v),
                ),
              // Switched-off accounts stay in the books; this is where
              // they are found again.
              if (disabledCount > 0)
                FilterChip(
                  key: const ValueKey('parties-show-disabled'),
                  label: Text('Disabled  $disabledCount'),
                  selected: _showDisabled,
                  onSelected: (v) => setState(() => _showDisabled = v),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: shown.isEmpty
                ? (_search.trim().isNotEmpty || _supplies != 'all'
                    ? const EmptyState.noMatch()
                    : EmptyState.noneExist(
                        icon: Icons.people_outline,
                        title: 'No ${typeLabel.toLowerCase()}s yet',
                        message: switch (_type) {
                          'vendor' =>
                            'Add your airlines, consolidators, '
                                'hotel suppliers and ground '
                                'operators with "New Vendor".',
                          'agent' =>
                            'Add your B2B sub-agent accounts here. '
                                'Their statements are in Statements.',
                          _ => 'Customers appear here with their '
                              'receivable balance and full ledger '
                              'statement.',
                        },
                      ))
                : ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final p = shown[i];
                      final bal = partyBalance(p, txns);
                      // A phone row (polish, 22 Dec): the balance, the
                      // Statement button and the actions menu sat in the
                      // tile's trailing slot and took almost all of a
                      // 390px row, so the name was drawn one letter per
                      // line and the Supplies chips were crushed. On a
                      // phone they take a line of their own under the
                      // name; a desktop keeps them on the right. A vendor
                      // row carries the Statement button too, so it folds
                      // under 720 (the General Ledger's cut): at 600 the
                      // desktop row left the name 80px. A list that shows
                      // no balance has only its menu there and room for it
                      // beside the name.
                      final phoneRow = !kMobileBefore &&
                          !bookOnly &&
                          !accountOnly &&
                          MediaQuery.sizeOf(context).width <
                              (_type == 'vendor' ? 720 : 600);
                      // Whole in every window and at every text size: it
                      // shrinks before it is cut, for a balance cut at the
                      // edge of its room ("Rs 1,158," for Rs 1,158,570)
                      // is read as another balance.
                      final money = bookOnly || accountOnly
                          ? null
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                crossAxisAlignment: phoneRow
                                    ? CrossAxisAlignment.start
                                    : CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                    Text(_rs(bal.abs()),
                                        softWrap: false,
                                        style: AppType.h3().copyWith(
                                            fontSize: 15,
                                            color: bal > 0
                                                ? (p.isReceivable
                                                    ? cc.success
                                                    : cc.error)
                                                : AppColors
                                                    .textTertiary,
                                            fontFeatures: const [
                                              FontFeature
                                                  .tabularFigures()
                                            ])),
                                    Text(
                                        partyBalanceWords(
                                            p.isReceivable, bal),
                                        style: AppType.bodySmall()
                                            .copyWith(fontSize: 10)),
                                ],
                              ),
                            );
                      final tools = Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (money != null && !phoneRow) money,
                              // A labelled Statement button on every
                              // vendor row (owner, 22 Dec): the door
                              // was an unlabelled icon and Statements
                              // offered no Vendors tab, so a vendor
                              // statement/ledger could not be found.
                              if (_type == 'vendor' && !bookOnly)
                                Padding(
                                  padding: EdgeInsets.only(
                                      left: phoneRow ? 0 : AppSpace.sm),
                                  child: OutlinedButton.icon(
                                    key: ValueKey(
                                        'vendor-statement-${p.id}'),
                                    onPressed: () =>
                                        showPartyStatementDialog(
                                            context, p),
                                    icon: const Icon(
                                        Icons.description_outlined,
                                        size: 16),
                                    label: const Text('Statement'),
                                  ),
                                ),
                          ...<(
                                String?,
                                IconData,
                                String,
                                VoidCallback,
                                bool
                              )>[
                                if (!bookOnly && !accountOnly)
                                  (
                                    null,
                                    Icons.description_outlined,
                                    'Open statement',
                                    () => showPartyStatementDialog(
                                        context, p),
                                    false
                                  ),
                                if (canEdit) ...[
                                  (
                                    'party-edit-${p.id}',
                                    Icons.edit_outlined,
                                    'Edit $typeLabel',
                                    () => showPartyDialog(context, ref, p,
                                        forceType: p.type),
                                    false
                                  ),
                                  (
                                    'party-toggle-${p.id}',
                                    p.enabled
                                        ? Icons.block_outlined
                                        : Icons.check_circle_outline,
                                    p.enabled
                                        ? 'Disable: hide from every picker, '
                                            'keep the ledger'
                                        : 'Enable again',
                                    () => _setPartyEnabled(p, !p.enabled),
                                    false
                                  ),
                                ],
                                if (isOwner)
                                  (
                                    'party-delete-${p.id}',
                                    Icons.delete_outline,
                                    'Delete $typeLabel',
                                    () => _deleteParty(p, txns),
                                    true
                                  ),
                              ].asPhoneMenu(context),
                        ],
                      );
                      return Container(
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: ListTile(
                          dense: true,
                          onTap: bookOnly || accountOnly
                              ? null
                              : () => showDialog<void>(
                                  context: context,
                                  builder: (_) =>
                                      _PartyStatementDialog(party: p)),
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: cc.ink100,
                            child: Text(p.name.isEmpty ? '?' : p.name[0],
                                style: AppType.h3(color: cc.ink800)
                                    .copyWith(fontSize: 13)),
                          ),
                          title: Text(p.name,
                              style:
                                  AppType.h3().copyWith(fontSize: 14)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                  [
                                    if (p.code.isNotEmpty) p.code,
                                    if (p.phone.isNotEmpty) p.phone,
                                    if (p.address.isNotEmpty) p.address,
                                    if (p.note.isNotEmpty) p.note,
                                    if (!bookOnly && !accountOnly)
                                      subHeadNames[subHeadIdOf(p)] ?? '',
                                    if (!bookOnly && !accountOnly)
                                      _type == 'vendor'
                                          ? 'tap for statement & ledger'
                                          : 'tap for ledger & aging',
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.bodySmall()
                                      .copyWith(fontSize: 11)),
                              if (_type == 'vendor')
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: _supplyChips(p,
                                      editable: canEdit),
                                ),
                              if (phoneRow)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  // The buttons stand under the balance
                                  // where the two do not fit on one line.
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: AppSpace.sm,
                                        runSpacing: 4,
                                        children: [?money, tools]),
                                  ),
                                ),
                            ],
                          ),
                          trailing: phoneRow ? null : tools,
                        ),
                      
                    ),
                  );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

extension on _PartiesTabState {
  Future<void> _setPartyEnabled(Party p, bool on) async {
    final label = Party.labelFor(p.type).toLowerCase();
    if (!on) {
      final ok = await confirmDialog(context,
          title: 'Disable ${p.name}?',
          message: 'This $label will no longer be offered in any picker. '
              'The ledger, invoices and statements stay as they are, and '
              'you can enable it again from the Disabled list.',
          confirmLabel: 'Disable',
          destructive: false);
      if (!ok || !mounted) return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(adminRepoProvider).setEnabled('parties', p.id, on);
      messenger.showSnackBar(SnackBar(
          content: Text('${p.name} ${on ? 'enabled' : 'disabled'}.')));
    } catch (_) {
      messenger.showSnackBar(SnackBar(
          content: Text('Could not ${on ? 'enable' : 'disable'} '
              '${p.name}. Try again.')));
    }
  }

  /// Only an account that never touched the books can be deleted; one
  /// with entries is disabled instead, so no ledger loses its name.
  Future<void> _deleteParty(Party p, List<FinTxn> txns) async {
    final label = Party.labelFor(p.type).toLowerCase();
    final used = txns.where((t) => t.partyId == p.id).length;
    if (used > 0 || p.openingPkr != 0) {
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text('${p.name} cannot be deleted'),
                content: Text(used > 0
                    ? 'This $label has $used ledger '
                        '${used == 1 ? 'entry' : 'entries'}. Deleting it '
                        'would leave them without a name. Disable it '
                        'instead: it disappears from every picker and '
                        'the books stay complete.'
                    : 'This $label has an opening balance. Set it to '
                        'zero first, or disable the account instead.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close')),
                  if (p.enabled)
                    FilledButton(
                        onPressed: () {
                          Navigator.pop(context);
                          _setPartyEnabled(p, false);
                        },
                        child: const Text('Disable instead')),
                ],
              ));
      return;
    }
    final ok = await confirmDialog(context,
        title: 'Delete ${p.name}?',
        message: 'This $label has no ledger entries and will be removed '
            'for good. This cannot be undone.',
        confirmLabel: 'Delete');
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(adminRepoProvider)
          .deleteDoc('parties', p.id, logAs: '${p.type} "${p.name}"');
      messenger.showSnackBar(SnackBar(content: Text('${p.name} deleted.')));
    } catch (_) {
      messenger.showSnackBar(SnackBar(
          content: Text('Could not delete ${p.name}. Try again.')));
    }
  }

  /// What a vendor supplies, one chip per service: tap to mark or
  /// unmark without opening the vendor.
  Widget _supplyChips(Party p, {required bool editable}) => Wrap(
        spacing: 4,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Supplies:',
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 11)),
          for (final e in kCostServices.entries)
            if (editable || p.services.contains(e.key))
              FilterChip(
                key: ValueKey('vendor-${p.id}-supplies-${e.key}'),
                label: Text(e.value,
                    style: AppType.bodySmall().copyWith(fontSize: 11)),
                selected: p.services.contains(e.key),
                showCheckmark: true,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                selectedColor: cc.gold100,
                onSelected: editable ? (v) => _markSupply(p, e.key, v) : null,
              ),
          if (!editable && p.services.isEmpty)
            Text('not marked yet',
                style: AppType.bodySmall(color: cc.warning)
                    .copyWith(fontSize: 11)),
        ],
      );

  Future<void> _markSupply(Party p, String service, bool on) async {
    final next = [
      for (final k in kCostServices.keys)
        if (k == service ? on : p.services.contains(k)) k,
    ];
    try {
      await ref.read(adminRepoProvider).saveDoc(
          'parties', p.id, {'services': next},
          logAs: 'vendor "${p.name}" supplies ${next.join(', ')}');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('That was not saved. Try again.')));
      }
    }
  }

  Future<void> _exportParties({required bool csv}) async {
    final parties = ref.read(partiesProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final shown =
        parties.where((p) => p.type == _type && p.enabled).toList();
    final headers = [
      'name', 'phone', 'email', 'address', 'cnic', 'note',
      'openingPkr', 'balance', //
      if (_type == 'vendor') 'supplies',
    ];
    final rows = [
      for (final p in shown)
        [
          p.name, p.phone, p.email, p.address, p.cnic, p.note,
          '${p.openingPkr}', '${partyBalance(p, txns)}', //
          if (_type == 'vendor')
            p.services.map((s) => kCostServices[s] ?? s).join(', '),
        ]
    ];
    final label = '${Party.labelFor(_type)}s';
    if (csv) {
      await exportSheet(
          'mavensfly-${label.toLowerCase()}.csv', headers, rows);
    } else {
      await runPdfGuarded(() => exportPdf(label, headers, rows));
    }
  }

  Future<void> _importParties(BuildContext context) async {
    if (_importingParties) return;
    // ignore: invalid_use_of_protected_member
    setState(() => _importingParties = true);
    try {
      await _importPartiesInner(context);
    } finally {
      // ignore: invalid_use_of_protected_member
      if (mounted) setState(() => _importingParties = false);
    }
  }

  Future<void> _importPartiesInner(BuildContext context) async {
    final rows = await pickCsvRows();
    if (rows == null || rows.length < 2) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('CSV needs a header row (name, phone, note, '
                'openingPkr) plus data rows.')));
      }
      return;
    }
    final header = [for (final h in rows.first) h.trim()];
    String cell(List<String> row, String name) {
      final i = header.indexOf(name);
      return i < 0 || i >= row.length ? '' : row[i].trim();
    }

    // Opening balances judged by the spreadsheet parser (the visa
    // import's pattern): an unreadable cell used to save as Rs 0
    // with no word, and every party balance after it was wrong
    // (audit M-8/P-08). The row is skipped and named instead.
    final openingErrors = <String>[];
    final parties = <Party>[];
    for (final row in rows.skip(1)) {
      if (cell(row, 'name').isEmpty) continue;
      final openingCell = cell(row, 'openingPkr');
      final opening =
          openingCell.isEmpty ? 0 : parsePkr(openingCell);
      if (opening == null) {
        openingErrors.add('"${cell(row, 'name')}": openingPkr '
            '"$openingCell" is not a whole-rupee amount — row '
            'skipped');
        continue;
      }
      parties.add(Party(
        name: cell(row, 'name'),
        type: _type,
        phone: cell(row, 'phone'),
        email: cell(row, 'email'),
        address: cell(row, 'address'),
        cnic: cell(row, 'cnic'),
        note: cell(row, 'note'),
        openingPkr: opening,
      ));
    }
    if (!context.mounted) return;
    if (parties.isEmpty) {
      // Was a silent return — the import looked dead (audit N-7).
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor:
              openingErrors.isEmpty ? null : cc.error,
          content: Text(openingErrors.isEmpty
              ? 'No parties found in that CSV — check the name '
                  'column.'
              : openingErrors.first)));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Import ${Party.labelFor(_type).toLowerCase()}s?'),
        content: Text('${parties.length} found:\n\n'
            '${parties.take(5).map((p) => '• ${p.name}').join('\n')}'
            '${parties.length > 5 ? '\n…' : ''}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('Import ${parties.length}')),
        ],
      ),
    );
    if (confirmed != true) return;
    final repo = ref.read(adminRepoProvider);
    // Guarded: a failed fetch here was an unhandled async error
    // and the import simply never happened, silently (audit N-7).
    final QuerySnapshot<Map<String, dynamic>> existing;
    try {
      existing = await FirebaseFirestore.instance
          .collection('parties')
          .get();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(failureBar(
            'Import did not start — the existing parties could not be '
            'loaded. Nothing was imported; please try again.'));
      }
      return;
    }
    // Match the way the posting centre matches (Wave 4): normalised
    // phone first, then normalised name. A re-import used to duplicate
    // every party INCLUDING its openingPkr, so total receivables rose by
    // the entire opening set — a number nobody would question because
    // the party list simply looked longer.
    final seenPhone = <String>{};
    final seenName = <String>{};
    for (final d in existing.docs) {
      final p = Party.fromMap(d.id, d.data());
      if (p.phoneKey.isNotEmpty) seenPhone.add(p.phoneKey);
      if (p.nameKey.isNotEmpty) seenName.add(p.nameKey);
    }
    final tally = ImportTally()..errors.addAll(openingErrors);
    for (final p in parties) {
      final dup = (p.phoneKey.isNotEmpty && seenPhone.contains(p.phoneKey)) ||
          (p.phoneKey.isEmpty && seenName.contains(p.nameKey));
      if (dup) {
        // Skipped, not updated: a party a human has since corrected must
        // not be overwritten by an older sheet, and openingPkr must
        // never be applied twice.
        tally.alreadyIn++;
        continue;
      }
      if (p.phoneKey.isNotEmpty) seenPhone.add(p.phoneKey);
      if (p.nameKey.isNotEmpty) seenName.add(p.nameKey);
      try {
        await repo.saveDoc('parties', null, p.toMap(),
            logAs: '${p.type} "${p.name}" imported');
        tally.posted++;
      } catch (e) {
        // One bad row used to abort the whole run where it stood: the
        // parties before it were in, the ones after were not, and the
        // only thing on screen was the dialog closing. The run finishes
        // and names what it could not take.
        tally.errors.add('"${p.name}": $e');
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor:
              tally.errors.isEmpty ? null : cc.error,
          content: Text(tally.errors.isEmpty
              ? tally.summary
              : '${tally.summary} — ${tally.errors.first}')));
    }
  }
}

/// Add/edit a customer, agent or vendor master record.
/// Returns the party's document id — the NEW one when a party was
/// created, so the caller can select it.
///
/// It used to be `void` over `showDialog<void>`, and the posting
/// dialog's "New customer" button did not await it. So after typing a
/// customer in, `_partyId` was still null: the operator had to dismiss,
/// then hunt the name they had just created in an unsearchable dropdown
/// of every party in the company. That is half of "search or create",
/// built and then disconnected.
Future<String?> showPartyDialog(
    BuildContext context, WidgetRef ref, Party? existing,
    {required String forceType,
    String? prefillName,
    List<String> prefillServices = const []}) async {
  final name = TextEditingController(text: existing?.name ?? prefillName);
  final phone = TextEditingController(text: existing?.phone);
  final email = TextEditingController(text: existing?.email);
  final address = TextEditingController(text: existing?.address);
  final cnic = TextEditingController(text: existing?.cnic);
  final note = TextEditingController(text: existing?.note);
  final opening =
      TextEditingController(text: '${existing?.openingPkr ?? 0}');
  final typeLabel = Party.labelFor(forceType);
  // The sub-head of the chart this account is filed under. Accounts
  // and the CEO choose it; everyone else leaves it as it is.
  final sideId =
      forceType == 'vendor' ? kAccountsPayableId : kAccountsReceivableId;
  final ownSubHead = subHeadIdOf(Party(
      name: '', type: forceType, accountId: existing?.accountId ?? ''));
  var subHead = ownSubHead;
  var salesAgent = existing?.salesAgent ?? '';
  final maySetSubHead =
      !isPartyBookOnly(ref.read(staffSelfProvider).value) &&
          ref.read(finPermsProvider).can('parties');
  // Dialog-local state, declared outside the builder (the
  // _showAccountDialog pattern): a double-tap on Save used to create
  // two parties — opening balance counted twice — because nothing
  // disabled the button while the first write was in flight.
  var saving = false;
  String? nameError;
  String? saveError;
  // The account of the same name this window has already spoken of.
  String? twinSaid;
  final services = <String>{...existing?.services ?? prefillServices};
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _WindowOf(
      [name, phone, email, address, cnic, note, opening],
      child: StatefulBuilder(
      builder: (context, setDialogState) => PopScope(
        canPop: !saving,
        child: AlertDialog(
      title: Text(existing == null
          ? 'New $typeLabel'
          : 'Edit ${existing.name}'),
      content: SizedBox(
        width: dialogWidth(context, 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The save error used to sit at the BOTTOM of the scroll,
            // below the note field — a refused save could look like a
            // dead button (§2.20). Pinned above the scroll now, the
            // voucher dialog's banner pattern.
            if (saveError != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: cc.error.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                      color: cc.error.withValues(alpha: .4)),
                ),
                child: Text(saveError!,
                    style: AppType.bodySmall(color: cc.error)),
              ),
              const SizedBox(height: AppSpace.sm),
            ],
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                        controller: name,
                        decoration: InputDecoration(
                            errorText: nameError,
                            labelText: switch (forceType) {
                          'vendor' =>
                            'Vendor name (airline / hotel supplier / '
                                'operator) *',
                          'agent' => 'Agent / sub-agent name *',
                          _ => 'Customer name *',
                        })),
                    const SizedBox(height: AppSpace.smd),
                    AdaptiveRow(
                      spacing: AppSpace.smd,
                      children: [
                        Expanded(
                          child: TextField(
                              controller: phone,
                              decoration: const InputDecoration(
                                  labelText: 'Phone / WhatsApp')),
                        ),
                        Expanded(
                          child: TextField(
                              controller: email,
                              decoration: const InputDecoration(
                                  labelText: 'Email')),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.smd),
                    TextField(
                        controller: address,
                        decoration: InputDecoration(
                            labelText: forceType == 'vendor'
                                ? 'Location / address'
                                : 'Address')),
                    if (forceType == 'vendor')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(spacing: 6, children: [
                          for (final c in kVendorLocations)
                            ActionChip(
                              key: ValueKey('vendor-location-$c'),
                              visualDensity: VisualDensity.compact,
                              label: Text(c),
                              onPressed: () =>
                                  setDialogState(() => address.text = c),
                            ),
                        ]),
                      ),
                    const SizedBox(height: AppSpace.smd),
                    AdaptiveRow(
                      spacing: AppSpace.smd,
                      children: [
                        Expanded(
                          child: TextField(
                              controller: cnic,
                              decoration: const InputDecoration(
                                  labelText: 'CNIC / Passport no.')),
                        ),
                        // Travel Agents is account-only (owner,
                        // 20 Dec): no money on the screen or in its
                        // dialog. An existing opening is preserved
                        // untouched by the save below.
                        if (forceType != 'agent' &&
                            !isPartyBookOnly(
                                ref.read(staffSelfProvider).value))
                        Expanded(
                          // The shared money field: commas parse, the
                          // preview shows the exact figure, and an
                          // unreadable opening blocks the save instead of
                          // silently becoming Rs 0 (audit P-08).
                          child: MoneyField(
                            label: forceType == 'vendor'
                                ? 'Opening we owe (PKR)'
                                : 'Opening they owe (PKR)',
                            controller: opening,
                            allowNegative: true,
                            hintText: 'e.g. 50,000',
                          ),
                        ),
                      ],
                    ),
                    if (forceType == 'vendor') ...[
                      const SizedBox(height: AppSpace.smd),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Supplies',
                            style:
                                AppType.bodySmall(color: cc.textSecondary)),
                      ),
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final e in kCostServices.entries)
                            FilterChip(
                              key: ValueKey('vendor-supplies-${e.key}'),
                              label: Text(e.value),
                              selected: services.contains(e.key),
                              visualDensity: VisualDensity.compact,
                              selectedColor: cc.gold100,
                              onSelected: (v) => setDialogState(() => v
                                  ? services.add(e.key)
                                  : services.remove(e.key)),
                            ),
                        ]),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                              'Only vendors marked for a service are '
                              'offered when its cost is entered.',
                              style: AppType.bodySmall(
                                  color: cc.textTertiary)),
                        ),
                      ),
                    ],
                    if (forceType != 'vendor') ...[
                      const SizedBox(height: AppSpace.smd),
                      Consumer(builder: (context, ref, _) {
                        final staff = [
                          for (final m in ref.watch(staffListProvider).value ??
                              const <StaffMember>[])
                            if (m.enabled &&
                                m.department != Department.superAdmin)
                              m,
                        ];
                        final ceo = ref.watch(staffSelfProvider).value
                                ?.department ==
                            Department.superAdmin;
                        return DropdownButtonFormField<String>(
                          key: const ValueKey('party-sales-agent'),
                          initialValue:
                              staff.any((m) => m.email == salesAgent)
                                  ? salesAgent
                                  : '',
                          isExpanded: true,
                          decoration: InputDecoration(
                              labelText: 'Dealt by (sales agent)',
                              helperText: ceo
                                  ? 'Invoices for this account count '
                                      'for this person.'
                                  : 'Only the CEO links a sales agent.'),
                          items: [
                            const DropdownMenuItem(
                                value: '', child: Text('Nobody yet')),
                            for (final m in staff)
                              DropdownMenuItem(
                                  value: m.email,
                                  child: Text(m.name.isEmpty
                                      ? m.email
                                      : m.name)),
                          ],
                          onChanged: ceo
                              ? (v) => setDialogState(() => salesAgent = v ?? '')
                              : null,
                        );
                      }),
                    ],
                    const SizedBox(height: AppSpace.smd),
                    TextField(
                        controller: note,
                        decoration: const InputDecoration(
                            labelText: 'Note (e.g. IATA / PIA GSA / Makkah '
                                'hotels)')),
                    if (maySetSubHead) ...[
                      const SizedBox(height: AppSpace.smd),
                      Consumer(builder: (context, ref, _) {
                        final heads = [
                          for (final a
                              in ref.watch(finAccountsProvider).value ??
                                  const <FinAccount>[])
                            if (a.enabled && a.id.startsWith('${sideId}_')) a,
                        ];
                        return DropdownButtonFormField<String>(
                          key: const ValueKey('party-subhead'),
                          // As wide as the dialog, like "Dealt by"
                          // above it: a long sub-head name overflowed
                          // a 360 px phone.
                          isExpanded: true,
                          initialValue:
                              heads.any((a) => a.id == subHead) ? subHead : null,
                          decoration: const InputDecoration(
                              labelText: 'Sub-head in Chart of Accounts',
                              helperText: 'Every entry for this account '
                                  'posts under it. Add more sub-heads in '
                                  'Chart of Accounts.'),
                          items: [
                            for (final a in heads)
                              DropdownMenuItem(
                                  value: a.id, child: Text(a.name)),
                          ],
                          onChanged: (v) =>
                              setDialogState(() => subHead = v ?? subHead),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed:
                saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: saving
              ? null
              : () async {
                  if (name.text.trim().isEmpty) {
                    // Was a bare `return` — Save looked dead.
                    setDialogState(
                        () => nameError = 'Enter the $typeLabel name.');
                    return;
                  }
                  setDialogState(() {
                    saving = true;
                    nameError = null;
                    saveError = null;
                  });
                  final openingParsed = parseMoneyInput(opening.text,
                      allowNegative: true);
                  if (!openingParsed.isValid) {
                    setDialogState(() {
                      saving = false;
                      saveError =
                          'Opening balance: ${openingParsed.error}';
                    });
                    return;
                  }
                  // A second account of the same name: said once, and
                  // opened when Save is pressed again.
                  final twin = existing != null
                      ? null
                      : (ref.read(partiesProvider).value ?? const <Party>[])
                          .where((p) =>
                              p.type == forceType &&
                              _plainName(p.name) == _plainName(name.text))
                          .firstOrNull;
                  if (twin != null && twinSaid != twin.id) {
                    setDialogState(() {
                      saving = false;
                      twinSaid = twin.id;
                      saveError = '"${twin.name}" is already in the list'
                          '${twin.enabled ? '' : ' (disabled)'}. Press '
                          'Cancel and choose it, or press Save again to '
                          'open a second account of the same name.';
                    });
                    return;
                  }
                  final repo = ref.read(adminRepoProvider);
                  final map = Party(
                    name: name.text.trim(),
                    type: forceType,
                    phone: phone.text.trim(),
                    email: email.text.trim(),
                    address: address.text.trim(),
                    cnic: cnic.text.trim(),
                    note: note.text.trim(),
                    openingPkr: openingParsed.value ?? 0,
                    enabled: existing?.enabled ?? true,
                    services: [
                      for (final k in kCostServices.keys)
                        if (services.contains(k)) k,
                    ],
                    accountId: maySetSubHead
                        ? subHead
                        : existing?.accountId ?? '',
                    salesAgent: salesAgent,
                  ).toMap();
                  final label = '$forceType "${name.text.trim()}"';
                  String? id = existing?.id;
                  try {
                    if (id == null || id.isEmpty) {
                      id =
                          await repo.addDoc('parties', map, logAs: label);
                    } else {
                      await repo.saveDoc('parties', id, map, logAs: label);
                    }
                  } catch (e) {
                    // Was a snackbar behind the modal; the reason now
                    // shows inside the dialog, input preserved.
                    if (context.mounted) {
                      setDialogState(() {
                        saving = false;
                        saveError = 'Could not save $typeLabel: $e';
                      });
                    }
                    return;
                  }
                  // Re-filed: its earlier entries follow it.
                  if (existing != null && subHead != ownSubHead) {
                    await syncPartyAccounts(partyId: id);
                  }
                  // Hand the id back so a caller that opened this to
                  // create a customer mid-posting can select the one
                  // it just made.
                  if (context.mounted) Navigator.pop(context, id);
                },
          child: Text(saving ? 'Saving…' : 'Save'),
        ),
      ],
        ),
      ),
      ),
    ),
  );
}

/// The window the [texts] belong to: they are disposed with it, once it has
/// left the screen (N-12: they used to leak on every open). The answer comes
/// before that, and a field that is drawn again while the window closes must
/// still have its text.
class _WindowOf extends StatefulWidget {
  const _WindowOf(this.texts, {required this.child});
  final List<TextEditingController> texts;
  final Widget child;

  @override
  State<_WindowOf> createState() => _WindowOfState();
}

class _WindowOfState extends State<_WindowOf> {
  @override
  void dispose() {
    for (final t in widget.texts) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One ledger row's words: the voucher's name, then what the entry says.
/// A cost bill's own words begin with that name ("Vendor bill MF-…"), so
/// it is not said twice (release 23 review, minor 4c).
String ledgerRowWords(String voucher, String said) {
  if (said.isEmpty) return voucher;
  if (said.toLowerCase().startsWith(voucher.toLowerCase())) return said;
  return '$voucher — $said';
}

/// Full ledger statement of one party with running balance + aging.
class _PartyStatementDialog extends ConsumerWidget {
  const _PartyStatementDialog({required this.party});

  final Party party;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    // `&& t.approved`, matching partyBalance: unapproved vouchers were
    // listed in the rows and the running balance while the header
    // balance excluded them — the dialog disagreed with its own title.
    final mine = txns
        .where((t) => !t.voided && t.approved && t.partyId == party.id)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final aging = partyAging(party, txns, DateTime.now());
    final balance = partyBalance(party, txns);
    final docs = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];

    var running = party.openingPkr;
    // The same rows twice. On the screen our staff reads whom a vendor's
    // bill is for; the Excel and the PDF go to the vendor, and there it is
    // told in the words of his statement: never our customer, a passport
    // or the rate we sell at.
    final rows = <List<String>>[
      if (party.openingPkr != 0)
        ['—', 'Opening balance', '', _n.format(party.openingPkr)],
    ];
    final paper = [...rows];
    final byNumber = _invoicesByNumber(docs);
    for (final line in pay.ledgerRows(mine)) {
      final t = line.first;
      // The ONE signed-amount definition (finance_providers) — the
      // inline switch this replaced returned 0 for journal adjustments
      // against AR/AP (refunds, write-offs), so this dialog's running
      // balance disagreed with partyBalance on exactly the parties
      // that needed looking at.
      final signed = money2(
          line.txns.fold<num>(0, (s, t) => s + partySignedAmount(party, t)));
      running += signed;
      // Named by who is reading it (statementVoucherLabel): the
      // PDF statement already called a customer refund "Refund"
      // while this on-screen ledger called it "Vendor Payment".
      List<List<String>> row(String said) => _bookRows(
              line,
              [
                _d(t.date),
                ledgerRowWords(statementVoucherLabel(party, t), said),
                signed >= 0 ? '+${_n.format(signed)}' : _n.format(signed),
                _n.format(running),
              ],
              words: 1,
              byNumber: byNumber);
      if (line.isShared) {
        final once = row(pay.paymentWords(line));
        rows.addAll(once);
        paper.addAll(once);
        continue;
      }
      final cost = staffCostDetails(t, docs, txns: txns);
      rows.addAll(row(cost.isEmpty ? t.description : cost.join(' · ')));
      paper.addAll(
          row(statementEntryDetails(t, docs, fallback: '').join(' · ')));
    }

    return AlertDialog(
      title: Row(children: [
        Expanded(child: Text('${party.name} — Ledger')),
        Text(_rs(balance),
            style: AppType.h3(
                color: balance > 0
                    ? (party.isReceivable
                        ? cc.success
                        : cc.error)
                    : cc.textTertiary)),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
              for (final (label, value) in [
                ('0–30 days', aging[0]),
                ('31–60', aging[1]),
                ('61–90', aging[2]),
                ('90+ days', aging[3]),
              ])
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: value > 0
                        ? cc.error.withValues(alpha: .07)
                        : cc.mist,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                        color: value > 0
                            ? cc.error.withValues(alpha: .4)
                            : cc.line),
                  ),
                  child: Text('$label: ${_rs(value)}',
                      style: AppType.bodySmall().copyWith(fontSize: 11)),
                ),
            ]),
            const SizedBox(height: AppSpace.md),
            Flexible(
              child: _ReportTable(
                headers: const ['Date', 'Voucher', 'Amount', 'Balance'],
                rows: rows.isEmpty
                    ? [
                        ['—', 'No entries yet', '', '0']
                      ]
                    : rows,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => exportSheet(
              'ledger-${party.name.toLowerCase().replaceAll(' ', '-')}.csv',
              const ['Date', 'Voucher', 'Amount', 'Balance'],
              paper),
          icon: const Icon(Icons.grid_on_outlined, size: 16),
          label: const Text('Excel'),
        ),
        TextButton.icon(
          onPressed: () => runPdfGuarded(() => exportPdf(
              'Statement of Account — ${party.name} '
              '(${Party.labelFor(party.type)})',
              const ['Date', 'Voucher', 'Amount', 'Balance'],
              paper,
              note: 'Closing balance: ${_rs(balance)}',
              signature: true)),
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
          label: const Text('PDF'),
        ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// File costing
// ---------------------------------------------------------------------------

class _FilesTab extends ConsumerStatefulWidget {
  const _FilesTab();

  @override
  ConsumerState<_FilesTab> createState() => _FilesTabState();
}

class _FilesTabState extends ConsumerState<_FilesTab> {
  String _status = 'all';

  // One booking import at a time: reopening the picker while an
  // import runs races the per-leg existence checks — both runs
  // see "not posted" and both post (audit N-6).
  bool _importingBooking = false;

  /// Pull a confirmed website booking into file costing: creates the
  /// booking file (sell = booking total), pre-fills the backend cost
  /// from Service Costing when the package has one, and optionally
  /// posts the sale voucher — the automatic accounting link.
  Future<void> _newFromBooking(BuildContext context) async {
    if (_importingBooking) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('A booking import is already running — '
              'wait for it to finish.')));
      return;
    }
    // Ordered NEWEST first at the query — without orderBy, Firestore's
    // default document-id order made this an arbitrary 100 once the
    // collection grew past it, and the picker quietly stopped showing
    // recent bookings.
    // Guarded: a failed fetch was an unhandled async error and
    // "From Booking" looked dead (audit N-6).
    final QuerySnapshot<Map<String, dynamic>> snap;
    try {
      snap = await FirebaseFirestore.instance
          .collection('bookings')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .get();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            failureBar('Could not load the bookings — please try again.'));
      }
      return;
    }
    final bookings = snap.docs
        .map((d) => Booking.fromMap(d.id, d.data()))
        .toList(growable: false);
    if (!context.mounted) return;
    if (bookings.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No website bookings yet.')));
      return;
    }
    final costs = ref.read(serviceCostsProvider).value ?? const [];
    var postSale = true;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create file from booking'),
          content: SizedBox(
            width: dialogWidth(context, 520),
            height: 420,
            child: Column(children: [
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: postSale,
                onChanged: (v) =>
                    setDialogState(() => postSale = v ?? true),
                title: Text(
                    'Also post the Sale voucher (updates ledgers, '
                    'P&L and receivables)',
                    style: AppType.bodySmall()),
              ),
              const Divider(),
              Expanded(
                child: ListView.builder(
                  itemCount: bookings.length,
                  itemBuilder: (context, i) {
                    final b = bookings[i];
                    return ListTile(
                      dense: true,
                      title: Text(
                          '${b.packageTitle} — ${b.phone}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.h3().copyWith(fontSize: 13.5)),
                      subtitle: Text(
                          '${b.travelers} travelers · '
                          '${b.totalPkr == null ? 'no total' : _rs(b.totalPkr!)} · '
                          '${_d(b.createdAt)}',
                          style: AppType.bodySmall()
                              .copyWith(fontSize: 11)),
                      trailing: const Icon(Icons.arrow_forward, size: 16),
                      onTap: () async {
                        Navigator.pop(context);
                        setState(() => _importingBooking = true);
                        try {
                          await _importBooking(b, costs, postSale);
                        } finally {
                          if (mounted) {
                            setState(() => _importingBooking = false);
                          }
                        }
                      },
                    );
                  },
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close')),
          ],
        ),
      ),
    );
  }

  Future<void> _importBooking(
      Booking b, List<ServiceCost> costs, bool postSale) async {
    final repo = ref.read(adminRepoProvider);
    final db = FirebaseFirestore.instance;
    final now = DateTime.now();
    // Keyed on the BOOKING, not the clock. `millisecondsSinceEpoch %
    // 10000` gave the same booking a different file number every time it
    // was imported, so nothing could recognise it and importing twice
    // made two files and two sale vouchers.
    final fileNo = stableImportRef('MF-FILE', [b.id]);
    // An existing file used to end the import here ("already
    // imported"), even when the first attempt had died between the
    // file write and the voucher — the sale could then never post
    // through this path. Existence of the file now only decides
    // whether the file write is skipped; the voucher legs below are
    // checked and resumed individually.
    final fileExists =
        await docExists(db, 'bookingFiles', 'fileNo', fileNo);
    final match = costs
        .where((c) =>
            c.linkedType == 'package' && c.linkedId == b.packageId)
        .toList();
    final sell = b.totalPkr ?? 0;
    // Recorded on the booking at submit time, because settings/pricing
    // .taxPct moves and a rate applied today would restate what a
    // customer was charged in March. Null — a booking taken before the
    // field existed — is NOT zero: nothing here can know the split, so
    // the whole figure goes to revenue exactly as it used to, and the
    // operator is told why below.
    // A stored tax larger than the booking total is bad source
    // data: `sell - tax` would post a NEGATIVE sale voucher, and
    // every balance in the ledger assumes amountPkr is positive.
    // Treat it like the unknown case — whole figure to revenue,
    // operator told — rather than corrupting the sale leg.
    final taxExceedsSell = (b.taxPkr ?? 0) > sell;
    final bookingTax = taxExceedsSell ? 0 : (b.taxPkr ?? 0);
    final taxUnknown = b.taxPkr == null;
    final file = BookingFile(
      fileNo: fileNo,
      customerName: b.customerName,
      phone: b.phone,
      dept: b.dept,
      packageTitle: b.packageTitle,
      sellPkr: sell,
      costs: [
        if (match.isNotEmpty)
          CostLine(
              description: 'Backend cost (Service Costing)',
              vendor: '',
              amountPkr: match.first.costPkr * b.travelers),
      ],
      notes: 'Imported from website booking ${b.id.substring(0, 8)}',
    );
    // The file and its sale voucher are two writes. If the second one
    // threw, the file existed with no voucher behind it and nothing on
    // screen said so — the operator saw the dialog close and moved on.
    var fileCreated = false;
    var postedSale = false;
    var postedTax = false;
    try {
      if (!fileExists) {
        await repo.saveDoc('bookingFiles', null, file.toMap(),
            logAs: 'File $fileNo from booking');
        fileCreated = true;
      }
      if (postSale && sell > 0) {
        await seedDefaultAccounts();
        final refNo = stableImportRef('MF-VCH-BK', [b.id]);
        final salePosted =
            await ledgerRefExists(db, refNo, VoucherType.sale);
        final taxPosted = bookingTax <= 0 ||
            await ledgerRefExists(db, '$refNo-TAX', VoucherType.journal);
        if (fileExists && salePosted && taxPosted) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('Booking already imported as $fileNo — '
                    'nothing was posted again.')));
          }
          return;
        }
        // The receivable belongs to a NAMED customer — without partyId
        // the sale sat in the AR control account and no statement, aging
        // or balance ever showed who owed it.
        final partyId = await repo.partyIdFor(
            name: b.customerName, phone: b.phone, type: 'customer');
        if (!salePosted) {
          await repo.saveDoc(
            'finTxns',
            // Deterministic id (audit P-02): a second operator
            // importing the same booking at the same moment writes
            // this same document, not a duplicate sale.
            autoVoucherDocId(refNo, VoucherType.sale),
            FinTxn(
              voucher: VoucherType.sale,
              // The BOOKING's date, not the import's: autoPost's own
              // contract, applied here too. A booking made on the 30th
              // and imported on the 2nd used to land in next month's
              // P&L, and the closed month came up short by that sale.
              date: b.createdAt ?? now,
              debitAccountId: kAccountsReceivableId,
              creditAccountId: salesAccountFor(b.dept),
              // REVENUE, net of tax — the same shape the Invoices screen
              // posts (see _postInvoiceLedger). Tax is a government fee
              // the agency collects and owes onward; it is not income at
              // any point, and crediting the gross figure to sales_<dept>
              // overstated revenue, dept-wise profit, the P&L, Sales by
              // Department and the dashboard's Sales tile by every rupee
              // of it — while Taxes Payable stayed at zero for money
              // owed to the government. The same booking raised through
              // Invoices posted the split correctly, so which button an
              // operator pressed decided the shape of the ledger.
              amountPkr: sell - bookingTax,
              dept: b.dept,
              partyId: partyId,
              approved: ref.read(finPermsProvider).can('approve'),
              description:
                  '${b.packageTitle} · ${b.travelers} travelers · '
                  'booking ${b.id.substring(0, 8)}',
              refNo: refNo,
              createdBy: ref.read(finPermsProvider).email,
            ).toMap(),
            logAs: 'Sale $refNo from booking');
          postedSale = true;
        }
        // The tax leg, as a JOURNAL. Every "sales" report selects on
        // `voucher == sale`, so posting this as a sale would put the tax
        // straight back into the revenue the split exists to take it out
        // of, while also showing it as a liability. Debit receivable,
        // credit liability, no revenue — and the `-TAX` refNo is the
        // same family the invoice path uses, which is what makes a
        // re-import re-sync rather than post a second one.
        if (bookingTax > 0 && !taxPosted) {
          await repo.saveDoc(
              'finTxns',
              // Deterministic id (audit P-02) — see the sale leg above.
              autoVoucherDocId('$refNo-TAX', VoucherType.journal),
              FinTxn(
                voucher: VoucherType.journal,
                date: b.createdAt ?? now,
                debitAccountId: kAccountsReceivableId,
                creditAccountId: kTaxesPayableId,
                amountPkr: bookingTax,
                dept: b.dept,
                partyId: partyId,
                approved: ref.read(finPermsProvider).can('approve'),
                description: 'Tax on $refNo — ${b.customerName}',
                refNo: '$refNo-TAX',
                createdBy: ref.read(finPermsProvider).email,
              ).toMap(),
              logAs: 'Tax on $refNo from booking');
          postedTax = true;
        }
      } else if (fileExists) {
        // The file is in and there is no sale to post — the import
        // genuinely has nothing left to do.
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('Booking already imported as $fileNo — '
                  'nothing was posted again.')));
        }
        return;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(failureBar(
            e.toString().contains('permission-denied')
                ? 'Importing a booking needs finance posting rights — '
                    'ask your Accounts Admin (Finance Users).'
                : fileCreated
                    ? 'File $fileNo was created, but posting failed: $e '
                        'Import the booking again to finish posting — '
                        'the file will not be duplicated.'
                    : 'Import failed: $e'));
      }
      return;
    }
    if (mounted) {
      // A booking taken before the tax component was recorded cannot be
      // split, so the whole figure went to revenue. Said out loud, with
      // the number, because the alternative is a silently overstated
      // P&L that nobody has a reason to go looking for.
      final legacyTax =
          (taxUnknown || taxExceedsSell) && postSale && sell > 0;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: Duration(seconds: legacyTax ? 10 : 4),
          content: Text(
              '${fileExists ? 'File $fileNo already existed; missing '
                  'postings completed' : 'File $fileNo created'}'
              '${postedSale ? ' + sale posted' : ''}.'
              '${legacyTax ? ' This booking has no usable stored tax '
                  'split, so the whole $sell went to revenue — raise a '
                  'tax journal by hand if it was taxed.' : ''}'
              '${postedTax ? ' Tax $bookingTax posted to Taxes '
                  'Payable.' : ''}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(bookingFilesProvider).value ?? const [];
    final shown = _status == 'all'
        ? files
        : files.where((f) => f.status == _status).toList();
    final sell = shown.fold<num>(0, (s, f) => s + f.sellPkr);
    final cost = shown.fold<num>(0, (s, f) => s + f.totalCost);

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Shared SectionToolbar (premium pass): New File stays
          // the one Filled primary; From Booking is Outlined.
          SectionToolbar(
            title: 'File Costing',
            count: shown.length,
            actions: [
              OutlinedButton.icon(
                onPressed: _importingBooking
                    ? null
                    : () => _newFromBooking(context),
                icon: const Icon(Icons.download_outlined, size: 16),
                label: Text(_importingBooking
                    ? 'Importing…'
                    : 'From Booking'),
              ),
              FilledButton.icon(
                onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const _FileDialog(existing: null)),
                icon: const Icon(Icons.create_new_folder_outlined,
                    size: 18),
                label: const Text('New File'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          // The shared SegmentedFilter (mist track, surface pill)
          // replaces the Material SegmentedButton, whose selected
          // segment rendered muted grey. Counts come from the
          // files already loaded — display only. The Sell/Cost/
          // Margin readout becomes a slim summary bar (the
          // Invoices grammar) instead of a loose text strip.
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedFilter(
                options: [
                  SegmentedOption('All', count: files.length),
                  SegmentedOption('Open',
                      count: files
                          .where((f) => f.status == 'open')
                          .length),
                  SegmentedOption('Closed',
                      count: files
                          .where((f) => f.status == 'closed')
                          .length),
                ],
                selectedIndex:
                    _status == 'open' ? 1 : _status == 'closed' ? 2 : 0,
                onChanged: (i) => setState(() =>
                    _status = i == 1 ? 'open' : i == 2 ? 'closed' : 'all'),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md, vertical: AppSpace.sm),
                decoration: BoxDecoration(
                  color: cc.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: cc.line),
                  boxShadow: AppShadows.e1,
                ),
                child: Text(
                    ref.watch(profitVisibleProvider)
                        ? 'Sell ${_rs(sell)} · Cost ${_rs(cost)} · '
                            'Margin ${_rs(sell - cost)}'
                        : 'Sell ${_rs(sell)} · Cost ${_rs(cost)}',
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: shown.isEmpty
                ? (files.isEmpty
                    ? const EmptyState.noneExist(
                        icon: Icons.folder_open_outlined,
                        title: 'No booking files yet',
                        message: 'One file per booking with the '
                            'sell price and every vendor cost — so '
                            'each Umrah group, ticket or tour shows '
                            'its true profit. Start with "New File" '
                            'or "From Booking".',
                      )
                    : const EmptyState.noMatch(
                        title: 'No files in this state',
                        message: 'No booking files match the '
                            'selected status. Try "All".',
                      ))
                : ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final f = shown[i];
                      final margin = f.profit;
                      return Container(
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: ListTile(
                          dense: true,
                          onTap: () => showDialog<void>(
                              context: context,
                              builder: (_) => _FileDialog(existing: f)),
                          leading: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: f.status == 'open'
                                  ? cc.ink500
                                      .withValues(alpha: .08)
                                  : cc.mist,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(f.fileNo,
                                style: AppType.eyebrow(
                                        color: cc.ink700)
                                    .copyWith(fontSize: 10)),
                          ),
                          title: Text(
                              '${f.customerName}'
                              '${f.packageTitle.isEmpty ? '' : ' — ${f.packageTitle}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  AppType.h3().copyWith(fontSize: 14)),
                          subtitle: Text(
                              '${Department.byId(f.dept).label} · '
                              '${f.costs.length} cost line'
                              '${f.costs.length == 1 ? '' : 's'} · '
                              '${f.status.toUpperCase()}',
                              style: AppType.bodySmall()
                                  .copyWith(fontSize: 11)),
                          trailing: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (ref.watch(profitVisibleProvider)) Text('Margin ${_rs(margin)}',
                                  softWrap: false,
                                  style: AppType.h3().copyWith(
                                      fontSize: 14,
                                      color: margin >= 0
                                          ? cc.success
                                          : cc.error,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ])),
                              Text(
                                  'Sell ${_rs(f.sellPkr)} · '
                                  'Cost ${_rs(f.totalCost)}',
                                  softWrap: false,
                                  style: AppType.bodySmall().copyWith(
                                      fontSize: 10.5,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ])),
                            ],
                          ),
                        ),
                      
                    ),
                  );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FileDialog extends ConsumerStatefulWidget {
  const _FileDialog({required this.existing});

  final BookingFile? existing;

  @override
  ConsumerState<_FileDialog> createState() => _FileDialogState();
}

class _FileDialogState extends ConsumerState<_FileDialog> {
  late final TextEditingController _customer =
      TextEditingController(text: widget.existing?.customerName);
  late final TextEditingController _phone =
      TextEditingController(text: widget.existing?.phone);
  late final TextEditingController _package =
      TextEditingController(text: widget.existing?.packageTitle);
  late final TextEditingController _sell = TextEditingController(
      text: '${widget.existing?.sellPkr ?? ''}');
  late final TextEditingController _notes =
      TextEditingController(text: widget.existing?.notes);
  late String _dept = widget.existing?.dept ?? 'umrah';
  late String _status = widget.existing?.status ?? 'open';
  late final List<(TextEditingController, TextEditingController,
          TextEditingController)> _costs = [
    for (final c in widget.existing?.costs ?? const <CostLine>[])
      (
        TextEditingController(text: c.description),
        TextEditingController(text: c.vendor),
        TextEditingController(text: '${c.amountPkr}'),
      ),
  ];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _customer.dispose();
    _phone.dispose();
    _package.dispose();
    _sell.dispose();
    _notes.dispose();
    for (final (a, b, c) in _costs) {
      a.dispose();
      b.dispose();
      c.dispose();
    }
    super.dispose();
  }

  // Display totals through the shared parser (the SaaS costing
  // pattern): an unusable figure reads as 0 in the margin header
  // only — _save blocks on it with the reason named, instead of
  // the old silent `?? 0` saving a Rs 0 file (audit H-19/M-8).
  num get _sellVal => parseMoneyInput(_sell.text).value ?? 0;
  num get _costVal => _costs.fold(
      0,
      (s, c) =>
          s +
          (parseMoneyInput(c.$3.text, allowNegative: true).value ??
              0));

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
      title: Row(children: [
        Expanded(
            child: Text(widget.existing == null
                ? 'New Booking File'
                : 'File ${widget.existing!.fileNo}')),
        ProfitOnly(
          child: Text('Margin ${_rs(_sellVal - _costVal)}',
              style: AppType.h3(
                  color: _sellVal - _costVal >= 0
                      ? cc.success
                      : cc.error)),
        ),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Error pinned above the scroll (was at its bottom,
            // below Notes — §2.20), totals pinned below it: the
            // operator watches Sell/Costs/Margin move while typing
            // cost lines at the top of the form.
            if (_error != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: cc.error.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                      color: cc.error.withValues(alpha: .4)),
                ),
                child: Text(_error!,
                    style: AppType.bodySmall(color: cc.error)),
              ),
              const SizedBox(height: AppSpace.sm),
            ],
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AdaptiveRow(
                      spacing: AppSpace.smd,
                      children: [
                        Expanded(
                          child: TextField(
                              controller: _customer,
                              decoration: const InputDecoration(
                                  labelText: 'Customer / group name *')),
                        ),
                        SizedBox(
                          width: 160,
                          child: TextField(
                              controller: _phone,
                              decoration: const InputDecoration(
                                  labelText: 'Phone')),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.smd),
                    AdaptiveRow(
                      spacing: AppSpace.smd,
                      children: [
                        Expanded(
                          child: TextField(
                              controller: _package,
                              decoration: const InputDecoration(
                                  labelText:
                                      'Package / service (e.g. 15-day Umrah)')),
                        ),
                        SizedBox(
                          width: 160,
                          child: DropdownButtonFormField<String>(
                            initialValue: _dept,
                            decoration:
                                const InputDecoration(labelText: 'Category'),
                            items: [
                              for (final d in _depts)
                                DropdownMenuItem(
                                    value: d,
                                    child: Text(invoiceCategoryLabel(d),
                                        overflow: TextOverflow.ellipsis)),
                            ],
                            onChanged: (v) =>
                                setState(() => _dept = v ?? 'umrah'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.smd),
                    AdaptiveRow(
                      spacing: AppSpace.smd,
                      children: [
                        Expanded(
                          // The shared money field: "250,000" parses with a
                          // live preview; a decimal or typo errors here
                          // instead of saving a Rs 0 sell price.
                          child: MoneyField(
                            label: 'Sell price (PKR) *',
                            controller: _sell,
                            hintText: 'e.g. 250,000',
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: DropdownButtonFormField<String>(
                            initialValue: _status,
                            decoration: const InputDecoration(
                                labelText: 'Status'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'open', child: Text('Open')),
                              DropdownMenuItem(
                                  value: 'closed', child: Text('Closed')),
                            ],
                            onChanged: (v) =>
                                setState(() => _status = v ?? 'open'),
                          ),
                        ),
                      ],
                    ),
              const SizedBox(height: AppSpace.lg),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('VENDOR COSTS',
                      style: AppType.eyebrow(color: cc.textTertiary)),
                  Text('Total ${_rs(_costVal)}',
                      style: AppType.bodySmall().copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [
                            FontFeature.tabularFigures()
                          ])),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _costs.add((
                          TextEditingController(),
                          TextEditingController(),
                          TextEditingController(),
                        ))),
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('Add cost'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              for (var i = 0; i < _costs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  // Below ~520px of dialog width the vendor/amount
                  // stack under the description instead of squeezing
                  // three fields + close into one row (the invoice
                  // editor's pattern). Same controllers/handlers.
                  child: LayoutBuilder(builder: (context, box) {
                    final desc = TextField(
                        controller: _costs[i].$1,
                        decoration: const InputDecoration(
                            hintText: 'Cost item (visa / hotel / '
                                'ticket / transport)',
                            isDense: true));
                    final vendor = TextField(
                        controller: _costs[i].$2,
                        decoration: const InputDecoration(
                            hintText: 'Vendor', isDense: true));
                    // MoneyField (close-out): parser is already
                    // parseMoneyInput, so the swap is display-safe;
                    // the column widens 110 to 170 for the
                    // "Will be saved as" preview. Same controller,
                    // same totals folds.
                    final amount = MoneyField(
                        label: 'Amount',
                        controller: _costs[i].$3,
                        allowNegative: true,
                        hintText: 'PKR',
                        onChanged: (_) => setState(() {}));
                    final remove = IconButton(
                      iconSize: 16,
                      onPressed: () => setState(() {
                        final gone = _costs.removeAt(i);
                        gone.$1.dispose();
                        gone.$2.dispose();
                        gone.$3.dispose();
                      }),
                      icon: const Icon(Icons.close),
                    );
                    if (box.maxWidth < 520) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          desc,
                          const SizedBox(height: AppSpace.sm),
                          Row(children: [
                            Expanded(child: vendor),
                            const SizedBox(width: AppSpace.sm),
                            SizedBox(width: 170, child: amount),
                            remove,
                          ]),
                        ],
                      );
                    }
                    return Row(children: [
                      Expanded(flex: 3, child: desc),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(flex: 2, child: vendor),
                      const SizedBox(width: AppSpace.sm),
                      SizedBox(width: 170, child: amount),
                      remove,
                    ]);
                  }),
                ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                  controller: _notes,
                  maxLines: 2,
                  decoration:
                      const InputDecoration(labelText: 'Notes')),
                  ],
                ),
              ),
            ),
            // Sticky totals footer above the actions (§2.20): the
            // same _sellVal/_costVal folds the title margin reads,
            // always on screen while cost lines are edited.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: AppSpace.smd),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: cc.line)),
              ),
              child: Wrap(
                spacing: AppSpace.lg,
                runSpacing: AppSpace.sm,
                children: [
                  _totalStat('SELL', _rs(_sellVal)),
                  _totalStat('COSTS', _rs(_costVal)),
                  ProfitOnly(
                    child: _totalStat('MARGIN', _rs(_sellVal - _costVal),
                        color: _sellVal - _costVal >= 0
                            ? cc.success
                            : cc.error),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.existing != null)
          TextButton(
            onPressed: _saving
                ? null
                : () async {
              // Was one click, no question, no undo — and a booking file
              // carries its whole cost sheet with it. Finance VOIDS
              // rather than deletes everywhere else in this screen,
              // which is the right pattern; until a file can be voided
              // too, it at least has to be asked about.
              final sure = await confirmDialog(
                context,
                title: 'Delete file ${widget.existing!.fileNo}?',
                message: 'The booking file and its entire cost sheet are '
                    'deleted. Postings already made against it are not '
                    'reversed and will no longer have a file to point '
                    'at. This cannot be undone.',
              );
              if (!sure || !context.mounted) return;
              final gone = await runGuarded(
                  context,
                  () => ref.read(adminRepoProvider).deleteDoc(
                      'bookingFiles', widget.existing!.id,
                      logAs: 'File ${widget.existing!.fileNo} deleted'),
                  success: 'File ${widget.existing!.fileNo} deleted.');
              if (gone && context.mounted) Navigator.pop(context);
            },
            child: Text('Delete',
                style: TextStyle(color: cc.error)),
          ),
        TextButton(
            onPressed:
                _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save File'),
        ),
      ],
      ),
    );
  }

  /// One figure in the sticky totals footer: letterspaced label
  /// over a tabular value (the journal bar's grammar).
  Widget _totalStat(String label, String value, {Color? color}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: AppType.eyebrow(color: cc.textTertiary)
                  .copyWith(fontSize: 9.5, letterSpacing: 1.4)),
          Text(value,
              style: AppType.h3(color: color).copyWith(fontSize: 15,
                  fontFeatures: const [
                    FontFeature.tabularFigures()
                  ])),
        ],
      );

  Future<void> _save() async {
    if (_customer.text.trim().isEmpty) {
      // Was a bare `return` — Save looked dead.
      setState(() => _error = 'Enter the customer name.');
      return;
    }
    // Every amount through the one money parser, as in the SaaS
    // costing dialog: the sell price and each cost line block the
    // save when unreadable instead of silently saving Rs 0, and
    // one parse judges both the keep/drop guard and the saved
    // value — the old guard parsed without the comma-strip the
    // value parse used, so a "12,500" line with no description
    // was dropped entirely (audit H-19/M-8).
    final sellParsed = parseMoneyInput(_sell.text);
    if (sellParsed.isEmpty) {
      setState(() => _error =
          'Enter the sell price — a file saved at Rs 0 shows a '
          'false margin.');
      return;
    }
    if (!sellParsed.isValid) {
      setState(() => _error = 'Sell price: ${sellParsed.error}');
      return;
    }
    final costLines = <CostLine>[];
    for (var i = 0; i < _costs.length; i++) {
      final (desc, vendor, amount) = _costs[i];
      final parsed =
          parseMoneyInput(amount.text, allowNegative: true);
      if (!parsed.isValid) {
        setState(() => _error = 'Cost line ${i + 1}: ${parsed.error}');
        return;
      }
      final value = parsed.value ?? 0;
      if (desc.text.trim().isNotEmpty || value != 0) {
        costLines.add(CostLine(
          description: desc.text.trim(),
          vendor: vendor.text.trim(),
          amountPkr: value,
        ));
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    // Was `MF-FILE-YYMM-<ms % 10000>`: no day in the date part and a
    // ten-second wrap in the suffix, so the same file number came round
    // again and again all month — on the number staff read down the
    // phone.
    final fileNo = widget.existing?.fileNo ?? docNumber('MF-FILE');
    final file = BookingFile(
      fileNo: fileNo,
      customerName: _customer.text.trim(),
      phone: _phone.text.trim(),
      dept: _dept,
      packageTitle: _package.text.trim(),
      sellPkr: sellParsed.value!,
      costs: costLines,
      status: _status,
      notes: _notes.text.trim(),
      createdAt: widget.existing?.createdAt,
    );
    try {
      await ref.read(adminRepoProvider).saveDoc(
          'bookingFiles', widget.existing?.id, file.toMap(),
          logAs: 'Booking file $fileNo');
      if (mounted) Navigator.pop(context);
    } catch (e) {
      // Was try/finally with no catch: a failed save surfaced as an
      // unhandled error and the operator was told nothing at all.
      // The dialog stays open with every field intact.
      if (mounted) {
        setState(() => _error =
            e.toString().contains('permission-denied')
                ? 'Saving a booking file needs finance posting rights.'
                : 'Could not save the file: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// ---------------------------------------------------------------------------
// Chart of accounts
// ---------------------------------------------------------------------------

class _AccountsTab extends ConsumerStatefulWidget {
  const _AccountsTab();

  static bool _seedTried = false;

  @override
  ConsumerState<_AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends ConsumerState<_AccountsTab> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(finAccountsProvider);
    final accounts = accountsAsync.value ?? const [];
    // Opened before the Finance Dashboard ever was: the default chart
    // is created here too, as the empty state promises.
    if (!_AccountsTab._seedTried &&
        accountsAsync.hasValue &&
        accounts.isEmpty) {
      _AccountsTab._seedTried = true;
      Future.microtask(() async {
        try {
          await seedDefaultAccounts();
        } catch (_) {/* re-seeded at first voucher save */}
      });
    }
    // Loading/denied must not render the chart at all-zero balances.
    final txnsAsync = ref.watch(finTxnsProvider);
    if (!txnsAsync.hasValue) {
      return AsyncSection<List<FinTxn>>(
          value: txnsAsync,
          what: 'the chart of accounts',
          onRetry: () => ref.invalidate(finTxnsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final txns = txnsAsync.value!;
    // Search keeps a head when it or any sub-head under it matches.
    final q = _search.text.trim().toLowerCase();
    bool matches(FinAccount a) =>
        q.isEmpty ||
        '${a.name} ${a.id} ${a.group} ${a.type.label}'
            .toLowerCase()
            .contains(q);
    final visible = accounts.where((a) => a.enabled).toList();
    final shownIds = <String>{
      for (final a in visible)
        if (matches(a)) ...[
          a.id,
          if (a.parentId.isNotEmpty) a.parentId,
        ],
    };
    // How many agents, customers and vendors sit under each sub-head.
    final tree = accountTree(
        visible.where((a) => q.isEmpty || shownIds.contains(a.id)));
    final filed = <String, int>{
      for (final a in accounts)
        if (a.id.contains('_') &&
            (isReceivableControl(a.id) || isPayableControl(a.id)))
          a.id: 0,
    };
    for (final p in ref.watch(partiesProvider).value ?? const <Party>[]) {
      final id = subHeadIdOf(p);
      if (filed.containsKey(id)) filed[id] = filed[id]! + 1;
    }

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Shared SectionToolbar (premium pass) — the hand-written
          // title Row drifted from the other finance headers.
          SectionToolbar(
            title: 'Chart of Accounts',
            count: accounts.where((a) => a.enabled).length,
            actions: [
              PdfMenuButton(
                key: const ValueKey('coa-pdf'),
                title: 'Chart of Accounts',
                solid: false,
                bytes: () {
                  final rows = <ReportPdfRow>[];
                  for (final type in AccountType.values) {
                    final list = [
                      for (final a in accounts)
                        if (a.type == type && a.enabled) a,
                    ];
                    if (list.isEmpty) continue;
                    rows.add(ReportPdfRow(
                        [type.label.toUpperCase()], ReportRowKind.group));
                    num sum = 0;
                    for (final a in list) {
                      final bal = accountDisplayBalance(a, txns);
                      sum += bal;
                      rows.add(ReportPdfRow([
                        a.name,
                        a.id,
                        a.group,
                        a.isCash ? 'Cash or bank' : '',
                        bal < 0 ? '(${_n.format(-bal)})' : _n.format(bal),
                      ]));
                    }
                    rows.add(ReportPdfRow([
                      'Total ${type.label.toLowerCase()}',
                      '',
                      '',
                      '',
                      sum < 0 ? '(${_n.format(-sum)})' : _n.format(sum),
                    ], ReportRowKind.total));
                  }
                  return buildReportPdfBytes(
                      title: 'Chart of Accounts',
                      subtitle: 'Every active account with its balance today',
                      facts: [
                        ('Accounts',
                            '${accounts.where((a) => a.enabled).length}'),
                        ('Currency', 'PKR'),
                      ],
                      headers: const [
                        'Account',
                        'Code',
                        'Group',
                        'Kind',
                        'Balance'
                      ],
                      rows: rows,
                      note: 'Balances are shown in the normal direction of '
                          'each account; brackets mean the opposite side.',
                      printedBy:
                          ref.read(staffSelfProvider).value?.name ?? '');
                },
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _showAccountDialog(context, ref, null),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New Account'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          TextField(
            key: const ValueKey('coa-search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search accounts by name, code or group…',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: accounts.where((a) => a.enabled).isEmpty
                ? const EmptyState.noneExist(
                    icon: Icons.account_tree_outlined,
                    title: 'No accounts yet',
                    message: 'The default travel chart is seeded '
                        'automatically — if this stays empty, add '
                        'accounts with "New Account".',
                  )
                : ListView(
              children: [
                for (final type in AccountType.values)
                  if (tree.any((n) => n.account.type == type)) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                          top: AppSpace.md, bottom: AppSpace.sm),
                      child: Row(children: [
                        Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                                color: accountTypeColor(type),
                                shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(type.label.toUpperCase(),
                              style: AppType.eyebrow(
                                  color: cc.textSecondary)),
                        ),
                        Text(
                            _rs(tree
                                .where((n) => n.account.type == type)
                                .fold<num>(
                                    0,
                                    (s, n) =>
                                        s +
                                        accountDisplayBalance(
                                            n.account, txns))),
                            key: ValueKey('coa-total-${type.name}'),
                            style: AppType.h3().copyWith(
                                fontSize: 13.5,
                                color: cc.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ])),
                        const SizedBox(width: 16),
                      ]),
                    ),
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: cc.surface,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: cc.line),
                        boxShadow: AppShadows.e1,
                      ),
                      child: Column(children: [
                        for (final (i, n) in tree
                            .where((n) => n.account.type == type)
                            .indexed) ...[
                          if (i > 0) Divider(height: 1, color: cc.line),
                          // Group heading where a new group starts:
                          // Cash & Bank, Receivables, Operating
                          // Expenses… the chart reads in proper
                          // accounting order.
                          if (n.depth == 0 &&
                              n.account.group.isNotEmpty &&
                              (i == 0 ||
                                  tree
                                          .where((x) =>
                                              x.account.type == type)
                                          .elementAt(i - 1)
                                          .account
                                          .group !=
                                      n.account.group))
                            Container(
                              width: double.infinity,
                              color: cc.mist.withValues(alpha: 0.35),
                              padding: const EdgeInsets.fromLTRB(
                                  16, 7, 16, 7),
                              child: Text(
                                  n.account.group.toUpperCase(),
                                  style: AppType.eyebrow(
                                          color: cc.textTertiary)
                                      .copyWith(fontSize: 10.5)),
                            ),
                          _accountRow(context, ref, n.account, txns,
                              depth: n.depth,
                              kids: n.kids,
                              filed: filed[n.account.id],
                              total: n.kids == 0
                                  ? accountDisplayBalance(n.account, txns)
                                  : accountDisplayBalance(n.account, txns) +
                                      tree
                                          .where((k) =>
                                              k.depth == 1 &&
                                              k.account.parentId ==
                                                  n.account.id)
                                          .fold<num>(
                                              0,
                                              (s, k) =>
                                                  s +
                                                  accountDisplayBalance(
                                                      k.account, txns))),
                        ],
                      ]),
                    ),
                  ],
                // Switched-off accounts, so one can be brought back.
                if (accounts.any((a) => !a.enabled)) ...[
                  Padding(
                    padding: const EdgeInsets.only(
                        top: AppSpace.md, bottom: AppSpace.sm),
                    child: Text('DISABLED ACCOUNTS',
                        style: AppType.eyebrow(color: cc.textTertiary)),
                  ),
                  for (final a in accounts.where((a) => !a.enabled))
                    ListTile(
                      key: ValueKey('account-disabled-${a.id}'),
                      dense: true,
                      title: Text(a.name),
                      subtitle: Text(a.type.label),
                      trailing: TextButton.icon(
                        onPressed: () => runGuarded(
                            context,
                            () => ref
                                .read(adminRepoProvider)
                                .setEnabled('finAccounts', a.id, true),
                            success: '${a.name} is enabled again.'),
                        icon: const Icon(Icons.check_circle_outline,
                            size: 16),
                        label: const Text('Enable again'),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountRow(BuildContext context, WidgetRef ref, FinAccount a,
      List<FinTxn> txns,
      {required int depth,
      required int kids,
      required num total,
      int? filed}) {
    final head = kids > 0;
    return Material(
      color: head ? cc.mist.withValues(alpha: 0.45) : Colors.transparent,
      child: InkWell(
        key: ValueKey('account-row-${a.id}'),
        onTap: () => showDialog<void>(
            context: context, builder: (_) => _LedgerDialog(account: a)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16.0 + depth * 28, 9, 6, 9),
          child: Row(children: [
            Icon(
                depth > 0
                    ? Icons.subdirectory_arrow_right
                    : a.isCash
                        ? Icons.account_balance_outlined
                        : head
                            ? Icons.account_tree_outlined
                            : Icons.menu_book_outlined,
                size: 17,
                color: depth > 0 ? cc.textTertiary : cc.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(accountHeadName(a, kids),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.h3().copyWith(
                            fontSize: 14,
                            fontWeight:
                                head ? FontWeight.w700 : FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                        [
                          if (head)
                            'Head · $kids sub-head${kids == 1 ? '' : 's'}'
                                ' · balance includes sub-heads'
                          else if (depth > 0)
                            'Sub-head'
                          else if (a.group.isNotEmpty)
                            a.group,
                          if (a.isCash) 'Cash or bank',
                          if (filed != null)
                            '$filed account${filed == 1 ? '' : 's'}',
                          'Code ${a.id}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textTertiary)
                            .copyWith(fontSize: 11.5)),
                  ]),
            ),
            const SizedBox(width: 12),
            Text(_rs(total),
                softWrap: false,
                style: AppType.h3().copyWith(
                    fontSize: 14.5,
                    color: total < 0 ? cc.error : null,
                    fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: 8),
            RowActions([
              if (depth == 0)
                RowAction(
                    'Add sub-head under this head',
                    Icons.add_circle_outline,
                    () => _showAccountDialog(context, ref, null,
                        presetParentId: a.id),
                    id: 'account-add-subhead-${a.id}',
                    iconSize: 17),
              RowAction(
                  'Open ledger',
                  Icons.receipt_long_outlined,
                  () => showDialog<void>(
                      context: context,
                      builder: (_) => _LedgerDialog(account: a)),
                  id: 'account-ledger-${a.id}',
                  iconSize: 17),
              RowAction('Edit account', Icons.edit_outlined,
                  () => _showAccountDialog(context, ref, a),
                  id: 'account-edit-${a.id}', iconSize: 17),
              RowAction(
                  'Disable: hide from every picker, keep its history',
                  Icons.block_outlined,
                  () => _retireAccount(context, ref, a, txns),
                  id: 'account-disable-${a.id}',
                  iconSize: 17),
              if (ref.watch(staffSelfProvider).value?.department ==
                  Department.superAdmin)
                RowAction(
                    'Delete account',
                    Icons.delete_outline,
                    () => _retireAccount(context, ref, a, txns,
                        delete: true),
                    id: 'account-delete-${a.id}',
                    color: cc.error,
                    iconSize: 17),
            ]),
          ]),
        ),
      ),
    );
  }

  /// Disables an account, or deletes one that never touched the books.
  /// The built-in accounts the postings rely on can be neither.
  Future<void> _retireAccount(BuildContext context, WidgetRef ref,
      FinAccount a, List<FinTxn> txns,
      {bool delete = false}) async {
    final used = txns
        .where((t) => t.debitAccountId == a.id || t.creditAccountId == a.id)
        .length;
    final bal = accountDisplayBalance(a, txns);
    final why = kDefaultAccounts.containsKey(a.id)
        ? 'This is a built-in account that sales, receipts and payments '
            'post to automatically, so it has to stay.'
        : delete && (used > 0 || a.openingPkr != 0)
            ? 'This account has ${used > 0 ? '$used ledger '
                '${used == 1 ? 'entry' : 'entries'}' : 'an opening balance'}. '
                'Deleting it would break the ledger. Disable it instead.'
            : !delete && bal != 0
                ? 'This account still holds ${_rs(bal)}. Move the balance '
                    'out with a journal entry first, then disable it.'
                : null;
    final messenger = ScaffoldMessenger.of(context);
    if (why != null) {
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text(
                    '${a.name} cannot be ${delete ? 'deleted' : 'disabled'}'),
                content: Text(why),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close')),
                ],
              ));
      return;
    }
    final ok = await confirmDialog(context,
        title: '${delete ? 'Delete' : 'Disable'} ${a.name}?',
        message: delete
            ? 'This account has no entries and will be removed for good.'
            : 'It will no longer be offered when posting. Its history '
                'stays, and it can be enabled again from the bottom of '
                'this list.',
        confirmLabel: delete ? 'Delete' : 'Disable',
        destructive: delete);
    if (!ok) return;
    try {
      final repo = ref.read(adminRepoProvider);
      if (delete) {
        await repo.deleteDoc('finAccounts', a.id,
            logAs: 'account "${a.name}"');
      } else {
        await repo.setEnabled('finAccounts', a.id, false);
      }
      messenger.showSnackBar(SnackBar(
          content: Text('${a.name} ${delete ? 'deleted' : 'disabled'}.')));
    } catch (_) {
      messenger.showSnackBar(SnackBar(
          content: Text('Could not ${delete ? 'delete' : 'disable'} '
              '${a.name}. Try again.')));
    }
  }

  Future<void> _showAccountDialog(
      BuildContext context, WidgetRef ref, FinAccount? existing,
      {String presetParentId = ''}) async {
    final name = TextEditingController(text: existing?.name);
    var groupName = existing?.group ?? '';
    final opening =
        TextEditingController(text: '${existing?.openingPkr ?? 0}');
    var type = existing?.type ?? AccountType.expense;
    var isCash = existing?.isCash ?? false;
    // The head this account sits under; '' for a top-level account.
    // Owner, 25 Dec: every head A to Z, not only customers/vendors —
    // a salary account for each person sits under Salaries & Staff.
    var subHeadOf = existing?.parentId ?? presetParentId;
    final allAccounts =
        ref.read(finAccountsProvider).value ?? const <FinAccount>[];
    // The chart's heads plus the standard heads not in it yet, A to Z.
    final heads =
        offeredHeadAccounts(allAccounts, excludeId: existing?.id ?? '');
    // Keep the current head listed even if it was since disabled, so
    // editing never silently un-files the account.
    if (subHeadOf.isNotEmpty && !heads.any((h) => h.id == subHeadOf)) {
      final current =
          allAccounts.where((a) => a.id == subHeadOf).firstOrNull;
      if (current != null) heads.insert(0, current);
    }
    // An account with sub-heads of its own stays a head: moving it
    // under another head would hide its sub-heads (two levels only).
    final hasKids = existing != null &&
        allAccounts.any((a) => a.parentId == existing.id);
    String? nameError;
    String? openingError;
    var saving = false;
    // N-12 + barrier guard (close-out): dispose on close;
    // PopScope blocks dismiss while saving.
    try {
      await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => PopScope(
          canPop: !saving,
          child: AlertDialog(
          title: Text(existing != null
              ? 'Edit Account'
              : presetParentId.isEmpty
                  ? 'New Account'
                  : 'New Sub-head'),
          content: SingleChildScrollView(child: SizedBox(
            width: dialogWidth(context, 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: InputDecoration(
                        labelText: 'Account name *',
                        errorText: nameError)),
                const SizedBox(height: AppSpace.smd),
                SearchPickerField(
                  key: const ValueKey('account-subhead-of'),
                  label: 'Head account (sub-head under)',
                  hint: 'Not a sub-head — top-level account',
                  searchHint: 'Search heads: salary, rent, sales…',
                  icon: Icons.account_tree_outlined,
                  noneLabel: 'Not a sub-head — top-level account',
                  value: subHeadOf,
                  options: [
                    for (final h in heads)
                      PickOption(h.id, h.name,
                          subtitle: [
                            h.type.label,
                            if (h.group.isNotEmpty) h.group,
                            'Code ${h.id}',
                          ].join(' · '),
                          tag: h.type.label,
                          search: headSearchWords(h)),
                  ],
                  onChanged: hasKids
                      ? null
                      : (v) => setDialogState(() => subHeadOf = v),
                ),
                const SizedBox(height: AppSpace.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                      hasKids
                          ? 'This account has sub-heads of its own, '
                              'so it stays a head account.'
                          : subHeadOf.isEmpty
                              ? 'Choose a head to file this account '
                                  'under it — for a salary account, '
                                  'choose Salaries & Staff.'
                              : 'Filed under '
                                  '${heads.where((h) => h.id == subHeadOf).firstOrNull?.name ?? subHeadOf}'
                                  ' — it takes that head\'s type and '
                                  'group.',
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 11.5)),
                ),
                const SizedBox(height: AppSpace.smd),
                if (subHeadOf.isEmpty) ...[
                  DropdownButtonFormField<AccountType>(
                    isExpanded: true,
                    initialValue: type,
                    decoration:
                        const InputDecoration(labelText: 'Type'),
                    items: [
                      for (final t in AccountType.values)
                        DropdownMenuItem(
                            value: t, child: Text(t.label)),
                    ],
                    onChanged: (v) => setDialogState(() {
                      type = v ?? AccountType.expense;
                      if (!standardGroupsFor(type).contains(groupName)) {
                        groupName = standardGroupsFor(type).first;
                      }
                    }),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  DropdownButtonFormField<String>(
                    key: ValueKey('account-group-$type'),
                    isExpanded: true,
                    initialValue: [
                      ...standardGroupsFor(type),
                      if (groupName.isNotEmpty &&
                          !standardGroupsFor(type).contains(groupName))
                        groupName,
                    ].contains(groupName)
                        ? groupName
                        : standardGroupsFor(type).first,
                    decoration:
                        const InputDecoration(labelText: 'Group'),
                    items: [
                      for (final g in {
                        ...standardGroupsFor(type),
                        if (groupName.isNotEmpty) groupName,
                      })
                        DropdownMenuItem(value: g, child: Text(g)),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => groupName = v ?? groupName),
                  ),
                  const SizedBox(height: AppSpace.smd),
                ],
                // The shared money field: an unreadable opening
                // blocks the save instead of silently becoming
                // Rs 0 (audit M-8).
                MoneyField(
                  label: 'Opening balance (PKR)',
                  controller: opening,
                  allowNegative: true,
                  hintText: 'e.g. 50,000',
                ),
                if (openingError != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  Text(openingError!,
                      style: AppType.bodySmall(color: cc.error)),
                ],
                const SizedBox(height: AppSpace.sm),
                Row(children: [
                  Expanded(
                      child: Text('Cash or bank account',
                          style: AppType.bodySmall())),
                  Switch(
                    value: isCash,
                    activeThumbColor: cc.gold600,
                    onChanged: (v) =>
                        setDialogState(() => isCash = v),
                  ),
                ]),
              ],
            ),
          )),
          actions: [
            TextButton(
                onPressed:
                    saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                if (name.text.trim().isEmpty) {
                  // Was a bare `return` — Save looked dead.
                  setDialogState(
                      () => nameError = 'Enter the account name.');
                  return;
                }
                // One account per name: a second "Test Salary
                // Account" is a duplicate, not a new account.
                final duplicate = allAccounts.where((a) =>
                    a.enabled &&
                    a.id != existing?.id &&
                    a.name.trim().toLowerCase() ==
                        name.text.trim().toLowerCase()).firstOrNull;
                if (duplicate != null) {
                  setDialogState(() => nameError =
                      'An account with this name already exists '
                      '(Code ${duplicate.id}). Open it from the chart '
                      'instead of creating it again.');
                  return;
                }
                final openingParsed = parseMoneyInput(opening.text,
                    allowNegative: true);
                if (!openingParsed.isValid) {
                  setDialogState(() => openingError =
                      'Opening balance: ${openingParsed.error}');
                  return;
                }
                setDialogState(() {
                  nameError = null;
                  openingError = null;
                  saving = true;
                });
                final parent =
                    heads.where((h) => h.id == subHeadOf).firstOrNull;
                final saved = await runGuarded(
                    context,
                    () async {
                    final repo = ref.read(adminRepoProvider);
                    // A standard head chosen for the first time is
                    // created first, then the sub-head under it.
                    if (parent != null &&
                        !allAccounts.any((a) => a.id == parent.id)) {
                      await repo.saveDoc('finAccounts', parent.id,
                          parent.toMap(),
                          logAs: 'Account "${parent.name}"');
                    }
                    await repo.saveDoc(
                    'finAccounts',
                    existing?.id ??
                        accountIdFor(name.text.trim(), subHeadOf,
                            {for (final a in allAccounts) a.id}),
                    FinAccount(
                      name: name.text.trim(),
                      // A sub-head takes its head's type and group:
                      // Salaries & Staff makes it an Operating
                      // Expense, Accounts Receivable a Receivable.
                      type: parent?.type ?? type,
                      group: parent?.group ??
                          (groupName.isEmpty
                              ? standardGroupsFor(type).first
                              : groupName),
                      // Fields the dialog does not SHOW ride through
                      // unchanged — rebuilding from the visible fields
                      // alone silently wiped currency/notes back to
                      // defaults on every edit.
                      parentId: subHeadOf,
                      currency: existing?.currency ?? 'PKR',
                      notes: existing?.notes ?? '',
                      openingPkr: openingParsed.value ?? 0,
                      isCash: isCash,
                      order: existing?.order ?? 99,
                      enabled: existing?.enabled ?? true,
                    ).toMap(),
                    logAs: 'Account "${name.text.trim()}"');
                    },
                    success: 'Account saved.');
                if (context.mounted) {
                  setDialogState(() => saving = false);
                }
                if (saved && context.mounted) Navigator.pop(context);
              },
              child: Text(saving ? 'Saving…' : 'Save'),
            ),
          ],
          ),
        ),
      ),
      );
    } finally {
      name.dispose();
      opening.dispose();
    }
  }
}

/// Ledger of one account: every voucher touching it, running balance.
class _LedgerDialog extends ConsumerWidget {
  const _LedgerDialog({required this.account});

  final FinAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    // `&& t.approved`, matching accountDisplayBalance — see the party
    // ledger above for the same disagreement this prevents.
    final mine = txns
        .where((t) =>
            !t.voided &&
            t.approved &&
            (t.debitAccountId == account.id ||
                t.creditAccountId == account.id))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    var running = switch (account.type) {
      AccountType.asset || AccountType.expense => account.openingPkr,
      _ => account.openingPkr,
    };
    final rows = <List<String>>[
      if (account.openingPkr != 0)
        ['—', 'Opening balance', '', '', _n.format(account.openingPkr)],
    ];
    final byNumber = _invoicesByNumber(
        ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[]);
    // A bank or cash account has one deposit of a payment, whoever's invoices
    // it went on; the account of our customers one line for each of them.
    for (final line in pay.ledgerRows(mine,
        byParty: !account.isCash,
        side: (t) => '${t.debitAccountId == account.id}')) {
      final t = line.first;
      final amount = line.amountPkr;
      final isDebit = t.debitAccountId == account.id;
      final natural = switch (account.type) {
        AccountType.asset || AccountType.expense =>
          isDebit ? amount : -amount,
        _ => isDebit ? -amount : amount,
      };
      running += natural;
      rows.addAll(_bookRows(
          line,
          [
            _d(t.date),
            line.isShared
                ? '${t.voucher.label} — ${pay.paymentWords(line)}'
                : '${t.voucher.label}'
                    '${t.description.isEmpty ? '' : ' — ${t.description}'}',
            isDebit ? _n.format(amount) : '',
            isDebit ? '' : _n.format(amount),
            _n.format(running),
          ],
          words: 1,
          byNumber: byNumber));
    }
    const headers = ['Date', 'Voucher', 'Debit', 'Credit', 'Balance'];

    final balance = Text(_rs(accountDisplayBalance(account, txns)),
        style: AppType.h3());
    return AlertDialog(
      // On a phone the name and the balance side by side folded the
      // name onto four lines: there the balance sits under the name.
      title: MediaQuery.sizeOf(context).width < 560
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${account.name} — Ledger'),
                const SizedBox(height: 4),
                balance,
              ])
          : Row(children: [
              Expanded(child: Text('${account.name} — Ledger')),
              balance,
            ]),
      content: SizedBox(
        width: dialogWidth(context, 640),
        child: _ReportTable(
            headers: headers,
            rows: rows.isEmpty
                ? [
                    ['—', 'No entries yet', '', '', '0']
                  ]
                : rows),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => exportSheet(
              'ledger-${account.name.toLowerCase().replaceAll(' ', '-')}.csv',
              headers,
              rows),
          icon: const Icon(Icons.grid_on_outlined, size: 16),
          label: const Text('Excel'),
        ),
        TextButton.icon(
          onPressed: () => runPdfGuarded(() => exportPdf(
              'Ledger — ${account.name}', headers, rows,
              signature: true)),
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
          label: const Text('PDF'),
        ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Reports
// ---------------------------------------------------------------------------

class _ReportsTab extends ConsumerWidget {
  const _ReportsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A report opened before the ledger has arrived would print an
    // empty, "balanced" statement: hold it until both are in.
    final ledgerReady = ref.watch(finAccountsProvider).hasValue &&
        ref.watch(finTxnsProvider).hasValue;
    ref.watch(partiesProvider);
    // Profit is the CEO's, and whoever the CEO ticked.
    final profit = ref.watch(profitReportsVisibleProvider);
    final reports = <(IconData, String, String, VoidCallback)>[
      if (profit)
        (
          Icons.assessment_outlined,
          'Profit & Loss',
          'Income vs cost of sales vs expenses for any period.',
          () => _pnl(context, ref)
        ),
      // It states retained profit: profit viewers only.
      if (profit)
      (
        Icons.account_balance_outlined,
        'Balance Sheet',
        'Assets vs liabilities & equity with retained profit.',
        () => _balanceSheet(context, ref)
      ),
      (
        Icons.balance_outlined,
        'Trial Balance',
        'Every account with its net debit/credit — must always balance.',
        () => _trialBalance(context, ref)
      ),
      (
        Icons.menu_book_outlined,
        'Cash Book',
        'Every rupee in and out of cash & bank accounts, day by day.',
        () => _cashBook(context, ref, bankOnly: false)
      ),
      (
        Icons.account_balance_wallet_outlined,
        'Bank Book',
        'Bank-account movements only, with in/out totals.',
        () => _cashBook(context, ref, bankOnly: true)
      ),
      (
        Icons.today_outlined,
        'Daily Sales Report',
        'Sales voucher totals per day for any date range.',
        () => _salesReport(context, ref, byMonth: false)
      ),
      (
        Icons.calendar_month_outlined,
        'Monthly Sales Report',
        'Sales voucher totals per month for any range.',
        () => _salesReport(context, ref, byMonth: true)
      ),
      (
        Icons.donut_small_outlined,
        'Sales by Department',
        'Umrah, tours, visas, ticketing, hotels, transport — any period.',
        () => _deptSales(context, ref)
      ),
      (
        Icons.groups_outlined,
        'B2B vs B2C Sales',
        'Agent sales vs retail customer sales for any period.',
        () => _b2bB2cSales(context, ref)
      ),
      if (ref.watch(profitVisibleProvider))
        (
          Icons.fact_check_outlined,
          'Costing Report',
          'Every sale in the console with no vendor cost, by account.',
          () => showCostingReport(context)
        ),
      if (profit)
        (
          Icons.workspaces_outline,
          'Department-wise Profit',
          'Booking-file margins grouped by department.',
          () => _fileProfit(context, ref, byDept: true)
        ),
      if (profit)
        (
          Icons.category_outlined,
          'Service-wise Profit',
          'Booking-file margins grouped by package/service.',
          () => _fileProfit(context, ref, byDept: false)
        ),
      (
        Icons.receipt_long_outlined,
        'Receivables Aging',
        'Who owes you, split 0–30 / 31–60 / 61–90 / 90+ days.',
        () => _aging(context, ref, customers: true)
      ),
      (
        Icons.request_page_outlined,
        'Payables Aging',
        'What you owe airlines, suppliers and operators, by age.',
        () => _aging(context, ref, customers: false)
      ),
      (
        Icons.call_received,
        'Outstanding Receivables',
        'Every customer/agent balance still due, largest first.',
        () => _outstanding(context, ref, receivable: true)
      ),
      (
        Icons.call_made,
        'Outstanding Payables',
        'Every vendor balance you still owe, largest first.',
        () => _outstanding(context, ref, receivable: false)
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Shared SectionToolbar (premium pass) — the tab opened
          // straight into tiles with no header.
          const SectionToolbar(
            title: 'Finance Reports',
            subtitle: 'Every report reads the live ledger — pick '
                'one, choose a period where asked, export to Excel '
                'or PDF.',
          ),
          const SizedBox(height: AppSpace.md),
          // Parent-computed tile widths (the Overview pattern)
          // instead of a fixed 320px grid: 3 across on desktop,
          // 2 on tablet, full-width on a phone.
          LayoutBuilder(builder: (context, constraints) {
            final w = constraints.maxWidth;
            final columns = w >= 1180 ? 3 : w >= 640 ? 2 : 1;
            final width =
                ((w - (columns - 1) * AppSpace.md) / columns)
                    .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.md,
              children: [
                for (final (icon, title, detail, onTap) in reports)
                  SizedBox(
                    width: width,
                    child: Container(
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                        onTap: ledgerReady
                            ? onTap
                            : () => ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(
                                    content: Text('The ledger is still '
                                        'loading. Try again in a '
                                        'moment.'))),
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.md),
                          child: Row(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              // Icon chip in the Posting Center
                              // grammar (navy gradient + ice icon)
                              // instead of a bare decorative glyph.
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  gradient: AppColors.inkGradient,
                                  borderRadius: BorderRadius.circular(
                                      AppRadius.sm),
                                ),
                                child: Icon(icon,
                                    size: 19, color: cc.gold300),
                              ),
                              const SizedBox(width: AppSpace.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(title,
                                        style: AppType.h3()
                                            .copyWith(fontSize: 15)),
                                    const SizedBox(height: 4),
                                    Text(detail,
                                        style: AppType.bodySmall()),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right,
                                  size: 18, color: cc.textTertiary),
                            ],
                          ),
                        ),
                      ),
                    
                    ),
                  ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Future<(DateTime, DateTime)?> _pickRange(BuildContext context) async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: DateTimeRange(
          start: DateTime(now.year, now.month, 1), end: now),
    );
    if (range == null) return null;
    return (
      range.start,
      range.end.add(const Duration(hours: 23, minutes: 59))
    );
  }

  void _trialBalance(BuildContext context, WidgetRef ref) {
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final rowsData = trialBalance(accounts, txns)
        .where((r) => r.debit != 0 || r.credit != 0)
        .toList();
    final totalDr = rowsData.fold<num>(0, (s, r) => s + r.debit);
    final totalCr = rowsData.fold<num>(0, (s, r) => s + r.credit);
    final grouped = trialBySubHead(rowsData, accounts);
    final rows = [
      for (final g in grouped)
        [
          g.label,
          g.total ? '' : g.row!.account.type.label,
          g.debit == 0 ? '' : _n.format(g.debit),
          g.credit == 0 ? '' : _n.format(g.credit),
        ],
      ['TOTAL', '', _n.format(totalDr), _n.format(totalCr)],
    ];
    _showReport(context, 'Trial Balance',
        const ['Account', 'Type', 'Debit', 'Credit'], rows,
        reportKey: 'trial-balance',
        note: totalDr == totalCr
            ? 'Balanced (Dr ${_rs(totalDr)} = Cr ${_rs(totalCr)})'
            : 'OUT OF BALANCE — check opening balances',
        pdf: (hiddenIndexes) {
          final out = <ReportPdfRow>[];
          for (final type in AccountType.values) {
            final list = [
              for (final r in rowsData)
                if (r.account.type == type) r,
            ];
            if (list.isEmpty) continue;
            out.add(ReportPdfRow(
                [type.label.toUpperCase()], ReportRowKind.group));
            for (final g in trialBySubHead(list, accounts)) {
              out.add(ReportPdfRow([
                g.label,
                g.total ? '' : g.row!.account.id,
                g.debit == 0 ? '' : _n.format(g.debit),
                g.credit == 0 ? '' : _n.format(g.credit),
              ], g.total ? ReportRowKind.total : ReportRowKind.normal));
            }
            out.add(ReportPdfRow([
              'Total ${type.label.toLowerCase()}',
              '',
              _n.format(list.fold<num>(0, (s, r) => s + r.debit)),
              _n.format(list.fold<num>(0, (s, r) => s + r.credit)),
            ], ReportRowKind.total));
          }
          out.add(ReportPdfRow(
              ['GRAND TOTAL', '', _n.format(totalDr), _n.format(totalCr)],
              ReportRowKind.total));
          return buildReportPdfBytes(
              title: 'Trial Balance',
              subtitle:
                  'As at ${DateFormat('dd MMM yyyy').format(DateTime.now())}',
              facts: [
                ('Accounts with a balance', '${rowsData.length}'),
                ('Currency', 'PKR'),
              ],
              summary: [
                ('Total debits', 'PKR ${_n.format(totalDr)}'),
                ('Total credits', 'PKR ${_n.format(totalCr)}'),
                (
                  'Difference',
                  totalDr == totalCr
                      ? 'Nil. Balanced'
                      : 'PKR ${_n.format((totalDr - totalCr).abs())}'
                ),
              ],
              headers: [
                for (var i = 0; i < 4; i++)
                  if (!hiddenIndexes.contains(i))
                    const ['Account', 'Code', 'Debit', 'Credit'][i],
              ],
              rows: [
                for (final r in out)
                  ReportPdfRow(
                      filterPrintRow(r.cells, 4, hiddenIndexes), r.kind),
              ],
              note: totalDr == totalCr
                  ? 'The books balance: total debits equal total credits.'
                  : 'OUT OF BALANCE. Check opening balances.',
              printedBy: ref.read(staffSelfProvider).value?.name ?? '');
        });
  }

  Future<void> _pnl(BuildContext context, WidgetRef ref) async {
    final range = await _pickRange(context);
    if (range == null || !context.mounted) return;
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final pnl = profitAndLoss(accounts, txns, range.$1, range.$2);
    final rows = pnlReportRows(pnl, _n.format);
    _showReport(
        context,
        'Profit & Loss (${_d(range.$1)} – ${_d(range.$2)})',
        const ['', 'PKR'],
        rows,
        reportKey: 'profit-loss',
        note: 'Net profit: ${_rs(pnl.netProfit)}');
  }

  Future<void> _cashBook(BuildContext context, WidgetRef ref,
      {required bool bankOnly}) async {
    final range = await _pickRange(context);
    if (range == null || !context.mounted) return;
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    var book = cashBook(accounts, txns, range.$1, range.$2);
    if (bankOnly) {
      // The seeded Bank account counts by ID as well as by name: a
      // renamed bank ("Meezan Current") used to vanish from the
      // Bank Book entirely, and the seeded Cash account is excluded
      // by ID even if somebody renames it with "bank" in the name.
      book = book
          .where((r) =>
              r.account.id != kCashId &&
              (r.account.id == kBankId ||
                  r.account.name.toLowerCase().contains('bank') ||
                  r.account.group.toLowerCase().contains('bank')))
          .toList();
    }
    final inflow =
        book.where((r) => r.signed > 0).fold<num>(0, (s, r) => s + r.signed);
    final outflow =
        book.where((r) => r.signed < 0).fold<num>(0, (s, r) => s - r.signed);
    // A payment that was shared over invoices stands here once, as on the
    // bank's own paper: at its first part, with all of its money.
    final cash = {for (final a in accounts) if (a.isCash) a.id};
    String till(String id) => cash.contains(id) ? id : '';
    final once = {
      for (final p in pay.ledgerRows({for (final r in book) r.txn},
          byParty: false,
          side: (t) => '${till(t.debitAccountId)}|${till(t.creditAccountId)}'))
        p.first.id: p,
    };
    final byNumber = _invoicesByNumber(
        ref.read(invoicesProvider).value ?? const <InvoiceDoc>[]);
    final rows = [
      for (final r in book)
        if (once[r.txn.id] case final line?)
          ..._bookRows(
              line,
              [
                _d(r.txn.date),
                r.account.name,
                line.isShared
                    ? '${r.txn.voucher.label} — ${pay.paymentWords(line)}'
                    : '${r.txn.refNo} · ${r.txn.voucher.label}'
                        '${r.txn.description.isEmpty ? '' : ' — ${r.txn.description}'}',
                r.signed > 0 ? _n.format(line.amountPkr) : '',
                r.signed < 0 ? _n.format(line.amountPkr) : '',
              ],
              words: 2,
              byNumber: byNumber),
      ['TOTAL', '', '', _n.format(inflow), _n.format(outflow)],
    ];
    _showReport(
        context,
        '${bankOnly ? 'Bank' : 'Cash'} Book '
        '(${_d(range.$1)} – ${_d(range.$2)})',
        const ['Date', 'Account', 'Voucher', 'In', 'Out'],
        rows,
        reportKey: bankOnly ? 'bank-book' : 'cash-book',
        note: 'Net movement: ${_rs(inflow - outflow)}');
  }

  void _balanceSheet(BuildContext context, WidgetRef ref) {
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final bs = balanceSheet(accounts, txns);
    final rows = <List<String>>[
      ['ASSETS', ''],
      for (final e in bs.assets.entries)
        ['  ${e.key.name}', _n.format(e.value)],
      ['Total Assets', _n.format(bs.totalAssets)],
      ['LIABILITIES', ''],
      for (final e in bs.liabilities.entries)
        ['  ${e.key.name}', _n.format(e.value)],
      ['Total Liabilities', _n.format(bs.totalLiabilities)],
      ['EQUITY', ''],
      for (final e in bs.equity.entries)
        ['  ${e.key.name}', _n.format(e.value)],
      ['  Retained Profit', _n.format(bs.retainedProfit)],
      ['Total Equity', _n.format(bs.totalEquity)],
      [
        'LIABILITIES + EQUITY',
        _n.format(bs.totalLiabilities + bs.totalEquity)
      ],
    ];
    _showReport(context, 'Balance Sheet (as of ${_d(DateTime.now())})',
        const ['', 'PKR'], rows,
        reportKey: 'balance-sheet',
        note: bs.totalAssets == bs.totalLiabilities + bs.totalEquity
            ? 'Balanced — Assets ${_rs(bs.totalAssets)}'
            : 'Assets ${_rs(bs.totalAssets)} vs L+E '
                '${_rs(bs.totalLiabilities + bs.totalEquity)}');
  }

  Future<void> _salesReport(BuildContext context, WidgetRef ref,
      {required bool byMonth}) async {
    final range = await _pickRange(context);
    if (range == null || !context.mounted) return;
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final data = salesByPeriod(txns, range.$1, range.$2, byMonth: byMonth);
    final total = data.fold<num>(0, (s, r) => s + r.amount);
    final count = data.fold<num>(0, (s, r) => s + r.count);
    final rows = [
      for (final r in data)
        [r.period, '${r.count}', _n.format(r.amount)],
      ['TOTAL', '$count', _n.format(total)],
    ];
    _showReport(
        context,
        '${byMonth ? 'Monthly' : 'Daily'} Sales '
        '(${_d(range.$1)} – ${_d(range.$2)})',
        [byMonth ? 'Month' : 'Date', 'Vouchers', 'Sales PKR'],
        rows,
        reportKey: byMonth ? 'monthly-sales' : 'daily-sales',
        note: 'Total sales: ${_rs(total)}');
  }

  void _fileProfit(BuildContext context, WidgetRef ref,
      {required bool byDept}) {
    final files = ref.read(bookingFilesProvider).value ?? const [];
    final groups = <String, ({num sell, num cost, int count})>{};
    for (final f in files) {
      final key = byDept
          ? Department.byId(f.dept).label
          : (f.packageTitle.isEmpty ? '(unspecified)' : f.packageTitle);
      final prev = groups[key] ?? (sell: 0, cost: 0, count: 0);
      groups[key] = (
        sell: prev.sell + f.sellPkr,
        cost: prev.cost + f.totalCost,
        count: prev.count + 1
      );
    }
    final keys = groups.keys.toList()
      ..sort((a, b) => (groups[b]!.sell - groups[b]!.cost)
          .compareTo(groups[a]!.sell - groups[a]!.cost));
    num sell = 0, cost = 0;
    final rows = <List<String>>[];
    for (final k in keys) {
      final g = groups[k]!;
      sell += g.sell;
      cost += g.cost;
      rows.add([
        k,
        '${g.count}',
        _n.format(g.sell),
        _n.format(g.cost),
        _n.format(g.sell - g.cost),
      ]);
    }
    rows.add([
      'TOTAL', '${files.length}', _n.format(sell), _n.format(cost),
      _n.format(sell - cost) //
    ]);
    _showReport(
        context,
        byDept ? 'Department-wise Profit' : 'Service-wise Profit',
        [
          byDept ? 'Department' : 'Service / Package',
          'Files', 'Sell', 'Cost', 'Margin' //
        ],
        rows,
        reportKey: byDept ? 'department-profit' : 'service-profit',
        note: 'Total margin: ${_rs(sell - cost)} on ${files.length} '
            'file${files.length == 1 ? '' : 's'}');
  }

  Future<void> _b2bB2cSales(BuildContext context, WidgetRef ref) async {
    final range = await _pickRange(context);
    if (range == null || !context.mounted) return;
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final parties = ref.read(partiesProvider).value ?? const [];
    final typeById = {for (final p in parties) p.id: p.type};
    final buckets = <String, ({num amount, int count})>{};
    for (final t in txns) {
      if (t.voided ||
          !t.approved ||
          t.voucher != VoucherType.sale ||
          t.date.isBefore(range.$1) ||
          t.date.isAfter(range.$2)) {
        continue;
      }
      final kind = switch (typeById[t.partyId]) {
        'agent' => 'B2B (agents)',
        'customer' => 'B2C (customers)',
        _ => 'Direct / unlinked',
      };
      final prev = buckets[kind] ?? (amount: 0, count: 0);
      buckets[kind] =
          (amount: prev.amount + t.amountPkr, count: prev.count + 1);
    }
    final total =
        buckets.values.fold<num>(0, (s, b) => s + b.amount);
    final rows = [
      for (final e in buckets.entries)
        [
          e.key,
          '${e.value.count}',
          _n.format(e.value.amount),
          total == 0
              ? ''
              : '${(e.value.amount * 100 / total).toStringAsFixed(1)}%',
        ],
      ['TOTAL', '', _n.format(total), '100%'],
    ];
    _showReport(
        context,
        'B2B vs B2C Sales (${_d(range.$1)} – ${_d(range.$2)})',
        const ['Channel', 'Vouchers', 'Sales PKR', 'Share'],
        rows,
        reportKey: 'b2b-b2c-sales',
        note: 'Total sales: ${_rs(total)}');
  }

  void _outstanding(BuildContext context, WidgetRef ref,
      {required bool receivable}) {
    final parties = ref.read(partiesProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final entries = <(Party, num)>[
      for (final p
          in parties.where((p) => p.enabled && p.isReceivable == receivable))
        (p, partyBalance(p, txns)),
    ]..removeWhere((e) => e.$2 <= 0);
    entries.sort((a, b) => b.$2.compareTo(a.$2));
    final total = entries.fold<num>(0, (s, e) => s + e.$2);
    final rows = [
      for (final (p, bal) in entries)
        [p.name, Party.labelFor(p.type), p.phone, _n.format(bal)],
      ['TOTAL', '', '', _n.format(total)],
    ];
    _showReport(
        context,
        receivable ? 'Outstanding Receivables' : 'Outstanding Payables',
        const ['Party', 'Type', 'Phone', 'Balance PKR'],
        rows,
        reportKey:
            receivable ? 'outstanding-receivables' : 'outstanding-payables',
        note: '${entries.length} parties · total ${_rs(total)}');
  }

  void _aging(BuildContext context, WidgetRef ref,
      {required bool customers}) {
    final parties = ref.read(partiesProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final now = DateTime.now();
    final shown = parties
        .where((p) => p.enabled && p.isReceivable == customers)
        .toList();
    final totals = <num>[0, 0, 0, 0];
    final rows = <List<String>>[];
    for (final p in shown) {
      final aging = partyAging(p, txns, now);
      final total = aging.fold<num>(0, (a, b) => a + b);
      if (total == 0) continue;
      for (var i = 0; i < 4; i++) {
        totals[i] += aging[i];
      }
      rows.add([
        p.name,
        for (final a in aging) a == 0 ? '' : _n.format(a),
        _n.format(total),
      ]);
    }
    rows.add([
      'TOTAL',
      for (final t in totals) _n.format(t),
      _n.format(totals.fold<num>(0, (a, b) => a + b)),
    ]);
    _showReport(
        context,
        customers ? 'Receivables Aging' : 'Payables Aging',
        const ['Party', '0–30', '31–60', '61–90', '90+', 'Total'],
        rows,
        reportKey: customers ? 'receivables-aging' : 'payables-aging');
  }

  Future<void> _deptSales(BuildContext context, WidgetRef ref) async {
    final range = await _pickRange(context);
    if (range == null || !context.mounted) return;
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final txns = ref.read(finTxnsProvider).value ?? const [];
    final pnl = profitAndLoss(accounts, txns, range.$1, range.$2);
    final sales = pnl.income.entries
        .where((e) => e.key.group == 'Sales')
        .toList();
    final total = sales.fold<num>(0, (s, e) => s + e.value);
    final rows = [
      for (final e in sales)
        [
          e.key.name,
          _n.format(e.value),
          total == 0
              ? ''
              : '${(e.value * 100 / total).toStringAsFixed(1)}%',
        ],
      ['TOTAL', _n.format(total), '100%'],
    ];
    _showReport(
        context,
        'Sales by Department (${_d(range.$1)} – ${_d(range.$2)})',
        const ['Department', 'Sales PKR', 'Share'],
        rows,
        reportKey: 'sales-by-department');
  }

  /// One door for every finance report. Print columns (owner,
  /// 26 Dec): the Columns button ticks what shows; the preview table,
  /// the Excel and the PDF all follow the same selection, remembered
  /// per report on this computer. The first column — account, date,
  /// party, the label — always shows. Only the columns this login
  /// was given reach the chooser, so a profit column a staff login
  /// cannot open cannot be ticked back here.
  void _showReport(BuildContext context, String title,
      List<String> headers, List<List<String>> rows,
      {required String reportKey,
      String? note,
      Future<Uint8List> Function(Set<int> hiddenIndexes)? pdf}) {
    var hidden = savedHiddenPrintColumns(reportKey, headers,
        lockedIndexes: const {0});
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final filtered = filterPrintColumns(headers, rows, hidden,
              lockedIndexes: const {0});
          final hiddenIndexes = hiddenPrintColumnIndexes(headers, hidden,
              lockedIndexes: const {0});
          return AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: dialogWidth(context, 640),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (note != null) ...[
                    Text(note,
                        style: AppType.bodySmall(color: cc.ink700)
                            .copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: AppSpace.sm),
                  ],
                  if (hidden.isNotEmpty) ...[
                    Text(
                        '${filtered.headers.length} of ${headers.length} '
                        'columns shown — Columns changes what prints.',
                        key: const ValueKey('report-columns-note'),
                        style: AppType.bodySmall(color: cc.textSecondary)),
                    const SizedBox(height: AppSpace.sm),
                  ],
                  Flexible(
                      child: _ReportTable(
                          headers: filtered.headers, rows: filtered.rows)),
                ],
              ),
            ),
            actions: [
              TextButton.icon(
                key: const ValueKey('report-columns'),
                onPressed: () async {
                  final picked = await showPrintColumnsDialog(
                    context,
                    reportTitle: title,
                    reportKey: reportKey,
                    headers: headers,
                    lockedIndexes: const {0},
                    actionLabel: 'Apply columns',
                  );
                  if (picked != null && context.mounted) {
                    setState(() => hidden = picked);
                  }
                },
                icon: const Icon(Icons.view_column_outlined, size: 16),
                label: Text(hidden.isEmpty
                    ? 'Columns'
                    : 'Columns (${hidden.length} hidden)'),
              ),
              TextButton.icon(
                onPressed: () => exportSheet(
                    '${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}.csv',
                    filtered.headers,
                    filtered.rows,
                    chooseColumns: false),
                icon: const Icon(Icons.grid_on_outlined, size: 16),
                label: const Text('Excel'),
              ),
              // Every statement prints on the same branded sheet, with
              // download, open and print.
              PdfMenuButton(
                key: const ValueKey('report-pdf'),
                title: title,
                solid: false,
                bytes: pdf != null
                    ? () => pdf(hiddenIndexes)
                    : () => buildReportPdfBytes(
                        title: title,
                        facts: [('Lines', '${rows.length}')],
                        headers: filtered.headers,
                        rows: reportRowsOf(filtered.rows),
                        note: note ?? ''),
              ),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close')),
            ],
          );
        },
      ),
    );
  }
}

/// Compact scrollable report table used across statements and reports.
class _ReportTable extends StatefulWidget {
  const _ReportTable({required this.headers, required this.rows});

  final List<String> headers;
  final List<List<String>> rows;

  /// The widest a column of words may grow before it wraps. A
  /// voucher narration on one line made the whole table wider than
  /// its window and pushed the money columns out of sight; a figure
  /// never reaches this width, so figures still stand on one line.
  static const double maxWordsWidth = 360;

  /// A column of words never wraps narrower than this, and where a cell has
  /// lines of its own not narrower than one number: a payment and the invoices
  /// it went on, none of them broken in two on a phone.
  static const double minWordsWidth = 120;
  static const double minNumberWidth = 160;

  /// What a column of dates or figures is allowed: wider than this,
  /// unwrapped, it cannot stand beside the words in a 640 px window.
  static const double figureColumnWidth = 100;

  /// A cell of words, as against a date, a figure, a dash or a short
  /// label: it is what pushes a table past its window when left on one
  /// line.
  static bool isWords(String cell) =>
      cell.length > 12 && !RegExp(r'^[\d,.\-—()%/\s]*$').hasMatch(cell);

  /// How wide a column of words may be in a window [width] wide when
  /// [columns] columns hold [wordColumns] of words: the window less a
  /// figure column's worth for every other column, shared among the
  /// word columns, between [minWordsWidth] and [maxWordsWidth]. A
  /// five-column cash book (two of words) then fits a 640 px window
  /// instead of carrying its In and Out off the right edge.
  static double wordsWidth(double width, int columns, int wordColumns,
      {double least = minWordsWidth}) {
    if (!width.isFinite || wordColumns == 0) return maxWordsWidth;
    final share = (width - (columns - wordColumns) * figureColumnWidth) /
        wordColumns;
    return share.clamp(least, maxWordsWidth).toDouble();
  }

  @override
  State<_ReportTable> createState() => _ReportTableState();
}

class _ReportTableState extends State<_ReportTable> {
  // One controller for the sideways scroll and its bar, so the bar
  // is drawn and stays visible: a reader on a phone could not tell
  // that the columns off the right edge were there at all. The bar
  // stands outside the up-and-down scroller, at the foot of the
  // window: inside it, it lay under the last row of a long ledger.
  final _sideways = ScrollController();

  @override
  void dispose() {
    _sideways.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final headers = widget.headers;
    final rows = widget.rows;
    final wordColumns = [
      for (var i = 0; i < headers.length; i++)
        rows.any((r) => i < r.length && _ReportTable.isWords(r[i])),
    ].where((w) => w).length;
    final least = rows.any((r) => r.any((cell) => cell.contains('\n')))
        ? _ReportTable.minNumberWidth
        : _ReportTable.minWordsWidth;
    // Horizontal scroll inside the vertical one: a 5-column ledger
    // table crushed its money columns at 390px. Tabular figures
    // on every cell so amounts line up digit for digit.
    // Columns as wide as their words: a flexible column inside a
    // sideways scroller has no width to share and draws nothing.
    return LayoutBuilder(builder: (context, box) => Scrollbar(
      controller: _sideways,
      thumbVisibility: true,
      notificationPredicate: (n) => n.depth == 1,
      child: SingleChildScrollView(
        child: SingleChildScrollView(
        controller: _sideways,
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
        constraints: BoxConstraints(
            minWidth: box.maxWidth.isFinite ? box.maxWidth : 0),
        child: Table(
        key: const ValueKey('report-table'),
        // No flex: with it every column was raised to a fifth of the
        // window whatever its words needed, so one wide column of
        // words pushed Credit and Balance out of sight. Without it
        // each column is as wide as its words and only the slack is
        // shared; a table wider than its window scrolls sideways.
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder(
          horizontalInside:
              BorderSide(color: cc.line.withValues(alpha: .7)),
        ),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(color: cc.ink800),
            children: [
              for (final h in headers)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 7),
                  child: Text(h,
                      style: AppType.eyebrow(color: cc.onAccent)
                          .copyWith(fontSize: 10)),
                ),
            ],
          ),
          for (final row in rows)
            TableRow(
              children: [
                for (var i = 0; i < headers.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                          // A figure keeps its one line however large
                          // the text is.
                          maxWidth: i < row.length &&
                                  _ReportTable.isWords(row[i])
                              ? _ReportTable.wordsWidth(
                                  box.maxWidth, headers.length, wordColumns,
                                  least: least)
                              : double.infinity),
                      child: Text(i < row.length ? row[i] : '',
                          style: AppType.bodySmall(
                                  color: cc.textPrimary)
                              .copyWith(fontSize: 12, fontFeatures: const [
                            FontFeature.tabularFigures()
                          ])),
                    ),
                  ),
              ],
            ),
        ],
        ),
        ),
        ),
      ),
    ));
  }
}


/// What a voucher is for, for its PDF: the services of the invoice it
/// belongs to (a receipt names its invoice; a vendor cost bill and
/// its reversal carry the invoice in their reference —
/// `<invoice>-COST-<n>` / `…-REV` — and in [FinTxn.invoiceId]), then
/// who entered it and when. [txns] lets a reversal written before
/// reversals carried the bill's words still show the cost it reverses.
List<String> voucherDetailLines(FinTxn txn, List<InvoiceDoc> docs,
    {List<FinTxn> txns = const []}) {
  InvoiceDoc? named;
  for (final d in docs) {
    if (d.number.isNotEmpty && d.number == txn.refNo) {
      named = d;
      break;
    }
  }
  InvoiceDoc? invoice = named;
  if (named != null && named.kind == 'receipt') {
    invoice = null;
    for (final d in docs) {
      if (d.kind == 'invoice' && d.number == named.relatedNumber) {
        invoice = d;
        break;
      }
    }
  }
  // A cost bill / reversal never equals the invoice number, so the
  // exact match above misses it: resolve by the linked invoice id,
  // else by the `<invoice>-COST-` reference prefix.
  // A payment settling a bill: its own reference is the payment
  // number, the bill stands in billId / its words. Resolve through
  // the bill or the paper shows only "Entered by" (owner, 26 Dec).
  final settledRef = settledCostBillRef(txn, txns: txns);
  final settledBill = settledCostBill(txn, txns);
  final vendorPaper = txn.voucher == VoucherType.bill ||
      txn.refNo.contains('-COST-') ||
      settledRef != null;
  invoice ??= linkedInvoiceOf(txn, docs, txns: txns);
  // The bill a reversal takes back, for reversals whose own
  // description is only "Reversal of …".
  FinTxn? reversedBill;
  if (txn.refNo.endsWith('-REV')) {
    final billRef = txn.refNo.substring(0, txn.refNo.length - 4);
    for (final t in txns) {
      if (t.refNo == billRef) {
        reversedBill = t;
        break;
      }
    }
  }
  final costWords =
      (reversedBill ?? settledBill)?.description.trim() ?? '';
  final lineIndex = costLineIndexOf(
      txn.description.isNotEmpty && costLineIndexOf(txn.description) != null
          ? txn.description
          : costWords);
  // A cost bill whose description carries no "Line n" tag still names
  // its line in its reference (`<invoice>-COST-1` is line 1): without
  // this the voucher Details showed the title alone and every entered
  // fact — check-out, room, adults, nights — went missing (owner,
  // 25 Dec, MF-INV-20261222-0011-COST-1).
  var costIndexes = costLineIndexesOf(
      txn.description.isNotEmpty && costLineIndexOf(txn.description) != null
          ? txn.description
          : costWords);
  if (costIndexes.isEmpty) {
    final m = RegExp(r'-COST-(\d+)')
        .firstMatch(settledRef ?? txn.refNo);
    final n = m == null ? null : int.tryParse(m.group(1)!);
    if (n != null && n >= 1) costIndexes = [n - 1];
  }
  return [
    if (named != null && named.kind == 'receipt') ...[
      if (named.moneyOnAccount)
        'On account'
      else if ((named.relatedNumber ?? '').isNotEmpty)
        'Against invoice ${named.relatedNumber}',
      if ((named.paymentMethod ?? '').isNotEmpty)
        'Method: ${named.paymentMethod}',
    ],
    if (settledRef != null && txn.refNo != settledRef)
      'Against vendor bill $settledRef',
    if (invoice != null && txn.refNo != invoice.number)
      'Against invoice ${invoice.number}',
    if (reversedBill != null &&
        costWords.isNotEmpty &&
        !txn.description.contains(costWords))
      costEntryWords(reversedBill).trim(),
    if (invoice != null) ...[
      'Customer: ${invoice.customerName}',
      if (invoice.agencyName.isNotEmpty)
        'Agency: ${invoice.agencyName}',
      if (invoice.bookingNumber.isNotEmpty)
        'Booking: ${invoice.bookingNumber}',
      if (invoice.quotationNumber.isNotEmpty)
        'Quotation: ${invoice.quotationNumber}',
      if (invoice.serviceCategory.isNotEmpty)
        'Service: ${invoice.serviceCategory}',
      // Owner rule: a vendor bill / cost voucher carries ONLY the
      // service line(s) this vendor's cost is for — that line in
      // full, passenger names and every fact as the invoice shows
      // them, never the invoice's other services. The amount is
      // the vendor COST, so no selling price or price calculation
      // is printed here, neither as a fact nor in the title ("@ SAR
      // 555" on a line made from a quotation).
      if (vendorPaper) ...[
        for (final i in costIndexes)
          if (i < invoice.items.length) ...[
            '${invoice.items[i].qty > 1 && !isLegacyPerPersonTransport(invoice.items[i]) ? '${invoice.items[i].qty} × ' : ''}'
                '${withoutOurRate(invoice.items[i].title)}',
            for (final row in invoice.items[i].detailRows)
              if (!saysOurPrice(row)) '   ${withoutOurRate(row)}',
            // Nights from the entered check-in/out when not stored.
            if (!invoice.items[i].details
                .any((d) => d.label.toLowerCase() == 'nights')) ...[
              () {
                DateTime? day(String label) {
                  for (final d in invoice!.items[i].details) {
                    if (d.label == label) return DateTime.tryParse(d.value);
                  }
                  return null;
                }

                final a = day('Check-in'), b = day('Check-out');
                if (a == null || b == null) return '';
                final nights = b.difference(a).inDays;
                return nights > 0 ? '   Nights: $nights' : '';
              }(),
            ].where((s) => s.isNotEmpty),
          ],
      ] else if (lineIndex != null && lineIndex < invoice.items.length)
        invoice.items[lineIndex].statementLine
      else
        ...invoice.detailLines,
    ],
    // The whole working at the end, unit rate first (per person,
    // or per vehicle for transport), then the total this voucher
    // posts — for this vendor's service only. A bill that carries the
    // working it was entered with is told in those words: a hotel cost
    // per room per night, or for the whole stay, is no sum per person.
    if (invoice != null && vendorPaper) ...[
      () {
        final inv = invoice!;
        // The working the bill was entered with, as the costing window
        // wrote it: a hotel's room rate × rooms × nights, a per-person
        // stay rate, a total. The paper repeats that, never a per-person
        // rate worked back from the sum the vendor did not quote. Only
        // an old total-only bill, or one whose words no longer come to
        // the rupees posted, has its unit rate derived below.
        for (final entry in [
          if (txn.voucher != VoucherType.payment) txn,
          ?reversedBill
        ]) {
          final working = enteredCostWorking(entry);
          if (working.isNotEmpty) return 'Calculation: $working';
        }
        final indexes = costIndexes;
        final units = indexes
            .where((i) => i < inv.items.length)
            .fold<int>(
                0, (a, i) => a + costUnitsOnInvoiceLine(inv.items[i]));
        if (units < 1) {
          return 'Calculation: PKR '
              '${MoneyFormat().format(txn.amountPkr)}';
        }
        final foreign = txn.currency != 'PKR' && txn.amountFx > 0;
        final perVehicle = indexes
            .where((i) => i < inv.items.length)
            .every((i) => isTransportLine(inv.items[i]));
        final unitFx =
            money2((foreign ? txn.amountFx : txn.amountPkr) / units);
        return 'Calculation: '
            '${perVehicle ? perVehicleCostWords(currency: foreign ? txn.currency : 'PKR', perVehicleFx: unitFx, vehicles: units, fxAmount: txn.amountFx, fxRate: txn.fxRate, amountPkr: txn.amountPkr) : perPersonCostWords(currency: foreign ? txn.currency : 'PKR', perPersonFx: unitFx, persons: units, fxAmount: txn.amountFx, fxRate: txn.fxRate, amountPkr: txn.amountPkr)}';
      }(),
    ],
    for (final f in txn.details)
      if (f.v.trim().isNotEmpty) '${f.l}: ${f.v}',
    if (txn.createdBy.isNotEmpty)
      'Entered by ${txn.createdBy}'
          '${txn.createdAt == null ? '' : ' on ${DateFormat('d MMM y, HH:mm').format(txn.createdAt!.toLocal())}'}',
  ];
}


// Four icons beside a name left the name a few letters wide on a
// phone. There they fold into one menu; a desktop keeps the icons.
extension on List<(String?, IconData, String, VoidCallback, bool)> {
  List<Widget> asPhoneMenu(BuildContext context) {
    if (isEmpty) return const [];
    if (kMobileBefore || MediaQuery.sizeOf(context).width >= 600) {
      return [
        for (final (key, icon, tip, run, danger) in this)
          IconButton(
            key: key == null ? null : ValueKey(key),
            iconSize: 16,
            tooltip: tip,
            onPressed: run,
            icon: Icon(icon, color: danger ? cc.error : null),
          ),
      ];
    }
    return [
      PopupMenuButton<int>(
        key: const ValueKey('party-actions-menu'),
        tooltip: 'Actions',
        icon: const Icon(Icons.more_vert),
        onSelected: (i) => this[i].$4(),
        itemBuilder: (_) => [
          for (var i = 0; i < length; i++)
            PopupMenuItem<int>(
              key: this[i].$1 == null ? null : ValueKey(this[i].$1!),
              value: i,
              child: Row(children: [
                Icon(this[i].$2,
                    size: 18, color: this[i].$5 ? cc.error : null),
                const SizedBox(width: AppSpace.sm2),
                Flexible(
                    child: Text(this[i].$3.split(':').first,
                        style: this[i].$5
                            ? TextStyle(color: cc.error)
                            : null)),
              ]),
            ),
        ],
      ),
    ];
  }
}

/// A name by its letters and figures alone, in any script, so that
/// "Sample-Agency  One" and "sample agency one" are the same.
String _plainName(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// The bill of an invoice line: MF-INV-…-COST-2.
final _costRef = RegExp(r'^(.+)-COST-\d+$');

/// Opens Costs and vendors on an invoice that is not among the loaded
/// ones, by the number that stands in the bill's reference.
Future<void> _costsOfOlderInvoice(BuildContext context, String refNo) async {
  final number = _costRef.firstMatch(refNo)!.group(1)!;
  try {
    final q = await FirebaseFirestore.instance
        .collection('invoices')
        .where('number', isEqualTo: number)
        .limit(1)
        .get();
    if (!context.mounted) return;
    if (q.docs.isEmpty) {
      showRootSnack('Invoice $number was not found.', error: true);
      return;
    }
    final d = q.docs.first;
    await showInvoiceCosts(context, InvoiceDoc.fromMap(d.id, d.data()));
  } catch (_) {
    showRootSnack('Invoice $number could not be read. Try again.',
        error: true);
  }
}
